#!/usr/bin/env bats
# tests/pacman_cleanup.bats — regressões de cleanup de órfãos

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  load_libs
  # shellcheck source=/dev/null
  source "${FU_LIB}/steps/pacman.sh"; source "${FU_LIB}/steps/cleanup.sh"
  ASSUME_YES=1
  ORPHAN_CALLS_FILE="$BATS_TEST_TMPDIR/orphan_calls"
  printf '0' >"$ORPHAN_CALLS_FILE"
  RUN_LOGGED_FILE="$BATS_TEST_TMPDIR/run_logged_calls"
  : >"$RUN_LOGGED_FILE"
  export ORPHAN_CALLS_FILE RUN_LOGGED_FILE
  eval 'run_logged() { printf "%s\n" "$*" >>"$RUN_LOGGED_FILE"; return 0; }'
  eval 'log() { :; }'
  # Isola do host: um pacman rodando de verdade não pode mudar o resultado.
  eval 'pacman_db_is_locked() { return 1; }'
}

pacman() {
  if [[ "$1" == "-Qdtq" ]]; then
    local calls
    calls="$(<"$ORPHAN_CALLS_FILE")"
    calls=$(( calls + 1 ))
    printf '%s' "$calls" >"$ORPHAN_CALLS_FILE"
    case "$calls" in
      1) printf 'pkg-a\n' ;;
      2) printf 'pkg-b\n' ;;
      *) return 0 ;;
    esac
    return 0
  fi
  return 1
}

run_logged() {
  RUN_LOGGED_CALLS+="$*"$'\n'
  return 0
}

log() { :; }

@test "cleanup_orphans: repete até não surgirem novos órfãos" {
  cleanup_orphans

  calls="$(<"$ORPHAN_CALLS_FILE")"
  logged="$(<"$RUN_LOGGED_FILE")"
  [ "$calls" -eq 3 ]
  [[ "$logged" == *"sudo pacman -Rns --noconfirm -- pkg-a"* ]]
  [[ "$logged" == *"sudo pacman -Rns --noconfirm -- pkg-b"* ]]
}

@test "cleanup_orphans: base bloqueada vira RC_WARN sem chamar pacman -Rns" {
  pacman_db_is_locked() { return 0; }
  STEP_REASON=""
  cleanup_orphans || status=$?

  [ "${status:-0}" -eq "$RC_WARN" ]
  [[ "$STEP_REASON" == *db.lck* ]]
  [ ! -s "$RUN_LOGGED_FILE" ]
}

@test "pacman_release_stale_lock: sem gerenciador rodando remove o lock via sudo -n" {
  local db="$BATS_TEST_TMPDIR/db"
  mkdir -p "$db"; : >"$db/db.lck"
  pacman-conf() { printf '%s/\n' "$db"; }
  pgrep() { return 1; }
  sudo() { [[ "$1" == -n ]] && shift; "$@"; }
  pacman_release_stale_lock

  [ ! -e "$db/db.lck" ]
}

@test "pacman_release_stale_lock: gerenciador ainda rodando mantém o lock" {
  local db="$BATS_TEST_TMPDIR/db"
  mkdir -p "$db"; : >"$db/db.lck"
  pacman-conf() { printf '%s/\n' "$db"; }
  pgrep() { return 0; }
  sleep() { :; }
  sudo() { echo "sudo não deveria rodar" >&2; return 9; }
  pacman_release_stale_lock

  [ -e "$db/db.lck" ]
}

# Base local fake: diretório por pacote com o desc no formato do pacman.
_fake_localdb() {
  PACMAN_LOCAL_DB="$BATS_TEST_TMPDIR/local"
  local entry name base
  for entry in "$@"; do
    name="${entry%%:*}"; base="${entry#*:}"
    mkdir -p "$PACMAN_LOCAL_DB/${name}-1-1"
    printf '%%NAME%%\n%s\n\n%%VERSION%%\n1-1\n\n%%BASE%%\n%s\n\n' \
      "$name" "$base" >"$PACMAN_LOCAL_DB/${name}-1-1/desc"
  done
  export PACMAN_LOCAL_DB
}

# pacman -Qi com a descrição que o makepkg dá ao pacote -debug.
_fake_qi() {
  local p
  for p in "$@"; do
    [[ "$p" == -- ]] && continue
    case "$p" in
      ruby-debug) printf 'Name            : ruby-debug\nDescription     : Debugging functionality for Ruby\n\n' ;;
      *-debug) printf 'Name            : %s\nDescription     : Detached debugging symbols for %s\n\n' "$p" "${p%-debug}" ;;
    esac
  done
}

@test "orphan_debug_packages_to_keep: mantém -debug cujo pkgbase segue instalado" {
  _fake_localdb bitter-browser:bitter-browser bitter-browser-debug:bitter-browser \
    python-foo:foo foo-debug:foo ruby:ruby ruby-debug:ruby-debug
  pacman() { [[ "$1" == -Qi ]] && { shift; _fake_qi "$@"; }; }
  run orphan_debug_packages_to_keep bitter-browser-debug foo-debug gone-debug ruby-debug cli11
  [ "$status" -eq 0 ]
  # foo-debug: pacote dividido (pkgname python-foo, pkgbase foo).
  # gone-debug: base desinstalado. ruby-debug: não é pacote de símbolos.
  [ "$output" = $'bitter-browser-debug\nfoo-debug' ]
}

@test "orphan_debug_packages_to_keep: ORPHAN_KEEP_DEBUG=0 não mantém nada" {
  _fake_localdb bitter-browser:bitter-browser
  pacman() { [[ "$1" == -Qi ]] && { shift; _fake_qi "$@"; }; }
  ORPHAN_KEEP_DEBUG=0 run orphan_debug_packages_to_keep bitter-browser-debug
  [ -z "$output" ]
}

@test "cleanup_orphans: não remove -debug de pacote instalado nem acusa órfão remanescente" {
  _fake_localdb bitter-browser:bitter-browser
  pacman() {
    case "$1" in
      -Qdtq) printf 'bitter-browser-debug\ncli11\n' ;;
      -Qi) shift; _fake_qi "$@" ;;
    esac
  }
  # Depois de remover cli11, só o -debug mantido continua em -Qdtq.
  run_logged() {
    printf '%s\n' "$*" >>"$RUN_LOGGED_FILE"
    pacman() { case "$1" in -Qdtq) printf 'bitter-browser-debug\n' ;; -Qi) shift; _fake_qi "$@" ;; esac; }
  }
  status=0
  cleanup_orphans || status=$?
  [ "$status" -eq 0 ]
  logged="$(<"$RUN_LOGGED_FILE")"
  [ "$logged" = "sudo pacman -Rns --noconfirm -- cli11" ]
}
