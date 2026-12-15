#!/usr/bin/env bats
# tests/homelab_backup.bats — backup_timeshift_homelab com sudo/sftp/findmnt
# stubados: pré-requisitos, homelab fora do ar, classificação dos erros ao abrir
# o repositório, envio pelo núcleo compartilhado com a nuvem (caminho fixo),
# retenção por calendário, prune espaçado, restic check periódico, exit 3,
# escalonamento de backup atrasado e o sftp.command que devolve o ssh ao
# usuário. Nada é montado nem enviado de verdade.

load test_helper
load stub_helper

setup() {
  load_libs
  source "${FU_LIB}/steps/cloud_backup.sh"
  BDEV="$(find /dev -maxdepth 1 -type b -print -quit)"
  [ -n "$BDEV" ]
  stub_path_init
  LOG_FILE=/dev/null QUIET=0 STEP_REASON=""
  export HOMELAB_BACKUP=1 HOME="$BATS_TEST_TMPDIR/home" BDEV XDG_STATE_HOME="$BATS_TEST_TMPDIR/state"
  mkdir -p "$HOME"
  export HOMELAB_BACKUP_REPOSITORY="sftp:homelab-lan:/srv/nas/backups/pc-timeshift"
  export HOMELAB_BACKUP_PASSWORD_FILE="$BATS_TEST_TMPDIR/pass"
  echo segredo > "$HOMELAB_BACKUP_PASSWORD_FILE"
}

_ready() {
  stub restic 0 ""; stub timeshift 0 ""
  stub sftp "${SFTP_RC:-0}" ""
  stub_script findmnt 'case "$*" in *FSTYPE*) echo btrfs ;; *SOURCE*) echo "$BDEV[/@]" ;; esac'
  stub mountpoint 1 ""
  stub_script sudo 'exit 0'
  timeshift_cloud_latest_name() { printf '2026-12-11_22-52-00'; }
  timeshift_cloud_snapshot_state() { return 0; }
  _homelab_backup_restic() {
    printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/restic"
    case "$1" in
      cat) [ -n "${CAT_ERR:-}" ] && printf '%s\n' "$CAT_ERR" >&2; return "${CAT_RC:-0}" ;;
      backup) printf '%s\n' '{"message_type":"summary","files_new":1,"files_changed":0,"files_unmodified":9,"data_added":10,"total_bytes_processed":10,"total_duration":1}'; return "${BACKUP_RC:-0}" ;;
      forget) printf 'keep 3 snapshots:\nremove 1 snapshots:\n'; return "${FORGET_RC:-0}" ;;
      check) printf 'no errors were found\n'; return "${CHECK_RC:-0}" ;;
    esac
  }
}

_restic_calls() { cat "$BATS_TEST_TMPDIR/restic" 2>/dev/null; }

@test "homelab_backup_sftp_host: alias, user@host e formatos sem host ssh" {
  run homelab_backup_sftp_host "sftp:homelab-lan:/srv/x"
  [ "$status" -eq 0 ]; [ "$output" = "homelab-lan" ]
  run homelab_backup_sftp_host "sftp:bitter@192.168.15.4:/srv/x"
  [ "$output" = "bitter@192.168.15.4" ]
  run homelab_backup_sftp_host "sftp://host:22//srv/x"
  [ "$status" -eq 1 ]
  run homelab_backup_sftp_host "rest:http://host:8000/"
  [ "$status" -eq 1 ]
}

@test "homelab: desligado é no-op; dependências, Btrfs e config viram todo" {
  HOMELAB_BACKUP=0 run backup_timeshift_homelab
  [ "$status" -eq 0 ]
  run backup_timeshift_homelab
  [ "$status" -eq "$RC_TODO" ]
  [[ "$output" == *"requer: restic, timeshift"* ]]
  _ready
  stub findmnt 0 "ext4"
  run backup_timeshift_homelab
  [ "$status" -eq "$RC_TODO" ]
  _ready
  HOMELAB_BACKUP_REPOSITORY="" run backup_timeshift_homelab
  [ "$status" -eq "$RC_TODO" ]
  [[ "$output" == *"Configure HOMELAB_BACKUP_REPOSITORY"* ]]
  : > "$HOMELAB_BACKUP_PASSWORD_FILE"
  run backup_timeshift_homelab
  [ "$status" -eq "$RC_TODO" ]
}

# Alcance pelo sftp, não por `ssh HOST true`: uma chave restrita a
# internal-sftp recusa comandos e o teste antigo daria o servidor como fora.
@test "homelab: servidor fora do ar é warn pelo sftp e não monta nada" {
  SFTP_RC=255 _ready
  backup_timeshift_homelab >/dev/null || status=$?
  [ "${status:-0}" -eq "$RC_WARN" ]
  [ "$STEP_REASON" = "homelab inacessível (homelab-lan)" ]
  stub_calls sftp | grep -q -- "-b /dev/null homelab-lan"
  [ ! -e "$BATS_TEST_TMPDIR/restic" ]
}

