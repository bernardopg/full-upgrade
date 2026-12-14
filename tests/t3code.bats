#!/usr/bin/env bats
# tests/t3code.bats — steps.d/72-t3code.sh (update_t3code) com PATH isolado:
# helpers puros (versão, canal, release, patch do PKGBUILD, estado do
# `t3 update`), leitura do estado (pacote, CLI, serviço, agentes, cgroup), o
# app desktop (conferência do AUR e reconstrução local do t3code-bin) e o
# serviço (política de reinício). pacman, makepkg, git, sudo, systemctl e a
# CLI t3 são stubs: nada é baixado, construído ou instalado de verdade.

load test_helper
load stub_helper

NIGHTLY_OLD="v0.1.17-nightly.20261213.6171"
NIGHTLY_NEW="v0.1.17-nightly.20261214.6183"
SUM_NEW="69b1222f2ceede2e6c2332a295d8c1b64cf102e4efe217b2f0084d9a70e86640"
SUM_OLD="25fcb7c46ea8968144376fc6443b6ea0b3d8df6707f6cf909023daf93fc124a5"
SUM_STABLE="a2ac3008b3335247ec097d3e09d08caf43ce7187fd40f46f930f0d4e4313c8de"
SUM_ARM="17eda2f958a6047c02588de0152d10be31683d3eca0ef39c10c1e4d49e48f554"

setup() {
  load_libs
  source "${FU_LIB}/steps/pacman.sh"
  source "${FU_ROOT}/steps.d/72-t3code.sh"
  stub_path_init
  LOG_FILE=/dev/null QUIET=0 STEP_REASON="" SUDO_READY=1
  export HOME="${BATS_TEST_TMPDIR}/home" TMPDIR="${BATS_TEST_TMPDIR}/tmp"
  mkdir -p "$HOME" "$TMPDIR"
  export T3CODE_SERVICE_HOME="${HOME}/.t3" T3CODE_CGROUP_FILE="${BATS_TEST_TMPDIR}/cgroup"
  echo "0::/user.slice/user-1000.slice/user@1000.service/app.slice/foot.scope" > "$T3CODE_CGROUP_FILE"
  unset T3CODE_CHANNEL T3CODE_SERVICE_RESTART T3CODE_DESKTOP_REBUILD T3CODE_BIN
  RELEASES="$(_releases_json)"
  export RELEASES
  # Depois do load_libs, que define o github_api_get real.
  github_api_get() { [[ -n "${RELEASES_FAIL:-}" ]] && return 22; printf '%s\n' "$RELEASES"; }
}

_releases_json() {
  cat <<EOF
[
  {"tag_name":"v0.1.18-preview.1","draft":true,"prerelease":true,"assets":[]},
  {"tag_name":"${NIGHTLY_NEW}","draft":false,"prerelease":true,"assets":[
    {"name":"T3-Code-Nightly-x86_64.AppImage","digest":"sha256:${SUM_NEW}"},
    {"name":"T3-Code-Nightly-arm64.AppImage","digest":"sha256:${SUM_ARM}"}]},
  {"tag_name":"v0.1.17-preview.2","draft":false,"prerelease":true,"assets":[
    {"name":"T3-Code-x86_64.AppImage","digest":"sha256:${SUM_STABLE}"}]},
  {"tag_name":"${NIGHTLY_OLD}","draft":false,"prerelease":true,"assets":[
    {"name":"T3-Code-0.1.17-nightly.20261213.6171-x86_64.AppImage","digest":"sha256:${SUM_OLD}"},
    {"name":"T3-Code-Nightly-x86_64.AppImage","digest":"sha256:${SUM_NEW}"}]},
  {"tag_name":"v0.1.16","draft":false,"prerelease":false,"assets":[
    {"name":"T3-Code-x86_64.AppImage","digest":"sha256:${SUM_STABLE}"},
    {"name":"T3-Code-arm64.AppImage"}]}
]
EOF
}

# Receita do AUR t3code-bin no formato atual (2026-12).
_pkgbuild() {
  cat > "$1" <<'EOF'
pkgname=t3code-bin
pkgver=0.1.16
pkgrel=1
_appimage="T3-Code-${pkgver}-${CARCH/aarch64/arm64}.AppImage"
_asset_x86_64="T3-Code-x86_64.AppImage"
_asset_aarch64="T3-Code-arm64.AppImage"
source=("${pkgname}-${pkgver}-LICENSE::https://raw.githubusercontent.com/pingdotgg/t3code/v${pkgver}/LICENSE")
sha256sums=('935d8f2af0c703f9c39517ee57cc4930b19d02d533be930b63f0e82f93614b43') # upstream license
source_x86_64=("T3-Code-${pkgver}-x86_64.AppImage::https://github.com/pingdotgg/t3code/releases/download/v${pkgver}/$_asset_x86_64")
sha256sums_x86_64=('a2ac3008b3335247ec097d3e09d08caf43ce7187fd40f46f930f0d4e4313c8de')
source_aarch64=("T3-Code-${pkgver}-arm64.AppImage::https://github.com/pingdotgg/t3code/releases/download/v${pkgver}/$_asset_aarch64")
sha256sums_aarch64=('359f990bff8c9560baaadcc883c2c5524d2c5014b376744044b4dce0b3c3c7f9')
EOF
}

