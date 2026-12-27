#!/usr/bin/env bash
# lib/tray.sh — daemon do systray (ícone de bandeja) do full-upgrade.
# Dependência opcional: yad (e notify-send p/ notificações). Gateado por `has`.
# Sourced por full-upgrade.sh. Não executar direto.
#
# Camadas:
#   1) Funções PURAS (sem yad, sem rede) — testáveis via bats:
#      tray_compute_state, tray_icon_name_for_state, tray_tooltip_for_state,
#      tray_summary_counts, tray_summary_reboot_reason, tray_extract_json_field,
#      tray_count_list, tray_total_updates.
#   2) Funções de I/O leve: resolve ícone, lê último summary JSONL, probe do lock.
#   3) Loop yad (--notification --listen) + notificações em transições de estado.
#
# Estado (prioridade): running > error > attention > updates > idle
#   running   — full-upgrade em execução (lock ativo)
#   error     — último run real com fail
#   attention — último run com item doctor em todo (reboot/CVE/...)
#   updates   — checkupdates/AUR sinalizam pacotes
#   idle      — tudo em dia
# shellcheck shell=bash
# shellcheck disable=SC2034  # globais cross-module

# ── Paths de estado do tray ────────────────────────────────────────────────────
TRAY_STATE_FILE="${LOG_DIR}/tray-state.json"
TRAY_PID_FILE="${XDG_RUNTIME_DIR:-/tmp}/full-upgrade-tray.pid"
TRAY_LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/full-upgrade-tray.lock"
FU_RUN_LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/full-upgrade.lock"

# ─────────────────────────────────────────────────────────────────────────────
# Camada 1 — funções PURAS (sem I/O, sem yad)
# ─────────────────────────────────────────────────────────────────────────────

# Conta linhas não-vazias em stdin. Puro; usado p/ contar pacotes de updates.
tray_count_list() {
  local n
  n=$(grep -cve '^[[:space:]]*$' 2>/dev/null) || n=0
  printf '%s' "$n"
}

# Soma de contagens. Uso: tray_total_updates <repo> <aur> [flatpak]
tray_total_updates() {
  local total=0 v
  for v in "$@"; do
    [[ "$v" =~ ^[0-9]+$ ]] && total=$(( total + v ))
  done
  printf '%s' "$total"
}

# Extrai um campo JSON (string ou numérico) de uma linha JSON. Puro.
# Uso: tray_extract_json_field <linha_json> <campo>
tray_extract_json_field() {
  local line="$1" field="$2" v
  [[ -n "$line" && -n "$field" ]] || return 1
  v=$(printf '%s' "$line" | grep -oE "\"${field}\":\"[^\"]*\"|\"${field}\":-?[0-9]+" | head -1)
  [[ -n "$v" ]] || return 1
  v="${v#*:}"
  v="${v#\"}"; v="${v%\"}"
  printf '%s' "$v"
}

# Contas do último summary. Puro.
# Uso: tray_summary_counts <linha_summary>  ->  "todo fail reboot_flag"
tray_summary_counts() {
  local line="$1"
  [[ -n "$line" ]] || { printf '0 0 0'; return 0; }
  local todo fail reboot
  todo=$(tray_extract_json_field "$line" todo)
  fail=$(tray_extract_json_field "$line" fail)
  [[ "$todo" =~ ^[0-9]+$ ]] || todo=0
  [[ "$fail" =~ ^[0-9]+$ ]] || fail=0
  if tray_summary_has_reboot "$line"; then reboot=1; else reboot=0; fi
  printf '%s %s %s' "$todo" "$fail" "$reboot"
}

# 1 se a linha summary tem reboot_recommendation não-vazia. Puro.
tray_summary_has_reboot() {
  local line="$1"
  [[ -n "$line" ]] || return 1
  local rr
  rr=$(tray_summary_reboot_reason "$line")
  [[ $rr == *[![:space:]]* ]]
}

# Texto do reboot_recommendation de uma linha summary. Puro.
tray_summary_reboot_reason() {
  local line="$1"
  [[ -n "$line" ]] || return 0
  printf '%s' "$line" | sed -nE 's/.*"reboot_recommendation":"([^"]*)".*/\1/p'
}

# Calcula o estado a partir das entradas. Puro.
# Uso: tray_compute_state <running:0|1> <fail> <todo> <updates>
tray_compute_state() {
  local running="$1" fail="$2" todo="$3" updates="$4"
  (( running )) && { printf 'running'; return 0; }
  [[ "$fail" =~ ^[0-9]+$ ]] || fail=0
  [[ "$todo" =~ ^[0-9]+$ ]] || todo=0
  [[ "$updates" =~ ^[0-9]+$ ]] || updates=0
  (( fail > 0 ))   && { printf 'error';     return 0; }
  (( todo > 0 ))   && { printf 'attention'; return 0; }
  (( updates > 0 )) && { printf 'updates';   return 0; }
  printf 'idle'
}

# Nome lógico do ícone (sem extensão/caminho) por estado. Puro.
tray_icon_name_for_state() {
  case "$1" in
    running)   printf 'full-upgrade-tray-running' ;;
    error)     printf 'full-upgrade-tray-error' ;;
    attention) printf 'full-upgrade-tray-attention' ;;
    updates)   printf 'full-upgrade-tray-updates' ;;
    idle|*)    printf 'full-upgrade-tray-idle' ;;
  esac
}

# "1 pendência" / "2 pendências". Puro. Uso: tray_plural <n> <singular> <plural>
tray_plural() {
  if [[ "$1" == 1 ]]; then printf '%s %s' "$1" "$2"; else printf '%s %s' "$1" "$3"; fi
}

# Tooltip curto (PT-BR) por estado. Puro.
# Uso: tray_tooltip_for_state <state> <updates> <todo> <fail> <reboot_reason>
tray_tooltip_for_state() {
  local state="$1" updates="$2" todo="$3" fail="$4" reboot="${5:-}"
  case "$state" in
    running) printf 'full-upgrade: executando…' ; return 0 ;;
    error)   printf 'full-upgrade: último run com %s' "$(tray_plural "$fail" falha falhas)"; return 0 ;;
  esac
  local -a parts=()
  if [[ $reboot == *[![:space:]]* ]]; then parts+=("Reboot pendente"); fi
  # "pendência" e não "todo": tray_last_doctor_pending_items conta warn, todo
  # e fail juntos, então rotular tudo de todo mente sobre o run (um run com
  # 0 todo e 2 warn aparecia como "2 doctor todo").
  [[ "$todo" =~ ^[0-9]+$ ]] && (( todo > 0 )) && parts+=("$(tray_plural "$todo" pendência pendências)")
  [[ "$updates" =~ ^[0-9]+$ ]] && (( updates > 0 )) && parts+=("$(tray_plural "$updates" atualização atualizações)")
  if (( ${#parts[@]} == 0 )); then
    printf 'full-upgrade: sistema atualizado'
    return 0
  fi
  local joined="" part
  for part in "${parts[@]}"; do
    if [[ -z "$joined" ]]; then joined="$part"; else joined="${joined} · ${part}"; fi
  done
  printf 'full-upgrade: %s' "$joined"
}

# Texto curto do "badge" (rótulo ao lado do ícone no painel, via AppIndicator
# set_label). Puro. Mostra o número de itens acionáveis por estado:
#   updates -> total de atualizações | attention -> nº de todos (ou "!" se só reboot)
#   error -> nº de falhas | running/idle -> vazio (sem badge).
# Uso: tray_badge_text <state> <updates> <todo> <fail>
tray_badge_text() {
  local state="$1" updates="$2" todo="$3" fail="$4"
  [[ "$updates" =~ ^[0-9]+$ ]] || updates=0
  [[ "$todo" =~ ^[0-9]+$ ]] || todo=0
  [[ "$fail" =~ ^[0-9]+$ ]] || fail=0
  case "$state" in
    updates)   (( updates > 0 )) && printf '%s' "$updates" ;;
    attention) if (( todo > 0 )); then printf '%s' "$todo"; else printf '!'; fi ;;
    error)     (( fail > 0 )) && printf '%s' "$fail" ;;
    *)         printf '' ;;
  esac
}

# Tempo relativo curto (PT-BR) a partir de um timestamp ISO-8601. Determinístico
# quando o "agora" (epoch) é passado em $2; senão usa a hora atual. rc 0 sempre;
# string vazia se o timestamp não puder ser parseado.
# Uso: tray_relative_time <iso8601> [now_epoch]  ->  "agora" | "há N min" | "há N h" | "há N d"
tray_relative_time() {
  local iso="$1" now="${2:-}" ts delta
  [[ $iso == *[![:space:]]* ]] || { printf ''; return 0; }
  ts=$(date -d "$iso" +%s 2>/dev/null) || { printf ''; return 0; }
  [[ "$ts" =~ ^[0-9]+$ ]] || { printf ''; return 0; }
  [[ "$now" =~ ^[0-9]+$ ]] || now=$(date +%s)
  delta=$(( now - ts ))
  (( delta < 0 )) && delta=0
  if   (( delta < 60 ));    then printf 'agora'
  elif (( delta < 3600 ));  then printf 'há %d min' "$(( delta / 60 ))"
  elif (( delta < 86400 )); then printf 'há %d h' "$(( delta / 3600 ))"
  else                           printf 'há %d d' "$(( delta / 86400 ))"
  fi
}

# ─────────────────────────────────────────────────────────────────────────────
# Camada 2 — I/O leve (sem yad)
# ─────────────────────────────────────────────────────────────────────────────

# JSONL completo mais recente de um run REAL. Ignora dry-runs e o run atual
# enquanto ele ainda não escreveu summary, para o tray não "esquecer" pendências
# do último Doctor/upgrade durante a execução de outro comando.
tray_latest_completed_real_jsonl() {
  local f first filtered=""
  while IFS= read -r f; do
    [[ -r "$f" ]] || continue
    # Predicado compartilhado com --history e --report (lib/json.sh): antes cada
    # consumidor decidia por conta própria o que era "run real", e só o tray
    # decidia.
    jsonl_is_dry_run "$f" && continue
    grep -q '"event":"summary"' "$f" 2>/dev/null || continue
    # Um --only bem-sucedido não comprova a resolução das falhas do
    # sistema. Use o último ciclo completo/resume como referência. Preserve
    # um erro novo no filtro e o resultado parcial se for o único histórico.
    IFS= read -r first < "$f" || first=""
    if [[ "$first" == *'"scope":"filtrado"'* ]] &&
       ! grep -Eq '"event":"step".*"status":"(warn|todo|fail)"' "$f"; then
      [[ -n "$filtered" ]] || filtered="$f"
      continue
    fi
    printf '%s\n' "$f"
    return 0
  done < <(jsonl_files_newest_first)
  if [[ -n "$filtered" ]]; then
    printf '%s\n' "$filtered"
    return 0
  fi
  return 1
}

# Última linha "summary" do JSONL real completo mais recente (rc 1 se indisponível).
tray_last_summary_line() {
  local jsonl
  jsonl=$(tray_latest_completed_real_jsonl 2>/dev/null) || return 1
  grep '"event":"summary"' "$jsonl" 2>/dev/null | tail -1
}

# "todo fail reboot" do último run real (0 0 0 se não houver).
tray_last_summary_counts() {
  local line
  line=$(tray_last_summary_line 2>/dev/null) || { printf '0 0 0'; return 0; }
  tray_summary_counts "$line"
}

