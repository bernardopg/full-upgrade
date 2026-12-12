#!/usr/bin/env bats
# tests/arch_audit.bats — CVEs de pacotes oficiais via arch-audit (G2/N1).
#
# arch_audit_affected_count é puro (conta afetados, formato moderno e antigo).
# doctor_arch_audit_cves orquestra arch-audit: o total vem da saída padrão, os
# corrigíveis de `arch-audit -u`. Os testes stubam has/arch-audit (este último
# distingue a chamada com -u/--upgradable) e validam a máquina de estados.

load test_helper

setup() {
  load_libs
  # shellcheck source=/dev/null
  for _p in "${FU_LIB}"/steps/doctor/*.sh; do source "$_p"; done; unset _p
  QUIET=0
  STEP_REASON=""
  has() { return 0; }
}

# ── parser puro ───────────────────────────────────────────────────────────────

@test "count: formato moderno (sem prefixo Package) é contado" {
  out="$(printf '%s\n' \
    'djvulibre is affected by arbitrary code execution. High risk!' \
    'libxml2 is affected by denial of service. High risk!' \
    'pam is affected by arbitrary filesystem access. High risk!' \
    | arch_audit_affected_count)"
  [ "$out" = "3" ]
}

@test "count: formato antigo (com prefixo Package) ainda é contado" {
  out="$(printf '%s\n' \
    'Package openssl is affected by CVE-2024-0001. High risk! Update to 3.0.1-1!' \
    'Package foo is affected by CVE-2024-0002. Medium risk!' \
    | arch_audit_affected_count)"
  [ "$out" = "2" ]
}

@test "count: saída vazia => 0" {
  run bash -c 'printf "" | { for _p in '"${FU_LIB}"'/steps/doctor/*.sh; do source "$_p"; done; unset _p; arch_audit_affected_count; }'
  [ "$output" = "0" ]
}

@test "count: ignora linhas não-afetadas" {
  out="$(printf '%s\n' 'banner irrelevante' 'Avisos: nenhum' | arch_audit_affected_count)"
  [ "$out" = "0" ]
}

# ── máquina de estados doctor_arch_audit_cves ─────────────────────────────────

@test "step: sem arch-audit retorna 0" {
  has() { return 1; }
  run doctor_arch_audit_cves
  [ "$status" -eq 0 ]
  [[ "$output" == *"não instalado"* ]]
}

@test "step: sem CVEs retorna 0" {
  arch-audit() { printf ''; return 0; }
  run doctor_arch_audit_cves
  [ "$status" -eq 0 ]
  [[ "$output" == *"Sem CVEs"* ]]
}

@test "step: CVE corrigível (via -u) vira RC_WARN citando pacman -Syu" {
  # saída padrão lista 1 afetado; -u confirma que ele já tem correção.
  arch-audit() {
    if [[ "$*" == *"-u"* || "$*" == *"--upgradable"* ]]; then
      printf 'openssl 3.0.0-1\n'
    else
      printf 'openssl is affected by arbitrary code execution. High risk!\n'
    fi
    return 0
  }
  run doctor_arch_audit_cves
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" == *"corrigível"* ]]
  [[ "$output" == *"pacman -Syu"* ]]
}

@test "step: tracker sem versão corrigida => RC_WARN requer validação" {
  # 2 afetados na saída padrão; -u vazio (nenhum corrigível ainda).
  arch-audit() {
    if [[ "$*" == *"-u"* || "$*" == *"--upgradable"* ]]; then
      printf ''
    else
      printf '%s\n' \
        'libheif is affected by information disclosure. Medium risk!' \
        'linux is affected by multiple issues. Medium risk!'
    fi
    return 0
  }
  run doctor_arch_audit_cves
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" == *"sem versão corrigida cadastrada"* ]]
  [[ "$output" == *"valide"* ]]
}

@test "step: mistura corrigível + sem-correção => RC_WARN e cita o resto" {
  # 3 afetados; -u confirma 1 corrigível => 2 sem correção.
  arch-audit() {
    if [[ "$*" == *"-u"* || "$*" == *"--upgradable"* ]]; then
      printf 'openssl 3.0.0-1\n'
    else
      printf '%s\n' \
        'openssl is affected by arbitrary code execution. High risk!' \
        'libheif is affected by information disclosure. Medium risk!' \
        'linux is affected by multiple issues. Medium risk!'
    fi
    return 0
  }
  run doctor_arch_audit_cves
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" == *"1 pacote(s) com CVE já corrigível"* ]]
  [[ "$output" == *"2 sem versão corrigida cadastrada"* ]]
}

@test "step: falha de rede vira RC_WARN" {
  sleep() { :; }
  arch-audit() { printf 'error: could not resolve host security.archlinux.org\n'; return 1; }
  run doctor_arch_audit_cves
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" == *"inconclusivo"* ]]
}

@test "step: falha de rede momentânea é superada pela segunda tentativa" {
  sleep() { :; }
  arch-audit() {
    if [[ ! -e "$BATS_TEST_TMPDIR/tentou" ]]; then
      : >"$BATS_TEST_TMPDIR/tentou"
      printf 'error: connection timed out\n'; return 1
    fi
    return 0
  }
  run doctor_arch_audit_cves
  [ "$status" -eq 0 ]
}

@test "step: falha operacional não vira ausência de CVEs" {
  arch-audit() { printf 'invalid response\n'; return 1; }
  run doctor_arch_audit_cves
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" != *"Sem CVEs"* ]]
}

@test "step: consulta de correções falhada é inconclusiva" {
  arch-audit() {
    [[ "$*" == *-u* ]] && return 1
    printf 'linux is affected by issues.\n'
  }
  doctor_arch_audit_cves || rc=$?
  [ "${rc:-0}" -eq "$RC_WARN" ]
  [[ "$STEP_REASON" == *"inconclusiva"* ]]
}

# ── ARCH_AUDIT_UNFIXED_POLICY=new: só avisa CVE sem correção ainda não vista ──

_stub_unfixed() {
  # $1 = linhas "pkg|CVEs" da consulta formatada (-f).
  _FMT="$1"
  arch-audit() {
    if [[ "$*" == *"-u"* ]]; then printf ''
    elif [[ "$*" == *"-f"* ]]; then printf '%s\n' "$_FMT"
    else
      printf '%s\n' "$_FMT" | sed -E 's/\|.*/ is affected by x. Medium risk!/'
    fi
    return 0
  }
}