@test "homelab: erros ao abrir o repositório são classificados pela causa" {
  _ready
  CAT_RC=10 CAT_ERR="Fatal: repository does not exist: unable to open config file" run backup_timeshift_homelab
  [ "$status" -eq "$RC_TODO" ]
  [[ "$output" == *"repository does not exist"* ]]
  [[ "$output" == *"restic -r"* && "$output" == *"init"* ]]
  CAT_RC=12 CAT_ERR="Fatal: wrong password or no key found" backup_timeshift_homelab >/dev/null || status=$?
  [ "$status" -eq "$RC_TODO" ]
  [ "$STEP_REASON" = "a senha de HOMELAB_BACKUP_PASSWORD_FILE não abre o repositório" ]
  unset status
  CAT_RC=1 CAT_ERR="bitter@host: Permission denied (publickey)." backup_timeshift_homelab >/dev/null || status=$?
  [ "$status" -eq "$RC_TODO" ]
  [ "$STEP_REASON" = "SSH recusou o acesso ao repositório do homelab" ]
  unset status
  CAT_RC=1 CAT_ERR="Fatal: unable to open repository: unexpected EOF" backup_timeshift_homelab >/dev/null || status=$?
  [ "$status" -eq "$RC_WARN" ]
  [ "$STEP_REASON" = "repositório Restic do homelab inacessível" ]
  ! _restic_calls | grep -q '^backup'
}

# O restic só pula arquivo inalterado no mesmo caminho do snapshot anterior. O
# layout antigo enviava .../snapshots/<NOME>/@, e cada envio relia 365 GiB.
@test "homelab: envia @ e @home montados em caminho fixo, independente do snapshot" {
  _ready
  run backup_timeshift_homelab
  [ "$status" -eq 0 ]
  _restic_calls | grep '^backup' | grep -q -- "--tag 2026-12-11_22-52-00 /run/full-upgrade-timeshift-homelab/@ /run/full-upgrade-timeshift-homelab/@home$"
  ! _restic_calls | grep '^backup' | grep -q "snapshots/"
  stub_calls sudo | grep -q "mount -o ro,subvolid=5 -- .* /run/full-upgrade-timeshift-homelab/top"
  stub_calls sudo | grep -q "mount -o ro,subvol=/timeshift-btrfs/snapshots/2026-12-11_22-52-00/@ -- .* /run/full-upgrade-timeshift-homelab/@$"
  stub_calls sudo | grep -q "mount -o ro,subvol=/timeshift-btrfs/snapshots/2026-12-11_22-52-00/@home -- .* /run/full-upgrade-timeshift-homelab/@home$"
  # Desmonta na ordem inversa: subvolumes antes do top-level.
  [ "$(stub_calls sudo | grep -n '^-n umount' | head -1 | grep -c '@home')" -eq 1 ]
  # O log quebra linhas longas na largura do terminal; compara sem a quebra.
  local flat; flat="$(tr -s '\n ' '  ' <<<"$output")"
  [[ "$flat" == *"ao repositório criptografado no homelab (homelab-lan)"* ]]
  [[ "$flat" == *"(HOMELAB_BACKUP_PROGRESS_INTERVAL)"* ]]
}

@test "homelab: falha ao montar um subvolume é warn e não envia" {
  _ready
  stub_script sudo 'case "$*" in *subvol=/timeshift*@home*) exit 32 ;; esac; exit 0'
  backup_timeshift_homelab >/dev/null || status=$?
  [ "${status:-0}" -eq "$RC_WARN" ]
  [ "$STEP_REASON" = "falha ao montar @home do snapshot 2026-12-11_22-52-00" ]
  ! _restic_calls | grep -q '^backup'
}

@test "homelab: retenção por calendário, resumo de uma linha, check e carimbos" {
  _ready
  local now; now="$(date +%s)"
  HOMELAB_BACKUP_KEEP=4 run backup_timeshift_homelab
  [ "$status" -eq 0 ]
  [[ "$output" == *"armazenado no homelab (homelab-lan) via Restic"* ]]
  [[ "$output" == *"manter as 4 últimas versões, 7 diárias, 4 semanais, 6 mensais"* ]]
  [[ "$output" == *"Retenção: 3 versão(ões) mantida(s), 1 removida(s); prune feito."* ]]
  [[ "$output" != *"keep 3 snapshots"* ]]
  _restic_calls | grep -q -- "^forget --tag full-upgrade-timeshift --group-by  --keep-last 4 --keep-daily 7 --keep-weekly 4 --keep-monthly 6 --prune$"
  _restic_calls | grep -q -- "^check --read-data-subset=5%$"
  [[ "$output" == *"Repositório íntegro"* ]]
  local st="$XDG_STATE_HOME/full-upgrade"
  [ -s "$st/homelab-backup-last-ok" ] && [ -s "$st/homelab-backup-last-prune" ] && [ -s "$st/homelab-backup-last-check" ]
  # O carimbo do envio guarda o início, não o fim.
  [ "$(cat "$st/homelab-backup-last-ok")" -ge "$now" ]
  run homelab_backup_cooldown_active
  [ "$status" -eq 0 ]
  [[ "$output" == *"cooldown"* ]]
  [ ! -e "$XDG_STATE_HOME/full-upgrade/timeshift-cloud-last-ok" ]
}

