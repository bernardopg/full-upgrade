#!/usr/bin/env bash
# lib/steps/pacman.sh — update/reparo do pacman e AUR (system+AUR, pacnew, hooks).
# Série T3: cleanup_paccache/cleanup_orphans migraram para cleanup.sh.
# shellcheck shell=bash

# shellcheck disable=SC2034  # STEP_REASON é global cross-module (lida em core.sh)

pacman_db_is_locked() {
  local dbpath
  dbpath="$(pacman-conf DBPath 2>/dev/null)" || dbpath=/var/lib/pacman/
  [[ -e "${dbpath%/}/db.lck" ]]
}

ensure_pacman_lock_is_clean() {
  local lock="${PACMAN_DB_LOCK:-/var/lib/pacman/db.lck}"
  if [[ ! -e "${lock}" ]]; then
    log "  Sem lock do pacman."
    return 0
  fi

  if command -v fuser >/dev/null 2>&1 && fuser "${lock}" >/dev/null 2>&1; then
    log "  Lock do pacman em uso por outro processo: ${lock}"
    return 1
  fi

  if pgrep -x pacman >/dev/null 2>&1 || pgrep -x yay >/dev/null 2>&1 || pgrep -x paru >/dev/null 2>&1; then
    log "  Lock encontrado e ha gerenciador de pacotes em execucao: ${lock}"
    return 1
  fi

  log "  Lock stale detectado, removendo: ${lock}"
  run_logged sudo rm -f -- "${lock}"
}

# Chamado por run_step depois de matar por timeout um step com tag `pacman`.
# pacman morto no meio do download deixa db.lck para trás, e todo step
# seguinte que usa pacman falhava com "unable to lock database" (visto num run
# real: o timeout do upgrade derrubou `Remover pacotes órfãos` 12 min depois).
# Espera o gerenciador encerrar e só remove o lock se nenhum estiver rodando;
# usa sudo -n para nunca pedir senha fora de um step.
pacman_release_stale_lock() {
  local lock dbpath waited=0
  dbpath="$(pacman-conf DBPath 2>/dev/null)" || dbpath=/var/lib/pacman/
  lock="${dbpath%/}/db.lck"
  [[ -e "$lock" ]] || return 0
  while pgrep -x 'pacman|paru|yay|pikaur' >/dev/null 2>&1; do
    ((waited >= 15)) && {
      log "  Lock do pacman mantido: gerenciador de pacotes ainda em execução."
      return 0
    }
    sleep 1
    waited=$((waited + 1))
  done
  if sudo -n rm -f -- "$lock" 2>/dev/null; then
    log "  Lock stale do pacman removido após timeout: ${lock}"
  else
    log "  Lock stale do pacman em ${lock}; remova com: sudo rm ${lock}"
  fi
}




repair_gnupg_runtime() {
  local gnupg_dir="${GNUPGHOME:-$HOME/.gnupg}"
  local crls_dir="${gnupg_dir}/crls.d"

  if [[ ! -e "$gnupg_dir" ]]; then
    log "  GNUPG home não encontrado: ${gnupg_dir}"
    return 0
  fi

  run_logged chmod 700 "$gnupg_dir"

  if [[ -d "$crls_dir" ]]; then
    run_logged chmod 700 "$crls_dir"
  fi

  if has systemctl; then
    systemctl --user reset-failed dirmngr.service dirmngr.socket >/dev/null 2>&1 || true
  fi

  if has gpgconf; then
    gpgconf --kill dirmngr >/dev/null 2>&1 || true
  fi
}




repair_known_pacman_conflicts_before_update() {
  local fixed=0

  # vlc-plugin-luajit is an AUR rebuild that provides vlc-plugin-lua. When the
  # repo VLC split package moves ahead first, pacman cannot answer the conflict
  # prompt under --noconfirm, so replace the stale AUR plugin with the official
  # package before the full upgrade transaction.
  if pacman -Qq vlc-plugin-luajit >/dev/null 2>&1 && pacman -Si vlc-plugin-lua >/dev/null 2>&1; then
    local pending_vlc=""
    if has checkupdates; then
      pending_vlc="$(checkupdates 2>/dev/null | awk '$1 ~ /^vlc($|-)|^libvlc$/ { print; found=1 } END { exit found ? 0 : 1 }' || true)"
    fi

    if [[ $pending_vlc == *[![:space:]]* ]]; then
      log "  Conflito conhecido: vlc-plugin-luajit (AUR) bloqueia vlc-plugin-lua oficial."
      log "  Trocando para o plugin oficial antes do update não interativo."
      run_logged sudo pacman -Rdd --noconfirm vlc-plugin-luajit || return 1
      run_logged sudo pacman -Syu --needed --noconfirm vlc-plugin-lua || return 1
      fixed=1
    fi
  fi

  if (( fixed == 0 )); then
    log "  Sem conflitos pacman conhecidos para reparar antes do update."
  fi

  return 0
}




refresh_pacman_keys() {
  log "  Atualizando chaves do pacman..."
  run_logged sudo pacman-key --refresh-keys 2>/dev/null || {
    log "  Falha ao atualizar chaves (rede ou keyserver indisponível); continuando."
    return 0
  }
  run_logged sudo pacman-key --populate archlinux 2>/dev/null || true
}

_AUR_NETWORK_RE="${NETWORK_TRANSIENT_RE:-name or service not known|name resolution|could not resolve|network is unreachable|no route to host|connection timed out|connection refused|failed to connect|temporary failure|error sending request|channel closed}"

