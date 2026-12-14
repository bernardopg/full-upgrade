#!/usr/bin/env bats
# tests/config_surfaces.bats — toda chave de config_known_keys aparece em todas
# as superfícies onde o usuário a encontra: `--config` (show_config),
# `--config-example` (print_config_example), o config.example do repositório,
# docs/configuration.md e o `--config-tui` (tui_param_catalog). Uma chave nova
# registrada só em config.sh passava despercebida: existia, mas o usuário não
# tinha como descobri-la nem editá-la. FULL_UPGRADE_SKIP fica fora do catálogo
# de parâmetros do TUI de propósito: é a tela Steps que o edita.

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  load_libs
  export HOME="${BATS_TEST_TMPDIR}/home" XDG_CONFIG_HOME="${BATS_TEST_TMPDIR}/xdg"
  mkdir -p "$HOME" "$XDG_CONFIG_HOME"
  # shellcheck source=/dev/null
  source "${FU_LIB}/config.sh"
  # shellcheck source=/dev/null
  source "${FU_LIB}/tui.sh"
  # Diretório de config vazio: sem config.example do usuário, que
  # print_config_example preferiria ao embutido.
  FU_CONFIG_DIR="${BATS_TEST_TMPDIR}/fu-config"
  mkdir -p "$FU_CONFIG_DIR"
}

_missing_in() {
  local surface="$1" text="$2" key bad=""
  while IFS= read -r key; do
    [[ -n "$key" ]] || continue
    case "$surface" in
      tui) [[ "$key" == FULL_UPGRADE_SKIP ]] && continue
           grep -qx -- "$key" <<<"$text" || bad+=" $key" ;;
      example) grep -qE "^#?[[:space:]]*${key}=" <<<"$text" || bad+=" $key" ;;
      show) grep -qE "(^|[^A-Z0-9_])${key}([^A-Z0-9_]|$)" <<<"$text" || bad+=" $key" ;;
      docs) grep -qF -- "\`${key}\`" <<<"$text" || bad+=" $key" ;;
    esac
  done < <(config_known_keys)
  printf '%s' "$bad"
}

@test "config: toda chave conhecida aparece no --config" {
  local missing
  missing="$(_missing_in show "$(show_config 2>/dev/null)")"
  [ -z "$missing" ] || { echo "fora do --config:${missing}"; false; }
}

@test "config: toda chave conhecida aparece no --config-example" {
  local missing
  missing="$(_missing_in example "$(print_config_example 2>/dev/null)")"
  [ -z "$missing" ] || { echo "fora do --config-example:${missing}"; false; }
}

@test "config: toda chave conhecida aparece no config.example do repositório" {
  local missing
  missing="$(_missing_in example "$(cat "${FU_ROOT}/config.example")")"
  [ -z "$missing" ] || { echo "fora do config.example:${missing}"; false; }
}

@test "config: toda chave conhecida está documentada em docs/configuration.md" {
  local missing
  missing="$(_missing_in docs "$(cat "${FU_ROOT}/docs/configuration.md")")"
  [ -z "$missing" ] || { echo "fora de docs/configuration.md:${missing}"; false; }
}

@test "config: toda chave conhecida (menos FULL_UPGRADE_SKIP) é editável no --config-tui" {
  local missing
  missing="$(_missing_in tui "$(tui_param_catalog | cut -d'|' -f1)")"
  [ -z "$missing" ] || { echo "fora do --config-tui:${missing}"; false; }
}

@test "config: enums do --config-tui do T3 Code têm as opções que o step entende" {
  local line
  line="$(tui_param_catalog | grep '^T3CODE_CHANNEL|')"
  [[ "$line" == "T3CODE_CHANNEL|enum|auto,nightly,stable,preview|"* ]]
  line="$(tui_param_catalog | grep '^T3CODE_SERVICE_RESTART|')"
  [[ "$line" == "T3CODE_SERVICE_RESTART|enum|auto,always,never|"* ]]
}