# pacman -Q devolve "<pkg> <versão>" para o pacote em $PKG_NAME.
_stub_pacman() {
  stub_script pacman '
case "$1" in
  -Q) [[ "$2" == "${PKG_NAME:-none}" ]] && { echo "$2 ${PKG_VER}"; exit 0; }; exit 1 ;;
  -U) exit "${PACMAN_U_RC:-0}" ;;
esac
exit 0'
  export PKG_NAME="${1:-none}" PKG_VER="${2:-}"
}

# Serviço instalado em $T3CODE_SERVICE_HOME com a versão $1 e unit conhecida;
# TASKS = processos na slice dos agentes.
_service() {
  mkdir -p "${T3CODE_SERVICE_HOME}/runtime" "${T3CODE_SERVICE_HOME}/bin"
  printf '{"protocol":4,"activeVersion":"%s"}\n' "$1" > "${T3CODE_SERVICE_HOME}/runtime/service-state.json"
  stub_script systemctl '
case "$*" in
  *"cat t3code.service"*) exit "${UNIT_RC:-0}" ;;
  *TasksCurrent*) echo "${TASKS:-0}" ;;
esac
exit 0'
}

# CLI t3 falsa: registra os argumentos, imprime $T3_OUT e, com --yes e
# $T3_NEW, troca a versão ativa do serviço.
_cli() {
  cat > "${T3CODE_SERVICE_HOME}/bin/t3" <<'EOF'
#!/usr/bin/env bash
printf '%s|T3CODE_HOME=%s\n' "$*" "$T3CODE_HOME" >> "${BATS_TEST_TMPDIR}/t3-calls"
printf '%s\n' "${T3_OUT:-}"
if [[ " $* " == *" --yes "* && -n "${T3_NEW:-}" ]]; then
  printf '{"activeVersion":"%s"}\n' "$T3_NEW" > "${T3CODE_HOME}/runtime/service-state.json"
fi
exit "${T3_RC:-0}"
EOF
  chmod +x "${T3CODE_SERVICE_HOME}/bin/t3"
}

# ── Versão e canal ────────────────────────────────────────────────────────────

@test "t3code_version_norm: tag, pkgver do pacman, underscore do AUR, epoch e estável" {
  [ "$(t3code_version_norm v0.1.17-nightly.20261214.6183)" = "0.1.17.20261214.6183" ]
  [ "$(t3code_version_norm 0.1.17.nightly.20261214.6183-1)" = "0.1.17.20261214.6183" ]
  [ "$(t3code_version_norm 0.1.17_nightly.20261214.6183-2)" = "0.1.17.20261214.6183" ]
  [ "$(t3code_version_norm 1:0.1.16-2)" = "0.1.16" ]
  [ "$(t3code_version_norm v0.1.16)" = "0.1.16" ]
  [ "$(t3code_version_norm 0.1.18-preview.3)" = "0.1.18.3" ]
}

@test "t3code_is_outdated: compara a build da nightly, não só a base" {
  t3code_is_outdated 0.1.17.nightly.20261213.6171-1 "$NIGHTLY_NEW"
  ! t3code_is_outdated 0.1.17.nightly.20261214.6183-1 "$NIGHTLY_NEW"
  ! t3code_is_outdated "$NIGHTLY_NEW" "$NIGHTLY_OLD"
  ! t3code_is_outdated "" "$NIGHTLY_NEW"
  ! t3code_is_outdated "$NIGHTLY_NEW" ""
}

@test "t3code_is_nightly" {
  t3code_is_nightly 0.1.17.nightly.20261214.6183-1
  ! t3code_is_nightly 0.1.16-1
}

@test "t3code_resolve_channel: explícito vence; auto segue a versão instalada" {
  T3CODE_CHANNEL=stable run t3code_resolve_channel 0.1.17.nightly.1-1
  [ "$output" = stable ]
  T3CODE_CHANNEL=preview run t3code_resolve_channel
  [ "$output" = preview ]
  run t3code_resolve_channel 0.1.16-1 0.1.17-nightly.20261214.6183
  [ "$output" = nightly ]
  run t3code_resolve_channel "" 0.1.18-preview.3
  [ "$output" = preview ]
  run t3code_resolve_channel 0.1.16-1 ""
  [ "$output" = stable ]
  T3CODE_CHANNEL=lixo run t3code_resolve_channel 0.1.17.nightly.1-1
  [ "$output" = nightly ]
}

