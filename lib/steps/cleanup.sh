#!/usr/bin/env bash
# lib/steps/cleanup.sh — limpeza: caches, snapshots, órfãos, journal, coredumps e relatórios.
# Série T3: verificações finais migraram para final_checks.sh; limpezas do pacman
# (paccache/órfãos) vieram de pacman.sh.
# shellcheck shell=bash

# shellcheck disable=SC2034  # STEP_REASON é global cross-module (lida em core.sh)

cleanup_broken_symlinks_local_bin() {
  local dir="${HOME}/.local/bin"
  local -a broken=()
  local link
  local removed=0

  [[ -d "$dir" ]] || return 0

  # `-xtype l` casa o symlink cujo destino não existe. A versão anterior usava
  # `! -e`, predicado que o find não tem: ele abortava com "predicado inválido",
  # o 2>/dev/null escondia o erro e o step relatou "sem symlinks quebrados" em
  # todo run, deixando o ~/.local/bin/cr quebrado por seis meses.
  mapfile -t broken < <(find "$dir" -maxdepth 1 -xtype l -print 2>/dev/null)

  if (( ${#broken[@]} == 0 )); then
    log "  Sem symlinks quebrados em ${dir}."
    return 0
  fi

  for link in "${broken[@]}"; do
    log "  Removendo symlink quebrado: ${link} -> $(readlink "$link" 2>/dev/null || echo '<sem-target>')"
    rm -f -- "$link" && ((removed++))
  done

  log "  Symlinks quebrados removidos de ~/.local/bin: ${removed}"
  return 0
}



# Tamanho (MiB) só dos arquivos que a rotação gerencia — os do primeiro nível
# de LOG_DIR. Um `du -sm "$LOG_DIR"` somaria backups/ e burpsuite/, que a
# rotação não toca: com ~2GB de backups o relatório saía "1996MB → 1996MB"
# depois de remover arquivos de verdade.
_logdir_files_mib() {
  find "$LOG_DIR" -maxdepth 1 -type f -printf '%s\n' 2>/dev/null | awk '{ s += $1 } END { printf "%.1f", s / 1048576 }'
}


# Remove de ~/.cache/system-upgrade os artefatos dos runs além dos MAX_LOGS mais
# recentes. rotate_logs (lib/json.sh) já faz isso a cada start via
# setup_logging — este step existe pra dar visibilidade no resumo/relatório e
# servir de rede de segurança caso algo escape à rotação automática (ex.:
# LOG_DIR trocado em runtime).
cleanup_old_reports() {
  [[ -d "$LOG_DIR" ]] || { log "  ${LOG_DIR} não existe; nada a limpar."; return 0; }

  local before after removed=0 antes_de depois_de
  before="$(_logdir_files_mib)"
  antes_de="$(find "$LOG_DIR" -maxdepth 1 -type f 2>/dev/null | wc -l)"

  # Mesma regra do rotate_logs (lib/json.sh): agrupa por RUN_ID em vez de por
  # extensão, para não repetir aqui a lista que já vazou duas vezes lá.
  rotate_logs

  depois_de="$(find "$LOG_DIR" -maxdepth 1 -type f 2>/dev/null | wc -l)"
  removed=$(( antes_de - depois_de ))
  (( removed < 0 )) && removed=0

  if (( removed == 0 )); then
    log "  ${LOG_DIR}: artefatos dentro do limite de ${MAX_LOGS} run(s); nada a remover."
    return 0
  fi

  after="$(_logdir_files_mib)"
  log "  Removidos ${removed} arquivo(s) de run(s) além dos ${MAX_LOGS} mais recentes: ${before}MB → ${after}MB."
  return 0
}



cleanup_journal() {
  if ! has journalctl; then
    log "  journalctl não encontrado."
    return 0
  fi
  log "  Vacuumizando journal (mantendo 2 semanas / 500MB)..."
  run_logged sudo journalctl --vacuum-time=2weeks --vacuum-size=500M
}



# Lista arquivos de coredump mais antigos que N dias (um por linha). Pura: só
# enumera, não remove — a remoção com sudo vive em cleanup_old_coredumps.
# Uso: coredump_files_to_delete <dir> <keep_days>
coredump_files_to_delete() {
  local dir="$1" keep="$2"
  [[ -d "$dir" ]] || return 0
  [[ "$keep" =~ ^[0-9]+$ ]] && (( keep > 0 )) || keep=7
  find "$dir" -maxdepth 1 -type f -mtime "+$keep" -print 2>/dev/null
}



# Remove dumps de crash em /var/lib/systemd/coredump mais antigos que
# COREDUMP_KEEP_DAYS (default 7). Crashes transitórios acumulam GB sem limite e
# o Doctor de recorrência lê o journal (não os arquivos), então limpar o disco
# nunca apaga a auditoria: os metadados seguem em `coredumpctl list` até o
# vacuum do journal. Sem dumps velhos retorna ok; falha operacional real
# (remoção) vira warn, nunca todo/fail — dump transitório não é erro do run.
cleanup_old_coredumps() {
  if ! has coredumpctl; then
    log "  coredumpctl não encontrado; nada a limpar."
    return 0
  fi
  local dir="${COREDUMP_DIR:-/var/lib/systemd/coredump}"
  local keep="${COREDUMP_KEEP_DAYS:-7}"
  [[ "$keep" =~ ^[0-9]+$ ]] && (( keep > 0 )) || keep=7
  if [[ ! -d "$dir" ]]; then
    log "  Diretório de coredumps ${dir} não existe; nada a limpar."
    return 0
  fi
  local before
  before="$(du -sb "$dir" 2>/dev/null | awk '{print $1}')"
  local -a victims=()
  mapfile -t victims < <(coredump_files_to_delete "$dir" "$keep")
  if (( ${#victims[@]} == 0 )); then
    log "  Nenhum coredump com mais de ${keep} dias em ${dir}."
    return 0
  fi
  log "  Removendo ${#victims[@]} coredump(s) com mais de ${keep} dias em ${dir}..."
  if ! run_logged sudo rm -f -- "${victims[@]}"; then
    STEP_REASON="falha ao remover coredumps antigos em ${dir}"
    return "$RC_WARN"
  fi
  local after freed_mib
  after="$(du -sb "$dir" 2>/dev/null | awk '{print $1}')"
  if [[ "$before" =~ ^[0-9]+$ && "$after" =~ ^[0-9]+$ ]]; then
    freed_mib="$(awk -v b="$before" -v a="$after" 'BEGIN { printf "%.1f", (b - a) / 1048576 }')"
    log "  Coredumps antigos removidos: ${#victims[@]} arquivo(s), liberado ${freed_mib}MiB."
  else
    log "  Coredumps antigos removidos: ${#victims[@]} arquivo(s)."
  fi
  return 0
}



# Limpa o cache de BUILD do AUR (clones + artefatos de makepkg), que paru/yay
# acumulam sem limite — facilmente dezenas de GB. Remove pacotes construídos,
# fontes baixadas e os diretórios src/ e pkg/ do makepkg; preserva o git clone
# (PKGBUILD/.SRCINFO/.git) para o helper reaproveitar em vez de re-clonar tudo.
# Espelha a lista de artefatos de _purge_aur_partial_sources (pacman.sh). Opera
# em ~/.cache do usuário — não precisa de sudo.
cleanup_aur_cache() {
  local -a dirs=()
  dirs+=("${PARU_CLONE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/paru/clone}")
  dirs+=("${XDG_CACHE_HOME:-$HOME/.cache}/yay")
  local dir before after found=0
  for dir in "${dirs[@]}"; do
    [[ -d "$dir" ]] || continue
    found=1
    before="$(du -sm "$dir" 2>/dev/null | awk '{print $1}')"

    # Diretórios src/ e pkg/ do makepkg (depth 2: <cache>/<pacote>/src).
    find "$dir" -mindepth 2 -maxdepth 2 -type d \( -name src -o -name pkg \) \
      -prune -exec rm -rf {} + 2>/dev/null || true

    # Pacotes construídos e fontes baixadas (preserva PKGBUILD/.SRCINFO/.git/.sh).
    find "$dir" -type f \( \
         -name '*.pkg.tar.*' \
      -o -name '*.tar.gz' -o -name '*.tar.xz' -o -name '*.tar.zst' -o -name '*.tar.bz2' \
      -o -name '*.tgz' -o -name '*.zip' -o -name '*.deb' -o -name '*.rpm' \
      -o -name '*.AppImage' -o -name '*.appimage' -o -name '*.jar' -o -name '*.iso' \
      -o -name '*.gz' -o -name '*.xz' -o -name '*.zst' -o -name '*.bz2' \
      \) -delete 2>/dev/null || true

    after="$(du -sm "$dir" 2>/dev/null | awk '{print $1}')"
    if [[ -n "$before" && -n "$after" ]]; then
      log "  Cache AUR ${dir}: ${before}MB → ${after}MB (liberado $(( before - after ))MB)."
    else
      log "  Cache AUR ${dir}: limpo."
    fi
  done
  (( found )) || log "  Sem cache de build do AUR para limpar."
  return 0
}



# Lista os temp dirs git-* do Codex em dir mais antigos que keep dias. O CLI
# vaza um clone bare por tentativa de refresh de marketplace de plugins (visto:
# ~9,5 mil dirs / 23 GiB acumulados); só o primeiro nível é tocado.
# Lista os temp dirs do Codex em dir (padrão glob, default git-*) mais antigos
# que keep dias. O CLI vaza um clone bare por tentativa de refresh de plugin e
# um staging marketplace-upgrade-* por refresh de marketplace (visto: ~9,5 mil
# git-* e 587 stagings, ~23 GiB no total); só o primeiro nível é tocado.
codex_tmp_dirs_to_delete() {
  local dir="$1" keep="$2" pattern="${3:-git-*}"
  [[ -d "$dir" ]] || return 0
  [[ "$keep" =~ ^[0-9]+$ ]] && (( keep > 0 )) || keep=1
  find "$dir" -maxdepth 1 -type d -name "$pattern" -mtime "+$keep" -print 2>/dev/null
}



# ── Pythons do uv superados ──────────────────────────────────────────────────────
# `uv python upgrade` (step "Atualizar Python gerenciado pelo uv") instala o patch
# novo de cada minor e aponta o diretório cpython-3.X-<plataforma> para ele, mas
# nunca desinstala o patch anterior: a cada release sobra ~100 MB. Os venvs e as
# ferramentas uv criados pelo uv >= 0.8 apontam o diretório do minor, então o
# patch velho só fica órfão. Um venv antigo pode ainda apontar o patch exato: por
# isso o step mantém todo patch citado num pyvenv.cfg das ferramentas uv, do pipx
# ou das árvores de UV_PYTHON_SCAN_DIRS.

# Puro: lê o JSON de `uv python list --only-installed --output-format json` e
# imprime a chave dos intérpretes do uv que têm um patch mais novo instalado na
# mesma linha (implementação, minor, variante e plataforma). Pré-releases
# (3.15.0rc1) não entram na comparação: nem saem nem contam como mais novas.
uv_python_superseded_keys() {
  jq -r '.[] | select(.path | test("/uv/python/")) | .key' <<<"$1" 2>/dev/null | awk '
    # kcov-excl-start (programa embutido, não é Bash)
    {
      key = $0
      n = split(key, f, "-")
      if (n < 3) next
      impl = f[1]; ver = f[2]
      plat = substr(key, length(impl) + length(ver) + 3)
      variant = ""
      if (match(ver, /\+.*/)) { variant = substr(ver, RSTART); ver = substr(ver, 1, RSTART - 1) }
      if (split(ver, v, ".") != 3 || v[1] !~ /^[0-9]+$/ || v[2] !~ /^[0-9]+$/ || v[3] !~ /^[0-9]+$/) next
      grp = impl SUBSEP v[1] "." v[2] SUBSEP variant SUBSEP plat
      patch = v[3] + 0
      if (!(grp in best) || patch > best[grp]) best[grp] = patch
      keys[key] = grp; patches[key] = patch
    }
    END {
      for (k in keys) if (patches[k] < best[keys[k]]) print k
    }
    # kcov-excl-stop
  ' | sort -V
}

# pyvenv.cfg dos venvs que podem apontar um intérprete do uv: ferramentas uv,
# venvs do pipx e as árvores de UV_PYTHON_SCAN_DIRS (padrão ~/development), sem
# descer em node_modules, .git e target.
uv_python_venv_cfgs() {
  local -a roots=() extra=()
  local d
  roots+=("$(uv tool dir 2>/dev/null || true)" "${XDG_DATA_HOME:-$HOME/.local/share}/pipx/venvs")
  read -r -a extra <<<"${UV_PYTHON_SCAN_DIRS//,/ }"
  roots+=("${extra[@]}")
  for d in "${roots[@]}"; do
    [[ -n "$d" && -d "$d" ]] || continue
    find "$d" -maxdepth 6 \( -name node_modules -o -name .git -o -name target \) -prune \
      -o -name pyvenv.cfg -type f -print 2>/dev/null
  done
}

cleanup_uv_python_superseded() {
  local json pydir k t before after
  json="$(uv python list --only-installed --output-format json 2>/dev/null)"
  if [[ -z "$json" ]]; then
    STEP_REASON="uv python list falhou; nada removido"
    return "$RC_WARN"
  fi
  local -a cands=() linked=() cfgs=() victims=() kept=()
  mapfile -t cands < <(uv_python_superseded_keys "$json")
  if (( ${#cands[@]} == 0 )); then
    log "  Nenhum Python do uv superado por patch mais novo."
    return 0
  fi
  pydir="$(uv python dir 2>/dev/null || true)"
  if [[ -n "$pydir" && -d "$pydir" ]]; then
    for t in "$pydir"/*; do
      [[ -L "$t" ]] && linked+=("$(basename "$(readlink -f "$t")")")
    done
  fi
  mapfile -t cfgs < <(uv_python_venv_cfgs)
  for k in "${cands[@]}"; do
    if array_contains "$k" "${linked[@]}"; then
      kept+=("$k (alvo de link)")
    elif (( ${#cfgs[@]} )) && grep -qsF "/${k}/" "${cfgs[@]}"; then
      kept+=("$k (usado por venv)")
    else
      victims+=("$k")
    fi
  done
  (( ${#kept[@]} )) && log "  Mantidos: ${kept[*]}"
  if (( ${#victims[@]} == 0 )); then
    log "  Nenhum Python do uv superado sem uso."
    return 0
  fi
  before="$(du -sm "$pydir" 2>/dev/null | awk '{print $1}')"
  log "  Removendo ${#victims[@]} Python(s) do uv superado(s): ${victims[*]}"
  if ! run_logged uv python uninstall "${victims[@]}"; then
    STEP_REASON="uv python uninstall falhou; veja o log"
    return "$RC_WARN"
  fi
  after="$(du -sm "$pydir" 2>/dev/null | awk '{print $1}')"
  [[ "$before" =~ ^[0-9]+$ && "$after" =~ ^[0-9]+$ ]] && log "  ${pydir}: ${before}MB → ${after}MB."
  return 0
}


# Remove os temp dirs que o Codex abandona a cada refresh de plugins:
#   - clones bare git-* em ~/.codex/.tmp;
#   - stagings marketplace-upgrade-* em ~/.codex/.tmp/marketplaces/.staging
#     (o grosso do volume: cada um é um clone completo do marketplace);
#   - stagings marketplace-plugin-source-* em
#     ~/.codex/plugins/.marketplace-plugin-source-staging.
# Só remove os mais antigos que CODEX_TMP_KEEP_DAYS (default 1) para não tocar
# num refresh em andamento. Cache do usuário — não precisa de sudo; falha
# operacional real (remoção) vira warn, nunca todo/fail — temp dir transitório
# não é erro do run.
cleanup_codex_plugin_tmp() {
  local keep="${CODEX_TMP_KEEP_DAYS:-1}"
  [[ "$keep" =~ ^[0-9]+$ ]] && (( keep > 0 )) || keep=1
  local codex_tmp="${CODEX_TMP_DIR:-${HOME}/.codex/.tmp}"
  local -a specs=()
  specs+=("${codex_tmp}|git-*")
  specs+=("${CODEX_MKT_STAGING_DIR:-${codex_tmp}/marketplaces/.staging}|marketplace-upgrade-*")
  specs+=("${CODEX_SRC_STAGING_DIR:-${HOME}/.codex/plugins/.marketplace-plugin-source-staging}|marketplace-plugin-source-*")
  local spec dir pattern before after found=0 removed=0 freed=0
  local -a victims=()
  for spec in "${specs[@]}"; do
    dir="${spec%%|*}"
    pattern="${spec#*|}"
    [[ -d "$dir" ]] || continue
    found=1
    victims=()
    mapfile -t victims < <(codex_tmp_dirs_to_delete "$dir" "$keep" "$pattern")
    if (( ${#victims[@]} == 0 )); then
      continue
    fi
    before="$(du -sm "$dir" 2>/dev/null | awk '{print $1}')"
    log "  Removendo ${#victims[@]} temp dir(s) ${pattern} com mais de ${keep} dia(s) em ${dir}..."
    if ! run_logged rm -rf -- "${victims[@]}"; then
      STEP_REASON="falha ao remover temp dirs do Codex em ${dir}"
      return "$RC_WARN"
    fi
    after="$(du -sm "$dir" 2>/dev/null | awk '{print $1}')"
    removed=$(( removed + ${#victims[@]} ))
    if [[ "$before" =~ ^[0-9]+$ && "$after" =~ ^[0-9]+$ ]]; then
      freed=$(( freed + before - after ))
      log "  ${dir}: ${before}MB → ${after}MB."
    fi
  done
  if (( found == 0 )); then
    log "  Sem diretórios temporários do Codex; nada a limpar."
    return 0
  fi
  if (( removed == 0 )); then
    log "  Nenhum temp dir do Codex com mais de ${keep} dia(s)."
    return 0
  fi
  log "  Temp dirs do Codex removidos: ${removed} diretório(s), liberado ${freed}MB."
  return 0
}



snapshot_keep_count() {
  local keep="${SNAPSHOT_KEEP:-5}"
  [[ "$keep" =~ ^[0-9]+$ ]] && (( keep > 0 )) || keep=5
  printf '%s' "$keep"
}



snapper_full_upgrade_ids_to_delete() {
  local keep="$1"
  awk -F'|' -v keep="$keep" '
    # kcov-excl-start (programa embutido, não é Bash)
    /full-upgrade pré-upgrade/ && $1 ~ /^[0-9]+$/ { ids[++n] = $1 }
    END {
      limit = n - keep
      for (i = 1; i <= limit; i++) print ids[i]
    }
  '
  # kcov-excl-stop
}



timeshift_full_upgrade_names_to_delete() {
  local keep="$1"
  local -a names=()
  local line name
  while IFS= read -r line; do
    [[ "$line" == *"full-upgrade pré-upgrade"* ]] || continue
    if [[ "$line" =~ ([0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2}) ]]; then
      name="${BASH_REMATCH[1]}"
      names+=("$name")
    fi
  done
  local limit=$(( ${#names[@]} - keep ))
  (( limit > 0 )) || return 0
  printf '%s\n' "${names[@]:0:limit}"
}



cleanup_old_snapshots() {
  local tool="${SNAPSHOT_TOOL:-auto}" keep
  keep="$(snapshot_keep_count)"
  [[ "$tool" == "none" ]] && { log "  Limpeza de snapshots desabilitada (SNAPSHOT_TOOL=none)."; return 0; }

  if [[ "$tool" == "auto" ]]; then
    if has snapper; then tool="snapper"
    elif has timeshift; then tool="timeshift"
    else log "  Nenhuma ferramenta de snapshot (snapper/timeshift) instalada; pulando limpeza."; return 0; fi
  fi

  local -a victims=()
  case "$tool" in
    snapper)
      has snapper || { log "  snapper não instalado; limpeza de snapshots pulada."; return 0; }
      # Colunas 1 (número) e 6 (descrição) do CSV, sem aspas: "id|descrição".
      mapfile -t victims < <(snapper -c root list --csvout 2>/dev/null | awk -F, 'NR > 1 { gsub(/"/, "", $1); gsub(/"/, "", $6); print $1 "|" $6 }' | snapper_full_upgrade_ids_to_delete "$keep")
      if (( ${#victims[@]} == 0 )); then
        log "  Nenhum snapshot snapper full-upgrade antigo para remover (mantendo ${keep})."
        return 0
      fi
      log "  Snapshots snapper full-upgrade antigos a remover: ${victims[*]} (mantendo ${keep})."
      if (( ASSUME_YES == 0 )); then
        if [[ -t 0 ]]; then
          printf '%b' "${C_YELLOW}  Remover estes snapshots snapper? [s/N] ${C_RESET}"
          local answer
          read -r answer
          case "$answer" in [sS][iI][mM]|[sS]) : ;; *) log "  Limpeza de snapshots cancelada pelo usuário."; return 0 ;; esac
        else
          log "  Execução não interativa sem --yes; pulando limpeza de snapshots."
          remediation "full-upgrade --yes --only cleanup"
          return 0
        fi
      fi
      local id
      for id in "${victims[@]}"; do
        run_logged sudo snapper -c root delete "$id" || return $?
      done
      ;;
    timeshift)
      has timeshift || { log "  timeshift não instalado; limpeza de snapshots pulada."; return 0; }
      local timeshift_list timeshift_list_rc
      timeshift_list="$(sudo timeshift --list 2>&1)"
      timeshift_list_rc=$?
      log_raw "$timeshift_list"
      if (( timeshift_list_rc != 0 )); then
        log "  Não foi possível listar snapshots Timeshift (rc=${timeshift_list_rc}); a rotação não foi executada."
        return "$RC_WARN"
      fi
      mapfile -t victims < <(printf '%s\n' "$timeshift_list" | timeshift_full_upgrade_names_to_delete "$keep")
      if (( ${#victims[@]} == 0 )); then
        log "  Nenhum snapshot timeshift full-upgrade antigo para remover (mantendo ${keep})."
        return 0
      fi
      log "  Snapshots Timeshift antigos a remover: ${#victims[@]} (mantendo ${keep}; de ${victims[0]} até ${victims[-1]})."
      log_raw "timeshift-victims: ${victims[*]}"
      if (( ASSUME_YES == 0 )); then
        if [[ -t 0 ]]; then
          printf '%b' "${C_YELLOW}  Remover estes snapshots timeshift? [s/N] ${C_RESET}"
          local answer
          read -r answer
          case "$answer" in [sS][iI][mM]|[sS]) : ;; *) log "  Limpeza de snapshots cancelada pelo usuário."; return 0 ;; esac
        else
          log "  Execução não interativa sem --yes; pulando limpeza de snapshots."
          remediation "full-upgrade --yes --only cleanup"
          return 0
        fi
      fi
      local snap
      for snap in "${victims[@]}"; do
        run_logged sudo timeshift --delete --snapshot "$snap" || return $?
      done
      log "  Rotação Timeshift concluída: ${#victims[@]} removido(s), ${keep} snapshot(s) full-upgrade mantido(s)."
      ;;
    *)
      log "  SNAPSHOT_TOOL inválido para limpeza: ${tool}"
      remediation "ajuste SNAPSHOT_TOOL=auto|snapper|timeshift|none em ${FU_CONFIG_FILE}"
      return "$RC_WARN"
      ;;
  esac
}



# NOTA: aur_ignore_args() vive em lib/core.sh (sourced antes deste arquivo).
# Mantida lá para reuso; não redefinir aqui para evitar divergência.

cleanup_paccache() {
  run_logged sudo paccache -r -k 2
}



# pkgname e pkgbase de todo pacote instalado que não é ele mesmo um -debug,
# um por linha. Lê a base local direto: `pacman -Qi` não mostra o pkgbase, e
# num pacote dividido o -debug leva o nome do pkgbase, não o de cada pkgname.
installed_pkgbases() {
  local db="${PACMAN_LOCAL_DB:-/var/lib/pacman/local}"
  awk '
    FNR == 1 { n = "" }
    p == "%NAME%" { n = $0; if (n !~ /-debug$/) print n }
    p == "%BASE%" && n !~ /-debug$/ { print }
    { p = $0 }
  ' "$db"/*/desc 2>/dev/null | sort -u
}

# makepkg com OPTIONS=(debug), o padrão do Arch, gera ${pkgbase}-debug junto
# de cada pacote AUR, e o yay/paru o instala como dependência. Como nada o
# declara, `pacman -Qdtq` o lista já no run seguinte. Removê-lo apagava os
# símbolos que o `coredumpctl debug` precisa de um pacote ainda instalado, e o
# próximo rebuild o reinstalava: bitter-browser-debug entrou e saiu 3 vezes
# entre 2026-11-22 e 2026-12-18. Lista os órfãos -debug a manter: pacote de
# símbolos de verdade (descrição gerada pelo makepkg, o que exclui pacotes
# comuns terminados em -debug, como ruby-debug) cujo pkgbase segue instalado.
# Sem o pacote base, o -debug é órfão de verdade e sai normalmente.
orphan_debug_packages_to_keep() {
  (( ${ORPHAN_KEEP_DEBUG:-1} )) || return 0
  local -a cands=()
  local p
  for p in "$@"; do
    [[ "$p" == *-debug ]] && cands+=("$p")
  done
  (( ${#cands[@]} > 0 )) || return 0
  local info
  info="$(LC_ALL=C pacman -Qi -- "${cands[@]}" 2>/dev/null || true)"
  awk '
    FNR == NR { have[$0] = 1; next }
    /^Name +:/ { name = $3 }
    /^Description +: Detached debugging symbols for / { if ($NF in have) print name }
  ' <(installed_pkgbases) - <<<"$info"
}

# Preenche os arrays nomeados com os órfãos a remover e os -debug mantidos.
_collect_orphans() {
  local -n _co_remove="$1" _co_keep="$2"
  local -a all=()
  mapfile -t all < <(pacman -Qdtq 2>/dev/null || true)
  mapfile -t _co_keep < <(orphan_debug_packages_to_keep "${all[@]}")
  _co_remove=()
  local p
  for p in "${all[@]}"; do
    array_contains "$p" "${_co_keep[@]}" || _co_remove+=("$p")
  done
}

cleanup_orphans() {
  local max_rounds="${ORPHAN_CLEANUP_MAX_ROUNDS:-5}"
  [[ "$max_rounds" =~ ^[0-9]+$ ]] && (( max_rounds > 0 )) || max_rounds=5

  local round=1 removed_any=0 kept_logged=0
  local -a orphans=() kept=()

  while (( round <= max_rounds )); do
    _collect_orphans orphans kept
    if (( ${#kept[@]} > 0 && ! kept_logged )); then
      log "  Mantidos (símbolos de debug de pacote instalado; ORPHAN_KEEP_DEBUG=1): ${kept[*]}"
      kept_logged=1
    fi

    if (( ${#orphans[@]} == 0 )); then
      if (( removed_any == 0 )); then
        log "  Nenhum pacote órfão encontrado."
      else
        log "  Limpeza de órfãos concluída; nenhuma dependência órfã remanescente."
      fi
      return 0
    fi

    log "  Pacotes órfãos encontrados (rodada ${round}/${max_rounds}, ${#orphans[@]}): ${orphans[*]}"

    if (( ASSUME_YES == 0 )); then
      if [[ -t 0 ]]; then
        printf '%b' "${C_YELLOW}  Remover pacotes órfãos? [s/N] ${C_RESET}"
        local answer
        read -r answer
        case "$answer" in
          [sS][iI][mM]|[sS]) : ;;
          *) log "  Remoção de órfãos cancelada pelo usuário."; return 0 ;;
        esac
      else
        log "  Execução não interativa sem --yes; pulando remoção de órfãos."
        return 0
      fi
    fi

    # Base bloqueada por outro pacman (ou lock stale) não é defeito do step:
    # a remoção fica para o próximo run em vez de marcar o run como falho.
    if pacman_db_is_locked; then
      log "  Base do pacman bloqueada (db.lck); remoção de órfãos adiada."
      STEP_REASON="base do pacman bloqueada (db.lck); órfãos não removidos"
      return "$RC_WARN"
    fi
    run_logged sudo pacman -Rns --noconfirm -- "${orphans[@]}" || return $?
    removed_any=1
    (( round++ ))
  done

  _collect_orphans orphans kept
  if (( ${#orphans[@]} > 0 )); then
    log "  Aviso: ainda há órfãos após ${max_rounds} rodada(s): ${orphans[*]}"
    log "  Remediação: rode novamente ou revise manualmente com pacman -Qdtq"
    STEP_REASON="órfãos remanescentes após ${max_rounds} rodada(s)"
    return "$RC_TODO"
  fi
  return 0
}
