#!/usr/bin/env bash
# steps/lang_rust.sh — rustup, cargo bins, cargo-audit
# Sourced por full-upgrade.sh. Não executar direto.
# shellcheck shell=bash
# shellcheck disable=SC2034  # STEP_REASON é global cross-module (lida em core.sh)

update_rustup() {
  local check_out check_rc
  check_out="$(run_network_cmd rustup check 2>&1)"
  check_rc=$?
  printf '%s\n' "$check_out" | log_stream

  # rustup check usa 100 para sinalizar atualização disponível, não falha.
  # Exigir também a saída reconhecida evita promover resposta inválida a sucesso.
  if (( check_rc != 0 )) && ! { (( check_rc == 100 )) && rustup_check_has_update "$check_out"; }; then
    STEP_REASON="não foi possível verificar atualizações do rustup (rc=${check_rc})"
    return "$RC_WARN"
  fi

  if ! grep -qi 'update available\|needs updating' <<<"$check_out"; then
    log "  rustup: toolchain já atualizado, pulando sync."
    return 0
  fi

  run_logged rustup update
}


update_cargo_bins() {
  run_logged cargo install-update -a
}


# K3 — true (rc 0) se `rustup check` indica atualização disponível para rustup
# ou para a toolchain. Usado para decidir se CVEs restritas a binários da
# toolchain são acionáveis (há update pendente) ou não (já na última → a CVE vive
# numa crate vendorizada no binário upstream e só some quando upstream reconstrói).
rustup_check_has_update() {
  grep -qiE 'Update available' <<<"$1"
}


# Puro. rc 0 (true) somente quando a saída do rustup afirma, POSITIVAMENTE, que
# nada mudou: há pelo menos uma linha "<alvo> unchanged - <ver>" e nenhuma de
# "updated"/"installed". Qualquer formato não reconhecido (inclusive vazio, erro
# de rede ou "self-update is disabled for this build") → rc 1, ou seja, "assuma
# que mudou". O viés é deliberado: quem consome isto usa o resultado para PULAR
# uma re-auditoria de segurança, e pular indevidamente esconderia CVE.
rustup_output_unchanged() {
  local out="$1"
  grep -qE '(^|[[:space:]])unchanged[[:space:]]+-' <<<"$out" || return 1
  grep -qE '(^|[[:space:]])(updated|installed)[[:space:]]+-' <<<"$out" && return 1
  return 0
}


# Puro. rc 0 (true) quando `cargo install-update -a` reporta que nenhum pacote
# precisava de update. Mesmo viés conservador de rustup_output_unchanged:
# formato desconhecido → rc 1 (assume que mudou).
cargo_install_update_unchanged() {
  grep -qiE 'no packages need updating|all packages are up to date' <<<"$1"
}


# Executa um comando de remediação preservando o streaming para terminal+log
# (como run_logged) e ainda ecoando a saída em stdout, para o chamador decidir
# via $( ) se houve mudança real. Existe porque run_logged consome a saída no
# pipe e só devolve o rc.
_rust_run_capture() {
  local out rc
  out="$("$@" 2>&1)"
  rc=$?
  printf '%s\n' "$out" | log_stream
  printf '%s' "$out"
  return "$rc"
}


