#!/usr/bin/env bats
# tests/core.bats — helpers puros de lib/core.sh

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  load_libs
  # Hermético: nunca ler o token dedicado real do usuário.
  GITHUB_TOKEN_FILE="$BATS_TEST_TMPDIR/nao-existe"
}

# ── elapsed ───────────────────────────────────────────────────────────────────

@test "elapsed: segundos abaixo de 1 minuto" {
  run elapsed 5
  [ "$status" -eq 0 ]
  [ "$output" = "5s" ]
}

@test "elapsed: exatamente 60s vira 1m 00s" {
  run elapsed 60
  [ "$output" = "1m 00s" ]
}

@test "elapsed: minutos e segundos com zero-pad" {
  run elapsed 90
  [ "$output" = "1m 30s" ]
}

@test "elapsed: zero segundos" {
  run elapsed 0
  [ "$output" = "0s" ]
}

# ── _strip_ansi ───────────────────────────────────────────────────────────────

@test "_strip_ansi: remove códigos de cor preservando texto" {
  result="$(printf '\033[1;32mverde\033[0m normal\n' | _strip_ansi)"
  [ "$result" = "verde normal" ]
}

@test "_strip_ansi: texto sem ANSI passa intacto" {
  result="$(printf 'sem cor aqui\n' | _strip_ansi)"
  [ "$result" = "sem cor aqui" ]
}

@test "_strip_ansi: colapsa progresso com carriage return (curl/wget)" {
  # Barras de progresso reescrevem a mesma linha com \r; só o último estado fica.
  result="$(printf '10%%\r55%%\r100%% done\n' | _strip_ansi)"
  [ "$result" = "100% done" ]
}

@test "_strip_ansi: remove carriage return solto no fim da linha" {
  result="$(printf 'linha\r\n' | _strip_ansi)"
  [ "$result" = "linha" ]
}

@test "_strip_ansi: remove CSI de cursor e spinner (?25l, J)" {
  result="$(printf '\033[?25l\033[999D\033[J■ Upgrade failed\033[?25h\n' | _strip_ansi)"
  [ "$result" = "■ Upgrade failed" ]
}

# ── has ───────────────────────────────────────────────────────────────────────

@test "has: comando existente retorna 0" {
  run has bash
  [ "$status" -eq 0 ]
}

@test "has: comando inexistente retorna não-zero" {
  run has __comando_que_nao_existe_xyz__
  [ "$status" -ne 0 ]
}

# ── array_contains ────────────────────────────────────────────────────────────
# Substituiu `printf '%s\n' "${arr[@]}" | grep -qx`, que devolve 141 sob
# `set -o pipefail` quando o grep casa antes de o printf terminar de escrever.

@test "array_contains: elemento presente retorna 0" {
  local -a arr=(alfa beta gama)
  run array_contains beta "${arr[@]}"
  [ "$status" -eq 0 ]
}

@test "array_contains: elemento ausente retorna não-zero" {
  local -a arr=(alfa beta gama)
  run array_contains delta "${arr[@]}"
  [ "$status" -ne 0 ]
}

@test "array_contains: casa elemento inteiro, não prefixo nem substring" {
  local -a arr=(typescript-eslint eslint-config)
  run array_contains eslint "${arr[@]}"
  [ "$status" -ne 0 ]
}

@test "array_contains: array vazio retorna não-zero sem quebrar sob set -u" {
  local -a arr=()
  run array_contains alfa "${arr[@]}"
  [ "$status" -ne 0 ]
}

@test "array_contains: elemento com espaço é comparado inteiro" {
  local -a arr=("pacote com espaco" outro)
  run array_contains "pacote com espaco" "${arr[@]}"
  [ "$status" -eq 0 ]
}

@test "array_contains: imune a pipefail com array grande e match no início" {
  # A armadilha original: o grep casava na primeira linha e saía, o printf
  # tomava SIGPIPE e o pipeline devolvia 141 — "não encontrado" falso.
  set -o pipefail
  local -a arr
  mapfile -t arr < <(printf 'ALVO\n'; seq 1 20000)
  run array_contains ALVO "${arr[@]}"
  [ "$status" -eq 0 ]
}

# ── add_skip_step / skip_step_count ───────────────────────────────────────────

@test "skip_step_count: lista vazia é 0" {
  FULL_UPGRADE_SKIP=""
  run skip_step_count
  [ "$output" = "0" ]
}

@test "add_skip_step + skip_step_count: dois itens contam 2" {
  FULL_UPGRADE_SKIP=""
  add_skip_step "Step A"
  add_skip_step "Step B"
  run skip_step_count
  [ "$output" = "2" ]
}

@test "skip_step_count: ignora espaços em branco entre vírgulas" {
  FULL_UPGRADE_SKIP="A ,  B , C"
  run skip_step_count
  [ "$output" = "3" ]
}

@test "skip_step_count: deduplica nomes repetidos" {
  FULL_UPGRADE_SKIP="A,B,A, B"
  run skip_step_count
  [ "$output" = "2" ]
}

# ── _step_skip_requested ──────────────────────────────────────────────────────

@test "_step_skip_requested: nome presente retorna 0" {
  FULL_UPGRADE_SKIP="Validar sudo,Atualizar mirrors"
  run _step_skip_requested "Atualizar mirrors"
  [ "$status" -eq 0 ]
}

@test "_step_skip_requested: respeita trim de espaços ao redor do nome" {
  FULL_UPGRADE_SKIP="  Validar sudo  ,  Atualizar mirrors  "
  run _step_skip_requested "Validar sudo"
  [ "$status" -eq 0 ]
}

@test "_step_skip_requested: nome ausente retorna não-zero" {
  FULL_UPGRADE_SKIP="Validar sudo"
  run _step_skip_requested "Step inexistente"
  [ "$status" -ne 0 ]
}

@test "_step_skip_requested: não casa substring parcial" {
  FULL_UPGRADE_SKIP="Atualizar mirrors"
  run _step_skip_requested "Atualizar"
  [ "$status" -ne 0 ]
}

@test "integration_disabled: ID exato é reconhecido mesmo com espaços" {
  FULL_UPGRADE_DISABLED_INTEGRATIONS=" coderabbit, openclaw "
  run integration_disabled openclaw
  [ "$status" -eq 0 ]
}

