#!/usr/bin/env bash
# lib/steps/preflight.sh — pré-flight obrigatório do run: lock de execução,
# espaço livre em disco e archlinux-keyring. Snapshot pré-upgrade mora em
# backup.sh e mirrors em pacman.sh (Série T4).
# Sourced por full-upgrade.sh. Não executar direto.
# shellcheck shell=bash
# shellcheck disable=SC2034  # STEP_REASON é global cross-module (lida em core.sh)

# ── Lockfile: impede instâncias concorrentes do próprio script ──────────────────
# Usa flock num descritor dedicado. O lock é liberado no EXIT (trap em sudo.sh chama
# release_run_lock). Evita corrida de pacman db entre dois `full-upgrade` simultâneos.
FU_LOCK_FILE=""
FU_LOCK_FD=""
FU_LOCK_HELD=0

acquire_run_lock() {
  local lock_dir="${XDG_RUNTIME_DIR:-/tmp}"
  FU_LOCK_FILE="${lock_dir}/full-upgrade.lock"
  # Abre FD 9 no lockfile (RW sem truncar: 9> apagaria o pid da instância
  # dona antes mesmo de tentar o flock) e tenta lock não-bloqueante.
  # ATENÇÃO: o FD precisa viver no shell PAI — este step deve ter timeout=0
  # no catálogo, senão run_step roda em subshell e o lock morre com ele.
  exec 9<>"$FU_LOCK_FILE" 2>/dev/null || {
    log "  Não foi possível abrir lockfile (${FU_LOCK_FILE}); seguindo sem lock."
    return 0
  }
  FU_LOCK_FD=9
  # Espera curta, não -n: o probe do tray (tray_is_full_upgrade_running) toma
  # este mesmo lock por instantes para testar se há run ativo, e um run que
  # começasse nesse instante desistia como "outra instância em execução".
  if ! flock -w 2 9; then
    local holder
    holder="$(cat "$FU_LOCK_FILE" 2>/dev/null || true)"
    holder="${holder//[^0-9]/}"
    log "  Outra instância de full-upgrade já está em execução${holder:+ (pid ${holder})}."
    STEP_REASON="outra instância em execução${holder:+ (pid ${holder})}"
    return "$RC_TODO"
  fi
  FU_LOCK_HELD=1
  # Já com o lock: agora sim pode truncar e gravar o próprio pid.
  printf '%s\n' "$$" >"$FU_LOCK_FILE"
  log "  Lock adquirido: ${FU_LOCK_FILE}"
  if (( ${DRY_RUN:-0} == 0 )) && [[ -r "${TRAY_STATE_FILE:-}" ]] && declare -F tray_check_now >/dev/null; then
    tray_check_now cached >/dev/null 2>&1 || true
  fi
  return 0
}


release_run_lock() {
  local was_held="${FU_LOCK_HELD:-0}"
  [[ -n "$FU_LOCK_FD" ]] || return 0
  flock -u 9 2>/dev/null || true
  exec 9>&- 2>/dev/null || true
  # Só remove o lockfile se ESTA instância segurava o lock; uma instância que
  # falhou em adquirir não pode apagar o arquivo da dona (uma terceira
  # instância recriaria o path com inode novo e conseguiria o flock).
  if (( FU_LOCK_HELD )) && [[ -n "$FU_LOCK_FILE" ]]; then
    rm -f "$FU_LOCK_FILE" 2>/dev/null || true
  fi
  FU_LOCK_FD=""
  FU_LOCK_HELD=0
  if (( was_held && ${DRY_RUN:-0} == 0 )) && [[ -r "${TRAY_STATE_FILE:-}" ]] && declare -F tray_check_now >/dev/null; then
    tray_check_now cached >/dev/null 2>&1 || true
  fi
}


# ── Pré-flight: espaço em disco ────────────────────────────────────────────────
preflight_disk_space() {
  local status=0 min_gib="${MIN_FREE_GIB:-2}"
  # Threshold por mount: / usa MIN_FREE_GIB; /boot (ESP) é pequeno, usa MIN_BOOT_FREE_MIB.
  local min_boot_mib="${MIN_BOOT_FREE_MIB:-200}"
  local mp avail_mib thresh_mib
  for mp in / /boot; do
    [[ -d "$mp" ]] || continue
    findmnt -no TARGET "$mp" >/dev/null 2>&1 || continue
    avail_mib="$(df -BM --output=avail "$mp" 2>/dev/null | awk 'NR==2{gsub(/M/,"");print $1}')"
    [[ -n "$avail_mib" ]] || continue
    if [[ "$mp" == "/boot" ]]; then
      thresh_mib="$min_boot_mib"
    else
      thresh_mib=$(( min_gib * 1024 ))
    fi
    if (( avail_mib < thresh_mib )); then
      log "  ${C_RED}Espaço baixo em ${mp}: $(fmt_mib "$avail_mib") livre (< $(fmt_mib "$thresh_mib")).${C_RESET}"
      status="$RC_WARN"
    else
      log "  ${mp}: $(fmt_mib "$avail_mib") livre (OK)."
    fi
  done

  return "$status"
}