audit_cargo_bins() {
  local cargo_bin="${CARGO_HOME:-$HOME/.cargo}/bin"
  if [[ ! -d "$cargo_bin" ]]; then
    log "  \$CARGO_HOME/bin não encontrado; pulando auditoria."
    return 0
  fi

  local -a bins=()
  mapfile -t bins < <(find "$cargo_bin" -maxdepth 1 -type f -executable -size -536870913c 2>/dev/null)

  local -a big=()
  mapfile -t big < <(find "$cargo_bin" -maxdepth 1 -type f -executable -size +536870912c -printf '%f\n' 2>/dev/null)
  ((${#big[@]} > 0)) && log "  Fora da auditoria (acima do limite de 512 MiB do cargo-audit): ${big[*]}."
  if (( ${#bins[@]} == 0 )); then
    if (( ${#big[@]} > 0 )); then
      STEP_REASON="nenhum binário cargo auditado: todos excedem 512 MiB"
      return "$RC_WARN"
    fi
    log "  Sem binários cargo para auditar."
    return 0
  fi

  log "  Auditando ${#bins[@]} binário(s) cargo por vulnerabilidades conhecidas..."
  local output rc_audit
  output="$(cargo audit bin --max-binary-size 536870912 "${bins[@]}" 2>&1)"
  rc_audit=$?
  if (( rc_audit != 0 )) && grep -qiE 'name or service not known|name resolution|could not resolve|network is unreachable|no route to host|connection timed out|connection refused|failed to connect' <<<"$output"; then
    log "  cargo audit: falha de rede; tentando novamente em 5s..."
    sleep 5
    output="$(cargo audit bin --max-binary-size 536870912 "${bins[@]}" 2>&1)"
    rc_audit=$?
  fi
  log_raw "$output"
  if (( rc_audit != 0 )) && grep -qiE 'name or service not known|name resolution|could not resolve|network is unreachable|no route to host|connection timed out|connection refused|failed to connect' <<<"$output"; then
    log "  cargo audit: falha de rede transitória ao buscar advisory DB."
    return "$RC_WARN"
  fi
  # Achados sem ação local (CVE em crate vendorizada, aviso yanked/unsound,
  # binário sem dados do cargo auditable) só avisam no primeiro run em que
  # aparecem; depois ficam na lista do escopo cargo-audit.
  local findings _b
  findings="$(printf '%s\n' "$output" | parse_cargo_audit_findings)"
  for _b in "${big[@]}"; do findings+=$'\n'"${_b}|acima de 512 MiB"; done

  # Extrai os binários com vulnerabilidade: cargo-audit emite
  #   error: N vulnerabilities found in /home/user/.cargo/bin/<nome>
  local -a vuln_bins=()
  mapfile -t vuln_bins < <(printf '%s\n' "$output" | parse_cargo_risk_bins)
  local vuln_count="${#vuln_bins[@]}"
  # Fallback se o formato mudar: conta linhas 'error:'.
  if (( vuln_count == 0 )); then
    vuln_count="$(printf '%s\n' "$output" | grep -c '^error:' || true)"
  fi

  if (( vuln_count == 0 )); then
    if (( rc_audit != 0 )); then
      STEP_REASON="auditoria cargo falhou (rc=${rc_audit}); consulte o log"
      return "$RC_WARN"
    fi
    if (( ${#big[@]} > 0 )) || grep -qiE 'report will be incomplete|Warning:[[:space:]]+(unsound|unmaintained|yanked)' <<<"$output"; then
      known_findings_all_reported cargo-audit "$findings" && return 0
      [[ -n "$KNOWN_FINDINGS_FRESH" ]] && printf '%s\n' "$KNOWN_FINDINGS_FRESH" | sed 's/^/    novo: /' | log_stream
      STEP_REASON="auditoria cargo com cobertura parcial ou advisories informativos; consulte o log"
      return "$RC_WARN"
    fi
    known_findings_filter cargo-audit "" >/dev/null
    log "  Sem achados de segurança em binários cargo do usuário."
    return 0
  fi

  # Remediação correta depende da ORIGEM do binário. rustup/cargo/rustc são
  # parte da toolchain — 'cargo install-update' NÃO os toca; precisam de
  # 'rustup self update' (binários do rustup) ou do gerenciador de pacotes
  # (toolchain via pacman). Só os demais são cargo-installed e atualizáveis
  # via 'cargo install-update -a'.
  local -a toolchain_bins=() cargo_bins=()
  for _b in "${vuln_bins[@]}"; do
    if [[ "$(classify_cargo_bin "$_b")" == "toolchain" ]]; then
      toolchain_bins+=("$_b")
    else
      cargo_bins+=("$_b")
    fi
  done

  # Risco permanece visível mesmo quando depende de correção upstream.
  printf '%s\n' "$output" \
    | grep -v '^\s*Fetching advisory\|^\s*Loaded \|^\s*Updating crates\|^warning:.*not built with' \
    | grep -v '^$' \
    | grep -A 8 '^Crate:' || true

  log "  ${C_YELLOW}Aviso: ${vuln_count} binário(s) com achados de segurança: ${vuln_bins[*]}${C_RESET}"
  if (( ${#cargo_bins[@]} > 0 )); then
    log "    • Instalados via cargo (${#cargo_bins[@]}): ${cargo_bins[*]}"
    remediation "cargo install-update -a"
  fi
  if (( ${#toolchain_bins[@]} > 0 )); then
    log "    • Toolchain/rustup (${#toolchain_bins[@]}): ${toolchain_bins[*]}"
    log "      'cargo install-update' não corrige estes."
    remediation "rustup self update && rustup update"
    remediation "sudo pacman -Syu rust rustup  # se gerenciados pelo pacman"
  fi
  # update_cargo_bins já rodou antes: o que sobra aqui está na última versão
  # publicada e só some com release novo do upstream (ou com o rebuild do
  # step de auto-remediação). Avisa uma vez por achado.
  known_findings_all_reported cargo-audit "$findings" && return 0
  [[ -n "$KNOWN_FINDINGS_FRESH" ]] && printf '%s\n' "$KNOWN_FINDINGS_FRESH" | sed 's/^/    novo: /' | log_stream
  STEP_REASON="${vuln_count} binário(s) com achados de segurança (${#toolchain_bins[@]} toolchain, ${#cargo_bins[@]} cargo)"
  return "$RC_WARN"
}


# Roda `cargo audit bin` nos binários de $CARGO_HOME/bin e emite (stdout) os
# basenames vulneráveis, um por linha. rc: RC_WARN se falha de rede transitória,
# 0 caso contrário (mesmo sem CVEs). Isola a coleta para o step de remediação
# medir o estado antes/depois sem duplicar a lógica de parsing.
_rust_collect_vuln_bins() {
  local cargo_bin="${CARGO_HOME:-$HOME/.cargo}/bin"
  [[ -d "$cargo_bin" ]] || return 0
  local -a bins=()
  mapfile -t bins < <(find "$cargo_bin" -maxdepth 1 -type f -executable -size -536870913c 2>/dev/null)
  (( ${#bins[@]} == 0 )) && return 0

  local output rc netre
  netre='name or service not known|name resolution|could not resolve|network is unreachable|no route to host|connection timed out|connection refused|failed to connect'
  output="$(cargo audit bin --max-binary-size 536870912 "${bins[@]}" 2>&1)"
  rc=$?
  log_raw "$output"
  if (( rc != 0 )) && grep -qiE "$netre" <<<"$output"; then
    return "$RC_WARN"
  fi
  local risks
  risks="$(printf '%s\n' "$output" | parse_cargo_risk_bins)"
  printf '%s\n' "$output" | parse_cargo_risk_ids > "$(_rust_cve_ids_file)" 2>/dev/null || true
  if (( rc != 0 )) && [[ -z "$risks" ]]; then
    return "$RC_WARN"
  fi
  printf '%s\n' "$risks"
  return 0
}

# ── Memo do rebuild sem fix (fase 2 do F7) ───────────────────────────────────
# `cargo install --force` de um crate grande custa minutos (cargo-outdated levou
# 14m19s num run real) e é determinístico enquanto nem o crate nem as deps dele
# publicarem versão corrigida: cada run pagava o mesmo rebuild para reencontrar
# exatamente as mesmas CVEs e fechar com a mesma nota informativa. O memo grava
# "crate@versão foi rebuildado e estas advisories persistiram" e pula o rebuild
# dentro da janela de RUST_CVE_REBUILD_TTL_D dias.
# ponytail: janela por tempo em vez de invalidação exata — o fix pode chegar por
# uma dependência nova sem o crate mudar de versão, então o TTL garante uma nova
# tentativa periódica sem precisar rastrear o grafo de deps.
#
# Linha do memo: <crate>\t<versão>\t<epoch>\t<IDs separados por vírgula>.
# A invalidação é por advisory, não pela revisão da advisory DB: a DB ganha
# commits quase todo dia, e invalidar o memo inteiro a cada commit refazia os
# três rebuilds (~12 min) em todo run para reencontrar as mesmas CVEs. Agora só
# uma advisory nova PARA AQUELE BINÁRIO força o rebuild — é o único caso em que
# a resolução fresca pode trazer algo que a tentativa anterior não viu.

_rust_rebuild_memo_file() {
  printf '%s/rust-cve-rebuild-nofix.tsv' "${LOG_DIR:-$HOME/.cache/system-upgrade}"
}

# Sidecar do run com as advisories por binário da última auditoria
# (`bin\tID1,ID2`), escrito por _rust_collect_vuln_bins. Arquivo, não variável:
# a coleta roda em command substitution e uma global se perderia.
_rust_cve_ids_file() {
  printf '%s/.rust-cve-ids-%s' "${LOG_DIR:-$HOME/.cache/system-upgrade}" "${RUN_ID:-$$}"
}

# IDs (vírgula) da última auditoria para o binário $1; vazio se desconhecido.
_rust_cve_ids_for_bin() {
  local f; f="$(_rust_cve_ids_file)"
  [[ -r "$f" ]] || return 0
  awk -F'\t' -v b="$1" '$1 == b { print $2; exit }' "$f"
}

# Puro: existe entrada <crate>\t<versão>\t<epoch> dentro do TTL?
# $1=conteúdo do memo  $2=crate  $3=versão  $4=agora(epoch)  $5=ttl em dias
rust_rebuild_memo_is_fresh() {
  local memo="$1" crate="$2" ver="$3" now="$4" ttl="$5" c v ts _ids
  [[ -n "$crate" && -n "$ver" ]] || return 1
  [[ "$now" =~ ^[0-9]+$ && "$ttl" =~ ^[0-9]+$ ]] || return 1
  (( ttl > 0 )) || return 1
  while IFS=$'\t' read -r c v ts _ids; do
    [[ "$c" == "$crate" && "$v" == "$ver" ]] || continue
    [[ "$ts" =~ ^[0-9]+$ ]] || continue
    (( now - ts < ttl * 86400 )) && return 0
  done <<< "$memo"
  return 1
}

# Puro: as advisories atuais ($3, vírgula) já estavam todas na tentativa
# gravada para o crate $2? Lista atual vazia ou entrada sem IDs (formato antigo)
# = desconhecido → rc 1, e o rebuild roda: na dúvida, faz o trabalho.
rust_rebuild_memo_covers() {
  local memo="$1" crate="$2" current="$3" c v ts ids id
  [[ -n "$crate" && -n "$current" ]] || return 1
  while IFS=$'\t' read -r c v ts ids; do
    [[ "$c" == "$crate" ]] || continue
    [[ -n "$ids" ]] || return 1
    for id in ${current//,/ }; do
      [[ ",${ids}," == *",${id},"* ]] || return 1
    done
    return 0
  done <<< "$memo"
  return 1
}

# Puro: devolve o memo com a entrada do crate substituída pela atual (uma linha
# por crate — versões antigas não se acumulam). $5=IDs (vírgula) que persistiram.
# Linhas sem timestamp (ex.: o cabeçalho "# advisory-db" do formato antigo) somem.
rust_rebuild_memo_upsert() {
  local memo="$1" crate="$2" ver="$3" now="$4" new_ids="${5:-}" c v ts ids
  while IFS=$'\t' read -r c v ts ids; do
    [[ -n "$c" && "$c" != "$crate" && "$ts" =~ ^[0-9]+$ ]] || continue
    printf '%s\t%s\t%s\t%s\n' "$c" "$v" "$ts" "$ids"
  done <<< "$memo"
  printf '%s\t%s\t%s\t%s\n' "$crate" "$ver" "$now" "$new_ids"
}

# rc 0 = pular o rebuild de $1@$2: tentativa fresca gravada e nenhuma advisory
# nova ($3, IDs atuais do binário) desde então.
_rust_rebuild_memo_skip() {
  local f memo; f="$(_rust_rebuild_memo_file)"
  [[ -r "$f" ]] || return 1
  memo="$(cat "$f" 2>/dev/null)"
  rust_rebuild_memo_is_fresh "$memo" "$1" "$2" \
    "$(date +%s)" "${RUST_CVE_REBUILD_TTL_D:-7}" || return 1
  rust_rebuild_memo_covers "$memo" "$1" "${3:-}"
}

# $1=crate $2=versão $3=IDs (vírgula) que persistiram após o rebuild.
_rust_rebuild_memo_record() {
  local f cur=""
  f="$(_rust_rebuild_memo_file)"
  [[ -r "$f" ]] && cur="$(cat "$f" 2>/dev/null)"
  # if explícito em vez de A && B || C (SC2015): aqui a semântica é "qualquer
  # falha no upsert ou no mv descarta o .tmp", e o encadeamento com || esconde
  # que o rm também roda quando o mv falha após upsert bem-sucedido.
  if rust_rebuild_memo_upsert "$cur" "$1" "$2" "$(date +%s)" "${3:-}" > "${f}.tmp" 2>/dev/null &&
    mv -f "${f}.tmp" "$f" 2>/dev/null; then
    return 0
  fi
  rm -f "${f}.tmp" 2>/dev/null
  return 0
}

# Puro (K4): rc 0 se TODO bin da lista (um por linha em $1) tem crate@versão
# com memo nofix fresco — ou seja, o rebuild com resolução fresca já foi
# tentado para este crate@versão e a CVE persistiu ("conhecida", como o K3 faz
# para a toolchain no latest). $2=saída de `cargo install --list`,
# $3=conteúdo do memo, $4=now (epoch), $5=ttl em dias. Bin sem crate
# correspondente → desconhecido (rc 1), para o warn continuar até o autofix
# tentar o rebuild ao menos uma vez.
cargo_cve_bins_all_memo_known() {
  local bins_nl="$1" install_list="$2" memo="$3" now="$4" ttl="$5"
  local b crate ver
  [[ $bins_nl == *[![:space:]]* ]] || return 0
  while IFS= read -r b; do
    [[ $b == *[![:space:]]* ]] || continue
    crate="$(cargo_crate_for_bin "$b" "$install_list")"
    [[ -n "$crate" ]] || return 1
    ver="$(cargo_crate_version "$crate" "$install_list")"
    rust_rebuild_memo_is_fresh "$memo" "$crate" "$ver" "$now" "$ttl" || return 1
  done <<< "$bins_nl"
  return 0
}

# cargo install de registry resolve um lock temporário, mas cargo-auditable
# consulta o manifest original. Copie a fonte e resolva um único lock explícito
# para a compilação e seus metadados, sem modificar o cache de crates.
#
# A fonte nem sempre está em registry/src (cache limpo, binário instalado por
# binstall ou em outra máquina). Sem ela, o fallback `cargo install --force` NÃO
# renova as dependências: o cargo 1.100 reaproveita o Cargo.lock empacotado no
# .crate — o tauri-driver 2.1.0 foi "recompilado" com o tokio 1.45.1 vulnerável
# mesmo com tokio ^1 e 1.54.1 publicado. Então a fonte é baixada antes, com um
# `cargo fetch` de um manifesto descartável que depende de =<versão>.
_rust_fetch_crate_source() {
  local crate="$1" version="$2" tmp rc
  [[ "$crate" =~ ^[A-Za-z0-9_-]+$ && "$version" =~ ^[0-9A-Za-z.+-]+$ ]] || return 1
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/full-upgrade-fetch.XXXXXX")" || return 1
  mkdir -p "$tmp/src" && printf 'fn main() {}\n' > "$tmp/src/main.rs"
  printf '[package]\nname = "full-upgrade-fetch"\nversion = "0.0.0"\nedition = "2021"\npublish = false\n\n[dependencies]\n%s = "=%s"\n' \
    "$crate" "$version" > "$tmp/Cargo.toml"
  run_logged cargo fetch --manifest-path "$tmp/Cargo.toml"
  rc=$?
  rm -rf -- "$tmp"
  return "$rc"
}

_rust_rebuild_crate() {
  local crate="$1" version="$2" source_dir work rc bin
  local -a installed_bins=()
  source_dir="$(find "${CARGO_HOME:-$HOME/.cargo}/registry/src" -mindepth 2 -maxdepth 2 -type d -name "${crate}-${version}" -print -quit 2>/dev/null)"
  if has cargo-auditable && [[ -z "$source_dir" ]] && _rust_fetch_crate_source "$crate" "$version"; then
    source_dir="$(find "${CARGO_HOME:-$HOME/.cargo}/registry/src" -mindepth 2 -maxdepth 2 -type d -name "${crate}-${version}" -print -quit 2>/dev/null)"
  fi
  if ! has cargo-auditable || [[ -z "$source_dir" ]]; then
    run_logged cargo install --force "$crate"
    return "$?"
  fi
  mapfile -t installed_bins < <(cargo install --list 2>/dev/null | awk -v crate="$crate" '
    # kcov-excl-start (programa embutido, não é Bash)
    /^[^[:space:]]/ { active=($1==crate); next }
    active && /^[[:space:]]/ { gsub(/^[[:space:]]+|[[:space:]]+$/, ""); print }
  ')
  # kcov-excl-stop
  (( ${#installed_bins[@]} > 0 )) || return 1
  work="$(mktemp -d "${TMPDIR:-/tmp}/full-upgrade-rust.XXXXXX")" || return 1
  if cp -a "$source_dir/." "$work/" && run_logged cargo update --manifest-path "$work/Cargo.toml"; then
    if run_logged cargo auditable build --release --locked --manifest-path "$work/Cargo.toml" --target-dir "$work/target"; then
      rc=0
      # Preserve o registro crates.io do cargo; install --path o trocaria por
      # um caminho temporário e impediria atualizações por cargo-install-update.
      for bin in "${installed_bins[@]}"; do
        if [[ ! "$bin" =~ ^[a-zA-Z0-9_.-]+$ || ! -x "$work/target/release/$bin" ]]; then
          rc=1; break
        fi
      done
      if (( rc == 0 )); then
        for bin in "${installed_bins[@]}"; do
          if ! install -m755 "$work/target/release/$bin" "${CARGO_HOME:-$HOME/.cargo}/bin/.${bin}.full-upgrade.$$" ||
             ! mv -f "${CARGO_HOME:-$HOME/.cargo}/bin/.${bin}.full-upgrade.$$" "${CARGO_HOME:-$HOME/.cargo}/bin/$bin"; then
            rm -f "${CARGO_HOME:-$HOME/.cargo}/bin/.${bin}.full-upgrade.$$"
            rc=1; break
          fi
        done
      fi
    else
      rc=1
    fi
  else
    rc=1
  fi
  rm -rf -- "$work"
  return "$rc"
}

# Achados que persistem depois da remediação sem nenhuma ação local possível
# (toolchain upstream, rebuild sem fix) avisam só no primeiro run: chaves
# "<bin>|<ID>" dos binários dados, tiradas da última auditoria deste run.
# rc 0 = todos já reportados (o step fecha ok).
_rust_persist_all_reported() {
  local f keys
  f="$(_rust_cve_ids_file)"
  [[ -r "$f" ]] || return 1
  keys="$(awk -F'\t' 'NR == FNR { want[$0] = 1; next } ($1 in want) { n = split($2, a, ","); for (i = 1; i <= n; i++) print $1 "|" a[i] }' \
    <(printf '%s\n' "$@") "$f")"
  known_findings_all_reported rust-cve-autofix "$keys" && return 0
  [[ -n "$KNOWN_FINDINGS_FRESH" ]] && printf '%s\n' "$KNOWN_FINDINGS_FRESH" | sed 's/^/    novo: /' | log_stream
  return 1
}

# F7 — auto-remediação opcional de CVEs de toolchain/cargo.
# O gate de config (AUTO_FIX_RUST_CVES) é aplicado em main.sh; aqui também é
# defensivo. Mede CVEs antes, aplica `rustup self update && rustup update`
# (toolchain) e `cargo install-update -a` (cargo-installed) sob confirmação/
# --yes, re-audita e reporta antes→depois. Se um binário cargo-installed segue
# vulnerável (já na última versão, CVE pinada no build), rebuilda com
# `cargo install --force` (resolução fresca de deps) e re-audita de novo.
# Sem rede → RC_WARN; recusa/não interativo sem --yes → RC_TODO; CVEs
# remanescentes sem remediação possível → RC_WARN; falha de rebuild → RC_WARN.
autofix_rust_cves() {
  if (( ${AUTO_FIX_RUST_CVES:-0} == 0 )); then
    log "  AUTO_FIX_RUST_CVES desligado; nada a remediar."
    return 0
  fi

  log "  Auditando binários cargo para identificar CVEs corrigíveis..."
  local before_list before_rc
  before_list="$(_rust_collect_vuln_bins)"
  before_rc=$?
  if (( before_rc == RC_WARN )); then
    log "  cargo audit: falha de rede transitória; adiando auto-remediação."
    STEP_REASON="rede indisponível para auditoria"
    return "$RC_WARN"
  fi

  local -a vuln=()
  mapfile -t vuln < <(printf '%s\n' "$before_list" | grep -v '^[[:space:]]*$')
  if (( ${#vuln[@]} == 0 )); then
    known_findings_filter rust-cve-autofix "" >/dev/null
    log "  Sem CVEs corrigíveis em binários cargo."
    return 0
  fi

  local -a toolchain=() cargobins=()
  local b
  for b in "${vuln[@]}"; do
    if [[ "$(classify_cargo_bin "$b")" == "toolchain" ]]; then
      toolchain+=("$b")
    else
      cargobins+=("$b")
    fi
  done

  log "  CVEs detectadas em ${#vuln[@]} binário(s): ${vuln[*]}"
  (( ${#toolchain[@]} > 0 )) && log "    • toolchain/rustup: ${toolchain[*]}"
  (( ${#cargobins[@]} > 0 )) && log "    • cargo-installed: ${cargobins[*]}"

  # Gate: aplicar mutações exige confirmação ou --yes.
  if (( ASSUME_YES == 0 )); then
    if [[ -t 0 ]]; then
      printf '%b' "${C_YELLOW}  Aplicar remediação (rustup self update/update + cargo install-update)? [s/N] ${C_RESET}"
      local ans
      read -r ans
      case "$ans" in
        [sS][iI][mM]|[sS]) : ;;
        *) log "  Auto-remediação cancelada pelo usuário."; STEP_REASON="cancelado pelo usuário"; return "$RC_TODO" ;;
      esac
    else
      log "  Execução não interativa sem --yes; pulando auto-remediação."
      STEP_REASON="requer --yes ou confirmação interativa"
      return "$RC_TODO"
    fi
  fi

  # `noop` só cai para 0 quando alguma ferramenta relata mudança real. Serve
  # para dispensar a re-auditoria no caso comum (máquina já atualizada), em que
  # ela repetiria um sweep de `cargo audit bin` idêntico — advisory DB + índice
  # do crates.io pela rede — sobre binários que ninguém reescreveu.
  local applied=0 noop=1
  if (( ${#toolchain[@]} > 0 )) && has rustup; then
    log "  Atualizando toolchain/rustup..."
    local _self_out _upd_out
    _self_out="$(_rust_run_capture rustup self update)" || true
    _upd_out="$(_rust_run_capture rustup update)" || true
    applied=1
    if ! rustup_output_unchanged "$_self_out" || ! rustup_output_unchanged "$_upd_out"; then
      noop=0
    fi
  fi
  if (( ${#cargobins[@]} > 0 )); then
    if has cargo-install-update; then
      log "  Atualizando binários cargo-installed..."
      local _ciu_out
      _ciu_out="$(_rust_run_capture cargo install-update -a)" || true
      applied=1
      cargo_install_update_unchanged "$_ciu_out" || noop=0
    else
      log "  cargo-update ausente; binários cargo-installed não puderam ser atualizados."
    fi
  fi

  if (( applied == 0 )); then
    log "  Nenhuma ferramenta de remediação disponível (rustup/cargo-update)."
    STEP_REASON="sem ferramenta de remediação aplicável"
    return "$RC_WARN"
  fi

  local -a after=()
  local after_list after_rc
  if (( noop == 1 )); then
    log "  Remediação foi no-op: tudo já na última versão, nenhum binário reescrito."
    log "  Re-auditoria dispensada — a mesma entrada em disco daria o mesmo veredito."
    after=("${vuln[@]}")
  else
    log "  Re-auditando após remediação..."
    after_list="$(_rust_collect_vuln_bins)"
    after_rc=$?
    if (( after_rc == RC_WARN )); then
      log "  Re-auditoria falhou por rede; resultado inconclusivo."
      STEP_REASON="re-auditoria sem rede"
      return "$RC_WARN"
    fi
    mapfile -t after < <(printf '%s\n' "$after_list" | grep -v '^[[:space:]]*$')
  fi
  log "  Binários com achados antes: ${#vuln[@]} → depois: ${#after[@]}."
  if (( ${#after[@]} == 0 )); then
    log "  ${C_GREEN}Todas as CVEs corrigíveis foram remediadas.${C_RESET}"
    known_findings_filter rust-cve-autofix "" >/dev/null
    return 0
  fi
  # K3: classificar o que sobrou. rustup já foi atualizado acima, então CVEs
  # remanescentes restritas a binários da toolchain vivem em crates vendorizadas
  # no binário upstream — irreparáveis localmente, só somem quando o upstream
  # reconstrói. Nesse caso vira nota informativa (ok) em vez de warn recorrente.
  local -a after_toolchain=() after_cargo=()
  for b in "${after[@]}"; do
    if [[ "$(classify_cargo_bin "$b")" == "toolchain" ]]; then
      after_toolchain+=("$b")
    else
      after_cargo+=("$b")
    fi
  done

  if (( ${#after_cargo[@]} == 0 )); then
    log "  CVEs remanescentes restritas à toolchain (${after_toolchain[*]}): vivem em crates vendorizadas no binário rustup upstream, já na última versão — aguarda upstream; risco persiste."
    _rust_persist_all_reported "${after[@]}" && return 0
    STEP_REASON="achados de segurança persistem na toolchain: ${after_toolchain[*]}"
    return "$RC_WARN"
  fi

  # Fase 2 — rebuild com resolução fresca. `cargo install-update` só age quando
  # há versão nova no registry; se o binário já está na última versão mas foi
  # buildado com uma crate vulnerável pinada (build --locked, prebuilt via
  # binstall ou Cargo.lock empacotado do release), `cargo install --force`
  # re-resolve as dependências para as versões compatíveis mais novas e remove
  # a CVE sem depender de release novo do upstream.
  local install_list crate crate_ver rebuilt=0
  local -a rebuild_failed=() memo_skipped=()
  local -A rebuilt_ver=() crate_done=()
  install_list="$(cargo install --list 2>/dev/null)"
  for b in "${after_cargo[@]}"; do
    crate="$(cargo_crate_for_bin "$b" "$install_list")"
    if [[ -z "$crate" ]]; then
      log "    ${b}: sem crate correspondente em 'cargo install --list'; rebuild indisponível."
      rebuild_failed+=("$b")
      continue
    fi
    crate_ver="$(cargo_crate_version "$crate" "$install_list")"
    # Um crate instala vários binários (cargo-update: cargo-install-update e
    # cargo-install-update-config). O primeiro decide; repetir o rebuild do
    # mesmo crate custava minutos para nada.
    if [[ -n "${crate_done[$crate]+x}" ]]; then
      case "${crate_done[$crate]}" in
        rebuilt) rebuilt_ver["$b"]="${crate}"$'\t'"$crate_ver" ;;
        skipped) memo_skipped+=("$b") ;;
        failed) rebuild_failed+=("$b") ;;
      esac
      continue
    fi
    if _rust_rebuild_memo_skip "$crate" "$crate_ver" "$(_rust_cve_ids_for_bin "$b")"; then
      log "    ${crate} v${crate_ver}: rebuild com resolução fresca já tentado nos últimos ${RUST_CVE_REBUILD_TTL_D:-7}d, sem advisory nova desde então; pulando o rebuild."
      memo_skipped+=("$b")
      crate_done["$crate"]=skipped
      continue
    fi
    log "  Rebuild com resolução fresca de dependências: cargo install --force ${crate}"
    if _rust_rebuild_crate "$crate" "$crate_ver"; then
      rebuilt=1
      rebuilt_ver["$b"]="${crate}"$'\t'"$crate_ver"
      crate_done["$crate"]=rebuilt
    else
      rebuild_failed+=("$b")
      crate_done["$crate"]=failed
    fi
  done

  if (( rebuilt )); then
    log "  Re-auditando após rebuild..."
    after_list="$(_rust_collect_vuln_bins)"
    after_rc=$?
    if (( after_rc == RC_WARN )); then
      log "  Re-auditoria (pós-rebuild) falhou por rede; resultado inconclusivo."
      STEP_REASON="re-auditoria sem rede"
      return "$RC_WARN"
    fi
    mapfile -t after < <(printf '%s\n' "$after_list" | grep -v '^[[:space:]]*$')
    after_toolchain=() after_cargo=()
    for b in "${after[@]}"; do
      if [[ "$(classify_cargo_bin "$b")" == "toolchain" ]]; then
        after_toolchain+=("$b")
      else
        after_cargo+=("$b")
      fi
    done
    log "  Binários com achados após rebuild: ${#after[@]}."
    if (( ${#after[@]} == 0 )); then
      log "  ${C_GREEN}Todas as CVEs corrigíveis foram remediadas.${C_RESET}"
      known_findings_filter rust-cve-autofix "" >/dev/null
      return 0
    fi
    if (( ${#after_cargo[@]} == 0 )); then
      log "  CVEs remanescentes restritas à toolchain (${after_toolchain[*]}): vivem em crates vendorizadas no binário rustup upstream, já na última versão — aguarda upstream; risco persiste."
      _rust_persist_all_reported "${after[@]}" && return 0
      STEP_REASON="achados de segurança persistem na toolchain: ${after_toolchain[*]}"
      return "$RC_WARN"
    fi
  fi

  # Rebuild aplicado e a CVE persiste: nem a resolução fresca tem versão
  # corrigida compatível — nada acionável localmente até o upstream publicar.
  # Memoriza o par crate@versão para não repetir o mesmo rebuild caro no próximo
  # run enquanto o upstream não se mexer.
  for b in "${after_cargo[@]}"; do
    [[ -n "${rebuilt_ver[$b]+x}" ]] || continue
    IFS=$'\t' read -r crate crate_ver <<< "${rebuilt_ver[$b]}"
    [[ -n "$crate" && -n "$crate_ver" ]] &&
      _rust_rebuild_memo_record "$crate" "$crate_ver" "$(_rust_cve_ids_for_bin "$b")"
  done

  if (( ${#rebuild_failed[@]} == 0 )); then
    if (( ${#memo_skipped[@]} > 0 )); then
      log "  CVEs seguem em ${after_cargo[*]}: rebuild com resolução fresca já foi tentado sem fix (memo de ${RUST_CVE_REBUILD_TTL_D:-7}d) — aguarda upstream; risco persiste."
    else
      log "  CVEs persistem após rebuild com resolução fresca (${after_cargo[*]}): sem versão corrigida compatível publicada — aguarda upstream; risco persiste."
    fi
    _rust_persist_all_reported "${after[@]}" && return 0
    STEP_REASON="achados de segurança persistem: ${after[*]} (rebuild sem fix ou dispensado pelo memo)"
    return "$RC_WARN"
  fi

  log "  ${C_YELLOW}CVEs remanescentes acionáveis (${#after_cargo[@]}): ${after_cargo[*]}${C_RESET}"
  log "    Rebuild indisponível/falhou para: ${rebuild_failed[*]}."
  log "    Podem exigir o gerenciador de pacotes (sudo pacman -Syu rust rustup) ou não ter fix upstream."
  (( ${#after_toolchain[@]} > 0 )) && log "    (${#after_toolchain[@]} CVE(s) de toolchain upstream ignoradas: não acionáveis localmente.)"
  STEP_REASON="${#after_cargo[@]} CVE(s) acionável(is) remanescente(s) após remediação"
  return "$RC_WARN"
}