# Itens pendentes (warn/todo/fail) do último run real completo, de qualquer
# categoria — não só Doctor.
# Formato por linha: "<símbolo> Nome do step (sem prefixo 'Doctor: ') — motivo
# (completo)". Sem o "status:" textual (redundante com o símbolo) e sem
# "Doctor: " (redundante com o rótulo do submenu "A resolver") —
# o motivo era truncado no meio da frase pelo limite de largura do popup.
tray_last_doctor_pending_items() {
  local jsonl line step status reason sym
  jsonl=$(tray_latest_completed_real_jsonl 2>/dev/null) || return 0
  while IFS= read -r line; do
    [[ "$line" == *'"event":"step"'* ]] || continue
    # O campo manteve o nome histórico doctor_pending por compatibilidade, mas
    # o tray expõe TODA pendência acionável do run, de qualquer categoria. O
    # filtro antigo (doctor|final) escondia todo/warn de categorias como ai,
    # lang e cleanup — e como este contador sobrescreve o `todo` do summary em
    # tray_check_now, o badge e o estado ficavam menores que o run real
    # (2 todo no resumo viravam "1 pendência" no tray).
    status=$(tray_extract_json_field "$line" status 2>/dev/null || true)
    case "$status" in warn|todo|fail) ;; *) continue ;; esac
    step=$(tray_extract_json_field "$line" step 2>/dev/null || true)
    reason=$(tray_extract_json_field "$line" reason 2>/dev/null || true)
    [[ -n "$step" ]] || continue
    step="${step#Doctor: }"
    case "$status" in
      warn) sym="${SYM_WARN:-!!}" ;;
      todo) sym="${SYM_TODO:-->}" ;;
      fail) sym="${SYM_FAIL:-XX}" ;;
    esac
    if [[ $reason == *[![:space:]]* ]]; then
      printf '%s %s — %s\n' "$sym" "$step" "$reason"
    else
      printf '%s %s\n' "$sym" "$step"
    fi
  done < "$jsonl"
}

# Array JSON de strings a partir de stdin (linhas vazias são ignoradas).
tray_json_array_from_lines() {
  local line sep=""
  printf '['
  while IFS= read -r line; do
    [[ $line == *[![:space:]]* ]] || continue
    printf '%s%s' "$sep" "$(json_escape "$line")"
    sep=','
  done
  printf ']'
}

# 1 (true) se uma instância de full-upgrade está em execução (lock ativo).
# Probe não-bloqueante: adquire e libera o lock imediatamente se estiver livre.
tray_is_full_upgrade_running() {
  local f="${FU_RUN_LOCK_FILE}"
  [[ -e "$f" ]] || return 1
  # Só usa o probe de flock se o lock puder ser aberto; um exec falhando
  # (permissão) não pode virar falso "rodando" — cai no fallback por PID.
  if has flock && { : <>"$f"; } 2>/dev/null; then
    # rc 0 = lock adquirido = NÃO rodando; rc≠0 = lock ocupado = rodando.
    if ( exec 9<>"$f" && flock -n 9 ) 2>/dev/null; then
      return 1
    fi
    return 0
  fi
  # Fallback sem flock (ou lock ilegível): pid vivo no lockfile.
  local pid
  pid=$(tr -dc '0-9' < "$f" 2>/dev/null | head -1)
  [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null
}

# Resolve o caminho do SVG do ícone lógico, ou devolve o nome (lookup de tema).
# O diretório do pacote vem antes das cópias em ~/.local: quem migrou do
# install.sh para o AUR fica com SVGs órfãos ali, e eles venciam o pacote,
# mostrando os ícones de uma versão antiga. Uma instalação via install.sh
# resolve antes, por ${FU_ROOT}/icons. TRAY_SYSTEM_ICON_DIR existe só para teste.
tray_resolve_icon() {
  local name="$1" candidate
  for candidate in \
    "${FU_ROOT}/icons/${name}.svg" \
    "${FU_ROOT}/assets/icons/${name}.svg" \
    "${TRAY_SYSTEM_ICON_DIR:-/usr/share/icons/hicolor/scalable/apps}/${name}.svg" \
    "${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/scalable/apps/${name}.svg" \
    "${XDG_DATA_HOME:-$HOME/.local/share}/full-upgrade/icons/${name}.svg"; do
    if [[ -r "$candidate" ]]; then
      printf '%s' "$candidate"
      return 0
    fi
  done
  printf '%s' "$name"
  return 1
}

# Lê um campo do arquivo de estado do tray.
tray_read_state_field() {
  local f="$1" field="$2" line
  [[ -r "$f" && -n "$field" ]] || return 1
  case "$field" in
    repo_updates|aur_updates|flatpak_updates|artcraft_updates|doctor_pending)
      python3 - "$f" "$field" <<'PYARRAY'
import json, sys
try:
    value = json.load(open(sys.argv[1])).get(sys.argv[2], [])
    print(json.dumps(value if isinstance(value, list) else []))
except (OSError, ValueError):
    print("[]")
PYARRAY
      return ;;
  esac
  line=$(grep -oE "\"${field}\":\"[^\"]*\"|\"${field}\":-?[0-9]+" "$f" 2>/dev/null | head -1)
  [[ -n "$line" ]] || return 1
  line="${line#*:}"; line="${line#\"}"; line="${line%\"}"
  printf '%s' "$line"
}

# Remove de uma lista de updates (array JSON de "pkg velha -> nova") os pacotes
# cuja versão instalada já alcançou a nova. Sem rede: só pacman -Q e vercmp.
# A publicação ao fim de um run (tray_check_now cached) reaproveitava a lista
# de antes do run, e o tray seguia mostrando como pendente o que o run acabou
# de instalar até o próximo probe (até 30 min). Imprime "<removidos>\t<json>".
# Sem pacman/vercmp, ou em entrada fora do formato, mantém o item.
tray_prune_applied_updates() {
  python3 - "${1:-[]}" <<'PYPRUNE'
import json, shutil, subprocess, sys
try:
    items = json.loads(sys.argv[1])
    items = [str(i) for i in items] if isinstance(items, list) else []
except ValueError:
    items = []
pending = {}
for item in items:
    parts = item.split()
    if len(parts) == 4 and parts[2] == "->":
        pending[parts[0]] = parts[3]
installed = {}
if pending and shutil.which("pacman") and shutil.which("vercmp"):
    out = subprocess.run(["pacman", "-Q", *pending], capture_output=True, text=True).stdout
    for line in out.splitlines():
        name, _, ver = line.partition(" ")
        installed[name] = ver.strip()

def applied(item):
    parts = item.split()
    if len(parts) != 4 or parts[0] not in installed:
        return False
    rc = subprocess.run(["vercmp", installed[parts[0]], parts[3]], capture_output=True, text=True).stdout.strip()
    try:
        return int(rc) >= 0
    except ValueError:
        return False

kept = [i for i in items if not applied(i)]
print(f"{len(items) - len(kept)}\t{json.dumps(kept, ensure_ascii=False)}")
PYPRUNE
}