_AUR_TRANSIENT_SRC_RE='não passaram na verificação de validade|did not pass the validity check|FALHOU|one or more files did not pass|falha ao baixar fontes|failure while downloading|error downloading sources'

# Fonte do PKGBUILD que responde 404: o arquivo não existe (tag apagada,
# repositório upstream fora do ar, asset ainda não anexado). Não cura com
# limpeza de cache nem com espera de segundos, então não vale a 2ª e a 3ª
# tentativa. Caso real: stably-orca-bin 1.4.263, 3 tentativas para o mesmo 404.
aur_source_gone() {
  grep -qE 'returned error: 404' <<<"$1" || return 1
  grep -qiE 'falha ao baixar|failed to download|failure while downloading|error downloading sources' <<<"$1"
}



# Regex (grep -E, case-insensitive) de erros de rede transitórios.
# Fonte única em lib/globals.sh (NETWORK_TRANSIENT_RE); inclui os erros do
# reqwest do paru ("error sending request ... channel closed" contra o RPC
# do AUR), que derrubavam o step inteiro sem retry nem fallback.

# Regex de falhas de download/integridade de fontes AUR que geralmente são
# transitórias (CDN cortou o stream, retomada de .part corrompida) e curam
# com uma limpeza de cache + novo download. Distinto de erro de PKGBUILD.

# Remove downloads de fontes AUR potencialmente corrompidos antes de um retry.
# Diferente da limpeza original (que só apagava os *.tar.* construídos), aqui
# alvejamos os ARTEFATOS DE DOWNLOAD parciais/baixados que causam o checksum
# "FALHOU": *.part (retomada interrompida) e os formatos de fonte upstream
# comuns (.zip/.deb/.AppImage/.tar.*/.gz/.xz/.bz2). PKGBUILD/.SRCINFO/.sh e o
# git clone do diretório são preservados, então paru só rebaixa o que faltou.
_purge_aur_partial_sources() {
  local clone_dir="${XDG_CACHE_HOME:-$HOME/.cache}/paru/clone"
  [[ -d "$clone_dir" ]] || return 0
  find "$clone_dir" -maxdepth 3 -type f \
    \( -name '*.part' \
       -o -name '*.tar.*' -o -name '*.tgz' \
       -o -name '*.zip' -o -name '*.deb' -o -name '*.rpm' \
       -o -name '*.AppImage' -o -name '*.appimage' \
       -o -name '*.gz' -o -name '*.xz' -o -name '*.bz2' -o -name '*.zst' \
    \) -delete 2>/dev/null || true
}



# Helper puro: fontes que falharam na verificação de integridade, por pacote.
# Lê a saída do makepkg ("==> Criando o pacote: NOME VER" / "==> Making
# package: NOME VER", depois "    arquivo ... FALHOU|FAILED"). Saída:
# "pacote<TAB>arquivo", uma por linha, sem repetição.
aur_failed_source_files() {
  awk '
    # kcov-excl-start (programa embutido, não é Bash)
    /==> (Criando o pacote|Making package):/ {
      sub(/.*: */, ""); pkg = $1; next
    }
    pkg != "" && /^[[:space:]]+[^[:space:]]+ \.\.\. (FALHOU|FAILED)[[:space:]]*$/ {
      key = pkg "\t" $1
      if (!seen[key]++) print key
    }
    # kcov-excl-stop
  ' <<<"$1"
}

# Apaga do clone as fontes que falharam no checksum e que o git do AUR NÃO
# versiona — ou seja, foram baixadas. O purge por extensão acima não pega um
# `ioruba.png::https://.../v${pkgver}/...`: o makepkg acha o ícone da versão
# anterior em cache ("Encontrado"), não baixa de novo, e os 3 retries falhavam
# igual. Arquivo versionado no AUR que falha é erro do PKGBUILD: fica.
_purge_aur_failed_sources() {
  local clone_dir="${XDG_CACHE_HOME:-$HOME/.cache}/paru/clone" pkg file path
  [[ -d "$clone_dir" ]] || return 0
  while IFS=$'\t' read -r pkg file; do
    [[ -n "$pkg" && -n "$file" && "$file" != */* && "$pkg" != */* ]] || continue
    path="${clone_dir}/${pkg}/${file}"
    [[ -f "$path" ]] || continue
    git -C "${clone_dir}/${pkg}" ls-files --error-unmatch -- "$file" >/dev/null 2>&1 && continue
    rm -f -- "$path" && log "  ${pkg}: fonte em cache com checksum divergente removida (${file})."
  done < <(aur_failed_source_files "$1")
}


_aur_failed_count_or_one() {
  local count="$1"
  [[ "$count" =~ ^[0-9]+$ ]] || count=0
  (( count > 0 )) || count=1
  printf '%s' "$count"
}



