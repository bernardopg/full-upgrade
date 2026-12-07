#!/usr/bin/env bash
# steps.d/tokensave — atualização do TokenSave pelo self-updater oficial.
# shellcheck shell=bash
# shellcheck disable=SC2034 # STEP_REASON é consumido pelo framework em core.sh

# Extrai somente a versão semântica de uma linha de versão ou tag GitHub.
_tokensave_version() {
  [[ "$1" =~ ([0-9]+\.[0-9]+\.[0-9]+) ]] || return 1
  printf '%s\n' "${BASH_REMATCH[1]}"
}

# Fallback read-only para quando o updater Rust não alcança GitHub, mas curl sim.
# Não instala nada por este caminho: só evita um aviso falso quando a API oficial
# confirma que o binário local já é a release atual.
_tokensave_latest_version() {
  github_latest_release_version aovestdipaperino/tokensave
}

update_tokensave() {
  local tokensave_bin before after output rc installed latest

  tokensave_bin="${TOKENSAVE_BIN:-$(command -v tokensave 2>/dev/null || true)}"

  if [[ -z "$tokensave_bin" || ! -x "$tokensave_bin" ]]; then
    log "  TokenSave não encontrado no PATH (defina TOKENSAVE_BIN no config se necessário)."
    return 0
  fi

  before="$("$tokensave_bin" --version 2>/dev/null | head -1 || true)"
  log "  TokenSave em: ${tokensave_bin} (versão atual: ${before:-desconhecida})"

  # O updater Rust consulta o GitHub anonimamente e caía em 403 (limite de
  # 60/h por IP) mesmo sem update. Pré-checagem pela API autenticada: já
  # atualizado = não chama o updater.
  installed="$(_tokensave_version "$before" 2>/dev/null || true)"
  latest="$(_tokensave_latest_version 2>/dev/null || true)"
  if [[ -n "$installed" && -n "$latest" ]] && ! version_is_outdated "$installed" "$latest"; then
    log "  TokenSave já na versão mais recente (release ${latest})."
    return 0
  fi

  # stdin em /dev/null: com TTY o updater pergunta se mata os `tokensave serve`
  # dos harnesses e travaria o step até o timeout. Sem TTY ele segue sem matar.
  output="$(_retry 2 "$tokensave_bin" upgrade </dev/null 2>&1)"
  rc=$?
  # _retry já gravou a saída crua no log; aqui é só exibição.
  [[ $output == *[![:space:]]* ]] && printf '%s\n' "$output" | _strip_ansi | log_out

  # Desde a 7.18 o `upgrade` só age quando reconhece o instalador (cargo,
  # brew, …). Num binário de release solto em ~/.local/bin ele responde
  # "Installer ownership could not be established" e sai com rc 0 sem trocar
  # nada: o step ficava verde e o TokenSave parado na versão antiga. Nesse
  # caso o caminho oficial é `upgrade --standalone`, que confere o binário
  # atual contra a release do GitHub antes de substituí-lo (um build local
  # não confere e é recusado sem mudança).
  if (( rc == 0 )) && [[ $output == *--standalone* ]]; then
    log "  Binário de release avulso; atualizando com 'tokensave upgrade --standalone'."
    output="$(_retry 2 "$tokensave_bin" upgrade --standalone </dev/null 2>&1)"
    rc=$?
    [[ $output == *[![:space:]]* ]] && printf '%s\n' "$output" | _strip_ansi | log_out
  fi

  if (( rc == RC_WARN )); then
    if [[ -n "$installed" && "$installed" == "$latest" ]]; then
      log "  Updater do TokenSave sem acesso ao GitHub, mas a API oficial confirma que ${installed} já é a versão atual."
      return 0
    fi
    if is_github_rate_limited "$output"; then
      STEP_REASON="tokensave upgrade: limite da API anônima do GitHub (HTTP 403); some em até 1h"
    else
      STEP_REASON="rede indisponível para tokensave upgrade"
    fi
    return "$RC_WARN"
  fi
  if (( rc != 0 )); then
    log "  TokenSave: self-update falhou (rc=${rc}); instalação atual foi preservada."
    STEP_REASON="tokensave upgrade falhou"
    return "$RC_WARN"
  fi

  hash -r 2>/dev/null || true
  after="$("$tokensave_bin" --version 2>/dev/null | head -1 || true)"
  log "  TokenSave após upgrade: ${after:-versão não detectada}."

  # rc 0 não prova que trocou: confere contra a release que a API publicou.
  local after_ver
  after_ver="$(_tokensave_version "$after" 2>/dev/null || true)"
  if [[ -n "$after_ver" && -n "$latest" ]] && version_is_outdated "$after_ver" "$latest"; then
    log "  TokenSave segue em ${after_ver}; a release ${latest} não foi instalada (veja a saída do updater acima)."
    STEP_REASON="tokensave ${after_ver} < ${latest}: updater não substituiu o binário"
    return "$RC_WARN"
  fi
  return 0
}
