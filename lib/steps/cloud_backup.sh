#!/usr/bin/env bash
# lib/steps/cloud_backup.sh — réplica off-site criptografada de snapshots Timeshift.
# shellcheck shell=bash
# shellcheck disable=SC2034  # STEP_REASON é global cross-module

# Retenção remota. Valores inválidos voltam ao padrão conservador de 3 versões.
timeshift_cloud_keep_count() {
  local keep="${TIMESHIFT_CLOUD_KEEP:-3}"
  [[ "$keep" =~ ^[0-9]+$ ]] && (( keep > 0 )) || keep=3
  printf '%s' "$keep"
}

# ── Cooldown entre envios ─────────────────────────────────────────────────────
# Um envio incremental ainda leva horas no OneDrive (scan completo de @ + @home
# e upload do que mudou), então replicar a cada full-upgrade prendia o fim de
# todo run. TIMESHIFT_CLOUD_COOLDOWN_DAYS espaça os envios: dentro da janela o
# step vira skip. O carimbo guarda o epoch do último envio bem-sucedido.

# Dias mínimos entre envios. 0 desliga o cooldown; inválido volta a 7.
timeshift_cloud_cooldown_days() {
  local days="${TIMESHIFT_CLOUD_COOLDOWN_DAYS:-7}"
  [[ "$days" =~ ^[0-9]+$ ]] || days=7
  printf '%s' "$((10#$days))"
}

# Carimbo durável (XDG state, não cache): limpar ~/.cache não deve disparar um
# envio de horas fora de hora, nem o contrário.
timeshift_cloud_stamp_file() {
  printf '%s\n' "${TIMESHIFT_CLOUD_STAMP:-${XDG_STATE_HOME:-${HOME}/.local/state}/full-upgrade/timeshift-cloud-last-ok}"
}

# Registra o envio bem-sucedido agora (ou no epoch $1, para testes).
timeshift_cloud_mark_done() {
  local stamp now="${1:-$(date +%s)}"
  stamp="$(timeshift_cloud_stamp_file)"
  mkdir -p -- "$(dirname -- "$stamp")" 2>/dev/null || return 1
  printf '%s\n' "$now" >"$stamp" 2>/dev/null
}

# Folga da janela de cooldown. O carimbo guarda o INÍCIO do envio, mas os steps
# anteriores variam de duração entre runs: sem folga, um run diário no mesmo
# horário chegava ao step minutos antes de completar 24h e pulava. Foi o que
# fez o cooldown de 1 dia do homelab virar um envio a cada 2 dias.
TIMESHIFT_COOLDOWN_SLACK_S=14400

# rc 0 + motivo no stdout quando o último envio ainda está dentro do cooldown.
# Qualquer dúvida (cooldown 0, sem carimbo, carimbo ilegível ou no futuro)
# => rc 1, ou seja, envia: um atalho que pula na dúvida congelaria o backup.
# $1 (opcional): epoch "agora", para testes.
timeshift_cloud_cooldown_active() {
  local now="${1:-$(date +%s)}" days stamp last age remaining window
  days="$(timeshift_cloud_cooldown_days)"
  (( days > 0 )) || return 1
  stamp="$(timeshift_cloud_stamp_file)"
  [[ -r "$stamp" ]] || return 1
  last="$(head -n1 -- "$stamp" 2>/dev/null)"
  [[ "$last" =~ ^[0-9]+$ ]] || return 1
  age=$(( now - last ))
  window=$(( days * 86400 - TIMESHIFT_COOLDOWN_SLACK_S ))
  (( age >= 0 && age < window )) || return 1
  remaining=$(( (window - age + 3599) / 3600 * 3600 ))
  printf 'cooldown: último envio há %s (< %sd); próximo em ~%s\n' \
    "$(timeshift_cloud_human_age "$age")" "$days" "$(timeshift_cloud_human_age "$remaining")"
}

# Duração legível de um carimbo: "3d", "4d20h", "5h", "12min".
timeshift_cloud_human_age() {
  local secs="${1:-0}" hours
  [[ "$secs" =~ ^[0-9]+$ ]] || secs=0
  if (( secs >= 86400 )); then
    hours=$(( (secs % 86400) / 3600 ))
    if (( hours > 0 )); then
      printf '%dd%dh' $(( secs / 86400 )) "$hours"
    else
      printf '%dd' $(( secs / 86400 ))
    fi
  elif (( secs >= 3600 )); then
    printf '%dh' $(( secs / 3600 ))
  else
    printf '%dmin' $(( secs / 60 ))
  fi
}

# Idade, em segundos, do carimbo $1 (vazio + rc 1 quando ausente ou inválido).
timeshift_stamp_age() {
  local stamp="$1" now="${2:-$(date +%s)}" last
  [[ -r "$stamp" ]] || return 1
  last="$(head -n1 -- "$stamp" 2>/dev/null)"
  [[ "$last" =~ ^[0-9]+$ ]] || return 1
  (( now >= last )) || return 1
  printf '%s' "$(( now - last ))"
}