# ── Releases ──────────────────────────────────────────────────────────────────

@test "t3code_pick_release_tag: mais nova por canal, sem rascunho" {
  [ "$(t3code_pick_release_tag nightly <<<"$RELEASES")" = "$NIGHTLY_NEW" ]
  [ "$(t3code_pick_release_tag stable <<<"$RELEASES")" = "v0.1.16" ]
  [ "$(t3code_pick_release_tag preview <<<"$RELEASES")" = "v0.1.17-preview.2" ]
  [ -z "$(t3code_pick_release_tag nightly <<<'[]')" ]
  [ -z "$(t3code_pick_release_tag nightly <<<'lixo')" ]
}

@test "t3code_release_asset: AppImage sem versão no nome (nightly atual)" {
  run t3code_release_asset "$NIGHTLY_NEW" x86_64 <<<"$RELEASES"
  [ "$status" -eq 0 ]
  [ "$output" = "T3-Code-Nightly-x86_64.AppImage ${SUM_NEW}" ]
}

@test "t3code_release_asset: nome versionado (nightly antiga) tem precedência" {
  run t3code_release_asset "$NIGHTLY_OLD" x86_64 <<<"$RELEASES"
  [ "$output" = "T3-Code-0.1.17-nightly.20261213.6171-x86_64.AppImage ${SUM_OLD}" ]
}

@test "t3code_release_asset: estável, arm64 e arquitetura desconhecida" {
  run t3code_release_asset v0.1.16 x86_64 <<<"$RELEASES"
  [ "$output" = "T3-Code-x86_64.AppImage ${SUM_STABLE}" ]
  run t3code_release_asset "$NIGHTLY_NEW" aarch64 <<<"$RELEASES"
  [ "$output" = "T3-Code-Nightly-arm64.AppImage ${SUM_ARM}" ]
  run t3code_release_asset "$NIGHTLY_NEW" riscv64 <<<"$RELEASES"
  [ "$status" -eq 1 ]
}

@test "t3code_release_asset: asset sem sha256 publicado é recusado" {
  run t3code_release_asset v0.1.16 aarch64 <<<"$RELEASES"
  [ "$status" -ne 0 ]
  [ -z "$output" ]
}

# ── Patch do PKGBUILD ─────────────────────────────────────────────────────────

@test "t3code_patch_pkgbuild: aponta a receita para a nightly com o checksum" {
  local f="${BATS_TEST_TMPDIR}/PKGBUILD"
  _pkgbuild "$f"
  run t3code_patch_pkgbuild "$f" 0.1.17-nightly.20261214.6183 T3-Code-Nightly-x86_64.AppImage "$SUM_NEW" x86_64
  [ "$status" -eq 0 ]
  grep -qx 'pkgver=0.1.17.nightly.20261214.6183' "$f"
  grep -qx 'pkgrel=1' "$f"
  grep -qx "_upstream_version='0.1.17-nightly.20261214.6183'" "$f"
  grep -qx "_asset='T3-Code-Nightly-x86_64.AppImage'" "$f"
  grep -q 'releases/download/v${_upstream_version}/${_asset}")' "$f"
  grep -q 't3code/v${_upstream_version}/LICENSE' "$f"
  grep -qx "sha256sums_x86_64=('${SUM_NEW}')" "$f"
  grep -q "^sha256sums=('SKIP')" "$f"
  # A outra arquitetura fica intocada.
  grep -q '/$_asset_aarch64")' "$f"
}

@test "t3code_patch_pkgbuild: pkgrel diferente de 1 volta a 1 e ainda injeta as variáveis" {
  local f="${BATS_TEST_TMPDIR}/PKGBUILD"
  _pkgbuild "$f"
  sed -i 's/^pkgrel=1/pkgrel=3/' "$f"
  t3code_patch_pkgbuild "$f" 0.1.17-nightly.20261214.6183 T3-Code-Nightly-x86_64.AppImage "$SUM_NEW"
  grep -qx 'pkgrel=1' "$f"
  grep -qx "_upstream_version='0.1.17-nightly.20261214.6183'" "$f"
}