# Roda `<helper> -Syu ...` com retry (backoff) para falha de rede transitória
# e, se o AUR seguir fora, fallback `pacman -Syu` para os repos oficiais.
# Mesma resiliência do caminho paru, para yay/pikaur. Uso:
#   _aur_syu_with_retry_and_fallback yay -Syu --noconfirm ...
_aur_syu_with_retry_and_fallback() {
  local -a cmd=("$@")
  local out rc=1 attempt max=3
  for (( attempt=1; attempt<=max; attempt++ )); do
    (( attempt > 1 )) && {
      log "  ${cmd[0]}: tentativa ${attempt}/${max} após falha de rede..."
      sleep $(( 5 * (attempt - 1) ))
    }
    out="$(env GRADLE_USER_HOME="$AUR_GRADLE_USER_HOME" "${cmd[@]}" 2>&1)"
    rc=$?
    printf '%s\n' "$out" | log_stream
    (( rc == 0 )) && return 0
    grep -qiE "$_AUR_NETWORK_RE" <<<"$out" || break
  done

  if grep -qiE "$_AUR_NETWORK_RE" <<<"$out"; then
    log "  ${cmd[0]}: falha de rede transitória após tentativas."
    log "  Fallback: aplicando upgrade dos repositórios oficiais via pacman (AUR fica para o próximo run)..."
    if run_logged sudo pacman -Syu --noconfirm; then
      STEP_REASON="AUR indisponível (rede); repos oficiais atualizados via fallback pacman"
    else
      STEP_REASON="AUR indisponível (rede); fallback pacman também falhou"
    fi
    return "$RC_WARN"
  fi
  return "$rc"
}



# Puro: nomes (sem versão) dos pacotes AUR que falharam build/download na saída
# do paru, um por linha, sem repetição. Vazio se a saída não citar nenhum.
paru_failed_aur_pkgs() {
  local found
  found="$(grep -oiE "os pacotes ([^ ]+) falharam na compilação|falha ao (compilar|baixar fontes) (de |para )?'?([^' ]+)'?" <<<"$1")" || return 0
  found="$(grep -oE "[a-z0-9][a-z0-9@._+-]+-[0-9][^ ']*" <<<"$found")" || return 0
  sed -E 's/-[0-9][^-]*-[0-9]+$//' <<<"$found" | sort -u
}



# Puro/testável: deriva nome(s) de processo candidato(s) para um pacote —
# nome do pacote + base sem sufixos comuns de empacotamento (-git, -svn,
# -appimage, -bin; nessa ordem, para casar foo-bin-git → foo). O binário
# instalado normalmente se chama como a base do pacote.
pkg_process_names() {
  local pkg="$1" base
  base="$pkg"
  base="${base%-git}"
  base="${base%-svn}"
  base="${base%-appimage}"
  base="${base%-bin}"
  printf '%s\n%s\n' "$pkg" "$base" | sort -u
}