# rc 0 quando a tarefa periódica do carimbo $1 está vencida (intervalo $2 dias;
# 0 desliga). Sem carimbo ou carimbo ilegível => vencida.
timeshift_stamp_due() {
  local stamp="$1" days="$2" now="${3:-$(date +%s)}" age
  [[ "$days" =~ ^[0-9]+$ ]] || return 1
  (( 10#$days > 0 )) || return 1
  age="$(timeshift_stamp_age "$stamp" "$now")" || return 0
  (( age >= 10#$days * 86400 - TIMESHIFT_COOLDOWN_SLACK_S ))
}

timeshift_stamp_write() {
  local stamp="$1" now="${2:-$(date +%s)}"
  mkdir -p -- "$(dirname -- "$stamp")" 2>/dev/null || return 1
  printf '%s\n' "$now" >"$stamp" 2>/dev/null
}

# Dado o mount do top-level Btrfs (subvolid=5), retorna o snapshot Timeshift mais
# recente. Os nomes ISO usados pelo Timeshift ordenam cronologicamente.
timeshift_cloud_latest_name() {
  local top="$1" snapshots="${1}/timeshift-btrfs/snapshots"
  local -a prefix=() names=()
  case "${2:-}" in
    '') : ;;
    sudo) prefix=(sudo -n) ;;
    *) return 2 ;;
  esac
  "${prefix[@]}" test -d "$snapshots" || return 1
  local listing
  listing="$("${prefix[@]}" find "$snapshots" -mindepth 1 -maxdepth 1 -type d \
    -name '????-??-??_??-??-??' -printf '%f\n' 2>/dev/null)" || return 2
  [[ -n "$listing" ]] || return 1
  mapfile -t names < <(printf '%s\n' "$listing" | LC_ALL=C sort)
  (( ${#names[@]} > 0 )) || return 1
  printf '%s' "${names[-1]}"
}

# Snapshots recentes podem ser root:root 0700 (inclusive sob umask 077).
# Validar como o leitor efetivo do backup, sem abrir permissões dos dados.
# rc=1: @ ausente/ilegível; rc=2: @home ausente/ilegível; rc=0: ambos presentes.
timeshift_cloud_snapshot_state() {
  sudo -n test -d "$1/@" || return 1
  sudo -n test -d "$1/@home" || return 2
  return 0
}

_timeshift_cloud_restic() {
  # Uma variável por linha (sem continuação "\"): o kcov não mede a primeira
  # linha de um comando quebrado.
  local -a envs=()
  envs+=(HOME="$HOME")
  envs+=(RCLONE_CONFIG="$TIMESHIFT_CLOUD_RCLONE_CONFIG")
  envs+=(RESTIC_PASSWORD_FILE="$TIMESHIFT_CLOUD_PASSWORD_FILE")
  sudo -n env "${envs[@]}" restic --repo "$TIMESHIFT_CLOUD_REPOSITORY" "$@"
}

# ── Progresso do upload ───────────────────────────────────────────────────────
# O upload leva ~95 min num repositório OneDrive de ~100 GiB. Sem feedback, o
# step parece travado: o único sinal era o cursor parado por uma hora e meia.
# `restic backup --json` emite um fluxo de linhas `status` (uma a cada ~60 ms) e
# uma `summary` final; as funções abaixo o convertem em heartbeats legíveis,
# limitados a um a cada TIMESHIFT_CLOUD_PROGRESS_INTERVAL segundos.

# Intervalo entre heartbeats. Valores inválidos voltam a 60s: um a cada minuto
# dá ~95 linhas num upload completo — informativo sem virar ruído no log.
# TS_RESTIC_PROGRESS_INTERVAL deixa outro destino (homelab) usar a própria chave.
timeshift_cloud_progress_interval() {
  local secs="${TS_RESTIC_PROGRESS_INTERVAL:-${TIMESHIFT_CLOUD_PROGRESS_INTERVAL:-60}}"
  [[ "$secs" =~ ^[0-9]+$ ]] && (( secs > 0 )) || secs=60
  printf '%s' "$secs"
}

# Extrai um campo escalar (número ou string) de uma linha JSON plana do restic.
# O fluxo `--json` do restic é plano por linha, então uma regex resolve sem
# arrastar jq/python para dentro de um step que roda como root.
timeshift_cloud_json_field() {
  local json="$1" key="$2"
  if [[ "$json" =~ \"$key\":[[:space:]]*\"([^\"]*)\" ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
    return 0
  fi
  if [[ "$json" =~ \"$key\":[[:space:]]*(-?[0-9]+(\.[0-9]+)?([eE][-+]?[0-9]+)?) ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
    return 0
  fi
  return 1
}

# Bytes → unidade legível com uma casa decimal (aritmética inteira: o step roda
# em contextos sem bc e `printf %.1f` não aceita divisão em Bash).
timeshift_cloud_human_bytes() {
  local bytes="${1:-0}"
  bytes="${bytes%%.*}"
  [[ "$bytes" =~ ^[0-9]+$ ]] || bytes=0
  local -a units=(B KiB MiB GiB TiB)
  local idx=0 value="$bytes" frac=0
  while (( value >= 1024 && idx < 4 )); do
    frac=$(( (value % 1024) * 10 / 1024 ))
    value=$(( value / 1024 ))
    (( idx++ ))
  done
  if (( idx == 0 )); then
    printf '%dB' "$value"
  else
    printf '%d.%d%s' "$value" "$frac" "${units[idx]}"
  fi
}

# Segundos → "1h05m" / "32m10s" / "45s".
timeshift_cloud_human_secs() {
  local secs="${1:-0}"
  secs="${secs%%.*}"
  [[ "$secs" =~ ^[0-9]+$ ]] || secs=0
  if (( secs >= 3600 )); then
    printf '%dh%02dm' $(( secs / 3600 )) $(( (secs % 3600) / 60 ))
  elif (( secs >= 60 )); then
    printf '%dm%02ds' $(( secs / 60 )) $(( secs % 60 ))
  else
    printf '%ds' "$secs"
  fi
}

# Formata uma linha `status` do restic. Antes de o scan terminar, total_bytes é
# 0 e uma porcentagem seria mentira — nessa fase reportamos o que existe de
# verdade (arquivos e bytes já lidos) em vez de um "0%" imóvel.
# $2/$3 (opcionais): bytes e instante da amostra anterior, para velocidade real
# da janela em vez da média desde o início, que esconde uma rede que caiu.
# $4 (opcional): 1 quando o scan já terminou (o consumidor viu um ETA antes).
#
# O restic só sabe o total quando o scan termina, e é aí que passa a mandar
# seconds_remaining. Antes disso total_bytes cresce junto com a leitura e a
# porcentagem oscilava (73 → 95 → 88 → 99 → 81% num run real de 1h11m). Sem
# ETA, a linha mostra o volume lido contra um total ainda parcial ("≥").
timeshift_cloud_progress_line() {
  local json="$1" prev_bytes="${2:-}" prev_elapsed="${3:-}" scan_done="${4:-0}"
  local total_bytes bytes_done total_files files_done elapsed remaining pct
  total_bytes="$(timeshift_cloud_json_field "$json" total_bytes || printf '0')"
  bytes_done="$(timeshift_cloud_json_field "$json" bytes_done || printf '0')"
  total_files="$(timeshift_cloud_json_field "$json" total_files || printf '0')"
  files_done="$(timeshift_cloud_json_field "$json" files_done || printf '0')"
  elapsed="$(timeshift_cloud_json_field "$json" seconds_elapsed || printf '0')"
  remaining="$(timeshift_cloud_json_field "$json" seconds_remaining || printf '')"
  [[ -n "$remaining" ]] && scan_done=1
  total_bytes="${total_bytes%%.*}"; bytes_done="${bytes_done%%.*}"
  total_files="${total_files%%.*}"; files_done="${files_done%%.*}"
  elapsed="${elapsed%%.*}"
  [[ "$total_bytes" =~ ^[0-9]+$ ]] || total_bytes=0
  [[ "$bytes_done" =~ ^[0-9]+$ ]] || bytes_done=0
  [[ "$elapsed" =~ ^[0-9]+$ ]] || elapsed=0

  # Velocidade da janela quando há amostra anterior; média desde o início senão.
  local speed_secs="$elapsed" speed_bytes="$bytes_done"
  if [[ "$prev_bytes" =~ ^[0-9]+$ && "$prev_elapsed" =~ ^[0-9]+$ ]] \
    && (( elapsed > prev_elapsed && bytes_done >= prev_bytes )); then
    speed_secs=$(( elapsed - prev_elapsed ))
    speed_bytes=$(( bytes_done - prev_bytes ))
  fi
  local speed="—"
  (( speed_secs > 0 )) && speed="$(timeshift_cloud_human_bytes $(( speed_bytes / speed_secs )))/s"

  local out
  if (( total_bytes <= 0 )); then
    out="escaneando… ${files_done} arq · $(timeshift_cloud_human_bytes "$bytes_done") lidos"
    out+=" · ${speed} · $(timeshift_cloud_human_secs "$elapsed") decorrido"
    printf '%s' "$out"
    return 0
  fi

  # A porcentagem do restic mede LEITURA, não envio: ao chegar a 100% ele ainda
  # está subindo packs por minutos (ou dezenas deles, nesta rede). Anunciar
  # "100% · 0B/s" ali seria pior que silêncio — parece travado justamente na
  # fase mais longa. Nomeia a fase em vez de fingir que acabou.
  if (( scan_done != 1 )); then
    out="lendo… $(timeshift_cloud_human_bytes "$bytes_done") de ≥$(timeshift_cloud_human_bytes "$total_bytes")"
    out+=" · ${files_done} arq · ${speed}"
    out+=" · $(timeshift_cloud_human_secs "$elapsed") decorrido · scan em andamento"
    printf '%s' "$out"
    return 0
  fi

  if (( bytes_done >= total_bytes )); then
    out="enviando pacotes ao remoto… $(timeshift_cloud_human_bytes "$total_bytes") lidos"
    out+=" · ${files_done}/${total_files} arq"
    out+=" · $(timeshift_cloud_human_secs "$elapsed") decorrido"
    printf '%s' "$out"
    return 0
  fi

  pct=$(( bytes_done * 100 / total_bytes ))
  (( pct > 100 )) && pct=100
  out="$(printf '%3d%%' "$pct")"
  out+=" · $(timeshift_cloud_human_bytes "$bytes_done")/$(timeshift_cloud_human_bytes "$total_bytes")"
  out+=" · ${files_done}/${total_files} arq"
  out+=" · ${speed}"
  out+=" · $(timeshift_cloud_human_secs "$elapsed") decorrido"
  remaining="${remaining%%.*}"
  if [[ "$remaining" =~ ^[0-9]+$ ]] && (( remaining > 0 )); then
    out+=" · ETA $(timeshift_cloud_human_secs "$remaining")"
  fi
  printf '%s' "$out"
}

# Formata a linha `summary` final: o que efetivamente subiu (data_added é o que
# custou rede; total_bytes_processed inclui o que a deduplicação já tinha).
timeshift_cloud_summary_line() {
  local json="$1"
  local added processed files_new files_changed files_unmodified duration snap
  added="$(timeshift_cloud_json_field "$json" data_added_packed \
    || timeshift_cloud_json_field "$json" data_added || printf '0')"
  processed="$(timeshift_cloud_json_field "$json" total_bytes_processed || printf '0')"
  files_new="$(timeshift_cloud_json_field "$json" files_new || printf '0')"
  files_changed="$(timeshift_cloud_json_field "$json" files_changed || printf '0')"
  files_unmodified="$(timeshift_cloud_json_field "$json" files_unmodified || printf '0')"
  duration="$(timeshift_cloud_json_field "$json" total_duration || printf '0')"
  snap="$(timeshift_cloud_json_field "$json" snapshot_id || printf '')"

  local out="Concluído: ${files_new} novo(s), ${files_changed} alterado(s), ${files_unmodified} inalterado(s)"
  out+=" · $(timeshift_cloud_human_bytes "$added") enviados"
  out+=" · $(timeshift_cloud_human_bytes "$processed") processados"
  out+=" · em $(timeshift_cloud_human_secs "$duration")"
  [[ -n "$snap" ]] && out+=" · snapshot ${snap:0:8}"
  printf '%s' "$out"
}

# rc 0 quando o resumo indica leitura completa: nenhum arquivo comparado com um
# snapshot anterior. Foi o sintoma ("2920095 novo(s), 0 alterado(s)") do bug
# que fazia cada envio reler o snapshot inteiro (~365 GiB, 71 min na LAN).
timeshift_cloud_summary_full_read() {
  local json="$1" unmodified new
  unmodified="$(timeshift_cloud_json_field "$json" files_unmodified || printf '0')"
  new="$(timeshift_cloud_json_field "$json" files_new || printf '0')"
  [[ "$unmodified" =~ ^[0-9]+$ && "$new" =~ ^[0-9]+$ ]] || return 1
  (( unmodified == 0 && new > 0 ))
}

# Consome o fluxo `--json` do restic e emite heartbeats. Linhas que não são JSON
# (erros de rclone, avisos de lock) são ecoadas: era exatamente esse texto que
# sumia do log — o step chamava restic sem passar por `log`, então a causa de
# uma falha só existia no terminal de quem estava olhando na hora.
timeshift_cloud_consume_progress() {
  local interval last line elapsed msg scan_done=0
  local prev_bytes="" prev_elapsed=""
  interval="$(timeshift_cloud_progress_interval)"
  # Primeiro status sai na hora: o valor de um heartbeat é dizer "comecei e
  # estou vivo", e esperar um intervalo inteiro para isso recria em menor
  # escala justamente o silêncio que este bloco existe para eliminar.
  last=$(( SECONDS - interval ))
  while IFS= read -r line; do
    case "$line" in
      *'"message_type":"status"'*)
        # Heartbeat com janela fixa: o restic emite ~16 status/s e imprimir
        # todos transformaria o log de um run em centenas de milhares de linhas.
        # O ETA só aparece depois do scan; daí em diante o total é final.
        [[ "$line" == *'"seconds_remaining"'* ]] && scan_done=1
        (( SECONDS - last < interval )) && continue
        last="$SECONDS"
        log "  ${C_DIM}↑${C_RESET} $(timeshift_cloud_progress_line "$line" "$prev_bytes" "$prev_elapsed" "$scan_done")"
        prev_bytes="$(timeshift_cloud_json_field "$line" bytes_done || printf '')"
        prev_bytes="${prev_bytes%%.*}"
        elapsed="$(timeshift_cloud_json_field "$line" seconds_elapsed || printf '')"
        prev_elapsed="${elapsed%%.*}"
        ;;
      *'"message_type":"summary"'*)
        log "  $(timeshift_cloud_summary_line "$line")"
        if timeshift_cloud_summary_full_read "$line"; then
          log "  ${C_YELLOW}Leitura completa:${C_RESET} nenhum arquivo comparado com um envio anterior (normal no primeiro envio ou depois de mudar os caminhos)."
        fi
        ;;
      *'"message_type":"error"'*)
        msg="$(timeshift_cloud_json_field "$line" message || timeshift_cloud_json_field "$line" error || printf '%s' "$line")"
        log "  ${C_YELLOW}restic:${C_RESET} ${msg}"
        ;;
      '') : ;;
      '{'*) : ;;   # verbose_status e afins: ruído por arquivo, sem valor agregado
      *)
        # Texto cru do restic/rclone (lock, rede, token): a causa raiz das
        # falhas deste step mora aqui.
        log "  ${line}"
        ;;
    esac
  done
  return 0
}

# Roda `restic backup --json` com stderr fundido ao stdout e alimenta o
# consumidor de progresso. Retorna o rc do restic, não o do pipeline.
# $1 (opcional, via TS_RESTIC_RUNNER): função que roda o restic com repo/credenciais
# do destino; padrão é o repositório em nuvem.
_timeshift_cloud_restic_progress() {
  "${TS_RESTIC_RUNNER:-_timeshift_cloud_restic}" "$@" 2>&1 | timeshift_cloud_consume_progress
  return "${PIPESTATUS[0]}"
}

# `restic unlock` remove apenas locks stale (processo morto ou fora do host);
# um run concorrente e vivo continua protegido. Falha aqui nunca derruba o
# step: se o lock era legítimo, o próprio restic reclama logo depois.
timeshift_cloud_clear_stale_locks() {
  run_logged "${TS_RESTIC_RUNNER:-_timeshift_cloud_restic}" unlock || true
  return 0
}

backup_timeshift_cloud() {
  if [[ "${TIMESHIFT_CLOUD_BACKUP:-0}" != "1" ]]; then
    log "  Backup Timeshift em nuvem desabilitado (TIMESHIFT_CLOUD_BACKUP=0)."
    return 0
  fi

  local missing=""
  has restic || missing="restic"
  has rclone || missing="${missing:+${missing}, }rclone"
  has timeshift || missing="${missing:+${missing}, }timeshift"
  if [[ -n "$missing" ]]; then
    STEP_REASON="dependências ausentes: ${missing}"
    log "  Backup Timeshift em nuvem requer: ${missing}."
    return "$RC_TODO"
  fi

  if [[ "$(findmnt -no FSTYPE / 2>/dev/null || true)" != "btrfs" ]]; then
    STEP_REASON="raiz não usa Btrfs"
    log "  Backup Timeshift em nuvem requer raiz Btrfs."
    return "$RC_TODO"
  fi

  local repository="${TIMESHIFT_CLOUD_REPOSITORY:-}"
  local password_file="${TIMESHIFT_CLOUD_PASSWORD_FILE:-}"
  local rclone_config="${TIMESHIFT_CLOUD_RCLONE_CONFIG:-}"
  if [[ -z "$repository" || -z "$password_file" || -z "$rclone_config" ]]; then
    STEP_REASON="configuração da nuvem incompleta"
    log "  Configure TIMESHIFT_CLOUD_REPOSITORY, TIMESHIFT_CLOUD_PASSWORD_FILE e TIMESHIFT_CLOUD_RCLONE_CONFIG."
    return "$RC_TODO"
  fi
  # O rclone roda sob sudo neste step e reescreve o rclone.conf ao renovar o
  # token do remote, deixando o arquivo root-owned. O chown de volta no fim da
  # execução não bastava: se o run anterior foi interrompido depois da
  # reescrita e antes do chown, a guarda abaixo passava a barrar o step com
  # "credenciais ausentes" ANTES de chegar ao conserto — e como só este step
  # conserta, o backup ficava travado para sempre. Repara aqui, na entrada.
  if [[ -e "$rclone_config" && ! -r "$rclone_config" ]]; then
    log "  ${rclone_config} ilegível pelo usuário; tentando devolver a posse..."
    sudo -n chown "$(id -u):$(id -g)" "$rclone_config" 2>/dev/null || true
  fi

  if [[ ! -s "$password_file" || ! -r "$rclone_config" ]]; then
    STEP_REASON="credenciais Restic/rclone ausentes"
    log "  Password file do Restic ou configuração do rclone ausente/ilegível."
    return "$RC_TODO"
  fi

  TS_RESTIC_RUNNER=_timeshift_cloud_restic \
    TS_RESTIC_DEST="no OneDrive" \
    TS_RESTIC_MARK=timeshift_cloud_mark_done \
    TS_RESTIC_EXCLUDE_FILE="${TIMESHIFT_CLOUD_EXCLUDE_FILE:-}" \
    TS_RESTIC_KEEP="$(timeshift_cloud_keep_count)" \
    TS_RESTIC_AFTER_SEND=_timeshift_cloud_fix_ownership \
    timeshift_restic_send_latest "/run/full-upgrade-timeshift-cloud"
}

# Pós-envio da nuvem: o rclone/restic sob sudo deixa arquivos do usuário com
# dono root. Roda depois de desmontar e antes da retenção.
_timeshift_cloud_fix_ownership() {
  local rclone_config="${TIMESHIFT_CLOUD_RCLONE_CONFIG:-}"
  # O rclone roda como root via sudo e reescreve o rclone.conf ao renovar o
  # token do remote (dono vira root). Devolve a posse ao usuário para não
  # quebrar os próximos runs do rclone fora do full-upgrade.
  sudo -n chown "$(id -u):$(id -g)" "$rclone_config" 2>/dev/null || true

  # Mesma armadilha, outro caminho: o restic sob sudo popula ~/.cache/restic com
  # subdiretórios root-owned, e depois um `restic snapshots` do usuário morre em
  # "permission denied" ao gravar o cache — o repositório parece quebrado quando
  # só a posse do cache está errada.
  local restic_cache="${XDG_CACHE_HOME:-${HOME}/.cache}/restic"
  [[ -d "$restic_cache" ]] && sudo -n chown -R "$(id -u):$(id -g)" "$restic_cache" 2>/dev/null || true

  return 0
}

# Desmonta o que um run anterior deixou sob $1: subvolumes do snapshot,
# top-level e, no layout antigo (top-level montado no próprio diretório), o
# diretório base. rc 1 quando algo continua montado.
_ts_restic_umount_all() {
  local base="$1" d rc=0
  for d in "${base}/@home" "${base}/@" "${base}/top" "$base"; do
    mountpoint -q "$d" 2>/dev/null || continue
    sudo -n umount "$d" >/dev/null 2>&1 || rc=1
  done
  return "$rc"
}

_ts_restic_rmdirs() {
  sudo -n rmdir "${1}/@home" "${1}/@" "${1}/top" 2>/dev/null || true
  sudo -n rmdir "$1" 2>/dev/null || true
}

# Últimas linhas não vazias de uma saída capturada, indentadas na tela: a causa
# de uma falha do restic mora no fim da saída.
_ts_restic_log_tail() {
  local line
  while IFS= read -r line; do
    [[ -n "$line" ]] && log "  ${line}"
  done < <(printf '%s\n' "$1" | grep -v '^[[:space:]]*$' | tail -n "${2:-4}")
}

# `restic forget` com a saída inteira no log e uma linha de resumo na tela. A
# tabela do restic tem ~200 colunas e um caminho por linha: no terminal ela
# quebrava em dezenas de linhas para dizer "mantive 2, removi 0".
_ts_restic_forget() {
  local runner="$1" out rc=0 line kept=0 removed=0 note=""
  shift
  out="$("$runner" forget "$@" 2>&1)" || rc=$?
  log_raw "$out"
  if (( rc != 0 )); then
    _ts_restic_log_tail "$out"
    return "$rc"
  fi
  while IFS= read -r line; do
    if [[ "$line" =~ ^keep\ ([0-9]+)\ snapshots? ]]; then
      kept=$(( kept + BASH_REMATCH[1] ))
    elif [[ "$line" =~ ^remove\ ([0-9]+)\ snapshots? ]]; then
      removed=$(( removed + BASH_REMATCH[1] ))
    fi
  done <<<"$out"
  array_contains --prune "$@" && note="; prune feito"
  log "  Retenção: ${kept} versão(ões) mantida(s), ${removed} removida(s)${note}."
  return 0
}

# Reescreve os padrões `**/X/**` e `**/X` (X sem curinga) na forma relativa
# `X`, que o restic casa em qualquer profundidade e exclui o mesmo conteúdo
# (só o diretório X vazio deixa de constar). O casamento de `**` custa caro por
# caminho: num incremental de 3M arquivos, 20 padrões `**/X/**` levavam o envio
# de ~2 para 45 min (medido: 254 mil arquivos, 7,5 s sem exclusões, 68 s com
# `**/X/**`, 10 s com `X`). Negações (`!`) e padrões com curinga no meio ficam
# como estão. Imprime quantos padrões foram reescritos.
timeshift_restic_fast_excludes() {
  local src="$1" dst="$2" line core n=0
  : >"$dst" || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" == '**/'* ]]; then
      core="${line#'**/'}"
      core="${core%'/**'}"
      if [[ -n "$core" && "$core" != *[\*?[]* ]]; then
        printf '%s\n' "$core" >>"$dst"
        n=$(( n + 1 ))
        continue
      fi
    fi
    printf '%s\n' "$line" >>"$dst"
  done <"$src"
  printf '%s' "$n"
}

# Núcleo compartilhado entre destinos (nuvem, homelab): monta o top-level Btrfs
# em $1/top, escolhe o snapshot Timeshift mais recente, monta @ e @home dele em
# $1/@ e $1/@home, envia com `restic backup` e aplica retenção. O destino vem
# por variáveis TS_RESTIC_*:
#   TS_RESTIC_RUNNER        função que roda `restic` com repo/credenciais (obrigatória)
#   TS_RESTIC_DEST          rótulo do destino nas mensagens ("no OneDrive")
#   TS_RESTIC_MARK          função chamada após envio ok, com o epoch do início
#   TS_RESTIC_EXCLUDE_FILE  arquivo de exclusões do restic
#   TS_RESTIC_KEEP          versões mantidas pelo forget (padrão da política)
#   TS_RESTIC_FORGET_POLICY flags de retenção (padrão: --keep-last TS_RESTIC_KEEP)
#   TS_RESTIC_KEEP_LABEL    descrição da política nas mensagens
#   TS_RESTIC_PRUNE_STAMP   carimbo do último prune (vazio: prune em todo envio)
#   TS_RESTIC_PRUNE_DAYS    dias entre prunes (0: todo envio)
#   TS_RESTIC_PROGRESS_KEY  chave de config do intervalo de progresso
#   TS_RESTIC_AFTER_SEND    função chamada após desmontar (consertos de posse)
timeshift_restic_send_latest() {
  local source mount_dir="$1"
  local runner="${TS_RESTIC_RUNNER:?}"
  local -a mounted=()
  source="$(findmnt -no SOURCE / 2>/dev/null || true)"
  source="${source%%\[*}"
  if [[ -z "$source" || ! -b "$source" ]]; then
    STEP_REASON="dispositivo Btrfs da raiz não identificado"
    log "  Não foi possível identificar o dispositivo Btrfs de /."
    return "$RC_WARN"
  fi

  # O lock global do full-upgrade impede concorrência. Ainda assim, limpa mounts
  # órfãos deixados por interrupção abrupta antes de montar novamente.
  if ! _ts_restic_umount_all "$mount_dir"; then
    STEP_REASON="mount temporário anterior ainda está ocupado"
    return "$RC_WARN"
  fi
  sudo -n mkdir -p "${mount_dir}/top" "${mount_dir}/@" "${mount_dir}/@home" || {
    STEP_REASON="não foi possível criar mount temporário"
    return "$RC_WARN"
  }
  if ! sudo -n mount -o ro,subvolid=5 -- "$source" "${mount_dir}/top"; then
    _ts_restic_rmdirs "$mount_dir"
    STEP_REASON="falha ao montar top-level Btrfs"
    return "$RC_WARN"
  fi
  mounted+=("${mount_dir}/top")

  local snapshot snapshot_rel rc=0 snapshot_rc=0 components_rc=1 ready=0
  snapshot="$(timeshift_cloud_latest_name "${mount_dir}/top" sudo)" || snapshot_rc=$?
  snapshot_rel="timeshift-btrfs/snapshots/${snapshot}"
  if (( snapshot_rc == 0 )) && [[ -n "$snapshot" ]]; then
    timeshift_cloud_snapshot_state "${mount_dir}/top/${snapshot_rel}" && components_rc=0 || components_rc=$?
  fi
  if (( snapshot_rc > 1 )); then
    STEP_REASON="falha ao listar snapshots Timeshift com privilégio"
    log "  Não foi possível concluir a descoberta dos snapshots; envio recusado."
    rc="$RC_WARN"
  elif [[ -z "$snapshot" ]] || (( components_rc == 1 )); then
    STEP_REASON="snapshot Timeshift ausente ou componente @ ilegível mesmo com privilégio"
    log "  Nenhum snapshot Timeshift completo e acessível foi encontrado para envio."
    rc="$RC_TODO"
  elif (( components_rc != 0 )); then
    STEP_REASON="snapshot ${snapshot}: @home ausente ou ilegível com privilégio"
    log "  Snapshot ${snapshot} sem @home acessível; envio recusado para não produzir backup pessoal incompleto."
    rc="$RC_TODO"
  else
    # Caminho FIXO por run. O restic só pula arquivo inalterado (mesmo mtime,
    # ctime, tamanho e inode) quando ele está no mesmo caminho do snapshot
    # anterior. Enviando .../snapshots/<NOME>/@, o <NOME> mudava a cada run e
    # todo envio relia o snapshot inteiro: 365 GiB e 71 min na LAN para subir
    # 4 GiB. Os snapshots Btrfs preservam inode e ctime, então montar cada
    # subvolume no mesmo lugar devolve o incremental de verdade.
    local part
    ready=1
    for part in @ @home; do
      if ! sudo -n mount -o "ro,subvol=/${snapshot_rel}/${part}" -- "$source" "${mount_dir}/${part}"; then
        STEP_REASON="falha ao montar ${part} do snapshot ${snapshot}"
        log "  Não foi possível montar ${part} do snapshot ${snapshot} em ${mount_dir}/${part}."
        rc="$RC_WARN"
        ready=0
        break
      fi
      mounted+=("${mount_dir}/${part}")
    done
  fi

  if (( ready )); then
    log "  Enviando snapshot Timeshift ${snapshot} (@ + @home) ao repositório criptografado ${TS_RESTIC_DEST:-}..."
    log "  Progresso a cada $(timeshift_cloud_progress_interval)s (${TS_RESTIC_PROGRESS_KEY:-TIMESHIFT_CLOUD_PROGRESS_INTERVAL})."
    timeshift_cloud_clear_stale_locks
    local -a backup_args=()
    local fast_excludes="" rewritten
    backup_args+=(backup --json --tag full-upgrade-timeshift --tag "$snapshot")
    if [[ -n "${TS_RESTIC_EXCLUDE_FILE:-}" && -r "$TS_RESTIC_EXCLUDE_FILE" ]]; then
      if fast_excludes="$(mktemp "${TMPDIR:-/tmp}/fu-restic-excludes.XXXXXX")" \
        && rewritten="$(timeshift_restic_fast_excludes "$TS_RESTIC_EXCLUDE_FILE" "$fast_excludes")"; then
        backup_args+=(--exclude-file "$fast_excludes")
        log "  Exclusões de caches/artefatos: ${TS_RESTIC_EXCLUDE_FILE} (${rewritten} padrão(ões) **/X na forma rápida)"
      else
        [[ -n "$fast_excludes" ]] && rm -f -- "$fast_excludes"
        fast_excludes=""
        backup_args+=(--exclude-file "$TS_RESTIC_EXCLUDE_FILE")
        log "  Exclusões de caches/artefatos: ${TS_RESTIC_EXCLUDE_FILE}"
      fi
    fi
    backup_args+=("${mount_dir}/@" "${mount_dir}/@home")
    # O carimbo do cooldown guarda o INÍCIO do envio: gravando o fim, um envio
    # de 1h fazia o run do dia seguinte, no mesmo horário, cair dentro da janela.
    local started backup_rc=0
    started="$(date +%s)"
    _timeshift_cloud_restic_progress "${backup_args[@]}" || backup_rc=$?
    [[ -n "$fast_excludes" ]] && rm -f -- "$fast_excludes"
    case "$backup_rc" in
      0)
        log "  Snapshot ${snapshot} armazenado ${TS_RESTIC_DEST:-no repositório} via Restic."
        ;;
      3)
        # Exit 3: o snapshot foi criado, mas o restic não leu alguns arquivos
        # (listados acima como "restic: ..."). Reenviar tudo no próximo run não
        # resolve um arquivo ilegível; o envio conta, a retenção espera um
        # snapshot completo para não girar os bons para fora.
        STEP_REASON="snapshot ${snapshot} enviado com arquivos ilegíveis"
        log "  Snapshot ${snapshot} armazenado ${TS_RESTIC_DEST:-no repositório}, mas o restic não leu alguns arquivos (exit 3; ver acima)."
        rc="$RC_WARN"
        ;;
      *)
        STEP_REASON="falha no upload Restic do snapshot ${snapshot}"
        rc="$RC_WARN"
        ;;
    esac
    # O cooldown conta do upload, não da retenção: o snapshot já está fora
    # da máquina mesmo que o forget/prune abaixo falhe.
    if (( backup_rc == 0 || backup_rc == 3 )) && [[ -n "${TS_RESTIC_MARK:-}" ]] \
      && ! "$TS_RESTIC_MARK" "$started"; then
      log "  Aviso: não foi possível gravar o carimbo do envio; o próximo run enviará de novo."
    fi
  fi

  local i
  for (( i = ${#mounted[@]} - 1; i >= 0; i-- )); do
    sudo -n umount "${mounted[i]}" >/dev/null 2>&1 || {
      log "  Aviso: não foi possível desmontar ${mounted[i]}."
      if (( rc == 0 )); then
        STEP_REASON="não foi possível desmontar ${mounted[i]}"
        rc="$RC_WARN"
      fi
    }
  done
  _ts_restic_rmdirs "$mount_dir"

  [[ -n "${TS_RESTIC_AFTER_SEND:-}" ]] && "$TS_RESTIC_AFTER_SEND"

  if (( rc == 0 )); then
    local -a policy=() forget_args=()
    read -r -a policy <<<"${TS_RESTIC_FORGET_POLICY:---keep-last ${TS_RESTIC_KEEP:-3}}"
    # Prune reescreve packs e exige lock exclusivo; com TS_RESTIC_PRUNE_STAMP o
    # destino espaça os prunes e o forget (barato) roda em todo envio.
    local prune=1
    if [[ -n "${TS_RESTIC_PRUNE_STAMP:-}" && "${TS_RESTIC_PRUNE_DAYS:-0}" =~ ^[0-9]+$ ]] \
      && (( 10#${TS_RESTIC_PRUNE_DAYS:-0} > 0 )) \
      && ! timeshift_stamp_due "$TS_RESTIC_PRUNE_STAMP" "$TS_RESTIC_PRUNE_DAYS"; then
      prune=0
    fi
    log "  Aplicando retenção remota: manter ${TS_RESTIC_KEEP_LABEL:-as ${TS_RESTIC_KEEP:-3} versões mais recentes}."
    # `forget --prune` exige lock EXCLUSIVO, ao contrário do backup, que se
    # contenta com um compartilhado. Por isso um lock stale de um run
    # interrompido deixava o backup passar e só a retenção falhar — foi esse o
    # warn de 2026-09-03, com um lock de 31h de um PID que não existia mais.
    timeshift_cloud_clear_stale_locks
    # --group-by '' é obrigatório aqui: por padrão o restic agrupa por
    # host+paths, e os paths do layout antigo carregavam o nome do snapshot
    # Timeshift, que mudava a cada run. Sem isso cada backup virava um grupo de
    # um elemento, "keep-last 3" nunca descartava nada e o repositório remoto
    # crescia para sempre.
    forget_args+=(--tag full-upgrade-timeshift --group-by '' "${policy[@]}")
    (( prune )) && forget_args+=(--prune)
    if _ts_restic_forget "$runner" "${forget_args[@]}"; then
      if (( prune )) && [[ -n "${TS_RESTIC_PRUNE_STAMP:-}" ]]; then
        timeshift_stamp_write "$TS_RESTIC_PRUNE_STAMP" || true
      fi
    else
      STEP_REASON="backup enviado, mas retenção remota falhou"
      rc="$RC_WARN"
    fi
  fi

  return "$rc"
}

# ── Backup Timeshift no homelab ───────────────────────────────────────────────
# Mesma réplica do snapshot Timeshift (@ + @home), para um repositório Restic
# num servidor da rede local via SFTP. O cooldown padrão é de 1 dia em vez dos
# 7 da nuvem: com o caminho fixo do núcleo, o envio é incremental de verdade.
#
# O restic roda como root (lê snapshots root-only), mas o ssh tem que rodar como
# o usuário: chave, ~/.ssh/config (aliases como `homelab-backup`) e known_hosts
# são dele. Sob sudo, `~` no IdentityFile viraria /root. Por isso o sftp.command
# volta ao usuário com runuser.

homelab_backup_stamp_file() {
  printf '%s\n' "${HOMELAB_BACKUP_STAMP:-${XDG_STATE_HOME:-${HOME}/.local/state}/full-upgrade/homelab-backup-last-ok}"
}

# Carimbos auxiliares (prune, check) moram ao lado do carimbo do envio.
_homelab_backup_state_file() {
  local stamp
  stamp="$(homelab_backup_stamp_file)"
  printf '%s/%s\n' "$(dirname -- "$stamp")" "$1"
}

# Inteiro >= 0 de config; inválido volta ao padrão $2.
_homelab_backup_int() {
  if [[ "$1" =~ ^[0-9]+$ ]]; then
    printf '%s' "$((10#$1))"
  else
    printf '%s' "$2"
  fi
}

homelab_backup_keep_count() {
  local keep="${HOMELAB_BACKUP_KEEP:-7}"
  [[ "$keep" =~ ^[0-9]+$ ]] && (( keep > 0 )) || keep=7
  printf '%s' "$keep"
}

# Retenção por quantidade E por calendário. Só `--keep-last` com cooldown
# guardava N envios, não N dias: uma semana sem rede encurtava o histórico.
# Saída: flags do restic na 1ª linha, descrição legível na 2ª.
homelab_backup_forget_policy() {
  local last daily weekly monthly flags label
  last="$(homelab_backup_keep_count)"
  daily="$(_homelab_backup_int "${HOMELAB_BACKUP_KEEP_DAILY:-7}" 7)"
  weekly="$(_homelab_backup_int "${HOMELAB_BACKUP_KEEP_WEEKLY:-4}" 4)"
  monthly="$(_homelab_backup_int "${HOMELAB_BACKUP_KEEP_MONTHLY:-6}" 6)"
  flags="--keep-last ${last}"
  label="as ${last} últimas versões"
  (( daily > 0 )) && { flags+=" --keep-daily ${daily}"; label+=", ${daily} diárias"; }
  (( weekly > 0 )) && { flags+=" --keep-weekly ${weekly}"; label+=", ${weekly} semanais"; }
  (( monthly > 0 )) && { flags+=" --keep-monthly ${monthly}"; label+=", ${monthly} mensais"; }
  printf '%s\n%s\n' "$flags" "$label"
}

# Reaproveita o cooldown da nuvem com o carimbo e a janela do homelab.
homelab_backup_cooldown_active() {
  TIMESHIFT_CLOUD_STAMP="$(homelab_backup_stamp_file)" \
    TIMESHIFT_CLOUD_COOLDOWN_DAYS="${HOMELAB_BACKUP_COOLDOWN_DAYS:-1}" \
    timeshift_cloud_cooldown_active "$@"
}

homelab_backup_mark_done() {
  TIMESHIFT_CLOUD_STAMP="$(homelab_backup_stamp_file)" timeshift_cloud_mark_done "$@"
}

# Host SSH de um repositório `sftp:HOST:/caminho` (HOST pode ser alias do
# ~/.ssh/config ou user@host). Vazio para outros formatos. Puro/testável.
homelab_backup_sftp_host() {
  local repo="$1" rest
  [[ "$repo" == sftp:* && "$repo" != sftp://* ]] || return 1
  rest="${repo#sftp:}"
  [[ "$rest" == *:* ]] || return 1
  printf '%s' "${rest%%:*}"
}

_homelab_backup_restic() {
  local -a envs=() opts=()
  envs+=(HOME="$HOME")
  envs+=(RESTIC_PASSWORD_FILE="$HOMELAB_BACKUP_PASSWORD_FILE")
  local host
  if host="$(homelab_backup_sftp_host "$HOMELAB_BACKUP_REPOSITORY")"; then
    opts+=(-o "sftp.command=runuser -u $(id -un) -- ssh -o BatchMode=yes -o ServerAliveInterval=30 ${host} -s sftp")
  fi
  sudo -n env "${envs[@]}" restic --repo "$HOMELAB_BACKUP_REPOSITORY" "${opts[@]}" "$@"
}

_homelab_backup_fix_ownership() {
  local restic_cache="${XDG_CACHE_HOME:-${HOME}/.cache}/restic"
  [[ -d "$restic_cache" ]] && sudo -n chown -R "$(id -u):$(id -g)" "$restic_cache" 2>/dev/null || true
  return 0
}

# Alcance do servidor pelo próprio SFTP, como o usuário. `ssh HOST true` falha
# com uma chave restrita a `command="internal-sftp"`; um lote vazio do sftp
# só abre e fecha a sessão, com ou sem restrição.
homelab_backup_reachable() {
  sftp -o BatchMode=yes -o ConnectTimeout=10 -b /dev/null "$1" >/dev/null 2>&1
}

# Abre o repositório e classifica a falha pelo código de saída do restic
# (10 = repositório inexistente, 12 = senha errada) e pela saída. Antes, tudo
# saía de `cat config >/dev/null 2>&1` como o mesmo todo, sem a causa.
_homelab_backup_open_repo() {
  local repository="$1" password_file="$2" out rc=0
  out="$(_homelab_backup_restic cat config 2>&1 >/dev/null)" || rc=$?
  (( rc == 0 )) && return 0
  log_raw "$out"
  _ts_restic_log_tail "$out" 3
  if (( rc == 10 )) || grep -q 'repository does not exist' <<<"$out"; then
    STEP_REASON="repositório Restic do homelab não inicializado"
    log "  Inicialize uma vez: RESTIC_PASSWORD_FILE=${password_file} restic -r ${repository} init"
    return "$RC_TODO"
  fi
  if (( rc == 12 )) || grep -q 'wrong password' <<<"$out"; then
    STEP_REASON="a senha de HOMELAB_BACKUP_PASSWORD_FILE não abre o repositório"
    return "$RC_TODO"
  fi
  if grep -Eq 'Permission denied|Host key verification failed|REMOTE HOST IDENTIFICATION HAS CHANGED' <<<"$out"; then
    STEP_REASON="SSH recusou o acesso ao repositório do homelab"
    log "  Confira a chave e o known_hosts do alias com: sftp -b /dev/null HOST"
    return "$RC_TODO"
  fi
  STEP_REASON="repositório Restic do homelab inacessível"
  return "$RC_WARN"
}

# `restic check` periódico (HOMELAB_BACKUP_CHECK_DAYS, 0 desliga), lendo uma
# fração dos dados. Roda no cliente para a senha não precisar morar no
# servidor. Repositório com erro é ação manual (todo); lock ocupado, warn.
_homelab_backup_maybe_check() {
  local stamp days subset out rc=0
  stamp="$(_homelab_backup_state_file homelab-backup-last-check)"
  days="$(_homelab_backup_int "${HOMELAB_BACKUP_CHECK_DAYS:-30}" 30)"
  timeshift_stamp_due "$stamp" "$days" || return 0
  subset="${HOMELAB_BACKUP_CHECK_SUBSET:-5%}"
  [[ "$subset" =~ ^(100|[1-9][0-9]?(\.[0-9]+)?)%$ ]] || subset="5%"
  log "  Verificando o repositório: restic check com ${subset} dos dados (a cada ${days}d)..."
  out="$(_homelab_backup_restic check --read-data-subset="$subset" 2>&1)" || rc=$?
  log_raw "$out"
  if (( rc == 0 )); then
    timeshift_stamp_write "$stamp" || true
    log "  Repositório íntegro (${subset} dos dados lidos e conferidos)."
    return 0
  fi
  _ts_restic_log_tail "$out"
  if (( rc == 11 )); then
    STEP_REASON="restic check adiado: repositório travado por outro processo"
    return "$RC_WARN"
  fi
  STEP_REASON="restic check encontrou erros no repositório do homelab"
  log "  Confirme com: restic -r ${HOMELAB_BACKUP_REPOSITORY} check --read-data"
  log "  e só então repare (restic repair index / repair snapshots); ver docs/safeguards.md."
  return "$RC_TODO"
}

# Warn transitório (servidor fora, upload interrompido) ganha a idade do último
# envio e vira todo depois de HOMELAB_BACKUP_STALE_DAYS: sem isso, uma semana
# de "adiado para o próximo run" passava como o mesmo aviso de um dia.
_homelab_backup_finish() {
  local rc="$1" stale age
  (( rc == RC_WARN )) || return "$rc"
  age="$(timeshift_stamp_age "$(homelab_backup_stamp_file)")" || return "$rc"
  # Envio de hoje (exit 3, retenção falhando) não precisa da idade no motivo.
  (( age >= 86400 )) || return "$rc"
  STEP_REASON="${STEP_REASON:+${STEP_REASON}; }último envio há $(timeshift_cloud_human_age "$age")"
  stale="$(_homelab_backup_int "${HOMELAB_BACKUP_STALE_DAYS:-7}" 7)"
  if (( stale > 0 && age >= stale * 86400 )); then
    log "  ${C_YELLOW}Último envio ao homelab foi há $(timeshift_cloud_human_age "$age"): acima de ${stale}d (HOMELAB_BACKUP_STALE_DAYS).${C_RESET}"
    return "$RC_TODO"
  fi
  return "$rc"
}

backup_timeshift_homelab() {
  if [[ "${HOMELAB_BACKUP:-0}" != "1" ]]; then
    log "  Backup no homelab desabilitado (HOMELAB_BACKUP=0)."
    return 0
  fi

  local missing=""
  has restic || missing="restic"
  has timeshift || missing="${missing:+${missing}, }timeshift"
  if [[ -n "$missing" ]]; then
    STEP_REASON="dependências ausentes: ${missing}"
    log "  Backup no homelab requer: ${missing}."
    return "$RC_TODO"
  fi
  if [[ "$(findmnt -no FSTYPE / 2>/dev/null || true)" != "btrfs" ]]; then
    STEP_REASON="raiz não usa Btrfs"
    log "  Backup no homelab requer raiz Btrfs (snapshots Timeshift)."
    return "$RC_TODO"
  fi

  local repository="${HOMELAB_BACKUP_REPOSITORY:-}" password_file="${HOMELAB_BACKUP_PASSWORD_FILE:-}"
  if [[ -z "$repository" || -z "$password_file" ]]; then
    STEP_REASON="configuração do homelab incompleta"
    log "  Configure HOMELAB_BACKUP_REPOSITORY e HOMELAB_BACKUP_PASSWORD_FILE."
    return "$RC_TODO"
  fi
  if [[ ! -s "$password_file" ]]; then
    STEP_REASON="password file do Restic ausente"
    log "  ${password_file} ausente ou vazio."
    return "$RC_TODO"
  fi

  # Servidor desligado ou fora da rede é transitório: warn, não fail. Testa
  # antes de montar o snapshot para não pagar o mount à toa.
  local host rc=0
  if host="$(homelab_backup_sftp_host "$repository")"; then
    if ! homelab_backup_reachable "$host"; then
      STEP_REASON="homelab inacessível (${host})"
      log "  ${host} não respondeu via SFTP; backup adiado para o próximo run."
      _homelab_backup_finish "$RC_WARN"
      return
    fi
  fi

  _homelab_backup_open_repo "$repository" "$password_file" || rc=$?
  if (( rc != 0 )); then
    _homelab_backup_fix_ownership
    _homelab_backup_finish "$rc"
    return
  fi

  local policy label
  { IFS= read -r policy; IFS= read -r label; } < <(homelab_backup_forget_policy)
  TS_RESTIC_RUNNER=_homelab_backup_restic \
    TS_RESTIC_DEST="no homelab (${host:-$repository})" \
    TS_RESTIC_MARK=homelab_backup_mark_done \
    TS_RESTIC_EXCLUDE_FILE="${HOMELAB_BACKUP_EXCLUDE_FILE:-}" \
    TS_RESTIC_KEEP="$(homelab_backup_keep_count)" \
    TS_RESTIC_FORGET_POLICY="$policy" \
    TS_RESTIC_KEEP_LABEL="$label" \
    TS_RESTIC_PRUNE_STAMP="$(_homelab_backup_state_file homelab-backup-last-prune)" \
    TS_RESTIC_PRUNE_DAYS="$(_homelab_backup_int "${HOMELAB_BACKUP_PRUNE_DAYS:-7}" 7)" \
    TS_RESTIC_PROGRESS_INTERVAL="${HOMELAB_BACKUP_PROGRESS_INTERVAL:-}" \
    TS_RESTIC_PROGRESS_KEY=HOMELAB_BACKUP_PROGRESS_INTERVAL \
    TS_RESTIC_AFTER_SEND=_homelab_backup_fix_ownership \
    timeshift_restic_send_latest "/run/full-upgrade-timeshift-homelab" || rc=$?

  if (( rc == 0 )); then
    _homelab_backup_maybe_check || rc=$?
    _homelab_backup_fix_ownership
  fi
  _homelab_backup_finish "$rc"
}