# Helper puro: pontos de montagem que o fstab monta leitura-escrita mas que
# estão read-only agora — o kernel remonta `ro` sozinho depois de erro de I/O
# (btrfs "forced readonly", ext4 errors=remount-ro). Entradas: texto de
# `findmnt -rn -o TARGET,OPTIONS` (montado agora) e de
# `findmnt --fstab -rn -o TARGET,OPTIONS`. Um `ro` declarado no fstab é
# intencional e não entra. Saída: um ponto por linha.
mounts_forced_readonly() {
  local current="$1" fstab="$2"
  awk '
    # kcov-excl-start (programa embutido, não é Bash)
    function has_ro(opts,   n, i, a) {
      n = split(opts, a, ",")
      for (i = 1; i <= n; i++) if (a[i] == "ro") return 1
      return 0
    }
    FNR == NR { if (NF >= 2 && !has_ro($2)) want[$1] = 1; next }
    NF >= 2 && ($1 in want) && has_ro($2) && !seen[$1]++ { print $1 }
    # kcov-excl-stop
  ' <(printf '%s\n' "$fstab") <(printf '%s\n' "$current")
}

# ── Pré-flight: sistemas de arquivos ───────────────────────────────────────────
# Um disco que caiu para read-only não falha num step só: caches de npm, cargo,
# uv e pnpm que moram nele quebram em cascata, e um diretório dele no PATH faz
# `timeout <cmd>` sair com 126. O run inteiro vira dezenas de warns/fails sem
# causa visível. Este step nomeia a causa logo no início.
preflight_filesystems() {
  local status=0 ro_mounts mp d
  if has findmnt; then
    ro_mounts="$(mounts_forced_readonly \
      "$(findmnt -rn -o TARGET,OPTIONS 2>/dev/null)" \
      "$(findmnt --fstab -rn -o TARGET,OPTIONS 2>/dev/null)")"
    if [[ $ro_mounts == *[![:space:]]* ]]; then
      while IFS= read -r mp; do
        [[ -n "$mp" ]] || continue
        log "  ${C_RED}${mp}: montado read-only, mas o fstab pede leitura-escrita (o kernel remonta ro após erro de I/O).${C_RESET}"
      done <<<"$ro_mounts"
      log "  Remediação: veja a causa em 'sudo dmesg | grep -iE \"I/O error|forced readonly\"';"
      log "  feche quem usa o ponto ('sudo fuser -vm <ponto>') e remonte: 'sudo umount <ponto> && sudo mount <ponto>'."
      log "  Erro de escrita por timeout em disco USB costuma ser porta, cabo ou hub: ligue direto numa porta USB-C."
      STEP_REASON="read-only forçado pelo kernel: $(tr '\n' ' ' <<<"$ro_mounts" | sed 's/ *$//')"
      status="$RC_TODO"
    else
      log "  Nenhum sistema de arquivos do fstab foi forçado para read-only."
    fi
  fi

  if (( ${#PATH_UNREADABLE_DIRS[@]} )); then
    for d in "${PATH_UNREADABLE_DIRS[@]}"; do
      log "  ${C_YELLOW}PATH: ${d} ilegível (erro de I/O); removido do PATH deste run.${C_RESET}"
    done
    if (( status == 0 )); then
      STEP_REASON="${#PATH_UNREADABLE_DIRS[@]} diretório(s) do PATH ilegível(is); removido(s) deste run"
      status="$RC_WARN"
    fi
  fi
  return "$status"
}


update_archlinux_keyring() {
  if ! has pacman; then
    log "  pacman ausente; archlinux-keyring pulado."
    return 0
  fi
  if (( ! SUDO_READY )); then
    log "  archlinux-keyring: pulado (sudo indisponível)."
    return 0
  fi

  # archlinux-keyring antes do upgrade grande (evita falhas de assinatura).
  if pacman_db_is_locked; then
    STEP_REASON="banco do pacman bloqueado; aguarde o gerenciador em execução"
    log "  Aviso: ${STEP_REASON}. Nenhum lock foi removido."
    return "$RC_WARN"
  fi
  log "  Atualizando archlinux-keyring..."
  if run_logged sudo pacman -Sy --needed --noconfirm archlinux-keyring; then
    log "  archlinux-keyring atualizado."
    return 0
  fi

  if pacman_db_is_locked; then
    STEP_REASON="banco do pacman bloqueado durante atualização do keyring"
    log "  Aviso: ${STEP_REASON}; não tentando novamente via cache."
    return "$RC_WARN"
  fi

  # Fallback: pacman -Sy é atômico — se um repo terceiro (warpdotdev, etc.)
  # estiver lento/indisponível, o rc≠0 descarta TODO o sync mesmo que core/extra
  # já tenham sido baixados com sucesso. Tentar sem -y reusa o DB local que
  # acabou de ser parcialmente atualizado; --needed pula se já está na versão
  # mais recente. Não atrapalha: o -Syu do step principal sincroniza depois.
  log "  Sync do DB falhou; tentando instalar o keyring via DB em cache..."
  if run_logged sudo pacman -S --needed --noconfirm archlinux-keyring; then
    log "  archlinux-keyring OK (via DB em cache)."
    return 0
  fi

  log "  Aviso: falha ao atualizar archlinux-keyring (seguindo)."
  return "$RC_WARN"
}
