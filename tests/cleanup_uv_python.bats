#!/usr/bin/env bats
# tests/cleanup_uv_python.bats — step "Limpar Pythons do uv superados".
# `uv python upgrade` deixa cada patch antigo para trás (20 intérpretes / 2 GB
# medidos em 2026-12-17). O step só desinstala patch com outro mais novo do
# mesmo minor, nunca o alvo de um link de minor nem patch citado em pyvenv.cfg.
# O uv é um script falso; nada toca ~/.local/share/uv.

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  load_libs
  # shellcheck source=/dev/null
  source "${FU_LIB}/steps/cleanup.sh"
  log() { printf '%s\n' "$*"; }
  log_stream() { cat; }
  run_logged() { "$@"; }
  STEP_REASON=""
  PYDIR="$BATS_TEST_TMPDIR/uv/python"
  TOOLDIR="$BATS_TEST_TMPDIR/uv/tools"
  export UV_PYTHON_SCAN_DIRS="$BATS_TEST_TMPDIR/dev"
  export XDG_DATA_HOME="$BATS_TEST_TMPDIR/data"
  mkdir -p "$PYDIR" "$TOOLDIR" "$UV_PYTHON_SCAN_DIRS"
  local k
  for k in cpython-3.13.16-linux-x86_64-gnu cpython-3.13.17-linux-x86_64-gnu \
           cpython-3.13.18-linux-x86_64-gnu cpython-3.12.16-linux-x86_64-gnu; do
    mkdir -p "$PYDIR/$k/bin"
  done
  ln -s "$PYDIR/cpython-3.13.18-linux-x86_64-gnu" "$PYDIR/cpython-3.13-linux-x86_64-gnu"
  ln -s "$PYDIR/cpython-3.12.16-linux-x86_64-gnu" "$PYDIR/cpython-3.12-linux-x86_64-gnu"
  cat >"$BATS_TEST_TMPDIR/list.json" <<JSON
[{"key":"cpython-3.13.18-linux-x86_64-gnu","path":"$PYDIR/cpython-3.13-linux-x86_64-gnu/bin/python3.13"},
 {"key":"cpython-3.13.17-linux-x86_64-gnu","path":"$PYDIR/cpython-3.13.17-linux-x86_64-gnu/bin/python3.13"},
 {"key":"cpython-3.13.16-linux-x86_64-gnu","path":"$PYDIR/cpython-3.13.16-linux-x86_64-gnu/bin/python3.13"},
 {"key":"cpython-3.12.16-linux-x86_64-gnu","path":"$PYDIR/cpython-3.12-linux-x86_64-gnu/bin/python3.12"},
 {"key":"cpython-3.14.10-linux-x86_64-gnu","path":"/usr/bin/python3.14"}]
JSON
  uv() {
    case "$1 $2" in
      "python list") cat "$BATS_TEST_TMPDIR/list.json" ;;
      "python dir") echo "$PYDIR" ;;
      "tool dir") echo "$TOOLDIR" ;;
      "python uninstall") shift 2; echo "uninstall $*" >>"$BATS_TEST_TMPDIR/calls"; return "${UV_UNINSTALL_RC:-0}" ;;
    esac
  }
}

@test "uv_python_superseded_keys: só patches com outro mais novo da mesma linha" {
  local json
  json='[{"key":"cpython-3.13.9-linux-x86_64-gnu","path":"/u/uv/python/a"},
         {"key":"cpython-3.13.10-linux-x86_64-gnu","path":"/u/uv/python/b"},
         {"key":"cpython-3.13.8+freethreaded-linux-x86_64-gnu","path":"/u/uv/python/c"},
         {"key":"cpython-3.13.10+freethreaded-linux-x86_64-gnu","path":"/u/uv/python/d"},
         {"key":"cpython-3.15.0rc1-linux-x86_64-gnu","path":"/u/uv/python/e"},
         {"key":"cpython-3.15.0-linux-x86_64-gnu","path":"/u/uv/python/f"},
         {"key":"cpython-3.12.1-linux-aarch64-gnu","path":"/u/uv/python/g"},
         {"key":"cpython-3.12.2-linux-x86_64-gnu","path":"/u/uv/python/h"},
         {"key":"cpython-3.11.1-linux-x86_64-gnu","path":"/usr/bin/python3.11"},
         {"key":"cpython-3.11.2-linux-x86_64-gnu","path":"/u/uv/python/i"}]'
  run uv_python_superseded_keys "$json"
  [ "$status" -eq 0 ]
  # 3.13.9 < 3.13.10 numericamente; freethreaded é outra linha; rc e outra
  # plataforma não contam; Python do sistema (/usr/bin) nunca entra.
  [ "$output" = "$(printf 'cpython-3.13.8+freethreaded-linux-x86_64-gnu\ncpython-3.13.9-linux-x86_64-gnu')" ]
}

@test "cleanup_uv_python_superseded: remove os patches velhos sem uso" {
  run cleanup_uv_python_superseded
  [ "$status" -eq 0 ]
  grep -qx "uninstall cpython-3.13.16-linux-x86_64-gnu cpython-3.13.17-linux-x86_64-gnu" "$BATS_TEST_TMPDIR/calls"
}

@test "cleanup_uv_python_superseded: patch citado em pyvenv.cfg ou alvo de link fica" {
  mkdir -p "$UV_PYTHON_SCAN_DIRS/proj/.venv"
  echo "home = $PYDIR/cpython-3.13.16-linux-x86_64-gnu/bin" >"$UV_PYTHON_SCAN_DIRS/proj/.venv/pyvenv.cfg"
  ln -s "$PYDIR/cpython-3.13.17-linux-x86_64-gnu" "$PYDIR/cpython-3.13-pin"
  run cleanup_uv_python_superseded
  [ "$status" -eq 0 ]
  [[ "$output" == *"cpython-3.13.16-linux-x86_64-gnu (usado por venv)"* ]]
  [[ "$output" == *"cpython-3.13.17-linux-x86_64-gnu (alvo de link)"* ]]
  [[ "$output" == *"Nenhum Python do uv superado sem uso"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/calls" ]
}

@test "cleanup_uv_python_superseded: venv em node_modules não segura o patch" {
  mkdir -p "$UV_PYTHON_SCAN_DIRS/app/node_modules/x/.venv"
  echo "home = $PYDIR/cpython-3.13.16-linux-x86_64-gnu/bin" >"$UV_PYTHON_SCAN_DIRS/app/node_modules/x/.venv/pyvenv.cfg"
  run cleanup_uv_python_superseded
  grep -q "cpython-3.13.16-linux-x86_64-gnu" "$BATS_TEST_TMPDIR/calls"
}

@test "cleanup_uv_python_superseded: nada superado, uninstall falho e list falho" {
  echo '[{"key":"cpython-3.13.18-linux-x86_64-gnu","path":"/x/uv/python/y"}]' >"$BATS_TEST_TMPDIR/list.json"
  run cleanup_uv_python_superseded
  [ "$status" -eq 0 ]
  [[ "$output" == *"Nenhum Python do uv superado por patch mais novo"* ]]
  setup
  UV_UNINSTALL_RC=1 cleanup_uv_python_superseded >/dev/null || status=$?
  [ "${status:-0}" -eq "$RC_WARN" ]
  [ "$STEP_REASON" = "uv python uninstall falhou; veja o log" ]
  : >"$BATS_TEST_TMPDIR/list.json"
  status=0
  cleanup_uv_python_superseded >/dev/null || status=$?
  [ "$status" -eq "$RC_WARN" ]
  [ "$STEP_REASON" = "uv python list falhou; nada removido" ]
}
