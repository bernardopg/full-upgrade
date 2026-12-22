#!/usr/bin/env bats
# tests/doctor.bats — funções puras de auditoria (lib/steps/doctor.sh).

load test_helper

setup() {
  load_libs
  # shellcheck source=/dev/null
  for _p in "${FU_LIB}"/steps/doctor/*.sh; do source "$_p"; done; unset _p
}

# ── FWUPD_HSI_MIN: limiar configurável do aviso de HSI ─────────────────────────

_stub_fwupd_hsi1() {
  has() { [[ "$1" == fwupdmgr ]]; }
  fwupdmgr() { printf 'Host Security ID: HSI:1 (v2.1.7)\n\nHSI-1\n  ✔ UEFI Secure Boot: Enabled\nHSI-2\n  ✘ IOMMU: Not found\n'; }
}

@test "fwupd security: HSI:1 com o padrão (FWUPD_HSI_MIN=2) é aviso" {
  _stub_fwupd_hsi1
  unset FWUPD_HSI_MIN
  run doctor_fwupd_security
  [ "$status" -eq "$RC_WARN" ]
}

@test "fwupd security: HSI:1 com FWUPD_HSI_MIN=1 é aceito" {
  _stub_fwupd_hsi1
  FWUPD_HSI_MIN=1
  run doctor_fwupd_security
  [ "$status" -eq 0 ]
}

# ── fwupd 2.1.7: Locked MTD sem dados não é regressão da máquina ─────────────

@test "fwupd HSI:1: somente Locked MTD não suportado é lacuna de medição" {
  local out
  out=$'HSI-1\n✔ TPM v2.0: Encontrado\n\n\e[1mHSI-2\e[0m\n✘ Locked MTD: Não suportado\n✘ Locked MTD: Não suportado\n\nHSI-3\n✔ CET Platform: Suportado'
  run fwupd_hsi_only_mtd_measurement_gap "$out" 1
  [ "$status" -eq 0 ]
}

@test "fwupd HSI:1: bloqueador real adicional continua acionável" {
  local out
  out=$'HSI-2\n✘ Locked MTD: Not supported\n✘ IOMMU: Disabled\n\nHSI-3'
  run fwupd_hsi_only_mtd_measurement_gap "$out" 1
  [ "$status" -ne 0 ]
}

@test "fwupd: helper não mascara HSI:0 nem nível já aceitável" {
  local out=$'HSI-2\n✘ Locked MTD: Not supported\n\nHSI-3'
  run fwupd_hsi_only_mtd_measurement_gap "$out" 0
  [ "$status" -ne 0 ]
  run fwupd_hsi_only_mtd_measurement_gap "$out" 2
  [ "$status" -ne 0 ]
}

# ── resumo da tabela de security (evita despejar ~55 linhas no terminal) ─────

@test "fwupd_security_failed_attrs: extrai o nome do atributo, sem o valor" {
  local out=$'HSI-2\n✘ Locked MTD:                    Não suportado\n✔ IOMMU: Habilitado'
  run fwupd_security_failed_attrs "$out"
  [ "$output" = "Locked MTD" ]
}

@test "fwupd_security_failed_attrs: atributo repetido aparece uma vez só" {
  local out=$'✘ Locked MTD: Não suportado\n✘ Locked MTD: Não suportado'
  run fwupd_security_failed_attrs "$out"
  [ "$output" = "Locked MTD" ]
}

@test "fwupd_security_failed_attrs: ignora o bloco de histórico com data" {
  local out=$'✘ RAM criptografada: Não suportado\n2026-03-13 18:11:41:  ✘ Kernel está contaminado'
  run fwupd_security_failed_attrs "$out"
  [ "$output" = "RAM criptografada" ]
}

@test "fwupd_security_failed_attrs: tabela sem ✘ devolve vazio" {
  local out=$'HSI-1\n✔ TPM v2.0: Encontrado\n✔ IOMMU: Habilitado'
  run fwupd_security_failed_attrs "$out"
  [ -z "$output" ]
}

@test "fwupd_security_failed_attrs: escapes ANSI não vazam para o nome" {
  local out
  out=$'\e[1mHSI-2\e[0m\n✘ Secure boot de UEFI:  \e[31m\e[1mDesabilitado\e[0m'
  run fwupd_security_failed_attrs "$out"
  [ "$output" = "Secure boot de UEFI" ]
}

@test "systemd_running_version: extrai versão Arch completa do parêntese" {
  run systemd_running_version "systemd 261 (261-1-arch)"
  [ "$status" -eq 0 ]
  [ "$output" = "261-1" ]
}

@test "systemd_running_version: preserva minor (257.8-1)" {
  run systemd_running_version "systemd 257 (257.8-1-arch)"
  [ "$output" = "257.8-1" ]
}

@test "systemd_running_version: parêntese sem sufixo -arch" {
  run systemd_running_version "systemd 254 (254)"
  [ "$output" = "254" ]
}

@test "systemd_running_version: sem parêntese cai no major do token" {
  run systemd_running_version "systemd 261"
  [ "$output" = "261" ]
}

@test "systemd_running_version: regressão — não falso-positiva após reboot" {
  # Versão em execução (parêntese) deve bater com a do pacman ("261-1"),
  # evitando 'reboot pendente' permanente que o antigo cut -d. -f1 causava.
  running="$(systemd_running_version "systemd 261 (261-1-arch)")"
  installed="261-1"
  [ "$running" = "$installed" ]
}

# ── restart_stale_services: proteção da sessão ────────────────────────────────

@test "restart_stale_services: nunca reinicia display manager da sessão" {
  QUIET=0
  RESTART_SERVICES=1
  ASSUME_YES=1
  STEP_REASON=""
  calls="${BATS_TEST_TMPDIR}/restart-calls"
  : >"$calls"
  export calls

  _doctor_sudo_ok() { return 0; }
  has() { [[ "$1" == checkservices || "$1" == systemctl ]]; }
  sudo() {
    [[ "$1 $2 $3 $4 $5 $6" == "-n checkservices -P -L -F -R" ]] || return 1
    printf '%s\n' \
      "'greetd.service'" \
      "'postgresql.service'"
  }
  systemctl() {
    [[ "$1" == show ]] && printf '%s\n' 'greetd.service display-manager.service'
  }
  run_logged() { printf '%s\n' "$*" >>"$calls"; }

  run restart_stale_services

  # Unit protegida só carrega as libs no próximo reboot: nota, não todo.
  [ "$status" -eq 0 ]
  [[ "$output" == *"greetd.service"*"NÃO"* || "$output" == *"NÃO"*"greetd.service"* ]]
  grep -q 'systemctl restart postgresql.service' "$calls"
  ! grep -q 'systemctl restart greetd.service' "$calls"
}

# ── usage_pct_severity (classificação de uso disco/inodes) ────────────────────
@test "usage_pct_severity: >=95 => todo" {
  run usage_pct_severity 95;  [ "$output" = "todo" ]
  run usage_pct_severity 99;  [ "$output" = "todo" ]
  run usage_pct_severity 100; [ "$output" = "todo" ]
}

@test "usage_pct_severity: 90..94 => warn" {
  run usage_pct_severity 90; [ "$output" = "warn" ]
  run usage_pct_severity 94; [ "$output" = "warn" ]
}

@test "usage_pct_severity: <90 => ok" {
  run usage_pct_severity 0;  [ "$output" = "ok" ]
  run usage_pct_severity 89; [ "$output" = "ok" ]
}

@test "usage_pct_severity: aceita sufixo % e ignora não-numérico" {
  run usage_pct_severity "96%"; [ "$output" = "todo" ]
  run usage_pct_severity "-";   [ "$output" = "ok" ]
  run usage_pct_severity "";    [ "$output" = "ok" ]
}

# ── http_code_class (classificação de status HTTP) ────────────────────────────
@test "http_code_class: 2xx/3xx => ok" {
  run http_code_class 200; [ "$output" = "ok" ]
  run http_code_class 204; [ "$output" = "ok" ]
  run http_code_class 301; [ "$output" = "ok" ]
}

@test "http_code_class: 4xx/5xx/vazio => fail" {
  run http_code_class 404; [ "$output" = "fail" ]
  run http_code_class 500; [ "$output" = "fail" ]
  run http_code_class "";  [ "$output" = "fail" ]
}

# ── smart_health_class ────────────────────────────────────────────────────────
@test "smart_health_class: PASSED/OK => ok" {
  run smart_health_class PASSED; [ "$output" = "ok" ]
  run smart_health_class OK;     [ "$output" = "ok" ]
}

@test "smart_health_class: vazio => unknown; outro => todo" {
  run smart_health_class "";       [ "$output" = "unknown" ]
  run smart_health_class FAILING;  [ "$output" = "todo" ]
  run smart_health_class FAILED;   [ "$output" = "todo" ]
}

@test "smart_failed_causes: extrai o motivo do FAILED (temperatura de NVMe)" {
  local out=$'SMART overall-health self-assessment test result: FAILED!\n- temperature is above or below threshold\n'
  run smart_failed_causes "$out"
  [ "$output" = "temperature is above or below threshold" ]
  run smart_failed_causes "SMART overall-health self-assessment test result: PASSED"
  [ -z "$output" ]
}

# ── smart_counter_severity ────────────────────────────────────────────────────
@test "smart_counter_severity: >0 => warn" {
  run smart_counter_severity 1;   [ "$output" = "warn" ]
  run smart_counter_severity 42;  [ "$output" = "warn" ]
}

@test "smart_counter_severity: 0/vazio/não-numérico => ok" {
  run smart_counter_severity 0;   [ "$output" = "ok" ]
  run smart_counter_severity "";  [ "$output" = "ok" ]
  run smart_counter_severity "-"; [ "$output" = "ok" ]
}

# ── bootctl_status_field ──────────────────────────────────────────────────────
@test "bootctl_status_field: extrai linux e initrd" {
  out=$'Default Boot Loader Entry:\n        title: Arch Linux\n        linux: /vmlinuz-linux\n        initrd: /initramfs-linux.img'
  run bootctl_status_field "$out" linux
  [ "$output" = "/vmlinuz-linux" ]
  run bootctl_status_field "$out" initrd
  [ "$output" = "/initramfs-linux.img" ]
}

@test "bootctl_status_field: normaliza barras duplicadas do bootctl" {
  out=$'Default Boot Loader Entry:\n        linux: /boot//vmlinuz-linux\n        initrd: /boot///intel-ucode.img'
  run bootctl_status_field "$out" linux
  [ "$output" = "/boot/vmlinuz-linux" ]
  run bootctl_status_field "$out" initrd
  [ "$output" = "/boot/intel-ucode.img" ]
}

@test "bootctl_status_field: extrai title da entrada padrão" {
  out=$'Default Boot Loader Entry:\n        title: Arch Linux'
  run bootctl_status_field "$out" title
  [ "$output" = "Arch Linux " ]
}

@test "bootctl_status_field: campo ausente => vazio" {
  out=$'Default Boot Loader Entry:\n        title: Arch'
  run bootctl_status_field "$out" linux
  [ -z "$output" ]
}

# ── pacman_qk_filter_noise (filtra falsos-positivos do pacman -Qkq) ────────────
@test "pacman_qk_filter_noise: remove linhas que casam padrões de ruído" {
  out=$'hicolor-icon-theme /usr/share/icons/hicolor/256x256@2/x.png\nfoo /usr/bin/foo: arquivo modificado\nbar /usr/lib/__pycache__/m.pyc'
  run pacman_qk_filter_noise '^hicolor-icon-theme /usr/share/icons/hicolor/256x256@2/' '/__pycache__/[^ ]*\.py[co]$' <<<"$out"
  [ "$output" = "foo /usr/bin/foo: arquivo modificado" ]
}

@test "pacman_qk_filter_noise: sem padrões => mantém linhas não-vazias" {
  out=$'a\n\nb'
  run pacman_qk_filter_noise <<<"$out"
  [ "${lines[0]}" = "a" ]
  [ "${lines[1]}" = "b" ]
  [ "${#lines[@]}" -eq 2 ]
}

@test "pacman_qk_filter_noise: tudo ruído => vazio" {
  out=$'intel-ucode /boot/intel-ucode.img'
  run pacman_qk_filter_noise '^intel-ucode /boot/intel-ucode.img$' <<<"$out"
  [ -z "$output" ]
}

# ── journal_strip_prefix (normaliza linhas do journal) ────────────────────────
@test "journal_strip_prefix: remove timestamp/host/unit deixando a mensagem" {
  line="2026-06-30T10:00:00+0000 host kernel: ACPI BIOS Error (bug): algo"
  run journal_strip_prefix <<<"$line"
  [ "$output" = "ACPI BIOS Error (bug): algo" ]
}

@test "journal_strip_prefix: descarta linhas vazias e frames de stack" {
  in=$'2026-06-30T10:00:00+0000 host app: msg real\n   #3 0xdeadbeef foo()\nStack trace of thread 123'
  run journal_strip_prefix <<<"$in"
  [ "$output" = "msg real" ]
}

# ── journal_group_signatures (agrupa por frequência) ──────────────────────────
@test "journal_group_signatures: conta e ordena por frequência decrescente" {
  in=$'erro A\nerro B\nerro A\nerro A'
  run journal_group_signatures <<<"$in"
  # primeira linha é a mais frequente (erro A, 3x)
  [[ "${lines[0]}" =~ 3.*erro\ A ]]
  [[ "${lines[1]}" =~ 1.*erro\ B ]]
}

# ── journal_signature_class (classificação de ruído pós-filtro) ───────────────
@test "journal_signature_class: ZapZap/ThemeContext é benigno" {
  run journal_signature_class '5 [ZapZap WAWeb Theme Controller] Unable to find WhatsApp Web ThemeContext after 60000 milliseconds.'
  [ "$output" = "benign" ]
}

@test "journal_signature_class: promise DisconnectedError é benigno" {
  run journal_signature_class '7 Uncaught (in promise) DisconnectedError: DisconnectedError, EndCause = 72'
  [ "$output" = "benign" ]
}

@test "journal_signature_class: Bluetooth AVDTP/PipeWire é benigno" {
  run journal_signature_class '1 profiles/audio/avdtp.c:handle_unanswered_req() No reply to Start request'
  [ "$output" = "benign" ]
  run journal_signature_class '1 pw.node: (bluez_output.XX) running -> error (Received error event)'
  [ "$output" = "benign" ]
}

@test "journal_signature_class: I/O error é acionável" {
  run journal_signature_class '1 kernel: Buffer I/O error on dev nvme0n1'
  [ "$output" = "actionable" ]
}

@test "journal_signature_class: desconhecido permanece unknown" {
  run journal_signature_class '1 app: some brand new failure'
  [ "$output" = "unknown" ]
}

@test "journal_effective_signature_class: erro antigo do tray ativo vira benigno" {
  has() { [[ "$1" == systemctl ]]; }
  systemctl() { return 0; }
  run journal_effective_signature_class '369 full-upgrade-tray.service: Failed at step EXEC spawning /home/user/.local/bin/full-upgrade: No such file or directory'
  [ "$output" = "benign" ]
}

@test "journal_effective_signature_class: erro do tray ainda quebrado permanece unknown" {
  has() { [[ "$1" == systemctl ]]; }
  systemctl() { return 3; }
  run journal_effective_signature_class '369 full-upgrade-tray.service: Failed at step EXEC spawning /home/user/.local/bin/full-upgrade: No such file or directory'
  [ "$output" = "unknown" ]
}

@test "journal_effective_signature_class: erro antigo do dmail ativo vira benigno" {
  has() { [[ "$1" == systemctl ]]; }
  systemctl() { [[ "$*" == "--user is-active dmail.service" ]]; }
  run journal_effective_signature_class '1 /home/user/.config/systemd/user/dmail.service:9: Neither a valid executable name nor an absolute path: ~/.local/bin/dmail'
  [ "$output" = "benign" ]
}

@test "journal_effective_signature_class: Battery Warning recuperado vira benigno" {
  has() { [[ "$1" == systemctl ]]; }
  systemctl() {
    [[ "$*" == *"-p Result --value"* ]] && { printf 'success\n'; return 0; }
    [[ "$*" == *"-p ExecMainStatus --value"* ]] && { printf '0\n'; return 0; }
    return 1
  }
  run journal_effective_signature_class '1 Failed to start Battery Low Warning Check.'
  [ "$output" = "benign" ]
}

@test "journal_effective_signature_class: Battery Warning ainda falhando permanece unknown" {
  has() { [[ "$1" == systemctl ]]; }
  systemctl() { printf 'exit-code\n'; }
  run journal_effective_signature_class '1 Failed to start Battery Low Warning Check.'
  [ "$output" = "unknown" ]
}

@test "journal_usb_unplug_error_port: extrai a porta de erros de URB -71/-19" {
  run journal_usb_unplug_error_port '1 usb 3-3: stat urb: status -71'
  [ "$status" -eq 0 ] && [ "$output" = "3-3" ]
  run journal_usb_unplug_error_port '2 usb 3-9.2: 3:1: usb_set_interface failed (-19)'
  [ "$status" -eq 0 ] && [ "$output" = "3-9.2" ]
  run journal_usb_unplug_error_port '1 usb 3-9.2: cannot submit urb (err = -19)'
  [ "$output" = "3-9.2" ]
}

@test "journal_usb_unplug_error_port: ignora outros erros USB e códigos" {
  run journal_usb_unplug_error_port '1089 usb 3-9-port2: Cannot enable. Maybe the USB cable is bad?'
  [ "$status" -ne 0 ]
  run journal_usb_unplug_error_port '1 usb 3-3: stat urb: status -710'
  [ "$status" -ne 0 ]
  run journal_usb_unplug_error_port '1 kernel: Buffer I/O error on dev sda'
  [ "$status" -ne 0 ]
}

@test "journal_effective_signature_class: -71 de porta que desconectou no run vira benigno" {
  has() { [[ "$1" == journalctl ]]; }
  journalctl() { printf 'usb 3-3: USB disconnect, device number 2\nusb 3-3: stat urb: status -71\n'; }
  RUN_START_ISO="2026-12-15T19:45:52-03:00"
  run journal_effective_signature_class '1 usb 3-3: stat urb: status -71'
  [ "$output" = "benign" ]
  run journal_effective_signature_class '1 usb 3-3: cmd cmplt err -71'
  [ "$output" = "benign" ]
}

@test "journal_effective_signature_class: -71 sem desconexão da porta permanece unknown" {
  has() { [[ "$1" == journalctl ]]; }
  journalctl() { printf 'usb 3-30: USB disconnect, device number 2\nusb 3-3: stat urb: status -71\n'; }
  run journal_effective_signature_class '1 usb 3-3: stat urb: status -71'
  [ "$output" = "unknown" ]
}

@test "journal_signature_class: coredump é acionável" {
  run journal_signature_class '2 Process 841215 (antigravity-ide) of user 1000 dumped core.'
  [ "$output" = "actionable" ]
}

@test "journal_hint_for: coredump aponta coredumpctl" {
  run journal_hint_for 'Process 841215 (antigravity-ide) of user 1000 dumped core.'
  [[ "$output" == *"coredumpctl"* ]]
}

# ── doctor_journal_errors: filtro de ruído (incl. USB enum failures) ──────────
# Erros de enumeração USB (device descriptor read error -32/-71, unable to
# enumerate, power cycle) são hardware não-acionável — o kernel já desiste.
# Devem ser filtrados como ruído, mas um erro real (ex.: I/O de disco) ainda
# surfaced como warn.

# Helper: mocka journalctl para devolver $1 (linhas) e has() p/ journalctl.
_mock_journal() {
  export _MOCK_JOURNAL_OUT="$1"
  has() { [[ "$1" == journalctl ]]; }
  journalctl() { printf '%s\n' "$_MOCK_JOURNAL_OUT"; }
}

_mock_journal_scoped() {
  export _MOCK_JOURNAL_OUT="$1" _MOCK_JOURNAL_RECENT="$2"
  has() { [[ "$1" == journalctl ]]; }
  journalctl() {
    if [[ "$*" == *"--since"* ]]; then
      printf '%s\n' "$_MOCK_JOURNAL_RECENT"
    else
      printf '%s\n' "$_MOCK_JOURNAL_OUT"
    fi
  }
}

@test "journal_errors: erro histórico não contamina o run atual" {
  QUIET=0 LOG_FILE=/dev/null RUN_START_ISO="2026-07-12T22:49:14-03:00"
  _mock_journal_scoped 'Process 123 (electron) of user 1000 dumped core.' ''
  run doctor_journal_errors
  [ "$status" -eq 0 ]
  [[ "$output" == *"históricas"* ]]
}

@test "journal_errors: erro novo durante o run mantém RC_WARN" {
  QUIET=0 LOG_FILE=/dev/null RUN_START_ISO="2026-07-12T22:49:14-03:00"
  _mock_journal_scoped 'nvme0n1: I/O error dev=nvme0n1 op=read' 'nvme0n1: I/O error dev=nvme0n1 op=read'
  run doctor_journal_errors
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" == *"durante o run"* ]]
}

@test "journal_errors: só erros USB de enumeração => filtrados (rc 0)" {
  QUIET=0 LOG_FILE=/dev/null
  _mock_journal $'usb 3-9.3: device descriptor read/64, error -32\nusb 3-9-port3: unable to enumerate USB device\nusb 3-9.3: device not accepting address 9, error -71'
  run doctor_journal_errors
  [ "$status" -eq 0 ]
  [[ "$output" == *"ruído conhecido filtrado"* ]]
  [[ "$output" != *"unable to enumerate"* ]]
}

@test "journal_errors: erro real (I/O disco) => mantém RC_WARN" {
  QUIET=0 LOG_FILE=/dev/null
  _mock_journal 'sd 0:0:0:0: [sda] tag#0 FAILED Result: hostbyte=DID_ERROR'
  run doctor_journal_errors
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" == *"FAILED Result"* ]]
}

@test "journal_errors: USB + erro real => só o real surfaced" {
  QUIET=0 LOG_FILE=/dev/null
  _mock_journal $'usb 3-9.3: device descriptor read/64, error -32\nnvme0n1: I/O error dev=sda op=read'
  run doctor_journal_errors
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" == *"I/O error"* ]]
  [[ "$output" != *"descriptor read"* ]]
}

@test "journal_errors: enumeração USB bem-sucedida NÃO é filtrada" {
  # 'new high-speed USB device' / 'New USB device found' são info, não erro,
  # mas confirmamos que os padrões de filtro NÃO os casam (não mascarar
  # detecção de dispositivo novo). São priority<=3? Provavelmente não chegam
  # ao doctor, mas garantimos que o regex é específico o bastante.
  QUIET=0 LOG_FILE=/dev/null
  _mock_journal $'usb 3-9: new high-speed USB device number 4 using xhci_hcd'
  run doctor_journal_errors
  # Essa linha não casa nenhum padrão de ruído → surfaced (não filtrada).
  [[ "$output" == *"new high-speed USB device"* ]]
}

@test "journal_errors: journal vazio => rc 0, sem erros" {
  QUIET=0 LOG_FILE=/dev/null
  _mock_journal ''
  run doctor_journal_errors
  [ "$status" -eq 0 ]
  [[ "$output" == *"Nenhum erro crítico"* ]]
}

@test "journal_errors: flood de unit em loop (80k linhas) termina rápido" {
  # Regressão real: uma unit --user órfã com Restart=always falhava a cada 2s e
  # deixou ~83k linhas (14 MB) no -p3 do boot. O teste de vazio via
  # "${output//[[:space:]]/}" é quadrático no bash e estourou o timeout de 30s
  # do catálogo sem chegar ao filtro. O limite abaixo é folgado para CI lento;
  # a versão quadrática não termina nem em minutos.
  #
  # O flood é gerado dentro do mock, sem export: 14 MB no ambiente fariam todo
  # comando externo falhar com E2BIG e o teste passaria por engano.
  QUIET=0 LOG_FILE=/dev/null
  has() { [[ "$1" == journalctl ]]; }
  journalctl() {
    local i
    for ((i = 0; i < 40000; i++)); do
      printf '2026-09-25T00:24:00-03:00 host systemd[729]: orphan.service: Failed to set up standard output: No such file or directory\n'
      printf '2026-09-25T00:24:00-03:00 host systemd[729]: orphan.service: Failed at step STDOUT spawning /nope: No such file or directory\n'
    done
  }
  local start=$SECONDS
  run doctor_journal_errors
  (( SECONDS - start < 20 ))
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" == *"orphan.service"* ]]
}

# ── doctor_recurrent_coredumps (crash recorrente por programa) ────────────────

_mock_coredumpctl() {
  export _MOCK_CORE_WINDOW="$1" _MOCK_CORE_RECENT="$2"
  has() { [[ "$1" == coredumpctl ]]; }
  # A janela curta (-2d) e a larga (-14d) são distinguidas pelo argumento
  # --since, exatamente como o step as emite.
  coredumpctl() {
    if [[ "$*" == *"-2d"* ]]; then
      [[ -n "$_MOCK_CORE_RECENT" ]] || return 1
      printf '%s\n' "$_MOCK_CORE_RECENT"
    else
      [[ -n "$_MOCK_CORE_WINDOW" ]] || return 1
      printf '%s\n' "$_MOCK_CORE_WINDOW"
    fi
  }
}

@test "coredump_group_by_executable: agrupa por basename, não por caminho" {
  # AppImage extrai num diretório novo a cada execução: agrupar por caminho
  # esconderia a recorrência.
  in=$'Thu 2026-07-30 00:38:57 -03 1 1000 1000 SIGTRAP present /tmp/appimage_extracted_aaa/hub 7.5M\nThu 2026-07-30 01:27:25 -03 2 0 0 SIGTRAP inaccessible /tmp/appimage_extracted_bbb/hub -\nThu 2026-07-30 01:53:13 -03 3 1000 1000 SIGSEGV present /opt/x/cli 145.9K'
  run coredump_group_by_executable <<<"$in"
  [[ "${lines[0]}" == "2 hub /tmp/appimage_extracted_bbb/hub" ]]
  [[ "${lines[1]}" == "1 cli /opt/x/cli" ]]
}

@test "coredump_group_by_executable: acha o executável mesmo com colunas variáveis" {
  # COREFILE varia (present/inaccessible/none) e SIZE some quando o dump já foi
  # removido — por isso o executável é o primeiro campo absoluto, não $10.
  in=$'Thu 2026-07-30 01:27:25 -03 2641601 0 0 SIGTRAP none /usr/bin/prog\nThu 2026-07-30 01:53:13 -03 2726827 1000 1000 SIGSEGV present /usr/bin/prog 145.9K'
  run coredump_group_by_executable <<<"$in"
  [[ "${lines[0]}" == "2 prog /usr/bin/prog" ]]
}

@test "recurrent_coredumps: 3+ crashes com ocorrência recente => todo" {
  QUIET=0 LOG_FILE=/dev/null
  STEP_REASON=""
  local crash="Sat 2026-08-01 23:13:52 -03 40031 1000 1000 SIGSEGV present /opt/x/vpn-cli 140K"
  _mock_coredumpctl "$crash"$'\n'"$crash"$'\n'"$crash" "$crash"
  run doctor_recurrent_coredumps
  [ "$status" -eq "$RC_TODO" ]
  [[ "$output" == *"Crash recorrente ativo"* ]]
  [[ "$output" == *"vpn-cli (3x)"* ]]
}

@test "recurrent_coredumps: executável saciado via COREDUMP_IGNORE_EXE não vira todo" {
  # ffmpeg de um probe ativo próprio que sonda streams hostis de propósito:
  # crash é esperado e não deve poluir o Doctor com TODO eterno.
  QUIET=0 LOG_FILE=/dev/null
  STEP_REASON=""
  COREDUMP_IGNORE_EXE="ffmpeg"
  local crash="Sat 2026-08-01 23:13:52 -03 40031 1000 1000 SIGSEGV none /usr/bin/ffmpeg -"
  _mock_coredumpctl "$crash"$'\n'"$crash"$'\n'"$crash" "$crash"
  run doctor_recurrent_coredumps
  [ "$status" -eq 0 ]
  [[ "$output" == *"Saciado via COREDUMP_IGNORE_EXE"* ]]
  [[ "$output" == *"ffmpeg (3x)"* ]]
  [[ "$output" != *"Crash recorrente ativo"* ]]
  unset COREDUMP_IGNORE_EXE
}

@test "recurrent_coredumps: binário de teste do cargo em target/ não vira todo" {
  # cargo test que panica/segfaulta é desenvolvimento normal, não defeito da
  # máquina (caso real: bitter_ui-874eccf6a459cdbb em target/debug/build/).
  QUIET=0 LOG_FILE=/dev/null
  STEP_REASON=""
  local crash="Sat 2026-11-22 10:00:00 -03 4242 1000 1000 SIGSEGV present /home/u/dev/app/target/debug/build/app/874eccf6a459cdbb/out/app-874eccf6a459cdbb 1M"
  _mock_coredumpctl "$crash"$'\n'"$crash"$'\n'"$crash" "$crash"
  run doctor_recurrent_coredumps
  [ "$status" -eq 0 ]
  [[ "$output" == *"Build local ou de teste"* ]]
  [[ "$output" == *"app-874eccf6a459cdbb (3x)"* ]]
  [[ "$output" != *"Crash recorrente ativo"* ]]
}

@test "coredump_path_is_dev_artifact: só target/ do cargo" {
  coredump_path_is_dev_artifact /src/target/debug/bitter-ui
  coredump_path_is_dev_artifact /p/target/release/deps/x-0123456789abcdef
  coredump_path_is_dev_artifact /p/target/x86_64-unknown-linux-gnu/debug/x
  ! coredump_path_is_dev_artifact /opt/termius/termius-app
  ! coredump_path_is_dev_artifact /usr/lib/target/foo
}

@test "coredump_path_is_dev_artifact: build-dir do cargo fora de target/" {
  coredump_path_is_dev_artifact /mnt/devcache/cargo-build/f2/d0091807d848f1/debug/build/bitter-ui/40e7cd428eb55e9a/out/bitter_ui-40e7cd428eb55e9a
  coredump_path_is_dev_artifact /mnt/devcache/cargo-build/f2/d0091807d848f1/release/deps/app-0123456789abcdef
  coredump_path_is_dev_artifact /mnt/devcache/cargo-build/ab/cd/x86_64-unknown-linux-gnu/debug/deps/x-0123
  ! coredump_path_is_dev_artifact /usr/lib/debug/usr/bin/foo.debug
  ! coredump_path_is_dev_artifact /opt/app/release/bin/app
}

@test "coredump_path_is_dev_artifact: funciona com nounset e sem TMPDIR" {
  (
    unset TMPDIR
    set -u
    coredump_path_is_dev_artifact /tmp/build/app
    ! coredump_path_is_dev_artifact /tmp/.mount_app123/app
    ! coredump_path_is_dev_artifact /app/bin/gnome-network-displays
  )
}

@test "coredump_path_is_dev_artifact: executável em diretório temporário, exceto AppImage" {
  coredump_path_is_dev_artifact /tmp/bitter-weston/usr/bin/weston
  coredump_path_is_dev_artifact /var/tmp/build/app
  TMPDIR=/run/user/1000/tmp coredump_path_is_dev_artifact /run/user/1000/tmp/x/bin
  ! coredump_path_is_dev_artifact /tmp/.mount_EdenAb12/usr/bin/eden
  TMPDIR=/run/user/1000/tmp
  ! coredump_path_is_dev_artifact /run/user/1000/tmp/.mount_X/AppRun
  ! coredump_path_is_dev_artifact /tmp/appimage_extracted_aaa/hub
  ! coredump_path_is_dev_artifact /usr/bin/weston
  ! coredump_path_is_dev_artifact /tmpfoo/bin/x
}

@test "recurrent_coredumps: crashes antigos sem ocorrência recente => ok" {
  QUIET=0 LOG_FILE=/dev/null
  local crash="Tue 2026-07-21 19:44:48 -03 3167135 0 0 SIGTRAP inaccessible /opt/e/hub -"
  _mock_coredumpctl "$crash"$'\n'"$crash"$'\n'"$crash" ""
  run doctor_recurrent_coredumps
  [ "$status" -eq 0 ]
  [[ "$output" == *"provavelmente já resolvido"* ]]
  [[ "$output" != *"Crash recorrente ativo"* ]]
}

@test "recurrent_coredumps: crash isolado não vira todo" {
  QUIET=0 LOG_FILE=/dev/null
  local crash="Sat 2026-08-01 22:57:03 -03 6726 1000 1000 SIGSEGV present /usr/lib/tb/tb 45.4M"
  _mock_coredumpctl "$crash" "$crash"
  run doctor_recurrent_coredumps
  [ "$status" -eq 0 ]
  [[ "$output" == *"Nenhum programa com crash recorrente ativo"* ]]
}

@test "recurrent_coredumps: sem coredumps na janela => ok" {
  QUIET=0 LOG_FILE=/dev/null
  _mock_coredumpctl "" ""
  run doctor_recurrent_coredumps
  [ "$status" -eq 0 ]
  [[ "$output" == *"Nenhum coredump"* ]]
}

@test "recurrent_coredumps: sem coredumpctl => ok sem ruído" {
  QUIET=0 LOG_FILE=/dev/null
  has() { return 1; }
  run doctor_recurrent_coredumps
  [ "$status" -eq 0 ]
  [[ "$output" == *"coredumpctl não encontrado"* ]]
}

# ── pnpm_global_shadow_managers ───────────────────────────────────────────────

@test "pnpm_global_shadow_managers: detecta pnpm instalado no próprio store global" {
  out="$(printf '%s' '[{"dependencies":{"pnpm":{"version":"11.21.0"}}}]' | pnpm_global_shadow_managers)"
  [ "$out" = "pnpm" ]
}

@test "pnpm_global_shadow_managers: store global sem gerenciador não acusa nada" {
  out="$(printf '%s' '[{"dependencies":{"tsx":{"version":"4.0.0"},"vercel":{"version":"1"}}}]' | pnpm_global_shadow_managers)"
  [ -z "$out" ]
}

@test "pnpm_global_shadow_managers: JSON inválido ou vazio não quebra o step" {
  out="$(printf '%s' 'not json' | pnpm_global_shadow_managers)"
  [ -z "$out" ]
  out="$(printf '%s' '' | pnpm_global_shadow_managers)"
  [ -z "$out" ]
}

@test "pnpm_global_shadow_managers: aceita objeto único e lista, deduplicando" {
  out="$(printf '%s' '{"dependencies":{"yarn":{"version":"1"}},"devDependencies":{"yarn":{"version":"1"}}}' | pnpm_global_shadow_managers)"
  [ "$out" = "yarn" ]
}

# ── kernel_running_pkgbase: variante do kernel em execução ───────────────────
# Regressão real: a máquina BOOTA linux-lts (6.18.48-1-lts) e tem `linux`
# (7.2.2.arch1-1) instalado em paralelo. Comparar contra o pacote `linux` fixo
# cravava "reboot pendente: 6.18.48-1-lts → 7.2.2-arch1-1" em todo run e
# envenenava REBOOT_RECOMMENDATION com um motivo falso.

@test "kernel_running_pkgbase: lê o pkgbase gravado pelo Arch" {
  local root="${BATS_TEST_TMPDIR}/modules"
  mkdir -p "${root}/6.18.48-1-lts"
  printf 'linux-lts\n' >"${root}/6.18.48-1-lts/pkgbase"
  run kernel_running_pkgbase "6.18.48-1-lts" "$root"
  [ "$status" -eq 0 ]
  [ "$output" = "linux-lts" ]
}

@test "kernel_running_pkgbase: distingue variantes coexistentes" {
  local root="${BATS_TEST_TMPDIR}/modules"
  mkdir -p "${root}/6.18.48-1-lts" "${root}/7.2.2-arch1-1"
  printf 'linux-lts\n' >"${root}/6.18.48-1-lts/pkgbase"
  printf 'linux\n' >"${root}/7.2.2-arch1-1/pkgbase"
  run kernel_running_pkgbase "7.2.2-arch1-1" "$root"
  [ "$status" -eq 0 ]
  [ "$output" = "linux" ]
}

@test "kernel_running_pkgbase: sem diretório de módulos falha (rc 1)" {
  # Kernel em execução já desinstalado — o chamador trata como reboot pendente.
  run kernel_running_pkgbase "9.9.9-1-inexistente" "${BATS_TEST_TMPDIR}/vazio"
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test "doctor_js_conflicts: npm global em /usr => warn com STEP_REASON" {
  QUIET=1 LOG_FILE=/dev/null
  STEP_REASON=""
  has() { [[ "$1" == npm ]]; }
  npm_global_prefix() { printf '%s' "/usr"; }
  local rc=0
  doctor_js_conflicts || rc=$?
  [ "$rc" -eq "$RC_WARN" ]
  [[ "$STEP_REASON" == *"npm global em /usr"* ]]
}

@test "doctor_js_conflicts: npm global no home => ok, sem STEP_REASON" {
  QUIET=0 LOG_FILE=/dev/null
  STEP_REASON=""
  has() { [[ "$1" == npm ]]; }
  npm_global_prefix() { printf '%s' "$HOME/.local"; }
  run doctor_js_conflicts
  [ "$status" -eq 0 ]
  [[ "$output" == *"prefixo global ok"* ]]
  [ -z "$STEP_REASON" ]
}

# ── journal noise derivado de COREDUMP_IGNORE_EXE ───────────────────────────
# Regressão: um ffmpeg em loop (probe de stream num container) gerava ~600
# linhas priority=err no journal. O Doctor de coredumps já saciava o exe via
# COREDUMP_IGNORE_EXE, mas o Doctor de journal contava os mesmos eventos e
# reabria warn a cada run.

@test "journal noise: COREDUMP_IGNORE_EXE vira padrão de ruído do journal" {
  COREDUMP_IGNORE_EXE="ffmpeg" run journal_noise_patterns
  [ "$status" -eq 0 ]
  [[ "$output" == *'Process [0-9]+ \(ffmpeg\) of user [0-9]+ (terminated abnormally|dumped core)'* ]]
}

@test "journal noise: padrão gerado casa com a linha real do systemd-coredump" {
  local pat
  pat="$(COREDUMP_IGNORE_EXE="ffmpeg" journal_noise_patterns | grep 'ffmpeg')"
  run grep -qE "$pat" <<< 'Process 996417 (ffmpeg) of user 1000 terminated abnormally without generating a coredump.'
  [ "$status" -eq 0 ]
}

@test "journal noise: exe sem ack não é filtrado" {
  local pat
  pat="$(COREDUMP_IGNORE_EXE="ffmpeg" journal_noise_patterns | grep 'ffmpeg')"
  run grep -qE "$pat" <<< 'Process 1 (sshd) of user 0 dumped core.'
  [ "$status" -ne 0 ]
}

@test "journal noise: metacaractere no nome do exe não vira padrão amplo" {
  local pat
  pat="$(COREDUMP_IGNORE_EXE="node.js" journal_noise_patterns | grep 'node')"
  # O '.' deve ser literal: 'nodeXjs' não pode casar.
  run grep -qE "$pat" <<< 'Process 9 (nodeXjs) of user 1000 dumped core.'
  [ "$status" -ne 0 ]
  run grep -qE "$pat" <<< 'Process 9 (node.js) of user 1000 dumped core.'
  [ "$status" -eq 0 ]
}

@test "journal noise: nome com mais de 15 caracteres casa com o comm cortado do journal" {
  # Regressão: WebKitNetworkProcess saciado no Doctor de coredumps reabria warn
  # no Doctor de journal, que mostra o comm cortado pelo kernel.
  local pats
  pats="$(COREDUMP_IGNORE_EXE="WebKitNetworkProcess" journal_noise_patterns | grep 'WebKit')"
  run grep -qE "$pats" <<< 'Process 214075 (WebKitNetworkPr) of user 1000 dumped core.'
  [ "$status" -eq 0 ]
  run grep -qE "$pats" <<< 'Process 214075 (WebKitNetworkXY) of user 1000 dumped core.'
  [ "$status" -ne 0 ]
}

@test "journal noise: pidref transitório do systemd é ruído embutido" {
  run journal_noise_patterns
  [ "$status" -eq 0 ]
  [[ "$output" == *'Failed to initialize pidref: No such process'* ]]
}

@test "journal hint: ciclo de ordenação systemd ganha remediação acionável" {
  run journal_hint_for 'graphical-session.target: Found ordering cycle: foo.service/start after bar.service/start'
  [ "$status" -eq 0 ]
  [[ "$output" == *"ciclo de ordenação systemd"* ]]
  [[ "$output" == *"WantedBy="* ]]
}

# ── ack de coredumps (--doctor-ack-coredumps) ───────────────────────────────
# Diferente de COREDUMP_IGNORE_EXE (mute permanente), o ack usa cutoff por
# timestamp: dumps antigos somem, um crash novo do mesmo exe volta a avisar.

_cd_line() { printf 'Qui %s -03  123  1000 1000 SIGABRT present /opt/app/%s 3.6M\n' "$1" "$2"; }

@test "coredump ack: descarta dumps anteriores ao ack" {
  local ack out
  ack="$(date -d '2026-09-19 00:00:00' +%s)"
  out="$(_cd_line '2026-09-18 17:33:42' 'ioruba-desktop' \
    | coredump_filter_acked "$(printf 'ioruba-desktop\t%s' "$ack")")"
  [ -z "${out//[[:space:]]/}" ]
}

@test "coredump ack: preserva dump POSTERIOR ao ack (regressão volta a avisar)" {
  local ack out
  ack="$(date -d '2026-09-19 00:00:00' +%s)"
  out="$(_cd_line '2026-09-20 08:00:00' 'ioruba-desktop' \
    | coredump_filter_acked "$(printf 'ioruba-desktop\t%s' "$ack")")"
  [[ "$out" == *"ioruba-desktop"* ]]
}

@test "coredump ack: exe sem ack passa intacto" {
  local ack out
  ack="$(date -d '2026-09-19 00:00:00' +%s)"
  out="$(_cd_line '2026-09-18 10:00:00' 'outro-app' \
    | coredump_filter_acked "$(printf 'ioruba-desktop\t%s' "$ack")")"
  [[ "$out" == *"outro-app"* ]]
}

@test "coredump ack: arquivo de ack vazio é passthrough" {
  local out
  out="$(_cd_line '2026-09-18 10:00:00' 'app' | coredump_filter_acked "")"
  [[ "$out" == *"app"* ]]
}

@test "coredump ack: ack só do exe certo não derruba os outros" {
  local ack out
  ack="$(date -d '2026-09-19 00:00:00' +%s)"
  out="$( { _cd_line '2026-09-18 10:00:00' 'ioruba-desktop'
            _cd_line '2026-09-18 10:00:00' 'sshd'; } \
    | coredump_filter_acked "$(printf 'ioruba-desktop\t%s' "$ack")")"
  [[ "$out" != *"ioruba-desktop"* ]]
  [[ "$out" == *"sshd"* ]]
}

@test "coredump_ack_cutoff: última entrada do exe vence" {
  local out
  out="$(printf 'app\t100\napp\t200\noutro\t50\n' | coredump_ack_cutoff app)"
  [ "$out" = "200" ]
}

@test "coredump_ack_cutoff: exe ausente não devolve nada" {
  local out
  out="$(printf 'app\t100\n' | coredump_ack_cutoff naoexiste)"
  [ -z "$out" ]
}

@test "coredump_ack_cutoff: comentário e epoch inválido são ignorados" {
  local out
  out="$(printf '# nota\napp\tnao-numero\napp\t300\n' | coredump_ack_cutoff app)"
  [ "$out" = "300" ]
}

@test "journal_noise_patterns: WRMSR não emulado de convidado KVM é ruído" {
  local line='kvm: kvm [2561776]: vcpu0, guest rIP: 0xffffffff87403a51 Unhandled WRMSR(0xc2) = 0xffff' p hit=0
  while IFS= read -r p; do
    [[ -n "$p" ]] && grep -qE "$p" <<<"$line" && hit=1
  done < <(journal_noise_patterns)
  [ "$hit" -eq 1 ]
}

@test "journal_noise_patterns: multicast RX não suportado do wpa_supplicant é ruído" {
  local line='wpa_supplicant[716]: p2p-dev-wlan0: nl80211: kernel reports: multicast RX registrations are not supported' p hit=0
  while IFS= read -r p; do
    [[ -n "$p" ]] && grep -qE "$p" <<<"$line" && hit=1
  done < <(journal_noise_patterns)
  [ "$hit" -eq 1 ]
}

@test "journal_noise_patterns: nome D-Bus duplicado do dbus-broker é ruído" {
  local line="2026-11-04T22:07:22-03:00 archlinux dbus-broker-launch[831]: Ignoring duplicate name 'org.freedesktop.FileManager1' in service file '/usr/share//dbus-1/services/org.kde.dolphin.FileManager1.service'" p hit=0
  while IFS= read -r p; do
    [[ -n "$p" ]] && grep -qE "$p" <<<"$line" && hit=1
  done < <(journal_noise_patterns)
  [ "$hit" -eq 1 ]
}

@test "journal_noise_patterns: dbus-broker sem nome duplicado não é ruído" {
  local line="archlinux dbus-broker-launch[831]: Service file '/usr/share/dbus-1/services/x.service' could not be parsed" p hit=0
  while IFS= read -r p; do
    [[ -n "$p" ]] && grep -qE "$p" <<<"$line" && hit=1
  done < <(journal_noise_patterns)
  [ "$hit" -eq 0 ]
}

@test "journal_noise_patterns: steam-remote antes do cliente Steam é ruído" {
  local line='archlinux steam-runtime-steam-remote[8023]: E: Steam is not running: No such device or address' p hit=0
  while IFS= read -r p; do
    [[ -n "$p" ]] && grep -qE "$p" <<<"$line" && hit=1
  done < <(journal_noise_patterns)
  [ "$hit" -eq 1 ]
}

@test "fwupd: runtime inseguro avisa mesmo acima do piso" {
  has() { [[ "$1" == fwupdmgr ]]; }
  fwupdmgr() { printf 'Host Security ID: HSI:3!\n'; }
  FWUPD_HSI_MIN=1
  run doctor_fwupd_security
  [ "$status" -eq "$RC_WARN" ]
}

@test "restart: runtimes ficam para manutenção, postgres pode reiniciar" {
  for unit in docker.service containerd.service podman.service; do
    run service_restart_is_session_critical "$unit"
    [ "$status" -eq 0 ]
  done
  run service_restart_is_session_critical postgresql.service
  [ "$status" -ne 0 ]
}

# ── service_is_bus_activated: restart de service só-D-Bus vira stop ───────────

@test "service_is_bus_activated: static + Type=dbus + BusName é ativado via D-Bus" {
  service_is_bus_activated $'Type=dbus\nUnitFileState=static\nBusName=org.freedesktop.GeoClue2'
}

@test "service_is_bus_activated: unit habilitada ou sem BusName não é" {
  run service_is_bus_activated $'Type=dbus\nUnitFileState=enabled\nBusName=org.x.Y'
  [ "$status" -ne 0 ]
  run service_is_bus_activated $'Type=dbus\nUnitFileState=static\nBusName='
  [ "$status" -ne 0 ]
  run service_is_bus_activated $'Type=simple\nUnitFileState=static\nBusName=org.x.Y'
  [ "$status" -ne 0 ]
}

# ── FWUPD_RUNTIME_ACCEPT: falhas de runtime aceitas por ID estável ────────────

_FWUPD_JSON='{"SecurityAttributes":[
 {"AppstreamId":"org.fwupd.hsi.Uefi.SecureBoot","Flags":["runtime-issue"]},
 {"AppstreamId":"org.fwupd.hsi.Kernel.Swap","Flags":["runtime-issue"]},
 {"AppstreamId":"org.fwupd.hsi.Mtd.Locked","Flags":["missing-data"]},
 {"AppstreamId":"org.fwupd.hsi.Tpm.Version20","Flags":["success"]}]}'

@test "fwupd_runtime_issues_unaccepted: aceita ID completo ou sufixo, lista o resto" {
  run fwupd_runtime_issues_unaccepted "$_FWUPD_JSON" "org.fwupd.hsi.Uefi.SecureBoot"
  [ "$status" -eq 0 ]
  [ "$output" = "org.fwupd.hsi.Kernel.Swap" ]
  run fwupd_runtime_issues_unaccepted "$_FWUPD_JSON" "Uefi.SecureBoot,Kernel.Swap"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "fwupd_runtime_issues_unaccepted: JSON ilegível ou vazio é rc 1" {
  run fwupd_runtime_issues_unaccepted "" "Uefi.SecureBoot"
  [ "$status" -eq 1 ]
  run fwupd_runtime_issues_unaccepted "não é json" "Uefi.SecureBoot"
  [ "$status" -eq 1 ]
}

@test "fwupd: HSI com ! fica ok quando todas as falhas de runtime estão aceitas" {
  has() { [[ "$1" == fwupdmgr || "$1" == jq ]]; }
  fwupdmgr() {
    if [[ "$*" == *--json* ]]; then printf '%s' "$_FWUPD_JSON"
    else printf 'Host Security ID: HSI:2! (v2.1.10)\n'; fi
  }
  QUIET=0 FWUPD_HSI_MIN=2 FWUPD_RUNTIME_ACCEPT="Uefi.SecureBoot Kernel.Swap"
  run doctor_fwupd_security
  [ "$status" -eq 0 ]
  FWUPD_RUNTIME_ACCEPT="Uefi.SecureBoot"
  run doctor_fwupd_security
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" == *"org.fwupd.hsi.Kernel.Swap"* ]]
}

@test "journal noise: btd_adv_monitor_power_down do bluez no restart é filtrado" {
  run journal_filter_known_noise '2026-12-15T20:02:11-03:00 archlinux bluetoothd[2159976]: src/adv_monitor.c:btd_adv_monitor_power_down() Unexpected NULL btd_adv_monitor_manager object upon power down'
  [[ "$output" != *adv_monitor* ]]
  run journal_filter_known_noise '2026-12-15T20:02:11-03:00 archlinux bluetoothd[1]: src/adapter.c:adapter_start() some new failure'
  [[ "$output" == *adapter_start* ]]
}