# Aviso não-bloqueante: entre os pacotes pendentes (argumentos), quais têm um
# processo homônimo em execução — o binário antigo segue em memória até o app
# reiniciar (ex.: app Electron de pacote -bin aberto durante o upgrade).
# Puro no processamento; pgrep serve só de probe de existência (stubável nos
# testes via PATH).
warn_running_binaries_for_packages() {
  (( $# > 0 )) || return 0
  local pkg pname
  local -A seen=()
  local -a hits=()
  for pkg in "$@"; do
    while IFS= read -r pname; do
      [[ -n "$pname" ]] || continue
      [[ -n "${seen[$pname]:-}" ]] && continue
      if pgrep -x "$pname" >/dev/null 2>&1; then
        seen["$pname"]=1
        hits+=("${pname} (pkg ${pkg})")
      fi
    done < <(pkg_process_names "$pkg")
  done
  if (( ${#hits[@]} > 0 )); then
    log "  ${C_YELLOW}Nota: ${#hits[@]} processo(s) em execução serão substituídos pelo update (reinicie-os depois): ${hits[*]}${C_RESET}"
  fi
  return 0
}



# Marca a base de sync como "deste run" quando os repositórios oficiais subiram
# (rc 0, ou RC_TODO, que só sai de falha restrita a pacote AUR). Veja
# pacman_synced_file em lib/core.sh.
update_system_aur() {
  local rc=0
  _update_system_aur_run || rc=$?
  if (( rc == 0 || rc == RC_TODO )); then
    pacman_mark_synced
  fi
  return "$rc"
}

_update_system_aur_run() {
  local -a ignore_args=()
  mapfile -t ignore_args < <(aur_ignore_args)

  if (( ${#ignore_args[@]} > 0 )); then
    log "  Ignorando no update automático: ${FULL_UPGRADE_AUR_IGNORE}"
  fi

  # Nota informativa (não bloqueante): pacotes pendentes cujo processo
  # homônimo está rodando serão substituídos no disco durante o update.
  local -a _pending_pkgs=()
  mapfile -t _pending_pkgs < <(pacman -Quq 2>/dev/null || true)
  warn_running_binaries_for_packages "${_pending_pkgs[@]}"

  repair_known_pacman_conflicts_before_update || return 1

  if [[ "${AUR_HELPER:-}" == paru ]] && has paru; then
    local -a cmd=(paru -Syu --skipreview --noconfirm --combinedupgrade "${ignore_args[@]}")
    (( DEVEL_UPDATE )) && cmd+=(--devel)
    local _paru_out _paru_rc
    local _paru_attempt _paru_max=3
    for (( _paru_attempt=1; _paru_attempt<=_paru_max; _paru_attempt++ )); do
      (( _paru_attempt > 1 )) && {
        log "  paru: tentativa ${_paru_attempt}/${_paru_max} — limpando downloads AUR parciais/corrompidos antes de retry..."
        _purge_aur_partial_sources
        _purge_aur_failed_sources "${_paru_out:-}"
        sleep $(( 5 * (_paru_attempt - 1) ))
      }
      # Mostra a saída enquanto o paru roda: capturar tudo antes de imprimir
      # deixava o terminal mudo por até 10 min num download grande, sem como
      # distinguir progresso lento de travamento. O arquivo guarda a cópia
      # que as classificações abaixo leem.
      local _paru_tmp
      _paru_tmp="$(mktemp)"
      env GRADLE_USER_HOME="$AUR_GRADLE_USER_HOME" "${cmd[@]}" 2>&1 | tee "$_paru_tmp" | log_stream
      _paru_rc=${PIPESTATUS[0]}
      _paru_out="$(<"$_paru_tmp")"
      rm -f "$_paru_tmp"
      if [[ -n "${RUN_ID:-}" ]]; then
        local _aur_ood_file="${LOG_DIR}/full-upgrade-${RUN_ID}.aur-out-of-date"
        printf '%s\n' "$_paru_out" | aur_out_of_date_pkgs > "$_aur_ood_file"
        [[ -s "$_aur_ood_file" ]] || rm -f "$_aur_ood_file"
      fi
      (( _paru_rc == 0 )) && break
      if aur_source_gone "$_paru_out"; then
        log "  paru: fonte do PKGBUILD respondeu 404; repetir não muda o resultado."
        break
      fi
      # Só vale repetir se a falha for de rede OU de integridade de fonte
      # (checksum/download), que a limpeza pode curar. Erro de PKGBUILD,
      # conflito ou compilação não cura com retry — aborta o loop.
      if (( _paru_attempt < _paru_max )) \
         && ! grep -qiE "${_AUR_NETWORK_RE}|${_AUR_TRANSIENT_SRC_RE}" <<<"$_paru_out"; then
        break
      fi
    done

    if (( _paru_rc != 0 )); then
      if grep -qiE "$_AUR_NETWORK_RE" <<<"$_paru_out"; then
        # O RPC do AUR caiu, mas os repos oficiais provavelmente estão de pé.
        # Sem este fallback, um soluço no aur.archlinux.org bloqueava TODO o
        # upgrade (nem core/extra atualizavam) e deixava pendências no final.
        log "  paru: falha de rede transitória após ${_paru_max} tentativas."
        log "  Fallback: aplicando upgrade dos repositórios oficiais via pacman (AUR fica para o próximo run)..."
        if run_logged sudo pacman -Syu --noconfirm "${ignore_args[@]}"; then
          pacman_mark_synced
          log "  Repositórios oficiais atualizados; só o AUR ficou pendente por rede."
          STEP_REASON="AUR indisponível (rede); repos oficiais atualizados via fallback pacman"
        else
          STEP_REASON="AUR indisponível (rede); fallback pacman também falhou"
        fi
        return "$RC_WARN"
      fi
    fi

    # Avisar pacotes AUR ainda desatualizados após update (PKGBUILD travado ou out-of-date)
    local -a still_outdated=()
    mapfile -t still_outdated < <(paru -Qu --aur 2>/dev/null | awk '{print $1}' || true)
    if (( ${#still_outdated[@]} > 0 )); then
      log "  ${C_YELLOW}Aviso: ${#still_outdated[@]} pacote(s) AUR ainda desatualizados (PKGBUILD travado?): ${still_outdated[*]}${C_RESET}"
      log "  Verifique: paru -Si <pacote>  ou  https://aur.archlinux.org/packages/<pacote>"
    fi

    # Classificação fina do rc≠0:
    # paru retorna ≠0 quando QUALQUER pacote AUR falha o build, mesmo que toda
    # a transação pacman (repos oficiais) tenha aplicado com sucesso. Um pacote
    # AUR opcional quebrado upstream (checksum mudou, PKGBUILD travado) não deve
    # marcar todo o run como FAIL e forçar exit 2. Se a falha for restrita a
    # build/download de pacote(s) AUR, rebaixa para RC_TODO (ação manual).
    if (( _paru_rc != 0 )); then
      if grep -qiE 'falharam na compilação|failed to build|falha ao compilar|failed to compile|falha ao baixar fontes|error downloading sources|não passaram na verificação de validade' <<<"$_paru_out"; then
        local -a _failed_aur=()
        mapfile -t _failed_aur < <(paru_failed_aur_pkgs "$_paru_out")
        if (( ${#_failed_aur[@]} > 0 )); then
          log "  ${C_YELLOW}Falha isolada em ${#_failed_aur[@]} pacote(s) AUR: ${_failed_aur[*]}${C_RESET}"
          # Persiste os que falharam em build()/download para o run inteiro:
          # falha de compilação é determinística, então `autofix_final_pending`
          # (lib/steps/cleanup.sh) lê este arquivo e não os recompila em vez de
          # queimar minutos num retry com resultado garantido. Mesmo critério que
          # o loop de retry acima já aplica internamente.
          if [[ -n "${RUN_ID:-}" ]]; then
            printf '%s\n' "${_failed_aur[@]}" > "$(aur_build_failed_file)"
          fi
        fi
        log "  Sistema (repos oficiais) atualizado; falha restrita ao AUR — marcando como ação manual, não erro fatal."
        remediation "paru -S ${_failed_aur[*]:-<pacote>}  # ou aguarde o mantenedor corrigir o PKGBUILD"
        STEP_REASON="$(_aur_failed_count_or_one "${#_failed_aur[@]}") pacote(s) AUR falharam build/download (sistema OK)"
        aur_source_gone "$_paru_out" && STEP_REASON+="; fonte do PKGBUILD em 404 (upstream sem o arquivo)"
        return "$RC_TODO"
      fi
    fi

    return "$_paru_rc"
  fi

  if [[ "${AUR_HELPER:-}" == yay ]] && has yay; then
    _aur_syu_with_retry_and_fallback yay -Syu --noconfirm --answerclean None --answerdiff None --answeredit None --answerupgrade None "${ignore_args[@]}"
    return $?
  fi

  if [[ "${AUR_HELPER:-}" == pikaur ]] && has pikaur; then
    _aur_syu_with_retry_and_fallback pikaur -Syu --noconfirm --noedit "${ignore_args[@]}"
    return $?
  fi

  if has pacman; then
    local -a cmd=(sudo pacman -Syu --noconfirm "${ignore_args[@]}")
    run_logged "${cmd[@]}"
    return $?
  fi

  log "  Nenhum gerenciador de pacotes Arch encontrado."
  return 1
}




# Arquivos em que um merge automático nunca é aceitável: um erro aqui tranca a
# máquina ou o login. Continuam sempre como decisão manual.

# Gera em stdout um merge de <atual> com <pacnew>: parte do .pacnew (comentários,
# opções e defaults novos do pacote) e reinsere nele, byte a byte, as linhas
# ATIVAS do arquivo atual. Só tem sucesso quando o resultado fica com EXATAMENTE
# a mesma configuração ativa do arquivo atual — nenhuma diretiva do usuário some
# e nenhum default novo do pacote entra em vigor sozinho; muda só comentário.
# Se o usuário alterou o VALOR de uma linha, ou o pacote passou a ativar algo
# que o arquivo atual não tem nem comentado, rc 1 e o arquivo segue como
# decisão manual. Diretiva que o pacote ativa e o arquivo atual tem comentada
# continua comentada (desligada pelo usuário).
# Regex de arquivos que NUNCA devem ser auto-mesclados (trancam a máquina).
PACNEW_NEVER_AUTO_RE='^/etc/(sudoers|passwd|shadow|group|gshadow|fstab|crypttab)$'


# ── Rebuild do dux-qt-runtime após update do Qt ──────────────────────────────────
# O dux-qt-runtime (UI do Dux Modular Shell, Dux Files, Dux Calendar e do
# greeter da tela de login) usa APIs privadas do Qt: precisa ser recompilado a
# cada update de qt6-base, qt6-declarative ou qt6-wayland. No AUR a versão do
# pacote não muda quando o Qt muda, então o update do AUR nunca o recompila e a
# próxima abertura do shell ou do greeter pode falhar ao carregar a biblioteca.
# O step compara a data de instalação do runtime com a desses pacotes do Qt e
# recompila (--rebuild) só quando algum deles é mais novo. Pacote do runtime
# vindo de repositório oficial é recompilado pelo próprio repositório: nada a
# fazer. A variante -bin é pré-compilada para um Qt fixo: rebuild não adianta.
DUX_QT_RUNTIME_LIB="/usr/lib/libdux-qt-runtime.so.0"
DUX_QT_RUNTIME_QT_PKGS=(qt6-base qt6-declarative qt6-wayland)

# Puro: %INSTALLDATE% (epoch) do pacote $1 no banco local do pacman
# (PACMAN_LOCAL_DB, padrão /var/lib/pacman/local). Confere %NAME% para que
# qt6-base não case qt6-base-algo. rc 1 se o pacote não está instalado.
pacman_local_installdate() {
  local db="${PACMAN_LOCAL_DB:-/var/lib/pacman/local}" d
  for d in "$db/$1"-[0-9]*/; do
    [[ -r "${d}desc" ]] || continue
    awk -v want="$1" '
      # kcov-excl-start (programa embutido, não é Bash)
      /^%NAME%$/ { getline; name = $0 }
      /^%INSTALLDATE%$/ { getline; date = $0 }
      END { if (name == want && date ~ /^[0-9]+$/) { print date; ok = 1 } exit !ok }
      # kcov-excl-stop
    ' "${d}desc" && return 0
  done
  return 1
}

# Puro: pacotes do Qt (DUX_QT_RUNTIME_QT_PKGS) instalados depois do pacote $1,
# um por linha. Vazio = runtime em dia com o Qt.
dux_qt_runtime_stale_qt_pkgs() {
  local rt q tq
  rt="$(pacman_local_installdate "$1")" || return 1
  for q in "${DUX_QT_RUNTIME_QT_PKGS[@]}"; do
    tq="$(pacman_local_installdate "$q")" || continue
    (( tq > rt )) && printf '%s\n' "$q"
  done
  return 0
}

rebuild_dux_qt_runtime_after_qt() {
  local pkg helper out rc probe
  local -a stale=() cmd=()
  pkg="$(pacman -Qoq "$DUX_QT_RUNTIME_LIB" 2>/dev/null | head -1)"
  if [[ -z "$pkg" ]]; then
    log "  dux-qt-runtime não instalado por pacote; nada a recompilar."
    return 0
  fi
  local -a foreign=()
  mapfile -t foreign < <(pacman -Qmq 2>/dev/null)
  if ! array_contains "$pkg" "${foreign[@]}"; then
    log "  ${pkg} vem de repositório oficial; o repositório o recompila a cada Qt."
    return 0
  fi
  mapfile -t stale < <(dux_qt_runtime_stale_qt_pkgs "$pkg")
  if (( ${#stale[@]} == 0 )); then
    log "  ${pkg} já compilado contra o Qt instalado."
    return 0
  fi
  log "  Qt atualizado depois do ${pkg}: ${stale[*]}."
  if [[ "$pkg" == *-bin ]]; then
    remediation "paru -S dux-qt-runtime  # troca a variante -bin pela compilada localmente"
    STEP_REASON="${pkg} é pré-compilado para outro Qt (${stale[*]} mudou); aguarde o -bin novo ou troque por dux-qt-runtime"
    return "$RC_TODO"
  fi
  helper="$(detect_aur_helper 2>/dev/null || true)"
  case "$helper" in
    paru) cmd=(paru -S --rebuild --noconfirm --skipreview "$pkg") ;;
    yay|pikaur) cmd=("$helper" -S --rebuild --noconfirm "$pkg") ;;
    *)
      remediation "makepkg -si no clone AUR do ${pkg}"
      STEP_REASON="${pkg} precisa de rebuild após update do Qt e não há helper AUR"
      return "$RC_TODO"
      ;;
  esac
  log "  Recompilando ${pkg} contra o Qt novo..."
  out="$(run_network_cmd "${cmd[@]}")"
  rc=$?
  printf '%s\n' "$out" | log_stream
  if (( rc != 0 )); then
    (( rc == RC_WARN )) && { STEP_REASON="${pkg}: rebuild sem rede; fica para o próximo run"; return "$RC_WARN"; }
    remediation "${cmd[*]}"
    STEP_REASON="${pkg}: rebuild contra o Qt novo falhou (rc=${rc}); o shell e o greeter podem não abrir"
    return 1
  fi
  mapfile -t stale < <(dux_qt_runtime_stale_qt_pkgs "$pkg")
  if (( ${#stale[@]} )); then
    STEP_REASON="${pkg}: rebuild rodou, mas a instalação segue mais velha que ${stale[*]}"
    return 1
  fi
  # A biblioteca nova carrega? `dms qs --version` (ou dfiles/dcal) a abre via
  # purego sem subir UI nem tocar no shell em execução.
  for probe in dms dfiles dcal; do
    has "$probe" || continue
    if timeout 20 "$probe" qs --version >/dev/null 2>&1; then
      log "  ${pkg} recompilado; ${probe} carrega a biblioteca nova. Shell em execução segue na antiga até o próximo restart (dms restart)."
      return 0
    fi
    STEP_REASON="${pkg} recompilado, mas '${probe} qs --version' não carrega a biblioteca"
    return 1
  done
  log "  ${pkg} recompilado contra o Qt novo."
  return 0
}


pacnew_safe_merge() {
  local current="$1" new="$2"
  [[ -r "$current" && -r "$new" ]] || return 1
  awk '
    # kcov-excl-start (programa embutido, não é Bash)
    function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
    !segundo {   # não FNR == NR: com o atual vazio, valeria também no .pacnew
      t = trim($0)
      if (t == "") next
      if (substr(t, 1, 1) == "#") {
        u = trim(substr(t, 2))
        if (u != "") { ccnt[u]++; cverb[u SUBSEP ccnt[u]] = $0 }
        next
      }
      cnt[t]++; total++
      verb[t SUBSEP cnt[t]] = $0
      next
    }
    { pn[++np] = $0 }
    END {
      for (i = 1; i <= np; i++) {
        t = trim(pn[i])
        if (t == "") continue
        if (substr(t, 1, 1) == "#") {
          u = trim(substr(t, 2))
          if (u != "" && (u in cnt) && used[u] < cnt[u]) {
            used[u]++; got++; repl[i] = verb[u SUBSEP used[u]]
          }
        } else {
          # Linha ativa no .pacnew sem contrapartida ativa no arquivo atual:
          # aceitar mudaria a configuração em vigor. Se o arquivo atual tem a
          # MESMA linha comentada, o usuário a desligou de propósito: mantém o
          # comentário dele (a configuração ativa segue idêntica). Caso real: o
          # paru 2.2 passou a enviar `Devel` ativo, o Doctor exige `#Devel`, e
          # todo update do paru deixava um .pacnew que caía em merge manual.
          # Sem nenhuma das duas contrapartidas, recusa o merge.
          if ((t in cnt) && used[t] < cnt[t]) {
            used[t]++; got++; repl[i] = verb[t SUBSEP used[t]]
          } else if ((t in ccnt) && cused[t] < ccnt[t]) {
            cused[t]++; repl[i] = cverb[t SUBSEP cused[t]]
          } else {
            exit 1
          }
        }
      }
      if (got != total) exit 1
      for (i = 1; i <= np; i++) {
        if (i in repl) print repl[i]; else print pn[i]
      }
    }
  ' "$current" segundo=1 "$new"
  # kcov-excl-stop
}



# Comando a rodar depois de mesclar um arquivo, quando o conteúdo precisa ser
# recompilado para valer. Silêncio = nada a fazer.
pacnew_post_merge_cmd() {
  case "$1" in
    /etc/locale.gen) printf 'locale-gen' ;;
    *) printf '' ;;
  esac
}



# Tenta o merge seguro em cada .pacnew de "${@:2}" e grava em $1 (um por linha)
# os caminhos que continuaram pendentes: merge recusado, .pacsave ou arquivo da
# blocklist. O que sobrou vai para arquivo, e não stdout, porque esta função usa
# `log` — que escreve no terminal e contaminaria a captura. Faz backup do
# arquivo atual antes de sobrescrever.
pacnew_auto_merge() {
  local out="$1"; shift
  local f cur ts post
  local cur_tmp new_tmp merged_tmp
  PACNEW_AUTO_MERGE_WARNINGS=0
  ts="$(date +%Y%m%d-%H%M%S)"
  : > "$out"
  for f in "$@"; do
    [[ "$f" == *.pacnew ]] || { printf '%s\n' "$f" >>"$out"; continue; }
    cur="${f%.pacnew}"
    if [[ "$cur" =~ $PACNEW_NEVER_AUTO_RE ]]; then
      log "    ${cur}: merge automático desabilitado para este arquivo."
      printf '%s\n' "$f" >>"$out"
      continue
    fi
    if ! sudo test -f "$cur"; then printf '%s\n' "$f" >>"$out"; continue; fi

    if ! cur_tmp="$(mktemp)" || ! new_tmp="$(mktemp)" || ! merged_tmp="$(mktemp)"; then
      rm -f "${cur_tmp:-}" "${new_tmp:-}" "${merged_tmp:-}"
      printf '%s\n' "$f" >>"$out"
      continue
    fi
    # shellcheck disable=SC2024  # o redirect é para tmp do usuário; sudo só precisa LER
    if ! sudo cat "$cur" >"$cur_tmp" 2>/dev/null || ! sudo cat "$f" >"$new_tmp" 2>/dev/null; then
      rm -f "$cur_tmp" "$new_tmp" "$merged_tmp"
      printf '%s\n' "$f" >>"$out"
      continue
    fi

    if ! pacnew_safe_merge "$cur_tmp" "$new_tmp" >"$merged_tmp" 2>/dev/null; then
      log "    ${cur}: diferença de configuração ativa; merge manual."
      rm -f "$cur_tmp" "$new_tmp" "$merged_tmp"
      printf '%s\n' "$f" >>"$out"
      continue
    fi

    if ! sudo cp --preserve=all -- "$cur" "${cur}.full-upgrade.bak.${ts}" 2>/dev/null \
       || ! sudo cp -- "$merged_tmp" "$cur" 2>/dev/null; then
      log "    ${cur}: falha ao gravar o merge; segue pendente."
      rm -f "$cur_tmp" "$new_tmp" "$merged_tmp"
      printf '%s\n' "$f" >>"$out"
      continue
    fi
    if ! sudo rm -f -- "$f" 2>/dev/null; then
      log "    ${cur}: merge gravado, mas não foi possível remover ${f}; segue pendente."
      rm -f "$cur_tmp" "$new_tmp" "$merged_tmp"
      printf '%s\n' "$f" >>"$out"
      continue
    fi
    rm -f "$cur_tmp" "$new_tmp" "$merged_tmp"
    log "    ${C_GREEN}${cur}: mesclado automaticamente${C_RESET} (backup em ${cur}.full-upgrade.bak.${ts})."

    post="$(pacnew_post_merge_cmd "$cur")"
    if [[ -n "$post" ]] && has "$post"; then
      log "    Reaplicando: ${post}"
      if ! run_logged sudo "$post"; then
        log "    ${C_YELLOW}${post} falhou; verifique manualmente.${C_RESET}"
        ((++PACNEW_AUTO_MERGE_WARNINGS))
      fi
    fi
  done
}



check_pacnew_files() {
  if ! has pacdiff; then
    log "  pacdiff não encontrado (instale pacman-contrib)."
    return 0
  fi

  local -a pacnew=()
  mapfile -t pacnew < <(sudo pacdiff --output 2>/dev/null)

  if (( ${#pacnew[@]} == 0 )); then
    log "  Nenhum arquivo .pacnew/.pacsave pendente."
    return 0
  fi

  # Autorremediação: o caso recorrente (.pacnew que só traz comentários/opções
  # novas, com o usuário tendo apenas descomentado linhas) é mesclável sem
  # decisão humana. O que sobra continua sendo todo.
  if (( ${AUTO_MERGE_PACNEW:-0} )) && (( ! NO_REPAIR )); then
    local -a remaining=()
    local _left merge_warnings=0
    log "  Tentando merge automático de ${#pacnew[@]} arquivo(s)..."
    _left="$(mktemp)" || _left=""
    if [[ -n "$_left" ]]; then
      pacnew_auto_merge "$_left" "${pacnew[@]}"
      merge_warnings="${PACNEW_AUTO_MERGE_WARNINGS:-0}"
      mapfile -t remaining < <(grep -v '^[[:space:]]*$' "$_left" || true)
      rm -f "$_left"
      local merged=$(( ${#pacnew[@]} - ${#remaining[@]} ))
      (( merged > 0 )) && log "  ${merged} arquivo(s) mesclado(s) automaticamente."
      pacnew=("${remaining[@]}")
    fi
    if (( ${#pacnew[@]} == 0 )); then
      log "  Nenhum arquivo .pacnew/.pacsave pendente após o merge automático."
      if (( merge_warnings > 0 )); then
        STEP_REASON="${merge_warnings} hook(s) pós-merge falharam"
        return "$RC_WARN"
      fi
      return 0
    fi
  fi

  log "  ${C_YELLOW}Aviso: ${#pacnew[@]} arquivo(s) .pacnew/.pacsave requerem atenção manual:${C_RESET}"
  local f
  for f in "${pacnew[@]}"; do
    log "    ${f}"
  done
  remediation "sudo pacdiff  # ou DIFFPROG=meld sudo pacdiff"
  STEP_REASON="${#pacnew[@]} arquivo(s) .pacnew/.pacsave pendente(s) de merge"
  mark_pacfiles_todo_reported
  return "$RC_TODO"
}


# Mirrorlist válido precisa ter ao menos uma linha Server ativa. Comentários não contam.
mirrorlist_has_server() {
  local file="$1"
  [[ -r "$file" ]] || return 1
  grep -Eq '^[[:space:]]*Server[[:space:]]*=' "$file"
}


_restore_mirror_backup() {
  local backup="$1" mirrorlist="$2"
  if mirrorlist_has_server "$backup"; then
    if ! run_logged sudo cp -pf "$backup" "$mirrorlist"; then
      log "  Aviso: falha ao restaurar backup do mirrorlist: ${backup}"
      return 1
    fi
  else
    log "  Aviso: backup do mirrorlist inválido/vazio; não restaurado: ${backup}"
    log "  Remediação: revise ${mirrorlist} ou regenere mirrors manualmente."
    return 1
  fi
}


# ── Mirror refresh (reflector / rate-mirrors) ───────────────────────────────────
# Verdadeiro se o mirrorlist é "fresco" (atualizado há menos de max_days dias).
# Puro/testável. Uso: mirror_is_fresh <mtime_epoch> <now_epoch> <max_days>.
mirror_is_fresh() {
  local mtime="$1" now="$2" max_days="$3"
  [[ "$mtime" =~ ^[0-9]+$ && "$now" =~ ^[0-9]+$ && "$max_days" =~ ^[0-9]+$ ]] || return 1
  (( mtime > 0 && max_days > 0 )) || return 1
  (( now - mtime < max_days * 86400 ))
}


refresh_mirrors() {
  local tool="${MIRROR_TOOL:-auto}"
  [[ "$tool" == "none" ]] && { log "  Mirror refresh desabilitado (MIRROR_TOOL=none)."; return 0; }
  has pacman || { log "  pacman ausente; mirror refresh pulado."; return 0; }

  local mirrorlist="${PACMAN_MIRRORLIST:-/etc/pacman.d/mirrorlist}"
  local backup="${mirrorlist}.full-upgrade.bak"

  # Freshness gate: rate-test de mirrors é caro (reflector baixa a .db de cada
  # candidato). Mirrors mudam devagar, então pulamos o refresh quando o
  # mirrorlist já foi atualizado há menos de MIRROR_MAX_AGE_DAYS dias — a maioria
  # dos runs nem toca nesta etapa. MIRROR_MAX_AGE_DAYS=0 força sempre rotear.
  local max_age="${MIRROR_MAX_AGE_DAYS:-7}"
  if [[ "$max_age" =~ ^[0-9]+$ ]] && (( max_age > 0 )) && [[ -r "$mirrorlist" ]]; then
    local mtime now
    mtime="$(stat -c %Y "$mirrorlist" 2>/dev/null || echo 0)"
    now="$(date +%s)"
    if mirror_is_fresh "$mtime" "$now" "$max_age"; then
      log "  Mirrorlist atualizado há $(( (now - mtime) / 86400 ))d (< ${max_age}d) — pulando refresh (MIRROR_MAX_AGE_DAYS=${max_age})."
      return 0
    fi
  fi

  if [[ "$tool" == "auto" ]]; then
    if has rate-mirrors; then tool="rate-mirrors"   # mais rápido (Rust, paralelo)
    elif has reflector; then tool="reflector"
    else log "  Nenhuma ferramenta de mirror (reflector/rate-mirrors); pulando."; return 0; fi
  fi

  case "$tool" in
    reflector)
      has reflector || { log "  reflector não instalado."; return 0; }
      run_logged sudo cp -pf "$mirrorlist" "$backup" || return "$RC_WARN"
      log "  Backup do mirrorlist: ${backup}"
      # Flags rápidas: --age 24 descarta mirrors não-sincronizados há >24h (menos
      # candidatos mortos), timeouts curtos (3s) cortam a penalidade de mirror
      # lento (default é 5s), e --number 10 devolve só os 10 mais rápidos.
      # O limite interno deixa tempo para rollback antes do timeout do step (120s).
      if run_logged timeout 90 sudo reflector --protocol https --age 24 --latest 10 --sort rate \
           --connection-timeout 3 --download-timeout 3 --number 10 --save "$mirrorlist"; then
        log "  Mirrors atualizados via reflector (top 10 por rate)."
      else
        log "  Aviso: reflector falhou; restaurando backup válido se possível."
        _restore_mirror_backup "$backup" "$mirrorlist" || STEP_REASON="reflector falhou e backup não pôde ser restaurado"
        return "$RC_WARN"
      fi
      ;;
    rate-mirrors)
      has rate-mirrors || { log "  rate-mirrors não instalado."; return 0; }
      run_logged sudo cp -pf "$mirrorlist" "$backup" || return "$RC_WARN"
      log "  Backup do mirrorlist: ${backup}"
      if rate-mirrors --save "$mirrorlist" arch 2>>"$LOG_FILE"; then
        log "  Mirrors atualizados via rate-mirrors."
      else
        log "  Aviso: rate-mirrors falhou; restaurando backup válido se possível."
        _restore_mirror_backup "$backup" "$mirrorlist" || STEP_REASON="rate-mirrors falhou e backup não pôde ser restaurado"
        return "$RC_WARN"
      fi
      ;;
    *)
      log "  MIRROR_TOOL inválido: ${tool}"; return "$RC_WARN" ;;
  esac
  return 0
}
