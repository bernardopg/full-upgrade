#!/usr/bin/env bats
# tests/known_findings.bats — achados externos avisam só na primeira vez
# (known_findings_* em lib/core.sh) e os steps que usam a lista.

load test_helper

setup() {
  load_libs
  LOG_DIR="${BATS_TEST_TMPDIR}/logs"
  mkdir -p "$LOG_DIR"
  unset KNOWN_FINDINGS_POLICY
}

@test "known_findings_new_keys: devolve só as chaves fora da lista" {
  run known_findings_new_keys $'a\nb\nc\nb' $'a\t100\nx\t200'
  [ "$output" = $'b\nc' ]
}

@test "known_findings_merge: replace guarda só as atuais e preserva a data" {
  run known_findings_merge replace $'a\nc' $'a\t100\nb\t200' 999
  [ "$output" = $'a\t100\nc\t999' ]
}

@test "known_findings_merge: merge mantém as antigas" {
  run known_findings_merge merge $'c' $'a\t100\nb\t200' 999
  [ "$output" = $'a\t100\nb\t200\nc\t999' ]
}

@test "known_findings_filter: 1º run devolve tudo, 2º nada, chave nova volta" {
  run known_findings_filter s $'x\ny'
  [ "$output" = $'x\ny' ]
  run known_findings_filter s $'y\nx'
  [ -z "$output" ]
  run known_findings_filter s $'x\ny\nz'
  [ "$output" = "z" ]
}

@test "known_findings_filter replace: achado que sumiu e voltou avisa de novo" {
  known_findings_filter s a >/dev/null
  known_findings_filter s "" >/dev/null
  run known_findings_filter s a
  [ "$output" = "a" ]
}

@test "known_findings_filter merge: ausência num run não esquece a chave" {
  known_findings_filter j a merge >/dev/null
  known_findings_filter j b merge >/dev/null
  run known_findings_filter j a merge
  [ -z "$output" ]
}

@test "known_findings_filter: KNOWN_FINDINGS_POLICY=always avisa sempre e não grava" {
  KNOWN_FINDINGS_POLICY=always run known_findings_filter s a
  [ "$output" = "a" ]
  KNOWN_FINDINGS_POLICY=always run known_findings_filter s a
  [ "$output" = "a" ]
  [ ! -e "$(known_findings_file s)" ]
}

@test "known_findings_filter: tab na chave não corrompe a lista" {
  known_findings_filter s $'a\tb' >/dev/null
  run known_findings_filter s $'a\tb'
  [ -z "$output" ]
}

@test "known_findings_all_reported: sem chaves avisa (rc 1), conhecidas => rc 0" {
  QUIET=0 LOG_FILE=/dev/null
  run known_findings_all_reported s ""
  [ "$status" -eq 1 ]
  known_findings_all_reported s k >/dev/null || true
  run known_findings_all_reported s k
  [ "$status" -eq 0 ]
  [[ "$output" == *"já reportado"* ]]
}

@test "parse_cargo_audit_findings: chaves por binário, ID ou tipo do aviso" {
  run parse_cargo_audit_findings <<'OUT'
warning: /home/u/.cargo/bin/rustup was not built with 'cargo auditable', the report will be incomplete (98 dependencies recovered)
Crate:     url
Version:   2.5.8
Title:     Stack overflow
ID:        RUSTSEC-2026-0592
Solution:  Upgrade to >=2.5.9 (patched)

Crate:     serde_core
Version:   1.0.229
Warning:   yanked

error: 1 vulnerability found in /home/u/.cargo/bin/rustup
       Found 'cargo auditable' data in /home/u/.cargo/bin/cargo-deny (137 dependencies)
Crate:     chrono
Version:   0.4.45
Warning:   unmaintained
ID:        RUSTSEC-2026-0543

warning: 1 allowed warning found in /home/u/.cargo/bin/cargo-deny
OUT
  [ "$output" = $'cargo-deny|chrono@0.4.45|RUSTSEC-2026-0543\nrustup|relatório incompleto\nrustup|serde_core@1.0.229|yanked\nrustup|url@2.5.8|RUSTSEC-2026-0592' ]
}