@test "t3code_patch_pkgbuild: aarch64/arm64 troca a linha da arquitetura certa" {
  local f="${BATS_TEST_TMPDIR}/PKGBUILD"
  _pkgbuild "$f"
  t3code_patch_pkgbuild "$f" 0.1.17-nightly.20261214.6183 T3-Code-Nightly-arm64.AppImage "$SUM_ARM" arm64
  grep -qx "sha256sums_aarch64=('${SUM_ARM}')" "$f"
  grep -qx "sha256sums_x86_64=('${SUM_STABLE}')" "$f"
}

@test "t3code_patch_pkgbuild: formato desconhecido, checksum inválido ou arquivo ausente => rc 1" {
  local f="${BATS_TEST_TMPDIR}/PKGBUILD"
  printf 'pkgname=t3code-bin\npkgver=0.1.16\npkgrel=1\nsource=(x)\n' > "$f"
  run t3code_patch_pkgbuild "$f" 0.1.17-nightly.1 a.AppImage "$SUM_NEW"
  [ "$status" -eq 1 ]
  _pkgbuild "$f"
  run t3code_patch_pkgbuild "$f" 0.1.17-nightly.1 a.AppImage "nao-hex"
  [ "$status" -eq 1 ]
  run t3code_patch_pkgbuild "${BATS_TEST_TMPDIR}/nao-existe" 0.1.17-nightly.1 a.AppImage "$SUM_NEW"
  [ "$status" -eq 1 ]
  # Checksum de linha com formato diferente (sem aspas simples) não entra.
  _pkgbuild "$f"
  sed -i 's/^sha256sums_x86_64=.*/sha256sums_x86_64=("abc")/' "$f"
  run t3code_patch_pkgbuild "$f" 0.1.17-nightly.1 a.AppImage "$SUM_NEW"
  [ "$status" -eq 1 ]
}

# ── Estado do `t3 update` e rc ────────────────────────────────────────────────

@test "t3code_update_state: classifica a saída do t3 update" {
  [ "$(t3code_update_state 't3 and its background service are already on 0.1.17 (nightly).')" = current ]
  [ "$(t3code_update_state '  Not a terminal, so the service keeps running its current version.')" = staged ]
  [ "$(t3code_update_state 'The background service is still running the version before 0.1.17 (nightly).')" = staged ]
  [ "$(t3code_update_state 'Updating the background service a -> b (nightly).')" = updated ]
  [ "$(t3code_update_state $'still running the version before x\nRestarted the T3 Code service on t3@x.')" = updated ]
  [ "$(t3code_update_state 'Switching T3 Code')" = updated ]
  [ "$(t3code_update_state 'qualquer coisa')" = unknown ]
}

@test "t3code_merge_rc: fail > todo > warn > ok" {
  [ "$(t3code_merge_rc 0 0)" = 0 ]
  [ "$(t3code_merge_rc 0 "$RC_WARN")" = "$RC_WARN" ]
  [ "$(t3code_merge_rc "$RC_WARN" "$RC_TODO")" = "$RC_TODO" ]
  [ "$(t3code_merge_rc "$RC_TODO" "$RC_WARN")" = "$RC_TODO" ]
  [ "$(t3code_merge_rc "$RC_TODO" 1)" = 1 ]
  [ "$(t3code_merge_rc 2 "$RC_TODO")" = 2 ]
}

# ── Estado da máquina ─────────────────────────────────────────────────────────

@test "t3code_desktop_package: t3code-nightly-bin, t3code-bin ou nada" {
  _stub_pacman t3code-nightly-bin 0.1.17_nightly.20261214.6183-1
  [ "$(t3code_desktop_package)" = "t3code-nightly-bin 0.1.17_nightly.20261214.6183-1" ]
  _stub_pacman t3code-bin 0.1.16-1
  [ "$(t3code_desktop_package)" = "t3code-bin 0.1.16-1" ]
  _stub_pacman none
  run t3code_desktop_package
  [ "$status" -eq 1 ]
}

@test "t3code_cli: T3CODE_BIN, wrapper do serviço, PATH; ignora o que não executa" {
  mkdir -p "${T3CODE_SERVICE_HOME}/bin"
  run t3code_cli
  [ "$status" -eq 1 ]
  stub t3 0 ""
  [ "$(t3code_cli)" = "${STUB_BIN}/t3" ]
  _cli
  [ "$(t3code_cli)" = "${T3CODE_SERVICE_HOME}/bin/t3" ]
  printf '#!/bin/sh\n' > "${BATS_TEST_TMPDIR}/meu-t3"; chmod +x "${BATS_TEST_TMPDIR}/meu-t3"
  T3CODE_BIN="${BATS_TEST_TMPDIR}/meu-t3" run t3code_cli
  [ "$output" = "${BATS_TEST_TMPDIR}/meu-t3" ]
  # Symlink quebrado (home que já não existe) não conta.
  T3CODE_BIN="${BATS_TEST_TMPDIR}/quebrado" run t3code_cli
  [ "$output" = "${T3CODE_SERVICE_HOME}/bin/t3" ]
}

