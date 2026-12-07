#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  load_libs
  source "${FU_ROOT}/steps.d/71-tokensave.sh"
  LOG_FILE=/dev/null QUIET=0
}

@test "update_tokensave: usa self-updater oficial e confirma versão" {
  local fake="${BATS_TEST_TMPDIR}/tokensave" calls="${BATS_TEST_TMPDIR}/calls"
  printf '#!/usr/bin/env bash\n[[ "$1" == "--version" ]] && { cat "%s/ver"; exit 0; }\n' "$BATS_TEST_TMPDIR" > "$fake"
  chmod +x "$fake"
  echo "tokensave 7.6.0" > "$BATS_TEST_TMPDIR/ver"
  TOKENSAVE_BIN="$fake"
  _retry() { shift; printf '%s\n' "$*" >> "$calls"; echo "tokensave 7.7.0" > "$BATS_TEST_TMPDIR/ver"; return 0; }
  _tokensave_latest_version() { echo 7.7.0; }
  export TOKENSAVE_BIN calls

  run update_tokensave
  [ "$status" -eq 0 ]
  grep -q 'upgrade' "$calls"
  [[ "$output" == *"tokensave 7.6.0"* ]]
}

@test "update_tokensave: falha de rede vira RC_WARN sem apagar binário" {
  local fake="${BATS_TEST_TMPDIR}/tokensave"
  printf '#!/usr/bin/env bash\necho "tokensave 7.6.0"\n' > "$fake"
  chmod +x "$fake"
  TOKENSAVE_BIN="$fake"
  _retry() { return "$RC_WARN"; }
  _tokensave_latest_version() { return 1; }
  export TOKENSAVE_BIN

  run update_tokensave
  [ "$status" -eq "$RC_WARN" ]
  [ -x "$fake" ]
}

# Caso real: o updater Rust consulta o GitHub anonimamente e caía em 403
# (limite de 60/h por IP) mesmo sem update; a pré-checagem autenticada evita
# chamar o updater quando a release instalada já é a última.
@test "update_tokensave: API confirma versão atual => não chama o updater" {
  local fake="${BATS_TEST_TMPDIR}/tokensave" calls="${BATS_TEST_TMPDIR}/calls"
  printf '#!/usr/bin/env bash\necho "tokensave 7.6.0"\n' > "$fake"
  chmod +x "$fake"
  TOKENSAVE_BIN="$fake"
  _retry() { printf 'chamado\n' >> "$calls"; return 0; }
  github_api_get() { printf '%s\n' '{"tag_name":"v7.6.0"}'; }
  export TOKENSAVE_BIN

  run update_tokensave

  [ "$status" -eq 0 ]
  [[ "$output" == *"já na versão mais recente (release 7.6.0)"* ]]
  [ ! -e "$calls" ]
}

@test "update_tokensave: 403 por limite da API vira RC_WARN com motivo próprio" {
  local fake="${BATS_TEST_TMPDIR}/tokensave"
  printf '#!/usr/bin/env bash\necho "tokensave 7.6.0"\n' > "$fake"
  chmod +x "$fake"
  TOKENSAVE_BIN="$fake"
  _retry() { echo 'Error: update error: failed to check for updates — could not reach GitHub (http status: 403)'; return "$RC_WARN"; }
  _tokensave_latest_version() { return 1; }
  export TOKENSAVE_BIN

  update_tokensave >/dev/null && rc=0 || rc=$?
  [ "$rc" -eq "$RC_WARN" ]
  [[ "$STEP_REASON" == *"limite da API"* ]]
}

# Caso real (2026-12-07): a 7.18 não reconhece o instalador de um binário de
# release em ~/.local/bin, imprime a dica de `--standalone` e sai com rc 0. O
# step ficava verde com o TokenSave parado em 7.18.0 e a 7.19.1 publicada.
@test "update_tokensave: instalador não reconhecido => tenta upgrade --standalone" {
  local fake="${BATS_TEST_TMPDIR}/tokensave" calls="${BATS_TEST_TMPDIR}/calls"
  printf '#!/usr/bin/env bash\n[[ "$1" == "--version" ]] && { cat "%s/ver"; exit 0; }\n' "$BATS_TEST_TMPDIR" > "$fake"
  chmod +x "$fake"
  echo "tokensave 7.18.0" > "$BATS_TEST_TMPDIR/ver"
  TOKENSAVE_BIN="$fake"
  _retry() {
    shift; printf '%s\n' "$*" >> "$calls"
    if [[ "$*" == *--standalone* ]]; then
      echo "tokensave 7.19.1" > "$BATS_TEST_TMPDIR/ver"; echo "Successfully upgraded to v7.19.1."
    else
      echo "Installer ownership could not be established. [...] use tokensave upgrade --standalone to verify and replace it"
    fi
    return 0
  }
  _tokensave_latest_version() { echo 7.19.1; }

  run update_tokensave
  [ "$status" -eq 0 ]
  grep -q 'upgrade --standalone$' "$calls"
  [[ "$output" == *"TokenSave após upgrade: tokensave 7.19.1"* ]]
}

@test "update_tokensave: rc 0 mas versão não mudou => RC_WARN, não ok" {
  local fake="${BATS_TEST_TMPDIR}/tokensave"
  printf '#!/usr/bin/env bash\necho "tokensave 7.18.0"\n' > "$fake"
  chmod +x "$fake"
  TOKENSAVE_BIN="$fake"
  _retry() { echo "Installer ownership could not be established. use tokensave upgrade --standalone"; return 0; }
  _tokensave_latest_version() { echo 7.19.1; }

  update_tokensave >/dev/null && rc=0 || rc=$?
  [ "$rc" -eq "$RC_WARN" ]
  [[ "$STEP_REASON" == "tokensave 7.18.0 < 7.19.1"* ]]
}