@test "integration_disabled: não casa substring parcial" {
  FULL_UPGRADE_DISABLED_INTEGRATIONS="openclaw"
  run integration_disabled claw
  [ "$status" -ne 0 ]
}

# ── aur_ignore_args ───────────────────────────────────────────────────────────

@test "aur_ignore_args: lista vazia não produz saída" {
  FULL_UPGRADE_AUR_IGNORE=""
  run aur_ignore_args
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "aur_ignore_args: cada pacote vira --ignore=<pkg>" {
  FULL_UPGRADE_AUR_IGNORE="foo bar"
  run aur_ignore_args
  [ "${lines[0]}" = "--ignore=foo" ]
  [ "${lines[1]}" = "--ignore=bar" ]
}

# ── parse_checkservices_units ───────────────────────────────────────────────────

@test "parse_checkservices_units: extrai só units, ignora Found/8</pacnew" {
  out=$'==> pacnew file found for /etc/pacman.d/mirrorlist\nFound: 3\n-------8<-------------------------------8<---------\nsystemctl restart \'NetworkManager.service\'\nsystemctl restart \'postgresql.service\'\nsystemctl restart \'udisks2.service\'\n-------8<-------------------------------8<---------'
  mapfile -t result < <(printf '%s\n' "$out" | parse_checkservices_units)
  [ "${#result[@]}" -eq 3 ]
  [ "${result[0]}" = "NetworkManager.service" ]
  [ "${result[1]}" = "postgresql.service" ]
  [ "${result[2]}" = "udisks2.service" ]
}

@test "parse_checkservices_units: deduplica units repetidas" {
  out=$'systemctl restart \'foo.service\'\nsystemctl restart \'foo.service\''
  mapfile -t result < <(printf '%s\n' "$out" | parse_checkservices_units)
  [ "${#result[@]}" -eq 1 ]
  [ "${result[0]}" = "foo.service" ]
}

@test "parse_checkservices_units: aceita formato read-only do checkservices -R" {
  out=$'-------8<-------------------------------8<---------\n\x27greetd.service\x27\n\x27postgresql.service\x27\n-------8<-------------------------------8<---------'
  mapfile -t result < <(printf '%s\n' "$out" | parse_checkservices_units)
  [ "${#result[@]}" -eq 2 ]
  [ "${result[0]}" = "greetd.service" ]
  [ "${result[1]}" = "postgresql.service" ]
}

@test "parse_checkservices_units: saída sem units não produz nada" {
  out=$'Found: 0\n:: header\nError:: Unable to read maps file of containerd.service for pid 123.'
  result="$(printf '%s\n' "$out" | parse_checkservices_units)"
  [ -z "$result" ]
}

@test "parse_checkservices_units: aceita nome de unit legado sem aspas" {
  result="$(printf '%s\n' 'containerd.service' | parse_checkservices_units)"
  [ "$result" = "containerd.service" ]
}

# ── service_restart_is_session_critical ───────────────────────────────────────

@test "service_restart_is_session_critical: protege login e sessão conhecidos" {
  run service_restart_is_session_critical greetd.service
  [ "$status" -eq 0 ]
  run service_restart_is_session_critical systemd-logind.service
  [ "$status" -eq 0 ]
  run service_restart_is_session_critical user@1000.service
  [ "$status" -eq 0 ]
  run service_restart_is_session_critical dbus-broker.service
  [ "$status" -eq 0 ]
}

@test "service_restart_is_session_critical: protege a rede que os steps seguintes usam" {
  run service_restart_is_session_critical NetworkManager.service
  [ "$status" -eq 0 ]
  run service_restart_is_session_critical wpa_supplicant.service
  [ "$status" -eq 0 ]
  run service_restart_is_session_critical systemd-resolved.service
  [ "$status" -eq 0 ]
  run service_restart_is_session_critical dhcpcd@wlan0.service
  [ "$status" -eq 0 ]
  # Serviço de rede que NÃO é o transporte da máquina segue reiniciável.
  run service_restart_is_session_critical tailscaled.service
  [ "$status" -ne 0 ]
}

@test "service_restart_is_session_critical: protege display manager por alias dinâmico" {
  run service_restart_is_session_critical my-greeter.service "my-greeter.service display-manager.service"
  [ "$status" -eq 0 ]
}

@test "service_restart_is_session_critical: permite serviço comum" {
  run service_restart_is_session_critical postgresql.service "greetd.service display-manager.service"
  [ "$status" -ne 0 ]
}

# ── stale_service_is_ignored ───────────────────────────────────────────────────

@test "stale_service_is_ignored: lista vazia não ignora nada" {
  STALE_SERVICES_IGNORE=""
  run stale_service_is_ignored NetworkManager.service
  [ "$status" -ne 0 ]
}

@test "stale_service_is_ignored: match exato pelo nome da unit" {
  STALE_SERVICES_IGNORE="NetworkManager.service"
  run stale_service_is_ignored NetworkManager.service
  [ "$status" -eq 0 ]
  run stale_service_is_ignored postgresql.service
  [ "$status" -ne 0 ]
}

@test "stale_service_is_ignored: globs são suportados" {
  STALE_SERVICES_IGNORE="dnsmasq*.service systemd-networkd.service"
  run stale_service_is_ignored dnsmasq@lan.service
  [ "$status" -eq 0 ]
  run stale_service_is_ignored systemd-networkd.service
  [ "$status" -eq 0 ]
  run stale_service_is_ignored NetworkManager.service
  [ "$status" -ne 0 ]
}

# ── parse_cargo_vuln_bins ───────────────────────────────────────────────────────

@test "parse_cargo_vuln_bins: extrai basename dos binários vulneráveis" {
  out=$'error: 7 vulnerabilities found in /home/u/.cargo/bin/rustup\nerror: 1 vulnerability found in /home/u/.cargo/bin/cargo-audit'
  mapfile -t result < <(printf '%s\n' "$out" | parse_cargo_vuln_bins)
  [ "${#result[@]}" -eq 2 ]
  [ "${result[0]}" = "cargo-audit" ]
  [ "${result[1]}" = "rustup" ]
}

@test "parse_cargo_vuln_bins: sem vulnerabilidades não produz nada" {
  out=$'Loaded 1123 security advisories\nwarning: not built with cargo auditable'
  result="$(printf '%s\n' "$out" | parse_cargo_vuln_bins)"
  [ -z "$result" ]
}

# ── classify_cargo_bin ──────────────────────────────────────────────────────────

@test "classify_cargo_bin: rustup/cargo/rustc são toolchain" {
  [ "$(classify_cargo_bin rustup)" = "toolchain" ]
  [ "$(classify_cargo_bin cargo)" = "toolchain" ]
  [ "$(classify_cargo_bin rustc)" = "toolchain" ]
  [ "$(classify_cargo_bin rust-analyzer)" = "toolchain" ]
}

@test "classify_cargo_bin: ferramentas instaladas via cargo são cargo" {
  [ "$(classify_cargo_bin cargo-audit)" = "cargo" ]
  [ "$(classify_cargo_bin ripgrep)" = "cargo" ]
  [ "$(classify_cargo_bin bat)" = "cargo" ]
}

# ── cargo_crate_for_bin ─────────────────────────────────────────────────────────

@test "cargo_crate_for_bin: mapeia binário homônimo ao crate" {
  list=$'cargo-audit v0.22.2:\n    cargo-audit\nripgrep v14.1.0:\n    rg'
  [ "$(cargo_crate_for_bin cargo-audit "$list")" = "cargo-audit" ]
}

@test "cargo_crate_for_bin: mapeia binário com nome diferente do crate" {
  list=$'cargo-audit v0.22.2:\n    cargo-audit\nripgrep v14.1.0:\n    rg'
  [ "$(cargo_crate_for_bin rg "$list")" = "ripgrep" ]
}

@test "cargo_crate_for_bin: crate instalado via git ou path mantém só o nome" {
  list=$'cargo-audit v0.22.1 (https://github.com/RustSec/rustsec#a880538b):\n    cargo-audit\nfoo v1.0.0 (/home/u/src/foo):\n    foo-bin'
  [ "$(cargo_crate_for_bin cargo-audit "$list")" = "cargo-audit" ]
  [ "$(cargo_crate_for_bin foo-bin "$list")" = "foo" ]
}

@test "cargo_crate_for_bin: binário desconhecido produz vazio" {
  list=$'ripgrep v14.1.0:\n    rg'
  [ -z "$(cargo_crate_for_bin rustup "$list")" ]
}

# ── space_is_sufficient ─────────────────────────────────────────────────────────

@test "space_is_sufficient: avail acima do mínimo retorna 0" {
  # 5 GiB disponíveis (5*1048576 KiB), mínimo 2 GiB
  run space_is_sufficient $((5 * 1048576)) 2
  [ "$status" -eq 0 ]
}

@test "space_is_sufficient: avail abaixo do mínimo retorna 1" {
  # 1 GiB disponível, mínimo 2 GiB
  run space_is_sufficient $((1 * 1048576)) 2
  [ "$status" -ne 0 ]
}

@test "space_is_sufficient: exatamente no limiar é suficiente" {
  run space_is_sufficient $((2 * 1048576)) 2
  [ "$status" -eq 0 ]
}

@test "space_is_sufficient: mínimo 0 desabilita (sempre suficiente)" {
  run space_is_sufficient 0 0
  [ "$status" -eq 0 ]
}

@test "space_is_sufficient: avail não-numérico retorna 1" {
  run space_is_sufficient "xyz" 2
  [ "$status" -ne 0 ]
}

# ── parse_sha256_field ──────────────────────────────────────────────────────────

@test "parse_sha256_field: extrai hash do formato sha256sum" {
  run parse_sha256_field "06394af259db19355ccf0b668c77ec0fdd9b8d5aa388d848e1bb5959e80e2a24  arquivo.sh"
  [ "$status" -eq 0 ]
  [ "$output" = "06394af259db19355ccf0b668c77ec0fdd9b8d5aa388d848e1bb5959e80e2a24" ]
}

@test "parse_sha256_field: aceita linha só com hash" {
  run parse_sha256_field "06394af259db19355ccf0b668c77ec0fdd9b8d5aa388d848e1bb5959e80e2a24"
  [ "$status" -eq 0 ]
  [ "$output" = "06394af259db19355ccf0b668c77ec0fdd9b8d5aa388d848e1bb5959e80e2a24" ]
}

@test "parse_sha256_field: normaliza maiúsculas" {
  run parse_sha256_field "06394AF259DB19355CCF0B668C77EC0FDD9B8D5AA388D848E1BB5959E80E2A24  x"
  [ "$output" = "06394af259db19355ccf0b668c77ec0fdd9b8d5aa388d848e1bb5959e80e2a24" ]
}

@test "parse_sha256_field: rejeita string que não é hash de 64 hex" {
  run parse_sha256_field "não-é-hash"
  [ "$status" -ne 0 ]
  run parse_sha256_field "abc123"
  [ "$status" -ne 0 ]
}

# ── file_sha256 / verify_sha256 ─────────────────────────────────────────────────

@test "file_sha256: calcula o hash de um arquivo" {
  tmp="$(mktemp)"
  printf 'conteudo conhecido' > "$tmp"
  expected="$(sha256sum "$tmp" | awk '{print $1}')"
  run file_sha256 "$tmp"
  rm -f "$tmp"
  [ "$status" -eq 0 ]
  [ "$output" = "$expected" ]
}

@test "verify_sha256: confere quando o hash bate" {
  tmp="$(mktemp)"
  printf 'payload' > "$tmp"
  h="$(sha256sum "$tmp" | awk '{print $1}')"
  run verify_sha256 "$tmp" "$h"
  rm -f "$tmp"
  [ "$status" -eq 0 ]
}

@test "verify_sha256: falha quando o hash não bate (adulteração)" {
  tmp="$(mktemp)"
  printf 'payload original' > "$tmp"
  wrong="0000000000000000000000000000000000000000000000000000000000000000"
  run verify_sha256 "$tmp" "$wrong"
  rm -f "$tmp"
  [ "$status" -ne 0 ]
}

@test "verify_sha256: aceita linha completa estilo sha256sum como esperado" {
  tmp="$(mktemp)"
  printf 'data' > "$tmp"
  line="$(sha256sum "$tmp")"   # "<hash>  <arquivo>"
  run verify_sha256 "$tmp" "$line"
  rm -f "$tmp"
  [ "$status" -eq 0 ]
}

@test "verify_sha256: hash esperado inválido falha" {
  tmp="$(mktemp)"; printf 'x' > "$tmp"
  run verify_sha256 "$tmp" "lixo"
  rm -f "$tmp"
  [ "$status" -ne 0 ]
}

# ── sum_btrfs_dev_errors ────────────────────────────────────────────────────────

@test "sum_btrfs_dev_errors: soma os contadores *_errs" {
  out=$'[/dev/sda].write_io_errs    0\n[/dev/sda].read_io_errs     2\n[/dev/sda].flush_io_errs    0\n[/dev/sda].corruption_errs  1\n[/dev/sda].generation_errs  0'
  run sum_btrfs_dev_errors <<< "$out"
  [ "$output" = "3" ]
}

@test "sum_btrfs_dev_errors: tudo zero soma 0" {
  out=$'[/dev/sda].write_io_errs 0\n[/dev/sda].read_io_errs 0'
  run sum_btrfs_dev_errors <<< "$out"
  [ "$output" = "0" ]
}

@test "sum_btrfs_dev_errors: entrada vazia é 0" {
  run sum_btrfs_dev_errors <<< ""
  [ "$output" = "0" ]
}

# ── systemd_time_to_seconds ─────────────────────────────────────────────────────

@test "systemd_time_to_seconds: segundos simples" {
  run systemd_time_to_seconds "45.6s"
  [ "$output" = "45" ]
}

@test "systemd_time_to_seconds: minutos e segundos" {
  run systemd_time_to_seconds "1min 23.456s"
  [ "$output" = "83" ]
}

@test "systemd_time_to_seconds: horas, minutos e segundos" {
  run systemd_time_to_seconds "1h 2min 3s"
  [ "$output" = "3723" ]
}

@test "systemd_time_to_seconds: milissegundos contam como fração" {
  run systemd_time_to_seconds "500ms"
  [ "$output" = "0" ]
}

@test "systemd_time_to_seconds: string sem unidades é 0" {
  run systemd_time_to_seconds "sem tempo aqui"
  [ "$output" = "0" ]
}

# ── pkg_diff (L3) ─────────────────────────────────────────────────────────────

@test "pkg_diff: detecta atualizado, instalado e removido" {
  local b="${BATS_TEST_TMPDIR}/b" a="${BATS_TEST_TMPDIR}/a"
  printf 'linux 7.0.12\nbash 5.2\nold-pkg 1.0\n' > "$b"
  printf 'linux 7.0.13\nbash 5.2\nnew-pkg 2.0\n' > "$a"
  out="$(pkg_diff "$b" "$a")"
  [[ "$out" == *"U linux 7.0.12 7.0.13"* ]]
  [[ "$out" == *"I new-pkg 2.0"* ]]
  [[ "$out" == *"R old-pkg 1.0"* ]]
  # bash inalterado não aparece
  [[ "$out" != *"bash"* ]]
}

@test "pkg_diff: sem mudanças não emite nada" {
  local b="${BATS_TEST_TMPDIR}/b2" a="${BATS_TEST_TMPDIR}/a2"
  printf 'linux 7.0.12\nbash 5.2\n' > "$b"
  cp "$b" "$a"
  out="$(pkg_diff "$b" "$a")"
  [ -z "$out" ]
}

@test "pkg_diff: arquivo ausente => rc 1" {
  run pkg_diff "/nao/existe1" "/nao/existe2"
  [ "$status" -eq 1 ]
}

# ── dep_satisfied (override *_BIN no dep check do catálogo) ───────────────────

@test "dep_satisfied: comando no PATH satisfaz" {
  run dep_satisfied bash
  [ "$status" -eq 0 ]
}

@test "dep_satisfied: comando ausente sem override falha" {
  run dep_satisfied cmd-que-nao-existe-xyz
  [ "$status" -ne 0 ]
}

@test "dep_satisfied: override <CMD>_BIN executável satisfaz" {
  local fake="${BATS_TEST_TMPDIR}/fake-tool"
  printf '#!/bin/sh\n' > "$fake"
  chmod +x "$fake"
  # nome inexistente no PATH: só o override pode satisfazer
  TOOLFAKE_BIN="$fake"
  dep_satisfied toolfake
}

@test "dep_satisfied: hífen no nome vira _ no override (xyz-cli => XYZ_CLI_BIN)" {
  local fake="${BATS_TEST_TMPDIR}/fake-xyz"
  printf '#!/bin/sh\n' > "$fake"
  chmod +x "$fake"
  XYZ_CLI_INEXISTENTE_BIN="$fake"
  dep_satisfied xyz-cli-inexistente
}

@test "dep_satisfied: override apontando para não-executável falha" {
  local fake="${BATS_TEST_TMPDIR}/fake-nx"
  printf '#!/bin/sh\n' > "$fake"   # sem chmod +x
  FERRAMENTA_INEXISTENTE_XYZ_BIN="$fake"
  run dep_satisfied ferramenta-inexistente-xyz
  [ "$status" -ne 0 ]
}

# ── augment_user_path (PATH mínimo de launchers systemd/tray) ─────────────────

@test "augment_user_path: prependa dir existente ausente do PATH" {
  HOME="${BATS_TEST_TMPDIR}/home"
  mkdir -p "$HOME/.local/bin"
  unset NPM_CONFIG_PREFIX
  PATH="/usr/bin"
  augment_user_path
  [[ ":$PATH:" == *":$HOME/.local/bin:"* ]]
}

@test "augment_user_path: não duplica dir já presente" {
  HOME="${BATS_TEST_TMPDIR}/home2"
  mkdir -p "$HOME/.local/bin"
  unset NPM_CONFIG_PREFIX
  PATH="$HOME/.local/bin:/usr/bin"
  augment_user_path
  local antes="$PATH"
  augment_user_path
  [ "$PATH" = "$antes" ]
  [[ "$PATH" != "$HOME/.local/bin:$HOME/.local/bin:"* ]]
}

@test "augment_user_path: ignora dir inexistente" {
  HOME="${BATS_TEST_TMPDIR}/home3"
  mkdir -p "$HOME"
  unset NPM_CONFIG_PREFIX
  PATH="/usr/bin"
  augment_user_path
  [[ ":$PATH:" != *":$HOME/.npm-global/bin:"* ]]
}

# ── NETWORK_TRANSIENT_RE (regressão: paru/reqwest "channel closed") ──────────

@test "NETWORK_TRANSIENT_RE: casa erro reqwest do paru contra o RPC do AUR" {
  local msg='erro: error sending request for url (https://aur.archlinux.org/rpc): channel closed'
  printf '%s\n' "$msg" | grep -qiE "$NETWORK_TRANSIENT_RE"
}

@test "NETWORK_TRANSIENT_RE: casa erros clássicos de DNS/conectividade" {
  printf '%s\n' 'curl: (6) Could not resolve host: example.com' | grep -qiE "$NETWORK_TRANSIENT_RE"
  printf '%s\n' 'connect: Network is unreachable' | grep -qiE "$NETWORK_TRANSIENT_RE"
  printf '%s\n' 'Connection timed out' | grep -qiE "$NETWORK_TRANSIENT_RE"
}

# Regressão: o `mimo upgrade` não repassa o timeout de TCP do servidor de
# release (Xiaomi FDS, cnbj1), só esta frase; sem ela a queda virava
# "mimo upgrade falhou" em vez de falha de rede.
@test "NETWORK_TRANSIENT_RE: casa falha de resolução de versão do mimo (FDS)" {
  grep -qiE "$NETWORK_TRANSIENT_RE" <<<'failed to resolve latest version from FDS'
}

# Regressão: as CLIs de IA em JS (pi, codex, gemini, qwen, cline, kimi) e o
# instalador nativo do Claude Code propagam o erro cru do Node/undici sem
# traduzir. Sem esses tokens no regex, uma queda de rede era classificada como
# "o updater falhou" e o ramo de RC_WARN de rede desses steps virava código morto.
@test "NETWORK_TRANSIENT_RE: casa self-updater sem detalhe de socket" {
  printf '%s\n' 'failed check updates — could not reach GitHub' | grep -qiE "$NETWORK_TRANSIENT_RE"
}

@test "NETWORK_TRANSIENT_RE: casa erros crus do Node/undici (fetch failed, E*)" {
  printf '%s\n' 'Error: Could not determine latest pi version: fetch failed (ENETUNREACH, EADDRNOTAVAIL)' \
    | grep -qiE "$NETWORK_TRANSIENT_RE"
  printf '%s\n' 'Error: Could not refresh model catalogs: anthropic: fetch failed' \
    | grep -qiE "$NETWORK_TRANSIENT_RE"
  printf '%s\n' 'TelemetrySafeError: Failed to fetch version from https://downloads.claude.ai: connect ECONNREFUSED 35.190.46.17:443' \
    | grep -qiE "$NETWORK_TRANSIENT_RE"
  printf '%s\n' 'request to https://registry.npmjs.org failed, reason: getaddrinfo ENOTFOUND registry.npmjs.org' \
    | grep -qiE "$NETWORK_TRANSIENT_RE"
  printf '%s\n' 'Error: socket hang up' | grep -qiE "$NETWORK_TRANSIENT_RE"
}

@test "NETWORK_TRANSIENT_RE: não casa erro de compilação/PKGBUILD" {
  run bash -c "printf '%s\n' 'error: os pacotes foo falharam na compilação' | grep -qiE \"\$1\"" _ "$NETWORK_TRANSIENT_RE"
  [ "$status" -ne 0 ]
}

# ── portão de conectividade (network_probe / network_gate_ready) ──────────────

@test "network_probe: sem rota IPv4 nem IPv6 => rede fora" {
  has() { [[ "$1" == ip ]]; }
  ip() { return 1; }
  run network_probe
  [ "$status" -eq 1 ]
}

@test "network_probe: rota só-IPv6 ainda conta como rede de pé" {
  has() { [[ "$1" == ip ]]; }
  ip() { [[ "$3" == *:* ]]; }
  run network_probe
  [ "$status" -eq 0 ]
}

@test "network_probe: rota de pé mas DNS mudo => rede fora" {
  has() { case "$1" in ip|timeout|getent) return 0 ;; *) return 1 ;; esac; }
  ip() { return 0; }
  timeout() { return 124; }
  run network_probe
  [ "$status" -eq 1 ]
}