@test "t3code_service_version/installed: state + unit; sem um deles não há serviço" {
  run t3code_service_version
  [ "$status" -eq 1 ]
  _service 0.1.17-nightly.20261214.6183
  [ "$(t3code_service_version)" = 0.1.17-nightly.20261214.6183 ]
  t3code_service_installed
  UNIT_RC=1 run t3code_service_installed
  [ "$status" -ne 0 ]
  echo '{"protocol":4}' > "${T3CODE_SERVICE_HOME}/runtime/service-state.json"
  run t3code_service_version
  [ "$status" -eq 1 ]
}

@test "t3code_agent_tasks: número da slice; lixo vira 0" {
  _service x
  TASKS=7 run t3code_agent_tasks
  [ "$output" = 7 ]
  TASKS=lixo run t3code_agent_tasks
  [ "$output" = 0 ]
}

@test "t3code_run_inside_t3: serviço ou agente do T3 no cgroup" {
  ! t3code_run_inside_t3
  echo "0::/user.slice/user-1000.slice/user@1000.service/app.slice/app-t3code.slice/app-t3code-agents.slice/x/t3code-claude-1.scope" > "$T3CODE_CGROUP_FILE"
  t3code_run_inside_t3
  echo "0::/user.slice/user-1000.slice/user@1000.service/app.slice/t3code.service" > "$T3CODE_CGROUP_FILE"
  t3code_run_inside_t3
}

@test "t3code_present: pacote, serviço ou CLI" {
  _stub_pacman none
  run t3code_present
  [ "$status" -ne 0 ]
  _stub_pacman t3code-bin 0.1.16-1
  t3code_present
  _stub_pacman none
  stub t3 0 ""
  t3code_present
}

@test "t3code_fetch_releases: endpoint de releases do repositório" {
  github_api_get() { printf '%s\n' "$1"; }
  [ "$(t3code_fetch_releases)" = "https://api.github.com/repos/pingdotgg/t3code/releases?per_page=30" ]
}

# ── App desktop ───────────────────────────────────────────────────────────────

@test "desktop: sem pacote não faz nada" {
  _stub_pacman none
  run _t3code_update_desktop nightly "$RELEASES"
  [ "$status" -eq 0 ]
  [[ "$output" == *"nenhum pacote"* ]]
}

@test "desktop: lista de releases indisponível só pula a conferência" {
  _stub_pacman t3code-bin 0.1.17.nightly.20261213.6171-1
  run _t3code_update_desktop nightly ""
  [ "$status" -eq 0 ]
  [[ "$output" == *"conferência pulada"* ]]
}

@test "desktop: t3code-bin estável fica com o AUR, avisa atraso e canal diferente" {
  _stub_pacman t3code-bin 0.1.15-1
  run _t3code_update_desktop nightly "$RELEASES"
  [ "$status" -eq 0 ]
  [[ "$output" == *"o AUR ainda não publicou"* ]]
  [[ "$output" == *"segue o canal estável do AUR"* ]]
  ! grep -q '^pacman -U' "$STUB_LOG"
}

@test "desktop: t3code-nightly-bin atrasado só informa (quem atualiza é o AUR)" {
  _stub_pacman t3code-nightly-bin 0.1.17_nightly.20261213.6171-1
  run _t3code_update_desktop nightly "$RELEASES"
  [ "$status" -eq 0 ]
  [[ "$output" == *"o AUR (t3code-nightly-bin) ainda não"* ]]
}

@test "desktop: já na nightly mais nova" {
  _stub_pacman t3code-bin 0.1.17.nightly.20261214.6183-1
  run _t3code_update_desktop nightly "$RELEASES"
  [ "$status" -eq 0 ]
  [[ "$output" == *"já na mais recente (0.1.17-nightly.20261214.6183)"* ]]
}

@test "desktop: sem nightly na lista não reconstrói" {
  _stub_pacman t3code-bin 0.1.17.nightly.20261213.6171-1
  run _t3code_update_desktop nightly '[{"tag_name":"v0.1.16","draft":false,"prerelease":false,"assets":[]}]'
  [ "$status" -eq 0 ]
  [[ "$output" == *"nenhuma nightly publicada"* ]]
}

@test "desktop: T3CODE_DESKTOP_REBUILD=0 vira todo" {
  _stub_pacman t3code-bin 0.1.17.nightly.20261213.6171-1
  T3CODE_DESKTOP_REBUILD=0 _t3code_update_desktop nightly "$RELEASES" || rc=$?
  [ "${rc:-0}" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *"0.1.17.nightly.20261213.6171-1 → 0.1.17-nightly.20261214.6183"* ]]
}