@test "homelab: prune e check espaçados; calendário 0 desliga a regra" {
  _ready
  HOMELAB_BACKUP_KEEP_WEEKLY=0 HOMELAB_BACKUP_KEEP_MONTHLY=0 backup_timeshift_homelab >/dev/null
  : > "$BATS_TEST_TMPDIR/restic"
  HOMELAB_BACKUP_KEEP_WEEKLY=0 HOMELAB_BACKUP_KEEP_MONTHLY=0 backup_timeshift_homelab >/dev/null
  _restic_calls | grep -q -- "^forget --tag full-upgrade-timeshift --group-by  --keep-last 7 --keep-daily 7$"
  ! _restic_calls | grep -q '^check'
  : > "$BATS_TEST_TMPDIR/restic"
  HOMELAB_BACKUP_PRUNE_DAYS=0 backup_timeshift_homelab >/dev/null
  _restic_calls | grep -q -- "--prune$"
}

@test "homelab: check com erro vira todo; lock ocupado, warn; 0 desliga" {
  _ready
  CHECK_RC=1 run backup_timeshift_homelab
  [ "$status" -eq "$RC_TODO" ]
  [[ "$output" == *"check --read-data"* ]]
  [ ! -e "$XDG_STATE_HOME/full-upgrade/homelab-backup-last-check" ]
  CHECK_RC=11 backup_timeshift_homelab >/dev/null || status=$?
  [ "$status" -eq "$RC_WARN" ]
  : > "$BATS_TEST_TMPDIR/restic"
  HOMELAB_BACKUP_CHECK_DAYS=0 backup_timeshift_homelab >/dev/null
  ! _restic_calls | grep -q '^check'
}

@test "homelab: falha no upload é warn e não grava carimbo" {
  _ready
  BACKUP_RC=1 backup_timeshift_homelab >/dev/null || status=$?
  [ "${status:-0}" -eq "$RC_WARN" ]
  [ ! -e "$XDG_STATE_HOME/full-upgrade/homelab-backup-last-ok" ]
  ! _restic_calls | grep -q '^forget'
}

# Exit 3: snapshot criado com arquivos ilegíveis. Reenviar não resolve, então o
# envio conta para o cooldown, mas a retenção espera um snapshot completo.
@test "homelab: exit 3 do restic grava carimbo, vira warn e pula a retenção" {
  _ready
  BACKUP_RC=3 backup_timeshift_homelab >/dev/null || status=$?
  [ "${status:-0}" -eq "$RC_WARN" ]
  [ "$STEP_REASON" = "snapshot 2026-12-11_22-52-00 enviado com arquivos ilegíveis" ]
  [ -s "$XDG_STATE_HOME/full-upgrade/homelab-backup-last-ok" ]
  ! _restic_calls | grep -q '^forget'
}

@test "homelab: servidor fora há mais de HOMELAB_BACKUP_STALE_DAYS vira todo" {
  SFTP_RC=255 _ready
  local st="$XDG_STATE_HOME/full-upgrade"
  mkdir -p "$st"
  printf '%s\n' "$(( $(date +%s) - 2 * 86400 ))" > "$st/homelab-backup-last-ok"
  backup_timeshift_homelab >/dev/null || status=$?
  [ "$status" -eq "$RC_WARN" ]
  [ "$STEP_REASON" = "homelab inacessível (homelab-lan); último envio há 2d" ]
  unset status
  printf '%s\n' "$(( $(date +%s) - 10 * 86400 ))" > "$st/homelab-backup-last-ok"
  run backup_timeshift_homelab
  [ "$status" -eq "$RC_TODO" ]
  [[ "$output" == *"acima de 7d (HOMELAB_BACKUP_STALE_DAYS)"* ]]
  HOMELAB_BACKUP_STALE_DAYS=0 backup_timeshift_homelab >/dev/null || status=$?
  [ "$status" -eq "$RC_WARN" ]
}

@test "_homelab_backup_restic: restic como root, ssh do sftp como o usuário" {
  stub_script sudo 'printf "%s\n" "$@" > "$STUB_LOG.args"'
  _homelab_backup_restic snapshots
  grep -qx -- "-n" "$STUB_LOG.args"
  grep -qx "RESTIC_PASSWORD_FILE=$HOMELAB_BACKUP_PASSWORD_FILE" "$STUB_LOG.args"
  grep -qx "sftp.command=runuser -u $(id -un) -- ssh -o BatchMode=yes -o ServerAliveInterval=30 homelab-lan -s sftp" "$STUB_LOG.args"
}