@test "network_probe: getent que nem executa (rc 126) não condena a rede" {
  # Regressão: execvp do timeout parou num diretório do PATH com EIO e a sonda
  # declarou 90 steps "sem conectividade" com a rede perfeita.
  has() { case "$1" in ip|timeout) return 0 ;; *) return 1 ;; esac; }
  ip() { return 0; }
  timeout() { return 126; }
  run network_probe
  [ "$status" -eq 0 ]
}

@test "network_probe: passa o getent por caminho absoluto" {
  has() { case "$1" in ip|timeout) return 0 ;; *) return 1 ;; esac; }
  ip() { return 0; }
  timeout() { [[ "$2" == /* ]]; }
  run network_probe
  [ "$status" -eq 0 ]
}

@test "sanitize_path_unreadable: tira só o diretório ilegível do PATH" {
  local ok="$BATS_TEST_TMPDIR/ok" bad="$BATS_TEST_TMPDIR/bad"
  mkdir -p "$ok" "$bad"; : >"$ok/x"
  path_dir_unreadable() { [[ "$1" == "$bad" ]]; }
  PATH="$ok:$bad:/usr/bin"
  sanitize_path_unreadable
  [ "$PATH" = "$ok:/usr/bin" ]
  [ "${PATH_UNREADABLE_DIRS[*]}" = "$bad" ]
}

@test "path_dir_unreadable: diretório legível (vazio ou não) e ausente => 1" {
  mkdir -p "$BATS_TEST_TMPDIR/vazio" "$BATS_TEST_TMPDIR/cheio"; : >"$BATS_TEST_TMPDIR/cheio/a"
  run path_dir_unreadable "$BATS_TEST_TMPDIR/vazio"; [ "$status" -eq 1 ]
  run path_dir_unreadable "$BATS_TEST_TMPDIR/cheio"; [ "$status" -eq 1 ]
  run path_dir_unreadable "$BATS_TEST_TMPDIR/nao-existe"; [ "$status" -eq 1 ]
}

@test "network_probe: rota e DNS ok => rede de pé" {
  has() { case "$1" in ip|timeout|getent) return 0 ;; *) return 1 ;; esac; }
  ip() { return 0; }
  timeout() { return 0; }
  run network_probe
  [ "$status" -eq 0 ]
}

@test "network_gate_ready: desligado por NETWORK_GATE=0 nem sonda" {
  NETWORK_GATE=0
  network_probe() { return 1; }
  run network_gate_ready
  [ "$status" -eq 0 ]
}

@test "network_gate_ready: veredito 'up' recente evita nova sonda" {
  NETWORK_GATE=1
  NETWORK_GATE_CACHE_STATE=up
  NETWORK_GATE_CACHE_AT=$SECONDS
  NETWORK_GATE_UP_TTL_S=30
  network_probe() { return 1; }   # falharia se fosse consultada
  run network_gate_ready
  [ "$status" -eq 0 ]
}

@test "network_gate_ready: veredito 'down' recente evita nova espera" {
  NETWORK_GATE=1
  NETWORK_GATE_CACHE_STATE=down
  NETWORK_GATE_CACHE_AT=$SECONDS
  NETWORK_GATE_DOWN_TTL_S=10
  NETWORK_GATE_WAIT_S=20
  NETWORK_GATE_WAITED=20          # sobra do step anterior
  network_probe() { return 1; }
  sleep() { echo "esperou" >&2; return 1; }   # falharia se esperasse
  network_gate_ready && rc=0 || rc=$?
  [ "$rc" -eq 1 ]
  # O step barrado pelo cache não esperou: o motivo não pode herdar os 20s.
  [ "$NETWORK_GATE_WAITED" -eq 0 ]
}

@test "network_gate_ready: 'down' recente ainda sonda e libera se a rede voltou" {
  # Caso real: 11 steps seguidos caíram no cache "down" por um soluço de DNS
  # de segundos, com a rede já de volta.
  NETWORK_GATE=1
  NETWORK_GATE_CACHE_STATE=down
  NETWORK_GATE_CACHE_AT=$SECONDS
  NETWORK_GATE_DOWN_TTL_S=10
  network_probe() { return 0; }
  network_gate_ready && rc=0 || rc=$?
  [ "$rc" -eq 0 ]
  [ "$NETWORK_GATE_CACHE_STATE" = up ]
}

@test "network_gate_ready: cache 'up' vencido volta a sondar" {
  NETWORK_GATE=1
  NETWORK_GATE_CACHE_STATE=up
  NETWORK_GATE_UP_TTL_S=30
  NETWORK_GATE_CACHE_AT=$(( SECONDS - 120 ))
  NETWORK_GATE_WAIT_S=0
  network_probe() { return 1; }
  run network_gate_ready
  [ "$status" -eq 1 ]
}

@test "network_gate_ready: rede fora e sem tempo de espera desiste na hora" {
  NETWORK_GATE=1
  NETWORK_GATE_CACHE_STATE=""
  NETWORK_GATE_WAIT_S=0
  network_probe() { return 1; }
  run network_gate_ready
  [ "$status" -eq 1 ]
}

@test "network_gate_ready: rede que volta durante a espera libera o step" {
  NETWORK_GATE=1
  NETWORK_GATE_CACHE_STATE=""
  NETWORK_GATE_WAIT_S=4
  _probe_calls_file="${BATS_TEST_TMPDIR}/probes"
  printf '0' > "$_probe_calls_file"
  network_probe() {
    local n; n="$(cat "$_probe_calls_file")"
    printf '%d' "$(( n + 1 ))" > "$_probe_calls_file"
    (( n >= 1 ))
  }
  run network_gate_ready
  [ "$status" -eq 0 ]
}

# ── protected_units_reason ────────────────────────────────────────────────────

@test "protected_units_reason: conta e NOMEIA as units que ficaram de fora" {
  run protected_units_reason NetworkManager.service greetd.service
  [ "$status" -eq 0 ]
  [ "$output" = "2 unit(s) crítica(s) com libs novas no próximo reboot/logout: NetworkManager.service greetd.service" ]
}

@test "protected_units_reason: sem units não produz motivo" {
  run protected_units_reason
  [ "$status" -ne 0 ]
  [ -z "$output" ]
}

@test "run_step: step com tag network vira warn imediato quando não há rede" {
  STEP_NAMES=(); STEP_RESULTS=(); STEP_TIMES=(); STEP_REASONS=(); STEP_CATEGORIES=()
  TOTAL_STEPS=0
  write_step_event_json() { :; }
  network_gate_ready() { NETWORK_GATE_WAITED=20; return 1; }

  _ran_file="${BATS_TEST_TMPDIR}/ran"
  _impl() { printf 'sim' > "$_ran_file"; return 0; }

  run_step "Atualizar mirrors" _impl

  [ "${STEP_RESULTS[-1]}" = "warn" ]
  [ "${STEP_REASONS[-1]}" = "sem conectividade (aguardou 20s)" ]
  # O corpo do step não pode ter rodado: é justamente o que penduraria.
  [ ! -e "$_ran_file" ]
}

@test "run_step: step com tag network roda normalmente com rede de pé" {
  STEP_NAMES=(); STEP_RESULTS=(); STEP_TIMES=(); STEP_REASONS=(); STEP_CATEGORIES=()
  TOTAL_STEPS=0
  write_step_event_json() { :; }
  network_gate_ready() { return 0; }

  _ran_file="${BATS_TEST_TMPDIR}/ran2"
  _impl() { printf 'sim' > "$_ran_file"; return 0; }

  run_step "Atualizar mirrors" _impl

  [ "${STEP_RESULTS[-1]}" = "ok" ]
  [ -e "$_ran_file" ]
}

@test "step_todo: units críticas sem restart viram a recomendação de reboot" {
  STEP_NAMES=("Reiniciar serviços com libs antigas")
  STEP_RESULTS=(); STEP_TIMES=(); STEP_REASONS=()
  STEP_START=$SECONDS
  REBOOT_RECOMMENDATION=""
  STEP_REASON="$(protected_units_reason NetworkManager.service)"
  write_step_event_json() { :; }

  step_todo
  [[ "$REBOOT_RECOMMENDATION" == *"NetworkManager.service"* ]]
}

@test "step_todo: recomendação já registrada não é sobrescrita" {
  STEP_NAMES=("Reiniciar serviços com libs antigas")
  STEP_RESULTS=(); STEP_TIMES=(); STEP_REASONS=()
  STEP_START=$SECONDS
  REBOOT_RECOMMENDATION="kernel 7.0.11 => 7.0.12"
  STEP_REASON="$(protected_units_reason NetworkManager.service)"
  write_step_event_json() { :; }

  step_todo
  [ "$REBOOT_RECOMMENDATION" = "kernel 7.0.11 => 7.0.12" ]
}

# ── NETWORK_TRANSIENT_RE: respostas HTTP transitórias (429 / 5xx) ────────────
# Regressão real: `hermes update` recusado pelo rate limit do GitHub emitia
# "error: RPC failed; HTTP 429 curl 22 The requested URL returned error: 429"
# e o step fechava como fail duro. 429 e os 5xx de gateway são transitórios por
# definição — o servidor pede retry e o full-upgrade não tem o que corrigir.

@test "NETWORK_TRANSIENT_RE: casa o rate limit HTTP 429 do GitHub (hermes)" {
  local msg='error: RPC failed; HTTP 429 curl 22 The requested URL returned error: 429'
  grep -qiE "$NETWORK_TRANSIENT_RE" <<<"$msg"
}

@test "NETWORK_TRANSIENT_RE: casa rate limit textual e 5xx de gateway" {
  grep -qiE "$NETWORK_TRANSIENT_RE" <<<'API rate limit exceeded for user'
  grep -qiE "$NETWORK_TRANSIENT_RE" <<<'You have exceeded a secondary rate limit'
  grep -qiE "$NETWORK_TRANSIENT_RE" <<<'HTTP 503 Service Unavailable'
  grep -qiE "$NETWORK_TRANSIENT_RE" <<<'The requested URL returned error: 502'
  grep -qiE "$NETWORK_TRANSIENT_RE" <<<'504 Gateway Timeout'
  # Forma crua do VSCode/Code-OSS contra o open-vsx (run real 2026-09-17):
  # `code --update-extensions` imprime só "Server returned 503" com rc=1.
  grep -qiE "$NETWORK_TRANSIENT_RE" <<<'Server returned 503'
}

@test "NETWORK_TRANSIENT_RE: NÃO casa os 4xx permanentes de GIT_REMOTE_GONE_RE" {
  # 401/403/404 continuam sendo pendência do usuário (remote morto/credencial
  # revogada), nunca retry automático — senão o step "recupera" para sempre.
  ! grep -qiE "$NETWORK_TRANSIENT_RE" <<<'The requested URL returned error: 403'
  ! grep -qiE "$NETWORK_TRANSIENT_RE" <<<'The requested URL returned error: 404'
  ! grep -qiE "$NETWORK_TRANSIENT_RE" <<<'remote: Repository not found'
}

@test "GIT_REMOTE_GONE_RE: continua casando os 4xx permanentes" {
  grep -qiE "$GIT_REMOTE_GONE_RE" <<<'The requested URL returned error: 403'
  grep -qiE "$GIT_REMOTE_GONE_RE" <<<'remote: Repository not found'
}

# ── merge_skip_lists / cargo_crate_version ────────────────────────────────────

@test "merge_skip_lists: une config e ambiente sem duplicar" {
  run merge_skip_lists "Atualizar A,Atualizar B" "Atualizar B,Backup em nuvem"
  [ "$status" -eq 0 ]
  [ "$output" = "Atualizar A,Atualizar B,Backup em nuvem" ]
}

@test "merge_skip_lists: listas vazias somem e espaços são aparados" {
  run merge_skip_lists "" "  Atualizar A , , Atualizar B  "
  [ "$output" = "Atualizar A,Atualizar B" ]
  run merge_skip_lists "" ""
  [ "$output" = "" ]
}

@test "cargo_crate_version: lê a versão da linha do crate" {
  list="$(printf 'cargo-outdated v0.19.0:\n    cargo-outdated\nripgrep v14.1.0:\n    rg\n')"
  run cargo_crate_version cargo-outdated "$list"
  [ "$output" = "0.19.0" ]
  run cargo_crate_version rg "$list"
  [ "$output" = "" ]
}

# ── github_api_token / github_api_get ─────────────────────────────────────────
# Sem token a REST API limita a 60 req/h por IP; um run real estourou o limite
# (ZAP e Artcraft com HTTP 403). O token nunca pode ir para argv (visível em ps).

@test "github_api_token: prefere GITHUB_TOKEN, depois GH_TOKEN, depois gh auth token" {
  gh() { printf 'from-gh'; }
  has() { [[ "$1" == gh ]]; }
  GITHUB_TOKEN=a GH_TOKEN=b run github_api_token
  [ "$output" = "a" ]
  GITHUB_TOKEN='' GH_TOKEN=b run github_api_token
  [ "$output" = "b" ]
  unset GITHUB_TOKEN GH_TOKEN
  timeout() { shift; "$@"; }
  run github_api_token
  [ "$output" = "from-gh" ]
}

@test "github_api_token: sem token e sem gh => rc 1" {
  unset GITHUB_TOKEN GH_TOKEN
  has() { return 1; }
  run github_api_token
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test "github_api_get: token vai por stdin (-K -), nunca em argv" {
  GITHUB_TOKEN=s3cr3t
  curl() {
    printf 'ARGS:%s\n' "$*"
    if [[ " $* " == *" -K - "* ]]; then printf 'STDIN:'; cat; fi
  }
  run github_api_get https://api.github.com/repos/o/r/releases/latest
  [ "$status" -eq 0 ]
  [[ "$output" == *"STDIN:header = \"Authorization: Bearer s3cr3t\""* ]]
  local args
  args="$(grep 'ARGS:' <<<"$output")"
  [[ -n "$args" && "$args" != *s3cr3t* ]]
}

@test "github_api_get: token rejeitado refaz a consulta anônima" {
  GITHUB_TOKEN=expirado
  curl() {
    if [[ " $* " == *" -K - "* ]]; then cat >/dev/null; return 22; fi
    printf '{"tag_name":"v1.0.0"}\n'
  }
  run github_api_get https://api.github.com/repos/o/r/releases/latest
  [ "$status" -eq 0 ]
  [ "$output" = '{"tag_name":"v1.0.0"}' ]
}

@test "github_api_get: recusa URL fora da API (token não vaza para outro host)" {
  GITHUB_TOKEN=s3cr3t
  curl() { printf 'chamado'; }
  run github_api_get https://example.com/x
  [ "$status" -eq 2 ]
  [ -z "$output" ]
}

# ── token dedicado e token para updaters de terceiros ─────────────────────────

@test "github_token_from_file: lê arquivo 600 e descarta espaços/quebra de linha" {
  GITHUB_TOKEN_FILE="$BATS_TEST_TMPDIR/tok"
  printf 'github_pat_abc  \n' > "$GITHUB_TOKEN_FILE"; chmod 600 "$GITHUB_TOKEN_FILE"
  run github_token_from_file
  [ "$status" -eq 0 ]
  [ "$output" = "github_pat_abc" ]
}

@test "github_token_from_file: arquivo legível por grupo/outros é recusado (rc 2)" {
  GITHUB_TOKEN_FILE="$BATS_TEST_TMPDIR/tok"
  printf 'github_pat_abc\n' > "$GITHUB_TOKEN_FILE"; chmod 644 "$GITHUB_TOKEN_FILE"
  run github_token_from_file
  [ "$status" -eq 2 ]
  [ -z "$output" ]
}

@test "github_api_token: arquivo dedicado vem antes do gh auth token" {
  unset GITHUB_TOKEN GH_TOKEN
  GITHUB_TOKEN_FILE="$BATS_TEST_TMPDIR/tok"
  printf 'dedicado\n' > "$GITHUB_TOKEN_FILE"; chmod 600 "$GITHUB_TOKEN_FILE"
  has() { [[ "$1" == gh ]]; }
  gh() { printf 'do-gh'; }
  timeout() { shift; "$@"; }
  run github_api_token
  [ "$output" = "dedicado" ]
}

@test "github_updater_token: não entrega o token do gh sem opt-in explícito" {
  unset GITHUB_TOKEN GH_TOKEN
  GITHUB_TOKEN_FILE="$BATS_TEST_TMPDIR/nao-existe"
  has() { [[ "$1" == gh ]]; }
  gh() { printf 'do-gh'; }
  timeout() { shift; "$@"; }
  GITHUB_UPDATER_TOKEN_FROM_GH=0
  run github_updater_token
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  GITHUB_UPDATER_TOKEN_FROM_GH=1
  run github_updater_token
  [ "$output" = "do-gh" ]
}

@test "with_updater_github_token: token só no ambiente do processo, nunca no run" {
  unset GITHUB_TOKEN GH_TOKEN GITHUB_ACCESS_TOKEN
  GITHUB_TOKEN_FILE="$BATS_TEST_TMPDIR/tok"
  printf 'dedicado\n' > "$GITHUB_TOKEN_FILE"; chmod 600 "$GITHUB_TOKEN_FILE"
  run with_updater_github_token sh -c 'printf "%s|%s" "$GITHUB_TOKEN" "$GITHUB_ACCESS_TOKEN"'
  [ "$output" = "dedicado|dedicado" ]
  [ -z "${GITHUB_TOKEN:-}" ]
}

@test "with_updater_github_token: sem token roda o comando anônimo" {
  unset GITHUB_TOKEN GH_TOKEN
  GITHUB_TOKEN_FILE="$BATS_TEST_TMPDIR/nao-existe"
  GITHUB_UPDATER_TOKEN_FROM_GH=0
  run with_updater_github_token sh -c 'printf "[%s]" "${GITHUB_TOKEN:-}"'
  [ "$status" -eq 0 ]
  [ "$output" = "[]" ]
}

# Caso real: token colado no nano veio com NBSP (c2 a0) na frente.
@test "github_token_from_file: remove NBSP/BOM e outros bytes fora do alfabeto do token" {
  GITHUB_TOKEN_FILE="$BATS_TEST_TMPDIR/tok"
  printf '\xc2\xa0\xef\xbb\xbfgithub_pat_AbC123\r\n' > "$GITHUB_TOKEN_FILE"; chmod 600 "$GITHUB_TOKEN_FILE"
  run github_token_from_file
  [ "$status" -eq 0 ]
  [ "$output" = "github_pat_AbC123" ]
}

# ── fetch_network_text ────────────────────────────────────────────────────────

@test "fetch_network_text: corpo vai ao stdout, não ao log, e stderr não se mistura" {
  curl() { printf '#!/bin/sh\necho ok\n'; printf 'curl: aviso qualquer\n' >&2; }
  local logged=""
  log_raw() { logged+="$*"; }
  body="$(fetch_network_text https://exemplo/install.sh)"
  [ "$body" = $'#!/bin/sh\necho ok' ]
  [ -z "$logged" ]
}

@test "fetch_network_text: timeout do curl (rc 28) vira RC_WARN" {
  curl() { printf 'curl: (28) Operation timed out\n' >&2; return 28; }
  log() { :; }; log_raw() { :; }
  fetch_network_text https://exemplo/x && rc=0 || rc=$?
  [ "$rc" -eq "$RC_WARN" ]
}

@test "fetch_network_text: HTTP 404 (rc 22) não vira aviso de rede" {
  curl() { printf 'curl: (22) The requested URL returned error: 404\n' >&2; return 22; }
  log() { :; }; log_raw() { :; }
  fetch_network_text https://exemplo/x && rc=0 || rc=$?
  [ "$rc" -eq 22 ]
}