# Ambiente de reconstrução: git clone entrega a receita, makepkg gera o pacote.
_rebuild_env() {
  _stub_pacman t3code-bin 0.1.17.nightly.20261213.6171-1
  stub_privilege
  export FIXTURE_PKGBUILD="${BATS_TEST_TMPDIR}/PKGBUILD.aur"
  _pkgbuild "$FIXTURE_PKGBUILD"
  stub_script git '
[[ -n "${GIT_FAIL:-}" ]] && { echo "$GIT_FAIL" >&2; exit 128; }
dest="${@: -1}"; mkdir -p "$dest"
cp "$FIXTURE_PKGBUILD" "$dest/PKGBUILD"
[[ -n "${BAD_RECIPE:-}" ]] && printf "pkgname=t3code-bin\n" > "$dest/PKGBUILD"
exit 0'
  stub_script makepkg '
grep -q "^sha256sums_x86_64=" PKGBUILD >> "${BATS_TEST_TMPDIR}/makepkg-pkgbuild" 2>&1
cp PKGBUILD "${BATS_TEST_TMPDIR}/makepkg-pkgbuild"
[[ -n "${MAKEPKG_OUT:-}" ]] && echo "$MAKEPKG_OUT"
[[ -n "${MAKEPKG_RC:-}" ]] && exit "$MAKEPKG_RC"
[[ -z "${NO_PKG:-}" ]] && : > "t3code-bin-$(sed -n "s/^pkgver=//p" PKGBUILD)-1-x86_64.pkg.tar.zst"
echo "==> Finished making: t3code-bin"
exit 0'
  sleep() { :; }
}

@test "reconstrução: clona a receita, aplica a nightly, makepkg e pacman -U" {
  _rebuild_env
  run _t3code_update_desktop nightly "$RELEASES"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Reconstruindo t3code-bin 0.1.17.nightly.20261214.6183"* ]]
  [[ "$output" == *"t3code-bin → 0.1.17.nightly.20261214.6183"* ]]
  grep -q "^git clone --quiet --depth 1 https://aur.archlinux.org/t3code-bin.git " "$STUB_LOG"
  grep -q "^makepkg --force --noconfirm --cleanbuild" "$STUB_LOG"
  grep -qx "sha256sums_x86_64=('${SUM_NEW}')" "${BATS_TEST_TMPDIR}/makepkg-pkgbuild"
  grep -q '^sudo -n pacman -U --noconfirm -- .*/t3code-bin-0.1.17.nightly.20261214.6183-1-x86_64.pkg.tar.zst' "$STUB_LOG"
  # Diretório de trabalho removido.
  [ -z "$(ls -A "$TMPDIR")" ]
}

@test "reconstrução: sem sudo vira todo sem clonar nada" {
  _rebuild_env
  SUDO_READY=0 _t3code_update_desktop nightly "$RELEASES" || rc=$?
  [ "${rc:-0}" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *"sudo indisponível"* ]]
  ! grep -q '^git ' "$STUB_LOG"
}

@test "reconstrução: sem makepkg vira todo" {
  _rebuild_env
  rm -f "${STUB_BIN}/makepkg"; hash -r
  _t3code_update_desktop nightly "$RELEASES" || rc=$?
  [ "${rc:-0}" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *"exige makepkg e git"* ]]
}

@test "reconstrução: release sem AppImage com sha256 vira warn" {
  _rebuild_env
  local rel='[{"tag_name":"v0.1.17-nightly.20261214.6183","draft":false,"prerelease":true,"assets":[{"name":"T3-Code-Nightly-x86_64.AppImage"}]}]'
  _t3code_update_desktop nightly "$rel" || rc=$?
  [ "${rc:-0}" -eq "$RC_WARN" ]
  [[ "$STEP_REASON" == *"sem AppImage"* ]]
}

@test "reconstrução: receita do AUR inacessível vira warn" {
  _rebuild_env
  GIT_FAIL="fatal: unable to access 'https://aur.archlinux.org/t3code-bin.git/': Could not resolve host: aur.archlinux.org" \
    _t3code_update_desktop nightly "$RELEASES" || rc=$?
  [ "${rc:-0}" -eq "$RC_WARN" ]
  [[ "$STEP_REASON" == *"receita do AUR t3code-bin indisponível"* ]]
  [ -z "$(ls -A "$TMPDIR")" ]
}

@test "reconstrução: PKGBUILD com formato novo vira todo sem rodar makepkg" {
  _rebuild_env
  BAD_RECIPE=1 _t3code_update_desktop nightly "$RELEASES" || rc=$?
  [ "${rc:-0}" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *"formato do PKGBUILD"* ]]
  ! grep -q '^makepkg' "$STUB_LOG"
}

