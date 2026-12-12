#!/usr/bin/env bats
# tests/homelab_backup.bats — backup_timeshift_homelab com sudo/ssh/findmnt
# stubados: pré-requisitos, homelab fora do ar, repositório não inicializado,
# envio pelo núcleo compartilhado com a nuvem, cooldown e o sftp.command que
# devolve o ssh ao usuário. Nada é montado nem enviado de verdade.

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
  stub ssh "${SSH_RC:-0}" ""
  stub_script findmnt 'case "$*" in *FSTYPE*) echo btrfs ;; *SOURCE*) echo "$BDEV[/@]" ;; esac'
  stub mountpoint 1 ""
  stub_script sudo 'exit 0'
  timeshift_cloud_latest_name() { printf '2026-12-11_22-52-00'; }
  timeshift_cloud_snapshot_state() { return 0; }
  _homelab_backup_restic() {
    printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/restic"
    case "$1" in
      cat) return "${CAT_RC:-0}" ;;
      backup) printf '%s\n' '{"message_type":"summary","files_new":1,"files_changed":0,"data_added":10,"total_bytes_processed":10,"total_duration":1}'; return "${BACKUP_RC:-0}" ;;
      forget) return "${FORGET_RC:-0}" ;;
    esac
  }
}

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

@test "homelab: servidor fora do ar é warn e não monta nada" {
  SSH_RC=255 _ready
  backup_timeshift_homelab >/dev/null || status=$?
  [ "${status:-0}" -eq "$RC_WARN" ]
  [ "$STEP_REASON" = "homelab inacessível (homelab-lan)" ]
  [ ! -e "$BATS_TEST_TMPDIR/restic" ]
}

@test "homelab: repositório não inicializado vira todo com o restic init" {
  _ready
  CAT_RC=1 run backup_timeshift_homelab
  [ "$status" -eq "$RC_TODO" ]
  [[ "$output" == *"restic -r"* && "$output" == *"init"* ]]
  ! grep -q '^backup' "$BATS_TEST_TMPDIR/restic"
}

@test "homelab: envio, retenção com HOMELAB_BACKUP_KEEP e carimbo do cooldown" {
  _ready
  HOMELAB_BACKUP_KEEP=4 run backup_timeshift_homelab
  [ "$status" -eq 0 ]
  [[ "$output" == *"armazenado no homelab (homelab-lan) via Restic"* ]]
  grep -q -- "forget --tag full-upgrade-timeshift --group-by  --keep-last 4 --prune" "$BATS_TEST_TMPDIR/restic"
  [ -s "$XDG_STATE_HOME/full-upgrade/homelab-backup-last-ok" ]
  run homelab_backup_cooldown_active
  [ "$status" -eq 0 ]
  [[ "$output" == *"cooldown"* ]]
  # O carimbo do homelab não toca o da nuvem.
  [ ! -e "$XDG_STATE_HOME/full-upgrade/timeshift-cloud-last-ok" ]
}

@test "homelab: falha no upload é warn e não grava carimbo" {
  _ready
  BACKUP_RC=1 backup_timeshift_homelab >/dev/null || status=$?
  [ "${status:-0}" -eq "$RC_WARN" ]
  [ ! -e "$XDG_STATE_HOME/full-upgrade/homelab-backup-last-ok" ]
}

@test "_homelab_backup_restic: restic como root, ssh do sftp como o usuário" {
  stub_script sudo 'printf "%s\n" "$@" > "$STUB_LOG.args"'
  _homelab_backup_restic snapshots
  grep -qx -- "-n" "$STUB_LOG.args"
  grep -qx "RESTIC_PASSWORD_FILE=$HOMELAB_BACKUP_PASSWORD_FILE" "$STUB_LOG.args"
  grep -qx "sftp.command=runuser -u $(id -un) -- ssh -o BatchMode=yes -o ServerAliveInterval=30 homelab-lan -s sftp" "$STUB_LOG.args"
}