# Resolve o binário full-upgrade para uso em .desktop/comandos do yad.
# Caminho absoluto: o systemd resolve ExecStart sem barra por um PATH fixo de
# compilação (/usr/local/bin:/usr/bin…), sem ~/.local/bin, então a unit de quem
# instalou via install.sh não subia com o nome puro.
tray_self_bin() {
  local bin
  if has full-upgrade && bin="$(command -v full-upgrade 2>/dev/null)" && [[ "$bin" == /* ]]; then
    printf '%s' "$bin"; return 0
  fi
  [[ -n "${SCRIPT_PATH:-}" ]] && { printf '%s' "$SCRIPT_PATH"; return 0; }
  printf '%s/full-upgrade.sh' "${FU_ROOT:-.}"
}

# ─────────────────────────────────────────────────────────────────────────────
# Camada 3 — coleta de updates, estado, notificações, daemon yad
# ─────────────────────────────────────────────────────────────────────────────

# Filtra do stdin (linhas "pkg ver -> ver" de <helper> -Qua) os pacotes listados
# em FULL_UPGRADE_AUR_IGNORE, emitindo as demais linhas intactas — a linha
# completa é o que o submenu Pendências exibe. Puro; lista vazia = passthrough.
tray_filter_aur_ignore() {
  [[ $FULL_UPGRADE_AUR_IGNORE == *[![:space:]]* ]] || { cat; return 0; }
  local -A _ig=()
  local _p _line _pkg
  for _p in $FULL_UPGRADE_AUR_IGNORE; do [[ -n "$_p" ]] && _ig["$_p"]=1; done
  while IFS= read -r _line; do
    [[ -n "$_line" ]] || continue
    _pkg="${_line%%[[:space:]]*}"
    [[ -n "${_ig[${_pkg}]:-}" ]] || printf '%s\n' "$_line"
  done
}

# Coleta listas de updates (repo + AUR; flatpak best-effort). Faz rede.
# Uso: tray_gather_updates_detail <repo_file> <aur_file> <flatpak_file>
# Emite "repo aur flatpak". Não muta o sistema.
tray_gather_updates_detail() {
  local repo_file="$1" aur_file="$2" flatpak_file="$3" repo=0 aur=0 flatpak=0 h rc failed=0
  : > "$repo_file"
  : > "$aur_file"
  : > "$flatpak_file"

  if has checkupdates; then
    checkupdates > "$repo_file" 2>/dev/null
    rc=$?
    (( rc == 0 || rc == 2 )) || failed=1
    repo=$(tray_count_list < "$repo_file")
  fi
  if h=$(detect_aur_helper 2>/dev/null); then
    if [[ -n "$h" ]]; then
      "$h" -Qua > "$aur_file" 2> "${aur_file}.err"
      rc=$?
      # pacman/yay -Qua sai 1 quando não há updates; erro real tem diagnóstico.
      if (( rc != 0 )) && ! { (( rc == 1 )) && [[ ! -s "$aur_file" && ! -s "${aur_file}.err" ]]; }; then
        failed=1
      fi
      rm -f "${aur_file}.err"
    fi
    # Pacotes que o update ignora por decisão do usuário (FULL_UPGRADE_AUR_IGNORE,
    # ex.: build quebrado upstream) não são pendência do tray: sem o filtro o
    # applet fica em updates/attention para sempre mesmo com runs limpos, e o
    # badge conta algo que o próprio update se recusa a instalar.
    if [[ $FULL_UPGRADE_AUR_IGNORE == *[![:space:]]* ]]; then
      if tray_filter_aur_ignore < "$aur_file" > "${aur_file}.filtered" 2>/dev/null; then
        mv -f "${aur_file}.filtered" "$aur_file"
      else
        rm -f "${aur_file}.filtered"
      fi
    fi
    aur=$(tray_count_list < "$aur_file")
  fi
  # Flatpak: `remote-ls --updates` é read-only (só consulta os remotes).
  if has flatpak; then
    flatpak remote-ls --updates --app --columns=application > "$flatpak_file" 2>/dev/null || failed=1
  fi
  flatpak=$(tray_count_list < "$flatpak_file")
  printf '%s %s %s' "$repo" "$aur" "$flatpak"
  return "$failed"
}

# Compatibilidade para chamadores/testes antigos: só devolve contagens.
tray_gather_updates() {
  local repo_file aur_file flatpak_file
  repo_file=$(mktemp 2>/dev/null || printf '%s' "${LOG_DIR}/tray-repo.$$" )
  aur_file=$(mktemp 2>/dev/null || printf '%s' "${LOG_DIR}/tray-aur.$$" )
  flatpak_file=$(mktemp 2>/dev/null || printf '%s' "${LOG_DIR}/tray-flatpak.$$" )
  local rc=0
  tray_gather_updates_detail "$repo_file" "$aur_file" "$flatpak_file" || rc=$?
  rm -f "$repo_file" "$aur_file" "$flatpak_file" 2>/dev/null || true
  return "$rc"
}

# Coerção defensiva: emite $1 se for inteiro não-negativo, senão 0. Puro.
# Evita JSON inválido ("repo":,) se um coletor devolver vazio/lixo.
tray_num_or_zero() {
  if [[ "$1" =~ ^[0-9]+$ ]]; then printf '%s' "$1"; else printf '0'; fi
}

# Escreve o JSON de estado do tray.
# Uso: tray_write_state <state> <prev> <repo> <aur> <flatpak> <todo> <fail> <reboot> <checked_at> <last_run_at> <log_file> <jsonl_file> <repo_json> <aur_json> <doctor_json>
tray_write_state() {
  mkdir -p "${LOG_DIR}" 2>/dev/null || true
  local tmp
  tmp=$(mktemp "${TRAY_STATE_FILE}.tmp.XXXXXX" 2>/dev/null) || return 1
  if printf '{"state":%s,"prev_state":%s,"repo":%s,"aur":%s,"flatpak":%s,"todo":%s,"fail":%s,"reboot":%s,"checked_at":%s,"last_run_at":%s,"log_file":%s,"jsonl_file":%s,"repo_updates":%s,"aur_updates":%s,"doctor_pending":%s,"flatpak_updates":%s,"artcraft":%s,"artcraft_updates":%s}\n' \
      "$(json_escape "$1")" "$(json_escape "$2")" \
      "$(tray_num_or_zero "$3")" "$(tray_num_or_zero "$4")" "$(tray_num_or_zero "$5")" \
      "$(tray_num_or_zero "$6")" "$(tray_num_or_zero "$7")" \
      "$(json_escape "$8")" "$(json_escape "$9")" "$(json_escape "${10}")" \
      "$(json_escape "${11}")" "$(json_escape "${12}")" "${13:-[]}" "${14:-[]}" "${15:-[]}" "${16:-[]}" "$(tray_num_or_zero "${17:-0}")" "${18:-[]}" > "$tmp" \
      && chmod 600 "$tmp" 2>/dev/null \
      && mv -f "$tmp" "${TRAY_STATE_FILE}" 2>/dev/null; then
    return 0
  fi
  rm -f -- "$tmp" 2>/dev/null || true
  return 1
}

# Envia notificação desktop (notify-send). Respeita TRAY_NOTIFICATIONS.
# Uso: tray_notify <urgency> <icon> <title> <body>
tray_notify() {
  (( ${TRAY_NOTIFICATIONS:-1} == 1 )) || return 0
  has notify-send || return 0
  local urgency="$1" icon="$2" title="$3" body="$4"
  notify-send -a full-upgrade -u "$urgency" -i "$icon" "$title" "$body" 2>/dev/null || true
}

# Notifica apenas em transição relevante de estado. Puro-ish (sem rede).
# Uso: _tray_notify_transition <prev> <state> <updates> <todo> <fail> <reboot>
_tray_notify_transition() {
  local prev="$1" state="$2" updates="$3" todo="$4" fail="$5" reboot="$6"
  local icon urgency title body
  icon=$(tray_resolve_icon "$(tray_icon_name_for_state "$state")")
  case "$state" in
    updates)
      urgency=normal
      if [[ "$updates" == 1 ]]; then
        title="full-upgrade: 1 atualização disponível"
      else
        title="full-upgrade: ${updates} atualizações disponíveis"
      fi
      body="Clique no ícone para executar o full-upgrade." ;;
    attention)
      urgency=normal
      title="full-upgrade: atenção necessária"
      if [[ $reboot == *[![:space:]]* ]]; then
        body="Reboot pendente: ${reboot}"
      else
        if [[ "$todo" == 1 ]]; then body="1 item precisa de revisão."; else body="${todo} itens precisam de revisão."; fi
      fi
      ;;
    error)
      urgency=critical
      title="full-upgrade: último run com falha"
      if [[ "$fail" == 1 ]]; then body="1 step falhou."; else body="${fail} steps falharam."; fi
      body+=" Veja o log: ~/.cache/system-upgrade/latest.log" ;;
    idle)
      # Só notifica "tudo ok" se vinha de updates/attention (evita spam).
      [[ "$prev" == "updates" || "$prev" == "attention" ]] || return 0
      urgency=low
      title="full-upgrade: sistema atualizado"
      body="Tudo em dia." ;;
    *) return 0 ;;
  esac
  tray_notify "$urgency" "$icon" "$title" "$body"
}

# Contagem e lista Artcraft do estado anterior, separadas por TAB, para quando
# a consulta falha. Sem estado legível: 0 e lista vazia.
# A checagem em cache não consulta o GitHub. Só descarta uma versão
# comprovadamente instalada pelo manifesto local da suíte.
tray_prune_artcraft() {
  python3 - "${1:-[]}" "${ARTCRAFT_DIR:-$HOME/development/artcraft}/installation.json" <<'PYCRAFT'
import json, re, sys
try:
    with open(sys.argv[2], encoding="utf-8") as src:
        installed = {app["app"]: app["version"] for app in json.load(src)}
    items = json.loads(sys.argv[1])
    if not isinstance(items, list):
        sys.exit(1)
except (OSError, ValueError, KeyError, TypeError):
    sys.exit(1)

def version(text):
    if isinstance(text, str) and re.fullmatch(r"v?[0-9]+[.][0-9]+[.][0-9]+", text):
        return tuple(map(int, text.lstrip("v").split(".")))

def applied(item):
    parts = item.split() if isinstance(item, str) else []
    if len(parts) != 4 or parts[2] != "->":
        return False
    have, want = version(installed.get(parts[0])), version(parts[3])
    return have and want and have >= want

kept = [item for item in items if not applied(item)]
print(len(items) - len(kept), json.dumps(kept), sep="\t")
PYCRAFT
}

tray_previous_artcraft() {
  local file="$1" n=0 list='[]'
  if [[ -r "$file" ]]; then
    n=$(tray_num_or_zero "$(tray_read_state_field "$file" artcraft 2>/dev/null)")
    list=$(tray_read_state_field "$file" artcraft_updates 2>/dev/null)
    [[ "$list" == \[* ]] || list='[]'
  fi
  printf '%s\t%s\n' "$n" "$list"
}

# Recalcula o estado completo, grava o arquivo e (opcionalmente) notifica.
# Uso: tray_check_now [notify|no_notify]  ->  ecoa o estado (state)
tray_check_now() {
  local do_notify=1 cached=0
  [[ "${1:-notify}" == "no_notify" || "${1:-}" == "cached" ]] && do_notify=0
  [[ "${1:-}" == "cached" ]] && cached=1

  local prev=""
  [[ -r "$TRAY_STATE_FILE" ]] && prev=$(tray_read_state_field "$TRAY_STATE_FILE" state 2>/dev/null || true)

  local running=0
  tray_is_full_upgrade_running && running=1
  # Sem consulta de rede durante o run, preserve listas e hora da última
  # consulta real, inclusive ao iniciar o applet ou no disparo periódico.
  (( running )) && cached=1

  local repo=0 aur=0 flatpak=0 artcraft=0 updates=0
  local repo_file aur_file flatpak_file doctor_file repo_json='[]' aur_json='[]' doctor_json='[]' flatpak_json='[]' artcraft_json='[]'
  local artcraft_file artcraft_stale=0
  repo_file=$(mktemp 2>/dev/null || printf '%s' "${LOG_DIR}/tray-repo.$$" )
  aur_file=$(mktemp 2>/dev/null || printf '%s' "${LOG_DIR}/tray-aur.$$" )
  flatpak_file=$(mktemp 2>/dev/null || printf '%s' "${LOG_DIR}/tray-flatpak.$$" )
  artcraft_file=$(mktemp 2>/dev/null || printf '%s' "${LOG_DIR}/tray-artcraft.$$" )
  doctor_file=$(mktemp 2>/dev/null || printf '%s' "${LOG_DIR}/tray-doctor.$$" )
  if (( ! cached )); then
    local counts
    if ! counts=$(tray_gather_updates_detail "$repo_file" "$aur_file" "$flatpak_file"); then
      rm -f "$repo_file" "$aur_file" "$flatpak_file" "$doctor_file" "$artcraft_file"
      printf '%s' "${prev:-unknown}"
      return 1
    fi
    if declare -F artcraft_installed >/dev/null && artcraft_installed && ! integration_disabled artcraft && ! _step_skip_requested "Atualizar suíte Artcraft"; then
      # Artcraft consulta a API do GitHub (60 req/h sem token): um rate limit
      # não pode congelar repo/AUR/Flatpak/Doctor. A fonte vira indisponível e
      # mantém a contagem anterior; o resto do estado é gravado normalmente.
      if artcraft_check_updates > "$artcraft_file"; then
        artcraft=$(tray_count_list < "$artcraft_file")
      else
        artcraft_stale=1
        : > "$artcraft_file"
      fi
    fi
    read -r repo aur flatpak <<< "$counts"
    updates=$(tray_total_updates "$repo" "$aur" "$flatpak" "$artcraft")
  fi
  local todo=0 fail=0 reboot=0
  read -r todo fail reboot <<< "$(tray_last_summary_counts)"

  local reboot_reason="" last_run_at="" last_log="" last_jsonl=""
  local sumline
  if sumline=$(tray_last_summary_line 2>/dev/null); then
    reboot_reason=$(tray_summary_reboot_reason "$sumline")
    last_run_at=$(tray_extract_json_field "$sumline" timestamp 2>/dev/null || true)
    last_log=$(tray_extract_json_field "$sumline" log_file 2>/dev/null || true)
    last_jsonl=$(tray_extract_json_field "$sumline" jsonl_file 2>/dev/null || true)
  fi

  tray_last_doctor_pending_items > "$doctor_file"
  todo=$(tray_count_list < "$doctor_file")
  repo_json=$(tray_json_array_from_lines < "$repo_file")
  aur_json=$(tray_json_array_from_lines < "$aur_file")
  flatpak_json=$(tray_json_array_from_lines < "$flatpak_file")
  doctor_json=$(tray_json_array_from_lines < "$doctor_file")
  artcraft_json=$(tray_json_array_from_lines < "$artcraft_file")
  rm -f "$repo_file" "$aur_file" "$flatpak_file" "$doctor_file" "$artcraft_file" 2>/dev/null || true
  if (( artcraft_stale )); then
    IFS=$'\t' read -r artcraft artcraft_json < <(tray_previous_artcraft "$TRAY_STATE_FILE")
    updates=$(tray_total_updates "$repo" "$aur" "$flatpak" "$artcraft")
  fi

  if (( cached )) && [[ -r "$TRAY_STATE_FILE" ]]; then
    repo=$(tray_num_or_zero "$(tray_read_state_field "$TRAY_STATE_FILE" repo)")
    aur=$(tray_num_or_zero "$(tray_read_state_field "$TRAY_STATE_FILE" aur)")
    flatpak=$(tray_num_or_zero "$(tray_read_state_field "$TRAY_STATE_FILE" flatpak)")
    artcraft=$(tray_num_or_zero "$(tray_read_state_field "$TRAY_STATE_FILE" artcraft)")
    updates=$(tray_total_updates "$repo" "$aur" "$flatpak" "$artcraft")
    artcraft_json=$(tray_read_state_field "$TRAY_STATE_FILE" artcraft_updates)
    [[ "$artcraft_json" == \[* ]] || artcraft_json='[]'
    repo_json=$(tray_read_state_field "$TRAY_STATE_FILE" repo_updates)
    aur_json=$(tray_read_state_field "$TRAY_STATE_FILE" aur_updates)
    flatpak_json=$(tray_read_state_field "$TRAY_STATE_FILE" flatpak_updates)
    [[ "$repo_json" == \[* ]] || repo_json='[]'
    [[ "$aur_json" == \[* ]] || aur_json='[]'
    [[ "$flatpak_json" == \[* ]] || flatpak_json='[]'
    # O run que acabou de soltar o lock pode ter instalado parte da lista.
    local removed pruned
    if IFS=$'\t' read -r removed pruned < <(tray_prune_applied_updates "$repo_json") && [[ "$removed" =~ ^[0-9]+$ ]]; then
      repo_json="$pruned"; repo=$(( repo > removed ? repo - removed : 0 ))
    fi
    if IFS=$'\t' read -r removed pruned < <(tray_prune_applied_updates "$aur_json") && [[ "$removed" =~ ^[0-9]+$ ]]; then
      aur_json="$pruned"; aur=$(( aur > removed ? aur - removed : 0 ))
    fi
    updates=$(tray_total_updates "$repo" "$aur" "$flatpak" "$artcraft")
  fi

  if (( (cached || artcraft_stale) && artcraft > 0 )); then
    local dropped remaining
    if IFS=$'\t' read -r dropped remaining < <(tray_prune_artcraft "$artcraft_json") && [[ "$dropped" =~ ^[0-9]+$ ]]; then
      artcraft_json="$remaining"
      artcraft=$(( artcraft > dropped ? artcraft - dropped : 0 ))
      updates=$(tray_total_updates "$repo" "$aur" "$flatpak" "$artcraft")
    fi
  fi

  local state checked_at
  checked_at="$(date -Is)"
  (( cached )) && checked_at="$(tray_read_state_field "$TRAY_STATE_FILE" checked_at 2>/dev/null || true)"
  # Uma consulta de rede pode atravessar o início/fim de outro run.
  running=0
  tray_is_full_upgrade_running && running=1
  state=$(tray_compute_state "$running" "$fail" "$todo" "$updates")

  tray_write_state "$state" "$prev" "$repo" "$aur" "$flatpak" "$todo" "$fail" "$reboot_reason" \
    "$checked_at" "$last_run_at" "$last_log" "$last_jsonl" "$repo_json" "$aur_json" "$doctor_json" "$flatpak_json" "$artcraft" "$artcraft_json" || return 1

  if (( do_notify )) && [[ -n "$prev" && "$prev" != "$state" && "$state" != "running" ]]; then
    _tray_notify_transition "$prev" "$state" "$updates" "$todo" "$fail" "$reboot_reason"
  fi

  printf '%s' "$state"
}

# ── Detecção de terminal e lançamento ──────────────────────────────────────────

# Detecta o terminal emulator a usar. Emite o nome (rc 0) ou nada (rc 1).
tray_detect_terminal() {
  if [[ -n "${TRAY_TERMINAL:-}" ]] && has "$TRAY_TERMINAL"; then
    printf '%s' "$TRAY_TERMINAL"; return 0
  fi
  if has xdg-terminal-exec; then printf 'xdg-terminal-exec'; return 0; fi
  local t
  for t in kitty alacritty foot wezterm ghostty konsole gnome-terminal \
           xfce4-terminal tilix terminator xterm; do
    if has "$t"; then printf '%s' "$t"; return 0; fi
  done
  return 1
}

# Executa um comando num terminal, em background. Uso: tray_run_in_terminal <cmd...>
tray_run_in_terminal() {
  local term
  term=$(tray_detect_terminal) || { echo "Nenhum terminal encontrado. Defina TRAY_TERMINAL no config." >&2; return 1; }
  case "$term" in
    xdg-terminal-exec) xdg-terminal-exec "$@" >/dev/null 2>&1 & ;;
    konsole)           konsole -e "$@" >/dev/null 2>&1 & ;;
    gnome-terminal)    gnome-terminal -- "$@" >/dev/null 2>&1 & ;;
    foot)              foot -- "$@" >/dev/null 2>&1 & ;;
    *)                 "$term" -e "$@" >/dev/null 2>&1 & ;;
  esac
  disown 2>/dev/null || true
}

# Lança o full-upgrade num terminal (left-click / menu "Executar").
tray_launch_full_upgrade() {
  local fu_bin
  fu_bin=$(tray_self_bin)
  tray_run_in_terminal "$fu_bin" "$@"
}

# Abre o último log humano.
tray_view_log() {
  local log="${LATEST_LOG_LINK:-${LOG_DIR}/latest.log}"
  if [[ ! -r "$log" ]]; then
    echo "Log não encontrado: $log" >&2
    return 1
  fi
  if has xdg-open; then
    xdg-open "$log" >/dev/null 2>&1 &
  else
    tray_run_in_terminal "${PAGER:-less}" "$log"
  fi
  disown 2>/dev/null || true
}

# ── Autostart (XDG + systemd user) ─────────────────────────────────────────────

tray_autostart_file() {
  printf '%s/full-upgrade-tray.desktop' "${XDG_CONFIG_HOME:-$HOME/.config}/autostart"
}

tray_systemd_unit_file() {
  printf '%s/systemd/user/full-upgrade-tray.service' "${XDG_CONFIG_HOME:-$HOME/.config}"
}

# Systemd user-scope utilizável nesta sessão? Compositores como Hyprland/sway
# não processam XDG autostart; a unit systemd garante o daemon em qualquer
# sessão que ative graphical-session.target.
tray_systemd_user_available() {
  has systemctl || return 1
  systemctl --user show-environment >/dev/null 2>&1
}

# Escreve e ativa a unit systemd user do tray. rc 1 se systemd user
# indisponível (caller mantém só o autostart XDG).
tray_enable_systemd_unit() {
  tray_systemd_user_available || return 1
  local self unit
  self=$(tray_self_bin)
  unit="$(tray_systemd_unit_file)"
  mkdir -p "$(dirname "$unit")" || return 1
  if ! cat > "$unit" <<EOF
[Unit]
Description=full-upgrade systray applet
After=graphical-session.target
PartOf=graphical-session.target

[Service]
Type=simple
ExecStart=${self} --tray
Restart=on-failure
RestartSec=10

[Install]
WantedBy=graphical-session.target
EOF
  then
    return 1
  fi
  systemctl --user daemon-reload 2>/dev/null || true
  if systemctl --user enable --now full-upgrade-tray.service >/dev/null 2>&1; then
    echo "Unit systemd habilitada e iniciada: ${unit}"
  else
    echo "Unit systemd escrita, mas não pôde ser habilitada/iniciada: ${unit}" >&2
    return 1
  fi
  return 0
}

tray_disable_systemd_unit() {
  local unit
  unit="$(tray_systemd_unit_file)"
  has systemctl && systemctl --user disable --now full-upgrade-tray.service >/dev/null 2>&1
  if [[ -f "$unit" ]]; then
    rm -f "$unit"
    has systemctl && systemctl --user daemon-reload 2>/dev/null
    echo "Unit systemd removida."
  fi
  return 0
}

tray_enable_autostart() {
  local self dir
  self=$(tray_self_bin)
  dir="$(dirname "$(tray_autostart_file)")"
  mkdir -p "$dir"
  cat > "$(tray_autostart_file)" <<EOF
[Desktop Entry]
Type=Application
Name=full-upgrade Tray
Name[pt_BR]=Bandeja do full-upgrade
Comment=Systray applet for full-upgrade
Comment[pt_BR]=Ícone de bandeja do full-upgrade
Exec=${self} --tray
Icon=full-upgrade
Terminal=false
Categories=System;Utility;
X-GNOME-Autostart-enabled=true
StartupNotify=false
EOF
  echo "Autostart habilitado: $(tray_autostart_file)"
  echo "Inicie agora com: full-upgrade --tray"
}

tray_disable_autostart() {
  if [[ -f "$(tray_autostart_file)" ]]; then
    rm -f "$(tray_autostart_file)"
    echo "Autostart desabilitado."
  else
    echo "Autostart não estava habilitado."
  fi
}

tray_remove_autostart_quiet() {
  rm -f -- "$(tray_autostart_file)" 2>/dev/null || true
}

# ── --tray-status: imprime estado atual (do arquivo, sem rede) ─────────────────

tray_print_status() {
  if [[ ! -r "$TRAY_STATE_FILE" ]]; then
    echo "Sem estado ainda. Rode 'full-upgrade --tray-check' para computar." >&2
    return 0
  fi
  local state repo aur flatpak artcraft todo fail checked reboot last_run log_file
  state=$(tray_read_state_field "$TRAY_STATE_FILE" state 2>/dev/null || echo "?")
  repo=$(tray_read_state_field "$TRAY_STATE_FILE" repo 2>/dev/null || echo 0)
  aur=$(tray_read_state_field "$TRAY_STATE_FILE" aur 2>/dev/null || echo 0)
  flatpak=$(tray_read_state_field "$TRAY_STATE_FILE" flatpak 2>/dev/null || echo 0)
  artcraft=$(tray_read_state_field "$TRAY_STATE_FILE" artcraft 2>/dev/null || echo 0)
  todo=$(tray_read_state_field "$TRAY_STATE_FILE" todo 2>/dev/null || echo 0)
  fail=$(tray_read_state_field "$TRAY_STATE_FILE" fail 2>/dev/null || echo 0)
  reboot=$(tray_read_state_field "$TRAY_STATE_FILE" reboot 2>/dev/null || echo "")
  checked=$(tray_read_state_field "$TRAY_STATE_FILE" checked_at 2>/dev/null || echo "?")
  last_run=$(tray_read_state_field "$TRAY_STATE_FILE" last_run_at 2>/dev/null || echo "")
  log_file=$(tray_read_state_field "$TRAY_STATE_FILE" log_file 2>/dev/null || echo "")
  local rel; rel=$(tray_relative_time "$checked")
  [[ -n "$rel" ]] && checked="${checked} (${rel})"
  local last_rel; last_rel=$(tray_relative_time "$last_run")
  [[ -n "$last_rel" ]] && last_run="${last_run} (${last_rel})"
  cat <<EOF
Estado      : ${state}
Updates     : ${repo} repo + ${aur} AUR + ${flatpak} Flatpak + ${artcraft} Artcraft
A resolver  : ${todo}
Falhas      : ${fail}
Reboot      : ${reboot:-não}
Verificado  : ${checked}
Último run  : ${last_run:-desconhecido}
Log fonte   : ${log_file:-desconhecido}
Daemon      : $(tray_daemon_status)
Unit systemd: $(tray_systemd_unit_status)
EOF
}

# "habilitada/desabilitada (ativa/inativa)" | "não instalada". Consulta o
# manager para também reconhecer units de /usr/lib/systemd/user, não apenas a
# cópia local criada por `--tray --enable`.
tray_systemd_unit_status() {
  local unit status rc load enabled label
  unit="$(tray_systemd_unit_file)"
  if ! has systemctl; then
    if [[ -f "$unit" ]]; then printf 'instalada (estado indisponível)'; else printf 'não instalada'; fi
    return 0
  fi

  load=$(systemctl --user show full-upgrade-tray.service -p LoadState --value 2>/dev/null)
  rc=$?
  if (( rc != 0 )); then
    if [[ -f "$unit" ]]; then printf 'instalada (estado indisponível)'; else printf 'não instalada'; fi
    return 0
  fi
  [[ "$load" != "not-found" && -n "$load" ]] || { printf 'não instalada'; return 0; }

  enabled=$(systemctl --user is-enabled full-upgrade-tray.service 2>/dev/null || true)
  case "$enabled" in
    enabled|enabled-runtime|linked|linked-runtime|alias) label=habilitada ;;
    disabled|masked|masked-runtime) label=desabilitada ;;
    *) label=instalada ;;
  esac
  status="$(systemctl --user is-active full-upgrade-tray.service 2>&1)"
  rc=$?
  if (( rc == 0 )); then
    printf '%s (ativa)' "$label"
  elif grep -qiE 'failed to connect|operation not permitted|permission denied|no medium|no such file or directory' <<<"$status"; then
    printf '%s (estado indisponível)' "$label"
  else
    printf '%s (inativa)' "$label"
  fi
}

# "rodando (pid N)" | "parado"
tray_daemon_status() {
  local pidf="$TRAY_PID_FILE" pid
  if [[ -r "$pidf" ]]; then
    pid=$(tr -dc '0-9' < "$pidf" 2>/dev/null | head -1)
    if [[ -n "$pid" ]] && tray_pid_is_daemon "$pid"; then
      printf 'rodando (pid %s)' "$pid"; return 0
    fi
  fi
  if has systemctl && systemctl --user is-active full-upgrade-tray.service >/dev/null 2>&1; then
    printf 'rodando (systemd)'
    return 0
  fi
  printf 'parado'
}

# Confirma que um PID vivo pertence a este daemon antes de sinalizá-lo. Evita
# atingir um processo alheio quando um pidfile stale coincide com PID reciclado.
tray_pid_is_daemon() {
  local pid="$1"
  [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null || return 1
  [[ "$pid" == "$$" ]] && return 0
  if [[ -r "/proc/${pid}/environ" ]]; then
    tr '\0' '\n' < "/proc/${pid}/environ" 2>/dev/null \
      | grep -Fxq "TRAY_DAEMON_PID=${pid}" && return 0
  fi
  return 1
}

# ── --tray-check: computa e imprime o estado (faz rede) ────────────────────────

tray_check_and_print() {
  local state rc=0
  state=$(tray_check_now no_notify) || rc=$?
  local repo aur flatpak artcraft todo fail
  repo=$(tray_read_state_field "$TRAY_STATE_FILE" repo 2>/dev/null || echo 0)
  aur=$(tray_read_state_field "$TRAY_STATE_FILE" aur 2>/dev/null || echo 0)
  flatpak=$(tray_read_state_field "$TRAY_STATE_FILE" flatpak 2>/dev/null || echo 0)
  artcraft=$(tray_read_state_field "$TRAY_STATE_FILE" artcraft 2>/dev/null || echo 0)
  todo=$(tray_read_state_field "$TRAY_STATE_FILE" todo 2>/dev/null || echo 0)
  fail=$(tray_read_state_field "$TRAY_STATE_FILE" fail 2>/dev/null || echo 0)
  printf 'Estado: %s | updates: %s repo + %s AUR + %s Flatpak + %s Artcraft | a resolver: %s | falhas: %s\n' \
    "$state" "$repo" "$aur" "$flatpak" "$artcraft" "$todo" "$fail"
  return "$rc"
}

# ─────────────────────────────────────────────────────────────────────────────
# Daemon (AppIndicator em Wayland; yad em X11)
# ─────────────────────────────────────────────────────────────────────────────

tray_python_bin() {
  if has python3; then printf 'python3'; return 0; fi
  if has python; then printf 'python'; return 0; fi
  return 1
}

tray_wayland_session() {
  [[ "${XDG_SESSION_TYPE:-}" == "wayland" || -n "${WAYLAND_DISPLAY:-}" ]]
}

tray_appindicator_available() {
  local py
  py=$(tray_python_bin) || return 1
  "$py" - <<'PY' >/dev/null 2>&1
import gi
try:
    gi.require_version("AyatanaAppIndicator3", "0.1")
    from gi.repository import AyatanaAppIndicator3  # noqa: F401
except Exception:
    gi.require_version("AppIndicator3", "0.1")
    from gi.repository import AppIndicator3  # noqa: F401
gi.require_version("Gtk", "3.0")
from gi.repository import Gtk  # noqa: F401
PY
}

# A versão GTK legada da biblioteca emite esta depreciação incondicionalmente
# ao criar qualquer indicador, embora seja a única API com bindings Python
# disponível hoje no Arch. Remove só essa linha conhecida e preserva todo erro
# real do backend no journal.
_tray_appindicator_stderr_filter() {
  local line
  while IFS= read -r line; do
    [[ "$line" == *"libayatana-appindicator is deprecated. Please use libayatana-appindicator-glib in newly written code." ]] && continue
    printf '%s\n' "$line" >&2
  done
}

tray_appindicator_main() {
  local self="$1" interval="$2" py
  py=$(tray_python_bin) || return 1
  FU_TRAY_SELF="$self" \
  FU_TRAY_INTERVAL="$interval" \
  FU_TRAY_STATE_FILE="$TRAY_STATE_FILE" \
  FU_TRAY_RUN_LOCK="$FU_RUN_LOCK_FILE" \
  FU_TRAY_PID_FILE="$TRAY_PID_FILE" \
  FU_TRAY_ROOT="${FU_ROOT:-}" \
  FU_TRAY_LOG_DIR="${LOG_DIR:-}" \
  FU_TRAY_BADGE="${TRAY_BADGE:-1}" \
  FU_TRAY_NOTIFICATIONS="${TRAY_NOTIFICATIONS:-1}" \
  FU_TRAY_ICON_COLOR="${TRAY_ICON_COLOR:-auto}" \
  FU_TRAY_SYSTEM_ICON_DIR="${TRAY_SYSTEM_ICON_DIR:-}" \
    exec "$py" - 2> >(_tray_appindicator_stderr_filter) <<'PY'
# kcov-excl-start (não-Bash: o kcov não instrumenta; testado por tests/tray_appindicator.py)
import atexit
import datetime
import json
import os
import re
import signal
import shutil
import subprocess
import threading
import textwrap
import time
import warnings

import gi

# Gtk3's native menu serializer requires ImageMenuItem for SNI icons.
warnings.filterwarnings("ignore", message=r"Gtk\.ImageMenuItem\..* is deprecated", category=DeprecationWarning)

try:
    gi.require_version("AyatanaAppIndicator3", "0.1")
    from gi.repository import AyatanaAppIndicator3 as AppIndicator
except Exception:
    gi.require_version("AppIndicator3", "0.1")
    from gi.repository import AppIndicator3 as AppIndicator

gi.require_version("Gtk", "3.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf, Gio, GLib, Gtk


SELF = os.environ.get("FU_TRAY_SELF", "full-upgrade")
STATE_FILE = os.environ.get("FU_TRAY_STATE_FILE", "")
PID_FILE = os.environ.get("FU_TRAY_PID_FILE", "")
FU_ROOT = os.environ.get("FU_TRAY_ROOT", "")
LOG_DIR = os.environ.get("FU_TRAY_LOG_DIR", "")
RUN_LOCK = os.environ.get("FU_TRAY_RUN_LOCK", "")
BADGE_ENABLED = os.environ.get("FU_TRAY_BADGE", "1") == "1"
NOTIFICATIONS_ENABLED = os.environ.get("FU_TRAY_NOTIFICATIONS", "1") == "1"
INTERVAL = max(int(os.environ.get("FU_TRAY_INTERVAL", "1800") or "1800"), 60)

# Ícones monocromáticos (Material Symbols Rounded, scripts/gen-icons.py) saem
# com esta cor neutra; o applet a troca pela cor de texto do tema GTK, que no
# DMS é a mesma surfaceText gerada pelo matugen para a barra e os menus.
ICON_PLACEHOLDER = "#bebebe"
ICON_COLOR = os.environ.get("FU_TRAY_ICON_COLOR", "auto").strip().lower()
SYSTEM_ICON_DIR = os.environ.get("FU_TRAY_SYSTEM_ICON_DIR") or "/usr/share/icons/hicolor/scalable/apps"
ICON_CACHE_DIR = os.path.join(
    os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache"),
    "full-upgrade", "tray-icons")
# Os ícones do menu vão como pixbuf (icon-data no dbusmenu): o host SNI não
# conhece nomes próprios do full-upgrade. 32px fica nítido com escala 2x.
MENU_ICON_PX = 32
TITLE = "full-upgrade"
# Largura útil de uma linha no menu do DMS (largura fixa, ~28 caracteres antes
# da reticência): acima disso a versão nova de um pacote sumia ("… → …").
MENU_TEXT_W = 28


def plural(n, one, many):
    return f"{n} {one if n == 1 else many}"


def write_pid():
    if PID_FILE:
        os.makedirs(os.path.dirname(PID_FILE), exist_ok=True)
        with open(PID_FILE, "w", encoding="utf-8") as f:
            f.write(f"{os.getpid()}\n")


def cleanup():
    if PID_FILE:
        try:
            with open(PID_FILE, "r", encoding="utf-8") as f:
                pid = f.read().strip()
            if pid == str(os.getpid()):
                os.unlink(PID_FILE)
        except OSError:
            pass


def icon_name_for_state(state):
    return {
        "running": "full-upgrade-tray-running",
        "error": "full-upgrade-tray-error",
        "attention": "full-upgrade-tray-attention",
        "updates": "full-upgrade-tray-updates",
    }.get(state, "full-upgrade-tray-idle")


def icon_source(name):
    """Caminho do SVG de `name` (dev, instalação ou hicolor); "" se não houver.

    Mesma ordem de tray_resolve_icon: o pacote vence cópias órfãs em ~/.local.
    """
    home = os.path.expanduser("~")
    xdg_data = os.environ.get("XDG_DATA_HOME", os.path.join(home, ".local/share"))
    candidates = [
        os.path.join(FU_ROOT, "icons", f"{name}.svg"),
        os.path.join(FU_ROOT, "assets/icons", f"{name}.svg"),
        os.path.join(SYSTEM_ICON_DIR, f"{name}.svg"),
        os.path.join(xdg_data, "icons/hicolor/scalable/apps", f"{name}.svg"),
        os.path.join(xdg_data, "full-upgrade/icons", f"{name}.svg"),
    ]
    return next((path for path in candidates if os.path.exists(path)), "")


_icon_color_probe = None


def icon_color():
    """Cor dos ícones: TRAY_ICON_COLOR (#rrggbb) ou a cor de texto do tema GTK."""
    global _icon_color_probe
    if len(ICON_COLOR) == 7 and ICON_COLOR[0] == "#":
        try:
            int(ICON_COLOR[1:], 16)
            return ICON_COLOR
        except ValueError:
            pass
    try:
        if _icon_color_probe is None:
            _icon_color_probe = Gtk.Menu()
        rgba = _icon_color_probe.get_style_context().get_color(Gtk.StateFlags.NORMAL)
        return "#%02x%02x%02x" % tuple(round(c * 255) for c in (rgba.red, rgba.green, rgba.blue))
    except Exception:
        return ICON_PLACEHOLDER


def tinted_icon(name):
    """SVG de `name` na cor do tema; cai no original se não der para tingir."""
    src = icon_source(name)
    color = icon_color()
    if not src or color == ICON_PLACEHOLDER:
        return src
    try:
        with open(src, "r", encoding="utf-8") as f:
            svg = f.read()
        if ICON_PLACEHOLDER not in svg:
            return src
        svg = svg.replace(ICON_PLACEHOLDER, color)
        # Um diretório por cor: o caminho muda quando o tema muda, e o host SNI
        # não reaproveita um ícone em cache com a cor antiga.
        dest_dir = os.path.join(ICON_CACHE_DIR, color[1:])
        dest = os.path.join(dest_dir, os.path.basename(src))
        try:
            with open(dest, "r", encoding="utf-8") as f:
                if f.read() == svg:
                    return dest
        except OSError:
            pass
        os.makedirs(dest_dir, exist_ok=True)
        tmp = f"{dest}.{os.getpid()}.tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            f.write(svg)
        os.replace(tmp, dest)
        return dest
    except OSError:
        return src


def resolve_icon_name(name):
    path = tinted_icon(name)
    if not path:
        return name
    try:
        indicator.set_icon_theme_path(os.path.dirname(path))
    except Exception:
        pass
    # StatusNotifier hosts such as Quickshell do not inherit the
    # AppIndicator-specific theme path. Publishing the absolute SVG
    # keeps the icon resolvable in both GTK and Wayland SNI hosts.
    return path


def menu_icon(role):
    return f"full-upgrade-menu-{role}"


def menu_image(name):
    """Gtk.Image com pixbuf: o serializer dbusmenu o publica como icon-data."""
    path = tinted_icon(name) if name else ""
    if not path:
        return None
    try:
        pixbuf = GdkPixbuf.Pixbuf.new_from_file_at_size(path, MENU_ICON_PX, MENU_ICON_PX)
    except GLib.Error:
        return None
    return Gtk.Image.new_from_pixbuf(pixbuf)


def load_state():
    try:
        with open(STATE_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
        if not isinstance(data, dict):
            raise ValueError("invalid tray state")
        return data
    except Exception:
        return {
            "state": "unknown",
            "repo": 0,
            "aur": 0,
            "todo": 0,
            "fail": 0,
            "reboot": "",
            "repo_updates": [],
            "aur_updates": [],
            "doctor_pending": [],
        }


def _int(value):
    try:
        return int(value or 0)
    except (TypeError, ValueError):
        return 0


def _ints(data):
    return (
        str(data.get("state") or "idle"),
        _int(data.get("repo")),
        _int(data.get("aur")),
        _int(data.get("todo")),
        _int(data.get("fail")),
        str(data.get("reboot") or "").strip(),
    )


def _updates_total(data):
    return _int(data.get("repo")) + _int(data.get("aur")) + _int(data.get("flatpak")) + _int(data.get("artcraft"))


def tooltip_for_state(data):
    state, repo, aur, todo, fail, reboot = _ints(data)
    updates = _updates_total(data)
    if state == "unknown":
        return "full-upgrade: aguardando verificação"
    if state == "running":
        return "full-upgrade: executando…"
    if state == "error":
        return f"full-upgrade: último run com {plural(fail, 'falha', 'falhas')}"
    parts = []
    if reboot:
        parts.append("Reboot pendente")
    if todo > 0:
        parts.append(plural(todo, "pendência", "pendências"))
    if updates > 0:
        parts.append(plural(updates, "atualização", "atualizações"))
    # Mesmo separador do tray_tooltip_for_state em Bash (caminho yad/X11), para
    # o tooltip não mudar de cara conforme o backend que atendeu.
    return "full-upgrade: " + (" · ".join(parts) if parts else "sistema atualizado")


def badge_text(data):
    """Rótulo curto ao lado do ícone no painel (set_label)."""
    if not BADGE_ENABLED:
        return ""
    state, repo, aur, todo, fail, _reboot = _ints(data)
    updates = _updates_total(data)
    if state == "updates" and updates > 0:
        return str(updates)
    if state == "attention":
        return str(todo) if todo > 0 else "!"
    if state == "error" and fail > 0:
        return str(fail)
    return ""


def relative_time(iso):
    if not iso:
        return ""
    try:
        then = datetime.datetime.fromisoformat(iso)
    except Exception:
        return ""
    now = datetime.datetime.now(then.tzinfo) if then.tzinfo else datetime.datetime.now()
    delta = int((now - then).total_seconds())
    if delta < 0:
        delta = 0
    if delta < 60:
        return "agora"
    if delta < 3600:
        return f"há {delta // 60} min"
    if delta < 86400:
        return f"há {delta // 3600} h"
    return f"há {delta // 86400} d"


def as_list(data, key):
    value = data.get(key) or []
    if isinstance(value, list):
        return [str(v) for v in value if str(v).strip()]
    return []


current_icon = ""


def desktop_notify(title, body="", urgency="normal"):
    if not NOTIFICATIONS_ENABLED:
        return
    notify = shutil.which("notify-send")
    if not notify:
        return
    args = [notify, "-a", "full-upgrade", "-u", urgency]
    # Mesmo ícone de estado do painel, como o caminho yad/X11 já fazia.
    if current_icon:
        args += ["-i", current_icon]
    args.append(title)
    if body:
        args.append(body)
    subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def state_headline(data):
    state, repo, aur, todo, fail, reboot = _ints(data)
    updates = _updates_total(data)
    # O estado aparece no ícone do item (o mesmo do painel), não num glifo de texto.
    if state == "unknown":
        return "Aguardando verificação"
    if state == "running":
        return "Executando full-upgrade…"
    if state == "error":
        return f"Último run falhou ({fail})"
    if state == "updates":
        return plural(updates, 'atualização', 'atualizações')
    if state == "attention":
        if todo > 0:
            return plural(todo, 'item para revisar', 'itens para revisar')
        return "Atenção necessária"
    return "Sistema atualizado"


def launch_and_refresh(args):
    if not launch(args):
        return
    desktop_notify("full-upgrade iniciado", "O status do tray será atualizado durante e após a execução.", "normal")
    GLib.timeout_add_seconds(2, refresh, True)
    schedule_post_launch_refresh()


def schedule_post_launch_refresh():
    # Após iniciar pelo menu, o intervalo normal do tray pode ser longo demais
    # para refletir a transição running → idle/attention/error. Faz polling curto
    # até observar o run terminar, com limite defensivo de ~30 min.
    tracker = {"seen_running": False, "ticks_left": 180}

    def tick():
        data = load_state()
        if data.get("state") == "running":
            tracker["seen_running"] = True
        # O próprio FU publica início e fim. Não lance uma consulta de
        # rede a cada dez segundos enquanto o lock estiver ocupado.
        reload_cached_state()
        tracker["ticks_left"] -= 1
        if tracker["seen_running"] and data.get("state") != "running":
            refresh(True)
            return False
        if not tracker["seen_running"] and tracker["ticks_left"] <= 174:
            return False
        return tracker["ticks_left"] > 0

    GLib.timeout_add_seconds(10, tick)


# ── Indicador + menu ────────────────────────────────────────────────────────────
checking = False
running_now = False
check_error = ""
_menu_key = None
# Itens com texto relativo ("há N min"), atualizados no lugar a cada minuto.
_relative_items = {}
# O serializer dbusmenu ainda consulta widgets do menu anterior logo após o
# set_menu; soltar a referência na hora destruía os ícones e gerava
# "gtk_widget_get_scale_factor: assertion 'GTK_IS_WIDGET (widget)' failed".
_previous_menus = []


def apply_state(data):
    global running_now, current_icon
    state, repo, aur, todo, fail, reboot = _ints(data)
    running_now = state == "running"
    icon = resolve_icon_name(icon_name_for_state(state))
    current_icon = icon
    tooltip = tooltip_for_state(data)

    # Ícone (com fallback). A descrição acessível leva o estado completo.
    try:
        indicator.set_icon_full(icon, tooltip)
    except Exception:
        indicator.set_icon(icon)
    # O título fica fixo: o DMS o usa como cabeçalho do menu, cortava o texto
    # no meio ("full-upgrade: …2 atualizações") e não acompanhava as trocas,
    # mostrando um estado velho acima do estado atual. O estado vive na linha
    # principal do menu, no ícone e no badge.
    try:
        indicator.set_title(TITLE)
    except Exception:
        pass

    # Badge: número de itens acionáveis ao lado do ícone no painel.
    try:
        indicator.set_label(badge_text(data), "00")
    except Exception:
        pass

    # Estados que pedem destaque viram ATTENTION (hosts realçam/piscam).
    try:
        if state in ("error", "attention"):
            indicator.set_attention_icon_full(icon, tooltip)
            indicator.set_status(AppIndicator.IndicatorStatus.ATTENTION)
        else:
            indicator.set_status(AppIndicator.IndicatorStatus.ACTIVE)
    except Exception:
        pass

    rebuild_menu(data)
    return False


def transition_notify(data):
    """Notifica transições de estado no modo AppIndicator.

    O probe (`--tray-check`) roda com no_notify no lado bash, então sem isto
    o modo Wayland/AppIndicator nunca avisava de updates/erros — só o loop
    yad (X11) notificava. Usa o prev_state gravado pelo próprio probe.
    """
    prev = str(data.get("prev_state") or "")
    state, repo, aur, todo, fail, reboot = _ints(data)
    if not prev or prev == state or state == "running":
        return
    updates = _updates_total(data)
    if state == "updates" and updates > 0:
        desktop_notify(
            f"full-upgrade: {plural(updates, 'atualização disponível', 'atualizações disponíveis')}",
            "Clique no ícone para executar o full-upgrade.",
        )
    elif state == "attention":
        body = (f"Reboot pendente: {reboot}" if reboot
                else f"{plural(todo, 'item precisa', 'itens precisam')} de revisão.")
        desktop_notify("full-upgrade: atenção necessária", body)
    elif state == "error":
        desktop_notify(
            "full-upgrade: último run com falha",
            ("1 step falhou." if fail == 1 else f"{fail} steps falharam.") + " Veja o log: ~/.cache/system-upgrade/latest.log",
            "critical",
        )
    elif state == "idle" and prev in ("updates", "attention"):
        desktop_notify("full-upgrade: sistema atualizado", "Tudo em dia.", "low")


def finish_refresh(data, user_initiated=False, probed=False, error=""):
    global checking, check_error
    previous_error = check_error
    checking = False
    check_error = error
    apply_state(data)
    if error:
        if user_initiated or error != previous_error:
            desktop_notify("Verificação incompleta", error + " Mantendo o último resultado.", "normal")
        return False
    if user_initiated:
        state, repo, aur, todo, fail, _reboot = _ints(data)
        updates = _updates_total(data)
        if state == "running":
            body = "full-upgrade está em execução. Mantendo o estado atual."
        elif fail > 0:
            body = f"Último run com {plural(fail, 'falha', 'falhas')}."
        elif todo > 0:
            body = f"{plural(todo, 'item para revisar', 'itens para revisar')}."
        elif updates > 0:
            body = f"{plural(updates, 'atualização', 'atualizações')}: {updates_breakdown(data)}."
        else:
            body = "Nenhuma atualização ou pendência detectada."
        desktop_notify("Verificação concluída", body, "normal")
    elif probed:
        transition_notify(data)
    return False


def refresh(run_probe=True, user_initiated=False):
    global checking
    if user_initiated and running_now:
        return False
    if checking:
        if user_initiated:
            desktop_notify("Verificação já em andamento", "Aguarde a conclusão da checagem atual.", "low")
        return False
    checking = True
    if user_initiated:
        desktop_notify("Verificando agora…", "Consultando atualizações e o último log real completo.", "low")
    rebuild_menu(load_state())

    def worker():
        # try/finally: sem isto, um TimeoutExpired matava a thread com
        # `checking=True` para sempre — menu preso em "Verificando agora…"
        # e nenhum refresh futuro.
        error = ""
        try:
            if run_probe:
                result = subprocess.run(
                    [SELF, "--tray-check"],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=300,
                    check=False,
                )
                if result.returncode:
                    error = f"Checagem terminou com código {result.returncode}."
        except subprocess.TimeoutExpired:
            error = "A checagem excedeu cinco minutos."
        except OSError as exc:
            error = f"Não foi possível iniciar a checagem: {exc}."
        finally:
            data = load_state()
            GLib.idle_add(finish_refresh, data, user_initiated, run_probe, error)

    threading.Thread(target=worker, daemon=True).start()
    return False


def reload_cached_state():
    # No network probe: another process has already published the result.
    data = load_state()
    apply_state(data)
    return False


def state_file_changed(_monitor, file, other_file, _event):
    paths = [item.get_path() for item in (file, other_file) if item is not None]
    if STATE_FILE in paths:
        GLib.idle_add(reload_cached_state)


def every_interval():
    refresh(True)
    return True


def launch(args):
    try:
        subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError as exc:
        desktop_notify("Não foi possível abrir", str(exc), "normal")
        return False
    return True


def open_path(path):
    if path:
        launch(["xdg-open", path])


def menu_item(label, callback=None, enabled=True, icon=""):
    item = Gtk.ImageMenuItem.new_with_label(label)
    item.set_sensitive(enabled)
    image = menu_image(icon)
    if image:
        item.set_image(image)
        item.set_always_show_image(True)
    if enabled and callback:
        item.connect("activate", lambda *_: callback())
    item.show_all()
    return item

def info_item(label, icon=""):
    """Linha secundária (esmaecida pelo host): metadados, "Nenhum item"."""
    return menu_item(label, enabled=False, icon=icon)


def text_item(label, icon=""):
    """Linha de conteúdo legível. Item desabilitado sai esmaecido no DMS, o que
    apagava justamente o estado e os nomes de pacote; habilitado sem ação, o
    clique só fecha o menu."""
    return menu_item(label, enabled=True, icon=icon)


def meta_labels(data):
    """["Verificado há 16 min", "Última execução há 37 min"] (o que houver).

    Cada um numa linha: juntos não cabiam na largura do menu do DMS."""
    if data.get("state") == "running":
        return {}
    labels = {}
    rel = relative_time(str(data.get("checked_at") or ""))
    run_rel = relative_time(str(data.get("last_run_at") or ""))
    if rel:
        labels["checked"] = f"Verificado {rel}"
    if run_rel:
        labels["run"] = f"Última execução {run_rel}"
    return labels

def entry_lines(entry, width=MENU_TEXT_W):
    """Quebra "<item> — <motivo>" em linhas: o item primeiro, o motivo recuado.

    Sem separar, o nome do step e o motivo corriam juntos e a quebra caía no
    meio do nome ("Atualizar plugins" / "DankMaterialShell — trabalho").
    """
    head, sep, tail = entry.partition(" — ")
    lines = textwrap.wrap(head, width=width, break_on_hyphens=False) or [head]
    if sep and tail.strip():
        lines += textwrap.wrap(tail, width=width, break_on_hyphens=False,
                               initial_indent="   ", subsequent_indent="   ")
    return lines


def package_lines(entry, width=MENU_TEXT_W):
    """"pkg 1.0-1 -> 1.1-1" vira o nome e, recuado, "1.0-1 → 1.1-1".

    A quebra por largura cortava a linha no "->" e jogava a versão nova
    sozinha na linha seguinte. Versões longas (pacotes -git) não cabem numa
    linha do menu: a atual e a nova vão em linhas próprias.
    """
    parts = entry.split()
    if len(parts) == 4 and parts[2] == "->":
        name, old, _, new = parts
        joined = f"   {old} → {new}"
        if len(joined) <= width:
            return [name, joined]
        return [name, f"   {old}", f"   → {new}"]
    return entry_lines(entry, width)


def updates_breakdown(data):
    """"2 oficiais, 1 AUR": só as fontes com atualização."""
    sources = (("repo", "oficiais"), ("aur", "AUR"), ("flatpak", "Flatpak"), ("artcraft", "Artcraft"))
    return ", ".join(f"{_int(data.get(key))} {label}" for key, label in sources if _int(data.get(key)))


def submenu_item(label, entries, empty_label="Nenhum item", icon="", formatter=None):
    item = menu_item(label, icon=icon)
    submenu = Gtk.Menu()
    for index, entry in enumerate(entries):
        if index:
            submenu.append(separator())
        # Hosts SNI como DMS usam linhas de altura fixa: publicar cada linha
        # preserva o texto inteiro sem depender de wrapping no host.
        for line in (formatter or entry_lines)(entry):
            submenu.append(text_item(line))
    if not entries and empty_label:
        submenu.append(info_item(empty_label))
    item.set_submenu(submenu)
    item.show_all()
    return item

def separator():
    sep = Gtk.SeparatorMenuItem()
    sep.show()
    return sep

def logs_submenu(data):
    log_file = str(data.get("log_file") or "")
    report_md = log_file[:-4] + ".md" if log_file.endswith(".log") else ""
    logs_menu = Gtk.Menu()
    # O log do run que o menu descreve, não latest.log (que pode ser um dry-run
    # mais novo que o último run real resumido acima).
    if log_file and os.path.exists(log_file):
        open_log = lambda: open_path(log_file)  # noqa: E731
    else:
        open_log = lambda: launch([SELF, "--tray-view-log"])  # noqa: E731
    logs_menu.append(menu_item("Último log", open_log, icon=menu_icon("log")))
    if report_md and os.path.exists(report_md):
        logs_menu.append(menu_item("Último relatório", lambda: open_path(report_md), icon=menu_icon("report")))
    if LOG_DIR:
        logs_menu.append(menu_item("Pasta de logs", lambda: open_path(LOG_DIR), icon=menu_icon("log-folder")))
    logs_item = menu_item("Logs e relatórios", icon=menu_icon("logs"))
    logs_item.set_submenu(logs_menu)
    logs_item.show_all()
    return logs_item


def active_log():
    """O latest.log pode ser de outra tentativa que nem adquiriu o lock."""
    if not LOG_DIR or not RUN_LOCK:
        return ""
    try:
        with open(RUN_LOCK, encoding="ascii") as lock:
            pid = lock.read(32).strip()
        if not pid.isdecimal():
            return ""
        pattern = rf"full-upgrade-[0-9]{{8}}-[0-9]{{6}}-{pid}\.log"
        with os.scandir(LOG_DIR) as files:
            return max((entry.path for entry in files if re.fullmatch(pattern, entry.name)
                        and entry.is_file(follow_symlinks=False)), default="")
    except (OSError, UnicodeError):
        return ""


def refresh_progress(headline, step, path):
    """Só lê o fim do log durante o run. Não troca o menu aberto no DMS."""
    if headline is not _progress_headline:
        return False
    try:
        with open(path, "rb") as log:
            log.seek(max(0, log.seek(0, os.SEEK_END) - 65536))
            lines = log.read(65536).decode("utf-8", "replace").splitlines()
    except OSError:
        return True
    for line in reversed(lines):
        if not line.startswith("▶ ["):
            continue
        match = re.fullmatch(r"▶ \[\s*(\d+)/(\d+)\]\s+\S+\s+(\d+%)\s+(.+?)\s+\+[\d:]+", line)
        if not match:
            continue
        index, total, percent, name = match.groups()
        title = f"{percent} · Etapa {index} de {total}"
        if headline.get_label() != title:
            headline.set_label(title)
        if len(name) > MENU_TEXT_W and name.startswith("Atualizar "):
            name = name[len("Atualizar "):]
        if len(name) > MENU_TEXT_W:
            name = name[:MENU_TEXT_W - 1].rstrip() + "…"
        if step.get_label() != name:
            step.set_label(name)
        break
    return True


_progress_headline = None


def rebuild_menu(data):
    """Atualiza apenas quando o conteúdo muda; preserva navegação no menu."""
    global _menu_key, _progress_headline
    active = data.get("state") == "running"
    path = active_log() if active else ""
    if active:
        # As contagens e o relatório em cache pertencem ao ciclo anterior.
        data = {"state": "running"}
    menu_data = {key: value for key, value in data.items() if key not in ("checked_at", "prev_state")}
    # Só a presença do texto relativo entra na chave; o valor muda a cada
    # minuto e é atualizado no lugar por refresh_relative_labels.
    key = (json.dumps(menu_data, sort_keys=True), path, checking, check_error, tuple(meta_labels(data)))
    if key == _menu_key:
        refresh_relative_labels(data)
        return
    _menu_key = key
    _progress_headline = None
    _relative_items.clear()
    state, repo, aur, todo, fail, reboot = _ints(data)
    flatpak = _int(data.get("flatpak"))
    can_run = state != "running"
    menu = Gtk.Menu()
    # O DMS descarta icon-data quando muda só o texto de uma linha.
    # Mantenha as duas linhas de progresso alinhadas desde a abertura.
    headline = text_item(state_headline(data), "" if path else icon_name_for_state(state))
    menu.append(headline)
    if path:
        step = text_item("Execução em andamento")
        menu.append(step)
        _progress_headline = headline
        refresh_progress(headline, step, path)
        GLib.timeout_add_seconds(3, refresh_progress, headline, step, path)
        menu.append(separator())
        menu.append(menu_item("Abrir log atual", lambda: open_path(path), icon=menu_icon("log")))
    meta = meta_labels(data)
    for name, text in meta.items():
        # Toda linha do menu leva ícone: sem ele o texto começa mais à esquerda
        # que o das vizinhas no DMS.
        _relative_items[name] = info_item(text, menu_icon("checked" if name == "checked" else "log"))
        menu.append(_relative_items[name])
    if reboot:
        menu.append(submenu_item("Reinicialização pendente", [reboot], icon=menu_icon("reboot")))
    if check_error and can_run:
        menu.append(submenu_item("Verificação incompleta", [check_error], icon=menu_icon("check-error")))
    menu.append(separator())
    has_sources = False
    for label, field, count, icon, formatter in (
        ("Pacotes oficiais", "repo_updates", repo, menu_icon("repo"), package_lines),
        ("Pacotes AUR", "aur_updates", aur, menu_icon("aur"), package_lines),
        ("Aplicativos Flatpak", "flatpak_updates", flatpak, menu_icon("flatpak"), entry_lines),
        ("Suíte Artcraft", "artcraft_updates", _int(data.get("artcraft")), menu_icon("artcraft"), entry_lines),
        ("Avisos e pendências", "doctor_pending", todo, menu_icon("pending"), entry_lines),
    ):
        entries = as_list(data, field)
        if entries or count:
            menu.append(submenu_item(f"{label} ({count})", entries, icon=icon, formatter=formatter))
            has_sources = True
    if has_sources:
        menu.append(separator())
    update_item = menu_item("Atualizar", enabled=can_run, icon=menu_icon("update"))
    update_menu = Gtk.Menu()
    update_menu.append(menu_item("Sistema completo", lambda: launch_and_refresh([SELF, "--tray-launch"]),
                                 enabled=can_run, icon=menu_icon("update-system")))
    update_menu.append(menu_item("Somente pacotes", lambda: launch_and_refresh([SELF, "--tray-launch", "--mode", "update"]),
                                 enabled=can_run, icon=menu_icon("update-packages")))
    update_item.set_submenu(update_menu)
    update_item.show_all()
    menu.append(update_item)
    menu.append(menu_item("Diagnosticar (Doctor)", lambda: launch_and_refresh([SELF, "--tray-launch", "--mode", "doctor"]),
                          enabled=can_run, icon=menu_icon("doctor")))
    menu.append(menu_item("Executar reparos", lambda: launch_and_refresh([SELF, "--tray-launch", "--mode", "repair"]),
                          enabled=can_run, icon=menu_icon("repair")))
    menu.append(separator())
    if can_run:
        menu.append(menu_item("Verificando…" if checking else "Verificar agora", lambda: refresh(True, True),
                              enabled=not checking, icon=menu_icon("refresh")))
        menu.append(logs_submenu(data))
    elif LOG_DIR:
        menu.append(menu_item("Pasta de logs", lambda: open_path(LOG_DIR), icon=menu_icon("log-folder")))
    menu.append(separator())
    menu.append(menu_item("Sair do applet", Gtk.main_quit, icon=menu_icon("quit")))
    menu.show_all()
    indicator.set_menu(menu)
    _previous_menus.append(menu)
    # Mais de duas trocas podem ocorrer no mesmo ciclo do GLib. Espere
    # o dbusmenu terminar a serialização antes de liberar os widgets.
    if len(_previous_menus) == 2:
        GLib.timeout_add_seconds(5, release_old_menus)


def release_old_menus():
    del _previous_menus[:-1]
    return False


def refresh_relative_labels(data=None):
    """Atualiza "Verificado há…" e "Último run há…" sem recriar o menu."""
    data = data if data is not None else load_state()
    for name, label in meta_labels(data).items():
        item = _relative_items.get(name)
        if item is not None and item.get_label() != label:
            item.set_label(label)
    return True

def handle_usr1(_signum, _frame):
    GLib.idle_add(refresh, True, True)


def handle_usr2(_signum, _frame):
    GLib.idle_add(Gtk.main_quit)


write_pid()
atexit.register(cleanup)
signal.signal(signal.SIGUSR1, handle_usr1)
signal.signal(signal.SIGUSR2, handle_usr2)

indicator = AppIndicator.Indicator.new(
    "full-upgrade",
    "full-upgrade-tray-idle",
    AppIndicator.IndicatorCategory.SYSTEM_SERVICES,
)
indicator.set_status(AppIndicator.IndicatorStatus.ACTIVE)
indicator.set_title(TITLE)
# Scroll sobre o ícone => verifica agora (atalho sem abrir o menu).
# Debounce: um gesto de scroll emite vários eventos; sem isto cada "notch"
# disparava um toast "Verificação já em andamento".
_last_scroll = {"t": 0.0}


def on_scroll(*_args):
    now = time.monotonic()
    if now - _last_scroll["t"] < 2.0:
        return
    _last_scroll["t"] = now
    refresh(True, True)


try:
    indicator.connect("scroll-event", on_scroll)
except Exception:
    pass
# Ícone, badge, tooltip e menu a partir do estado em cache: o primeiro probe
# leva de segundos a minutos, e até lá o applet mostrava o ícone "idle" e o
# título genérico mesmo com pendências conhecidas.
apply_state(load_state())

# Monitor the directory because writers atomically replace the state file.
state_monitor = None
if STATE_FILE:
    try:
        state_monitor = Gio.File.new_for_path(os.path.dirname(STATE_FILE)).monitor_directory(
            Gio.FileMonitorFlags.NONE, None)
        state_monitor.connect("changed", state_file_changed)
    except Exception:
        # Filesystems without monitors retain a cheap local fallback.
        GLib.timeout_add_seconds(2, lambda: (reload_cached_state(), True)[1])
refresh(True)
GLib.timeout_add_seconds(INTERVAL, every_interval)
# "Verificado há N min" e "Última execução" são textos relativos: sem este
# tique o menu congelava no valor do último refresh (ex.: "agora" por 30 min).
# O texto é trocado no lugar, sem recriar o menu.
GLib.timeout_add_seconds(60, refresh_relative_labels)
Gtk.main()
PY
  # kcov-excl-stop
}

# FD do coproc yad é ${FU_YAD[1]}; PID é FU_YAD_PID. Definidos por `coproc`.
FU_YAD_PID=""
declare -a FU_YAD=()

_tray_yad_send() {
  [[ -n "${FU_YAD[1]:-}" ]] || return 0
  printf '%s\n' "$1" 1>&"${FU_YAD[1]}" || true
}

tray_yad_pid_alive() {
  [[ -n "${FU_YAD_PID:-}" ]] && kill -0 "$FU_YAD_PID" 2>/dev/null
}

# Constrói a string de menu do yad: name[!action] separados por '|'. O menu
# de notificação do yad não suporta submenus aninhados (só lista plana), então
# a separação Atualizar/Doctor/Reparos pedida no tray AppIndicator (Wayland)
# aqui vira apenas agrupamento visual por separador — mesma organização,
# limitação da ferramenta no fallback X11.
tray_build_menu() {
  local self="$1" pid="$2"
  printf '%s' \
    "Atualizar sistema completo!${self} --tray-launch" \
    "|Atualizar pacotes!${self} --tray-launch --mode update" \
    "|" \
    "|Executar Doctor!${self} --tray-launch --mode doctor" \
    "|Executar reparos!${self} --tray-launch --mode repair" \
    "|" \
    "|Verificar agora!kill -USR1 ${pid}" \
    "|Abrir último log!${self} --tray-view-log" \
    "|Abrir pasta de logs!xdg-open \"${LOG_DIR}\"" \
    "|" \
    "|Sair do tray!kill -USR2 ${pid}"
}

_tray_yad_apply() {
  # $1=estado. Atualiza ícone+tooltip do yad a partir do arquivo de estado.
  local state="$1"
  local icon tooltip updates todo fail reboot_reason
  icon=$(tray_resolve_icon "$(tray_icon_name_for_state "$state")")
  reboot_reason=$(tray_read_state_field "$TRAY_STATE_FILE" reboot 2>/dev/null || true)
  updates=$(tray_read_state_field "$TRAY_STATE_FILE" repo 2>/dev/null || echo 0)
  local aur fpk artcraft
  aur=$(tray_read_state_field "$TRAY_STATE_FILE" aur 2>/dev/null || echo 0)
  fpk=$(tray_read_state_field "$TRAY_STATE_FILE" flatpak 2>/dev/null || echo 0)
  artcraft=$(tray_read_state_field "$TRAY_STATE_FILE" artcraft 2>/dev/null || echo 0)
  updates=$(tray_total_updates "$updates" "$aur" "$fpk" "$artcraft")
  todo=$(tray_read_state_field "$TRAY_STATE_FILE" todo 2>/dev/null || echo 0)
  fail=$(tray_read_state_field "$TRAY_STATE_FILE" fail 2>/dev/null || echo 0)
  tooltip=$(tray_tooltip_for_state "$state" "$updates" "$todo" "$fail" "$reboot_reason")
  _tray_yad_send "icon:${icon}"
  _tray_yad_send "tooltip:${tooltip}"
}

_tray_cleanup() {
  if [[ -n "${FU_YAD_PID:-}" ]] && kill -0 "$FU_YAD_PID" 2>/dev/null; then
    kill "$FU_YAD_PID" 2>/dev/null || true
    wait "$FU_YAD_PID" 2>/dev/null || true
  fi
  local owner=""
  [[ -r "$TRAY_PID_FILE" ]] && owner=$(tr -dc '0-9' < "$TRAY_PID_FILE" 2>/dev/null | head -1)
  if [[ "$owner" == "$$" ]]; then
    rm -f "$TRAY_PID_FILE" 2>/dev/null || true
  fi
}

# Reinicia o daemon: encerra a instância antiga (graceful via USR2) e sobe uma
# nova no lugar. Útil após atualizar o full-upgrade para carregar novo
# comportamento/ícones. Bloqueante (a nova instância assume o primeiro plano).
tray_restart() {
  if has systemctl && systemctl --user is-active full-upgrade-tray.service >/dev/null 2>&1; then
    echo "Reiniciando full-upgrade-tray.service…"
    systemctl --user restart full-upgrade-tray.service
    return $?
  fi
  local old i
  if [[ -r "$TRAY_PID_FILE" ]]; then
    old=$(tr -dc '0-9' < "$TRAY_PID_FILE" 2>/dev/null | head -1)
    if [[ -n "$old" ]] && tray_pid_is_daemon "$old"; then
      echo "Encerrando applet antigo (pid ${old})…"
      kill -USR2 "$old" 2>/dev/null || kill "$old" 2>/dev/null || true
      for i in 1 2 3 4 5 6; do kill -0 "$old" 2>/dev/null || break; sleep 0.5; done
      kill -0 "$old" 2>/dev/null && kill -9 "$old" 2>/dev/null || true
    fi
    rm -f "$TRAY_PID_FILE" 2>/dev/null || true
  fi
  echo "Iniciando applet…"
  tray_main
}

# Ponto de entrada do daemon (--tray). Bloqueante.
tray_main() {
  # flock é a autoridade de instância única. O FD permanece aberto no exec do
  # backend Python e durante todo o loop yad, sem depender apenas de PID.
  if has flock; then
    exec 8>"$TRAY_LOCK_FILE" || { echo "Não foi possível abrir o lock do tray." >&2; exit 1; }
    if ! flock -n 8; then
      echo "full-upgrade tray já está em execução." >&2
      exit 0
    fi
  fi
  # Instância única.
  if [[ -r "$TRAY_PID_FILE" ]]; then
    local old
    old=$(tr -dc '0-9' < "$TRAY_PID_FILE" 2>/dev/null | head -1)
    if [[ -n "$old" ]] && tray_pid_is_daemon "$old"; then
      echo "full-upgrade tray já está em execução (pid ${old})." >&2
      exit 0
    fi
  fi
  printf '%s\n' "$$" > "$TRAY_PID_FILE"
  local TRAY_DAEMON_PID=$$
  export TRAY_DAEMON_PID

  local self interval
  self=$(tray_self_bin)
  interval=$(( ${TRAY_CHECK_INTERVAL_M:-30} * 60 ))
  (( interval < 60 )) && interval=60

  trap '_tray_cleanup' EXIT
  trap 'exit 0' INT TERM
  trap '_tray_force=1' USR1
  trap '_tray_quit=1' USR2

  local _tray_force=0 _tray_quit=0

  if tray_wayland_session; then
    if tray_appindicator_available; then
      tray_appindicator_main "$self" "$interval"
    fi
  fi

  if ! has yad; then
    echo "full-upgrade --tray requer 'yad' ou AppIndicator Python/GI." >&2
    exit 1
  fi

  # Inicia yad (notification, listen). coproc abre FDs de comunicação.
  local initial_icon initial_menu
  initial_icon=$(tray_resolve_icon "$(tray_icon_name_for_state idle)")
  initial_menu=$(tray_build_menu "$self" "$TRAY_DAEMON_PID")
  # shellcheck disable=SC2034
  coproc FU_YAD { yad --notification --listen --no-middle \
      --image="$initial_icon" \
      --tooltip="full-upgrade" \
      --command="${self} --tray-launch" \
      --menu="$initial_menu" >/dev/null 2>&1; } 2>/dev/null

  if ! tray_yad_pid_alive; then
    echo "full-upgrade --tray: yad não iniciou o modo notification." >&2
    exit 1
  fi

  # Primeira verificação + atualização do ícone.
  local cur_state
  cur_state=$(tray_check_now no_notify)
  _tray_yad_apply "$cur_state"

  # Loop principal: verifica, espera o intervalo (em incrementos reativos), repete.
  while tray_yad_pid_alive && (( _tray_quit == 0 )); do
    _tray_force=0
    cur_state=$(tray_check_now)
    _tray_yad_apply "$cur_state"

    local waited=0 prev_running=-1 r
    while (( waited < interval )) && (( _tray_force == 0 )) && (( _tray_quit == 0 )) \
          && tray_yad_pid_alive; do
      sleep 5
      waited=$(( waited + 5 ))
      tray_is_full_upgrade_running && r=1 || r=0
      if (( prev_running >= 0 && r != prev_running )); then break; fi
      prev_running=$r
    done
  done

  _tray_yad_send "quit" 2>/dev/null || true
  exit 0
}
