#!/usr/bin/env bats
# tests/lang_py.bats — helpers puros de steps/lang_py.sh

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  load_libs
  HEADROOM_USER_UNIT="$BATS_TEST_TMPDIR/no-unit"
  # shellcheck source=/dev/null
  source "${FU_LIB}/steps/lang_py.sh"
}

@test "pip_user_effective_ignore: preserva ignores existentes normalizados" {
  run pip_user_effective_ignore "Foo_Bar chardet" ""
  [ "$status" -eq 0 ]
  [ "$output" = "foo-bar chardet" ]
}

@test "pip_user_effective_ignore: adiciona poetry-core quando Poetry fixa requisito" {
  run pip_user_effective_ignore "chardet" "poetry-core (==2.4.0)"
  [ "$status" -eq 0 ]
  [ "$output" = "chardet poetry-core" ]
}

@test "pip_user_effective_ignore: não duplica poetry-core" {
  run pip_user_effective_ignore "poetry_core chardet" "poetry-core (==2.4.0)"
  [ "$status" -eq 0 ]
  [ "$output" = "poetry-core chardet" ]
}

@test "pip_user_effective_ignore: não adiciona poetry-core sem requisito do Poetry" {
  run pip_user_effective_ignore "chardet" ""
  [ "$status" -eq 0 ]
  [ "$output" = "chardet" ]
}

@test "headroom compat: emite somente flag ausente no help da CLI" {
  local unit help
  unit='ExecStart=/usr/bin/headroom proxy --port 8787 --flag-removida'
  help=$'Options:\n  --port INTEGER\n  --memory'
  run headroom_unit_unsupported_flags "$unit" "$help"
  [ "$status" -eq 0 ]
  [ "$output" = "--flag-removida" ]
}

@test "headroom compat: unit compatível não emite nada" {
  local unit help
  unit='ExecStart=/usr/bin/headroom proxy --port 8787 --memory'
  help=$'Options:\n  --port INTEGER\n  --memory'
  run headroom_unit_unsupported_flags "$unit" "$help"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

# ── update_* (caminhos com mocks) ─────────────────────────────────────────────
@test "update_pipx: nada a atualizar => propaga rc" {
  log() { :; }; log_raw() { :; }
  pipx() { echo "No packages upgraded"; return 0; }
  run update_pipx
  [ "$status" -eq 0 ]
}

@test "update_pipx: pacotes atualizados => rc 0" {
  log() { :; }; log_raw() { :; }; remediation() { :; }
  pipx() { printf 'upgrading foo...\nfoo 1.0 -> 2.0\n'; return 0; }
  run update_pipx
  [ "$status" -eq 0 ]
}

# Regressão: o aviso vinha junto de "No packages upgraded" e o step retornava
# antes de checá-lo, então o poetry 2.4.1 do pip --user seguia no PATH enquanto
# o venv do pipx já estava no 2.5.1, sem nenhum aviso.
@test "update_pipx: link sombreado com nada a atualizar vira TODO" {
  log() { :; }; log_raw() { :; }; remediation() { :; }
  pipx() {
    printf 'upgrading poetry...\n⚠️  File exists at /home/u/.local/bin/poetry and points to /home/u/.local/bin/poetry, not /home/u/.local/share/pipx/venvs/poetry/bin/poetry. Not modifying.\nNo packages upgraded\n'
  }
  local rc
  set +e
  update_pipx >/dev/null
  rc=$?
  set -e
  [ "$rc" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *"/home/u/.local/bin/poetry"* ]]
}

@test "update_uv_self: propaga rc do uv" {
  uv() { echo "updated"; return 0; }
  run update_uv_self
  [ "$status" -eq 0 ]
}

@test "update_uv_python: sem versões gerenciadas => 0" {
  log() { :; }
  uv() { :; }   # lista vazia
  run update_uv_python
  [ "$status" -eq 0 ]
}

@test "update_uv_tools: nenhuma tool instalada => 0" {
  log() { :; }
  uv() { echo "No tools installed"; return 1; }
  run update_uv_tools
  [ "$status" -eq 0 ]
}

@test "update_uv_tools: sucesso => 0" {
  log() { :; }
  uv() { echo "upgraded"; return 0; }
  run update_uv_tools
  [ "$status" -eq 0 ]
}

@test "uv_tools_broken_env: só causas que o --force resolve" {
  out=$'Updated a\nerror: Failed to upgrade pymobiledevice3\n  cause: `pymobiledevice3` is missing a valid environment; run ...\nerror: Failed to upgrade foo\n  cause: `foo` is not installed; run ...\nerror: Failed to upgrade bar\n  cause: network unreachable'
  run uv_tools_broken_env "$out"
  [ "$status" -eq 0 ]
  [ "$output" = $'foo\npymobiledevice3' ]
}

@test "update_uv_tools: venv quebrado é reinstalado e o step fecha ok" {
  log() { :; }; log_stream() { cat >/dev/null; }; run_logged() { "$@"; }
  check_headroom_unit_compat() { return 0; }; uv_tools_held_back() { :; }
  uv_tool_receipt_python() { :; }
  uv() {
    case "$1 $2" in
      "tool upgrade") printf 'error: Failed to upgrade pmd\n  cause: `pmd` is missing a valid environment\n'; return 2 ;;
      "tool install") [[ "$3" == --force && "$4" == pmd ]] ;;
    esac
  }
  run update_uv_tools
  [ "$status" -eq 0 ]
}

@test "update_uv_tools: reinstalação que falha vira todo com o nome" {
  log() { :; }; log_stream() { cat >/dev/null; }; run_logged() { "$@"; }; remediation() { :; }
  check_headroom_unit_compat() { return 0; }; uv_tools_held_back() { :; }
  uv_tool_receipt_python() { :; }
  uv() {
    case "$1 $2" in
      "tool upgrade") printf 'error: Failed to upgrade pmd\n  cause: `pmd` is not installed\n'; return 2 ;;
      *) return 1 ;;
    esac
  }
  update_uv_tools >/dev/null 2>&1 && rc=0 || rc=$?
  [ "$rc" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *pmd* ]]
}

@test "update_uv_tools: erro que não é venv quebrado continua fail, com motivo" {
  log() { :; }; log_stream() { cat >/dev/null; }
  uv() { printf 'error: Failed to fetch index\n'; return 2; }
  update_uv_tools >/dev/null 2>&1 && rc=0 || rc=$?
  [ "$rc" -eq 2 ]
  [[ "$STEP_REASON" == *"Failed to fetch index"* ]]
}

@test "Headroom upstream local fechado vira pendência sem testar destino externo" {
  run headroom_local_upstream_unavailable 'ExecStart=headroom proxy --openai-api-url http://127.0.0.1:0 --anthropic-api-url https://api.anthropic.com'
  [ "$status" -eq 0 ]
  [ "$output" = '--openai-api-url: destino local indisponível' ]
}