@test "reconstrução: download do makepkg sem rede vira warn" {
  _rebuild_env
  MAKEPKG_RC=1 MAKEPKG_OUT="curl: (6) Could not resolve host: github.com" \
    _t3code_update_desktop nightly "$RELEASES" || rc=$?
  [ "${rc:-0}" -eq "$RC_WARN" ]
  [[ "$STEP_REASON" == *"(rede)"* ]]
}

@test "reconstrução: makepkg com erro real vira fail" {
  _rebuild_env
  MAKEPKG_RC=4 MAKEPKG_OUT="==> ERROR: Falha na validação" \
    _t3code_update_desktop nightly "$RELEASES" || rc=$?
  [ "${rc:-0}" -eq 1 ]
  [[ "$STEP_REASON" == *"makepkg do t3code-bin 0.1.17.nightly.20261214.6183 falhou (rc=4)"* ]]
}

@test "reconstrução: makepkg sem pacote gerado vira fail" {
  _rebuild_env
  NO_PKG=1 _t3code_update_desktop nightly "$RELEASES" || rc=$?
  [ "${rc:-0}" -eq 1 ]
  [[ "$STEP_REASON" == *"não gerou"* ]]
}

@test "reconstrução: base do pacman bloqueada vira warn sem pacman -U" {
  _rebuild_env
  pacman_db_is_locked() { return 0; }
  _t3code_update_desktop nightly "$RELEASES" || rc=$?
  [ "${rc:-0}" -eq "$RC_WARN" ]
  [[ "$STEP_REASON" == *"db.lck"* ]]
  ! grep -q 'pacman -U' "$STUB_LOG"
}

@test "reconstrução: pacman -U falhando vira fail" {
  _rebuild_env
  PACMAN_U_RC=1 _t3code_update_desktop nightly "$RELEASES" || rc=$?
  [ "${rc:-0}" -eq 1 ]
  [[ "$STEP_REASON" == *"pacman -U do t3code-bin"* ]]
}

# ── Serviço ───────────────────────────────────────────────────────────────────

@test "serviço: não instalado não faz nada" {
  stub_script systemctl 'exit 1'
  run _t3code_update_service nightly
  [ "$status" -eq 0 ]
  [[ "$output" == *"não instalado"* ]]
}

@test "serviço: instalado sem CLI vira todo" {
  _service 0.1.17-nightly.20261213.6171
  _t3code_update_service nightly || rc=$?
  [ "${rc:-0}" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *"defina T3CODE_BIN"* ]]
}

@test "serviço: já na mais recente" {
  _service 0.1.17-nightly.20261214.6183; _cli
  T3_OUT="t3 and its background service are already on 0.1.17-nightly.20261214.6183 (nightly)." \
    run _t3code_update_service nightly
  [ "$status" -eq 0 ]
  [[ "$output" == *"Serviço já na mais recente"* ]]
  grep -q "^update --channel nightly --yes|T3CODE_HOME=${T3CODE_SERVICE_HOME}$" "${BATS_TEST_TMPDIR}/t3-calls"
}

@test "serviço: sem agentes reinicia com --yes e troca a versão" {
  _service 0.1.17-nightly.20261213.6171; _cli
  TASKS=0 T3_NEW=0.1.17-nightly.20261214.6183 T3_OUT="Updating the background service" \
    run _t3code_update_service nightly
  [ "$status" -eq 0 ]
  [[ "$output" == *"0.1.17-nightly.20261213.6171 → 0.1.17-nightly.20261214.6183"* ]]
  grep -q -- '--yes' "${BATS_TEST_TMPDIR}/t3-calls"
}

@test "serviço: agentes ativos adiam o reinício (sem --yes) e viram todo" {
  _service 0.1.17-nightly.20261213.6171; _cli
  TASKS=12 T3_OUT="  Not a terminal, so the service keeps running its current version." \
    _t3code_update_service nightly || rc=$?
  [ "${rc:-0}" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *"12 processo(s) de agentes ativos"* ]]
  [[ "$STEP_REASON" == *"t3 service restart"* ]]
  ! grep -q -- '--yes' "${BATS_TEST_TMPDIR}/t3-calls"
}

@test "serviço: dentro do T3 nunca reinicia, nem com always" {
  _service 0.1.17-nightly.20261213.6171; _cli
  echo "0::/user.slice/user-1000.slice/user@1000.service/app.slice/t3code.service" > "$T3CODE_CGROUP_FILE"
  T3CODE_SERVICE_RESTART=always TASKS=0 T3_OUT="" _t3code_update_service nightly || rc=$?
  [ "${rc:-0}" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *"roda dentro do T3 Code"* ]]
  ! grep -q -- '--yes' "${BATS_TEST_TMPDIR}/t3-calls"
}