@test "policy new: primeira vez avisa, repetição fica ok, CVE nova volta a avisar" {
  LOG_DIR="$BATS_TEST_TMPDIR"
  ARCH_AUDIT_UNFIXED_POLICY=new
  _stub_unfixed $'libheif|CVE-1\nlinux|CVE-2'
  run doctor_arch_audit_cves
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" == *"libheif|CVE-1"* ]]
  run doctor_arch_audit_cves
  [ "$status" -eq 0 ]
  [[ "$output" == *"já reportados"* ]]
  _stub_unfixed $'libheif|CVE-1,CVE-9\nlinux|CVE-2'
  run doctor_arch_audit_cves
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" == *"libheif|CVE-1,CVE-9"* ]]
  [[ "$output" != *"linux|CVE-2"* ]]
}

@test "policy new: consulta formatada vazia cai no aviso padrão" {
  LOG_DIR="$BATS_TEST_TMPDIR"
  ARCH_AUDIT_UNFIXED_POLICY=new
  arch-audit() {
    if [[ "$*" == *"-u"* || "$*" == *"-f"* ]]; then printf ''
    else printf 'linux is affected by x. Medium risk!\n'; fi
  }
  run doctor_arch_audit_cves
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" == *"valide"* ]]
}

@test "policy new: corrigível nos repos avisa mesmo já visto" {
  LOG_DIR="$BATS_TEST_TMPDIR"
  ARCH_AUDIT_UNFIXED_POLICY=new
  printf 'linux|CVE-2\n' > "$BATS_TEST_TMPDIR/arch-audit-unfixed-seen.txt"
  arch-audit() {
    if [[ "$*" == *"-u"* ]]; then printf 'linux\n'
    else printf 'linux is affected by x. Medium risk!\n'; fi
  }
  run doctor_arch_audit_cves
  [ "$status" -eq "$RC_WARN" ]
  [[ "$output" == *"pacman -Syu"* ]]
}
