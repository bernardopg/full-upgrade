#!/usr/bin/env bats
# tests/goose.bats — step "Atualizar goose": só chama `goose update` (que baixa
# ~200 MB) quando a release estável do GitHub é mais nova que a local, passa
# CONFIGURE=false (sem `goose configure` interativo) e confere a versão depois.
# O goose é um script falso em $BATS_TEST_TMPDIR; nada toca rede nem ~/.local/bin.

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  load_libs
  # shellcheck source=/dev/null
  source "${FU_LIB}/steps/manual_apps.sh"
  # shellcheck source=/dev/null
  source "${FU_LIB}/steps/ai.sh"
  log() { printf '%s\n' "$*"; }
  log_stream() { cat; }
  run_network_cmd() { "$@"; }
  STEP_REASON=""
  GBIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$GBIN"
  echo "1.63.0" >"$BATS_TEST_TMPDIR/ver"
  cat >"$GBIN/goose" <<SH
#!/usr/bin/env bash
case "\$1" in
  --version) echo " \$(cat "$BATS_TEST_TMPDIR/ver")" ;;
  update)
    echo "update CONFIGURE=\${CONFIGURE:-} BIN_DIR=\${GOOSE_BIN_DIR:-}" >>"$BATS_TEST_TMPDIR/calls"
    [ -n "\${GOOSE_NEWVER:-}" ] && echo "\$GOOSE_NEWVER" >"$BATS_TEST_TMPDIR/ver"
    exit "\${GOOSE_UPDATE_RC:-0}" ;;
esac
SH
  chmod +x "$GBIN/goose"
  manual_bin_path() { printf '%s\n' "$GBIN/goose"; }
}

@test "goose_parse_version: tira o espaço inicial e ignora texto extra" {
  [ "$(goose_parse_version " 1.63.0")" = 1.63.0 ]
  [ "$(goose_parse_version "goose 1.64.0 (abc)")" = 1.64.0 ]
  [ -z "$(goose_parse_version "erro")" ]
}

@test "update_goose: já na última não chama o updater" {
  github_latest_release_version() { echo 1.63.0; }
  run update_goose
  [ "$status" -eq 0 ]
  [[ "$output" == *"já está na versão mais recente (1.63.0)"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/calls" ]
}

@test "update_goose: atrasado roda update com CONFIGURE=false no diretório do binário" {
  github_latest_release_version() { echo 1.64.0; }
  GOOSE_NEWVER=1.64.0 run update_goose
  [ "$status" -eq 0 ]
  [[ "$output" == *"goose atualizado para 1.64.0"* ]]
  grep -qx "update CONFIGURE=false BIN_DIR=$GBIN" "$BATS_TEST_TMPDIR/calls"
}

@test "update_goose: GitHub indisponível vira warn sem chamar o updater" {
  github_latest_release_version() { return 1; }
  update_goose >/dev/null || status=$?
  [ "${status:-0}" -eq "$RC_WARN" ]
  [ "$STEP_REASON" = "goose: release mais recente indisponível" ]
  [ ! -e "$BATS_TEST_TMPDIR/calls" ]
}

@test "update_goose: updater falho e update que não muda a versão viram warn" {
  github_latest_release_version() { echo 1.64.0; }
  GOOSE_UPDATE_RC=1 update_goose >/dev/null || status=$?
  [ "${status:-0}" -eq "$RC_WARN" ]
  [ "$STEP_REASON" = "goose: update falhou (rc=1)" ]
  status=0
  update_goose >/dev/null || status=$?
  [ "$status" -eq "$RC_WARN" ]
  [ "$STEP_REASON" = "goose: update rodou mas a versão segue 1.63.0 (esperado 1.64.0)" ]
}

@test "update_goose: versão local ilegível vira warn sem update" {
  echo "lixo" >"$BATS_TEST_TMPDIR/ver"
  github_latest_release_version() { echo 1.64.0; }
  update_goose >/dev/null || status=$?
  [ "${status:-0}" -eq "$RC_WARN" ]
  [ ! -e "$BATS_TEST_TMPDIR/calls" ]
}
