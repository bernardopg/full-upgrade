#!/usr/bin/env bats
# tests/dux_qt_runtime.bats — step "Recompilar dux-qt-runtime após update do Qt".
# O runtime usa APIs privadas do Qt: depois de um update de qt6-base,
# qt6-declarative ou qt6-wayland ele precisa ser recompilado, e no AUR a versão
# do pacote não muda, então o update normal nunca o recompila. O banco local do
# pacman é um diretório falso; pacman, paru e dms são funções. Nada compila,
# nada toca a rede nem o sistema.

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  load_libs
  # shellcheck source=/dev/null
  source "${FU_LIB}/steps/pacman.sh"
  log() { printf '%s\n' "$*"; }
  log_stream() { cat; }
  remediation() { printf 'REMEDIACAO: %s\n' "$*"; }
  run_network_cmd() { "$@"; }
  STEP_REASON=""
  export PACMAN_LOCAL_DB="$BATS_TEST_TMPDIR/local"
  mkdir -p "$PACMAN_LOCAL_DB"
  RT_PKG=dux-qt-runtime FOREIGN="dux-qt-runtime"
  pacman() {
    case "$1" in
      -Qoq) printf '%s\n' "$RT_PKG" ;;
      -Qmq) printf '%s\n' $FOREIGN ;;
    esac
  }
  detect_aur_helper() { printf 'paru'; }
  paru() {
    echo "paru $*" >>"$BATS_TEST_TMPDIR/calls"
    [ "${PARU_RC:-0}" -eq 0 ] && [ -z "${PARU_NOBUMP:-}" ] && _pkg "$RT_PKG" 0.4.86-1 2000
    return "${PARU_RC:-0}"
  }
  has() { [[ "$1" == dms ]]; }
  dms() { echo "dms $*" >>"$BATS_TEST_TMPDIR/calls"; return "${DMS_RC:-0}"; }
  timeout() { shift; "$@"; }
}

# _pkg nome versão installdate
_pkg() {
  rm -rf "$PACMAN_LOCAL_DB/$1"-[0-9]*
  mkdir -p "$PACMAN_LOCAL_DB/$1-$2"
  printf '%%NAME%%\n%s\n\n%%VERSION%%\n%s\n\n%%INSTALLDATE%%\n%s\n' "$1" "$2" "$3" >"$PACMAN_LOCAL_DB/$1-$2/desc"
}

@test "pacman_local_installdate: data do pacote exato, não de prefixo parecido" {
  _pkg qt6-base 6.12.1-2 100
  _pkg qt6-base-doc 6.12.1-1 999
  [ "$(pacman_local_installdate qt6-base)" = 100 ]
  run pacman_local_installdate qt6-wayland
  [ "$status" -ne 0 ]
}

@test "dux_qt_runtime_stale_qt_pkgs: lista só o Qt instalado depois do runtime" {
  _pkg dux-qt-runtime 0.4.86-1 500
  _pkg qt6-base 6.12.2-1 600
  _pkg qt6-declarative 6.12.1-1 400
  run dux_qt_runtime_stale_qt_pkgs dux-qt-runtime
  [ "$output" = qt6-base ]
  _pkg qt6-base 6.12.2-1 450
  run dux_qt_runtime_stale_qt_pkgs dux-qt-runtime
  [ -z "$output" ]
}

@test "rebuild: runtime em dia não chama o helper" {
  _pkg dux-qt-runtime 0.4.86-1 500
  _pkg qt6-base 6.12.1-2 400
  run rebuild_dux_qt_runtime_after_qt
  [ "$status" -eq 0 ]
  [[ "$output" == *"já compilado contra o Qt instalado"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/calls" ]
}

@test "rebuild: Qt mais novo recompila com paru --rebuild e confere dms qs --version" {
  _pkg dux-qt-runtime 0.4.86-1 500
  _pkg qt6-wayland 6.12.2-1 900
  run rebuild_dux_qt_runtime_after_qt
  [ "$status" -eq 0 ]
  grep -qx "paru -S --rebuild --noconfirm --skipreview dux-qt-runtime" "$BATS_TEST_TMPDIR/calls"
  grep -qx "dms qs --version" "$BATS_TEST_TMPDIR/calls"
  [[ "$output" == *"dms carrega a biblioteca nova"* ]]
}

@test "rebuild: falha do helper vira fail; rebuild que não reinstala também" {
  _pkg dux-qt-runtime 0.4.86-1 500
  _pkg qt6-base 6.12.2-1 900
  PARU_RC=1 rebuild_dux_qt_runtime_after_qt >/dev/null || status=$?
  [ "${status:-0}" -eq 1 ]
  [[ "$STEP_REASON" == *"rebuild contra o Qt novo falhou (rc=1)"* ]]
  status=0
  PARU_NOBUMP=1 rebuild_dux_qt_runtime_after_qt >/dev/null || status=$?
  [ "$status" -eq 1 ]
  [[ "$STEP_REASON" == *"segue mais velha que qt6-base"* ]]
}

@test "rebuild: sem rede vira warn; biblioteca que não carrega vira fail" {
  _pkg dux-qt-runtime 0.4.86-1 500
  _pkg qt6-base 6.12.2-1 900
  PARU_RC="$RC_WARN" rebuild_dux_qt_runtime_after_qt >/dev/null || status=$?
  [ "${status:-0}" -eq "$RC_WARN" ]
  status=0
  DMS_RC=1 rebuild_dux_qt_runtime_after_qt >/dev/null || status=$?
  [ "$status" -eq 1 ]
  [[ "$STEP_REASON" == *"'dms qs --version' não carrega"* ]]
}

@test "rebuild: variante -bin vira todo; pacote oficial e sem pacote ficam ok" {
  RT_PKG=dux-qt-runtime-bin FOREIGN=dux-qt-runtime-bin
  _pkg dux-qt-runtime-bin 0.4.86-1 500
  _pkg qt6-base 6.12.2-1 900
  rebuild_dux_qt_runtime_after_qt >/dev/null || status=$?
  [ "${status:-0}" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *"pré-compilado para outro Qt"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/calls" ]
  RT_PKG=dux-qt-runtime FOREIGN=""
  run rebuild_dux_qt_runtime_after_qt
  [ "$status" -eq 0 ]
  [[ "$output" == *"vem de repositório oficial"* ]]
  RT_PKG=""
  run rebuild_dux_qt_runtime_after_qt
  [ "$status" -eq 0 ]
  [[ "$output" == *"não instalado por pacote"* ]]
}

@test "rebuild: sem helper AUR vira todo com makepkg" {
  _pkg dux-qt-runtime 0.4.86-1 500
  _pkg qt6-base 6.12.2-1 900
  detect_aur_helper() { return 1; }
  run rebuild_dux_qt_runtime_after_qt
  [ "$status" -eq "$RC_TODO" ]
  [[ "$output" == *"REMEDIACAO: makepkg -si"* ]]
}