@test "serviço: T3CODE_SERVICE_RESTART=never não reinicia" {
  _service 0.1.17-nightly.20261213.6171; _cli
  T3CODE_SERVICE_RESTART=never TASKS=0 T3_OUT="Not a terminal, so the service keeps running its current version." \
    _t3code_update_service nightly || rc=$?
  [ "${rc:-0}" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *"T3CODE_SERVICE_RESTART=never"* ]]
}

@test "serviço: T3CODE_SERVICE_RESTART=always reinicia mesmo com agentes" {
  _service 0.1.17-nightly.20261213.6171; _cli
  T3CODE_SERVICE_RESTART=always TASKS=5 T3_NEW=0.1.17-nightly.20261214.6183 T3_OUT="Updating" \
    run _t3code_update_service stable
  [ "$status" -eq 0 ]
  grep -q -- '^update --channel stable --yes' "${BATS_TEST_TMPDIR}/t3-calls"
}

@test "serviço: --yes sem troca de versão vira warn" {
  _service 0.1.17-nightly.20261213.6171; _cli
  TASKS=0 T3_OUT="algo inesperado" _t3code_update_service nightly || rc=$?
  [ "${rc:-0}" -eq "$RC_WARN" ]
  [[ "$STEP_REASON" == *"sem trocar a versão"* ]]
}

@test "serviço: staged mesmo com --yes (reinício recusado) vira todo" {
  _service 0.1.17-nightly.20261213.6171; _cli
  TASKS=0 T3_OUT="The background service is still running the version before x." \
    _t3code_update_service nightly || rc=$?
  [ "${rc:-0}" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *"reinício recusado"* ]]
}

@test "serviço: falha de rede vira warn; outra falha vira fail" {
  _service 0.1.17-nightly.20261213.6171; _cli
  T3_RC=1 T3_OUT="getaddrinfo ENOTFOUND api.github.com" _t3code_update_service nightly || rc=$?
  [ "${rc:-0}" -eq "$RC_WARN" ]
  [[ "$STEP_REASON" == *"falha de rede"* ]]
  rc=0
  T3_RC=1 T3_OUT="CliUpdateError: t3@x is older than the installed y" _t3code_update_service nightly || rc=$?
  [ "${rc:-0}" -eq 1 ]
  [[ "$STEP_REASON" == *"t3 update falhou (rc=1)"* ]]
}

# ── Step completo ─────────────────────────────────────────────────────────────

@test "update_t3code: desktop e serviço em dia => ok, canal do pacote" {
  _stub_pacman t3code-bin 0.1.17.nightly.20261214.6183-1
  _service 0.1.17-nightly.20261214.6183; _cli
  T3_OUT="t3 and its background service are already on 0.1.17-nightly.20261214.6183 (nightly)." run update_t3code
  [ "$status" -eq 0 ]
  [[ "$output" == *"Canal: nightly."* ]]
  grep -q -- '--channel nightly' "${BATS_TEST_TMPDIR}/t3-calls"
}

@test "update_t3code: o mais grave vence e os motivos se somam" {
  _stub_pacman t3code-bin 0.1.17.nightly.20261213.6171-1
  _service 0.1.17-nightly.20261213.6171; _cli
  T3CODE_DESKTOP_REBUILD=0 TASKS=3 T3_OUT="Not a terminal, so the service keeps running its current version." \
    update_t3code || rc=$?
  [ "${rc:-0}" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *"T3CODE_DESKTOP_REBUILD=0"*"; serviço T3 Code em"* ]]
}

@test "update_t3code: só o motivo do desktop quando o serviço fecha ok" {
  _stub_pacman t3code-bin 0.1.17.nightly.20261213.6171-1
  stub_script systemctl 'exit 1'
  T3CODE_DESKTOP_REBUILD=0 update_t3code || rc=$?
  [ "${rc:-0}" -eq "$RC_TODO" ]
  [[ "$STEP_REASON" == *"T3CODE_DESKTOP_REBUILD=0)" ]]
}

@test "update_t3code: API de releases fora segue para o serviço" {
  _stub_pacman t3code-bin 0.1.17.nightly.20261213.6171-1
  _service 0.1.17-nightly.20261214.6183; _cli
  RELEASES_FAIL=1 T3_OUT="already on 0.1.17-nightly.20261214.6183" run update_t3code
  [ "$status" -eq 0 ]
  [[ "$output" == *"conferência pulada"* ]]
  [[ "$output" == *"Serviço já na mais recente"* ]]
}
