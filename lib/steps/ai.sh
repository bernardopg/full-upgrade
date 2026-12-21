#!/usr/bin/env bash
# steps/ai.sh — CLIs de IA genéricos (claude code)
# shellcheck shell=bash
# shellcheck disable=SC2034  # globais cross-module (STEP_REASON etc.)

# H2 — helper puro: extrai a versão de `ollama --version`
# ("ollama version is X.Y.Z" → "X.Y.Z"). Vazio se não casar.
parse_ollama_version() {
  sed -nE 's/.*version is[[:space:]]+([0-9][^[:space:]]*).*/\1/p' | head -1
}


# H2 — atualiza o Ollama, instalado por script próprio em /usr/local/bin (fora do
# pacman e do npm). Default: só reporta a versão (não muta), pois o update oficial
# é `curl … install.sh | sh` (script remoto + sudo). Sob OLLAMA_SELF_UPDATE=1,
# reexecuta o instalador oficial. Sem rede → RC_WARN; falha do instalador → RC_WARN.
update_ollama() {
  if ! has ollama; then
    log "  ollama não encontrado no PATH."
    return 0
  fi
  local before
  before="$(ollama --version 2>/dev/null | parse_ollama_version)"
  log "  ollama atual: ${before:-?}"

  if (( ${OLLAMA_SELF_UPDATE:-0} == 0 )); then
    log "  OLLAMA_SELF_UPDATE=0; atualização automática desligada."
    log "  Para atualizar manualmente: curl -fsSL https://ollama.com/install.sh | sh"
    return 0
  fi
  if ! has curl; then
    log "  curl não instalado; não é possível rodar o instalador do Ollama."
    return 0
  fi

  # Otimização: o instalador oficial (curl|sh) leva ~20s mesmo quando o Ollama já
  # está atual. Antes de rodá-lo, compara a versão local com a última release no
  # GitHub (via o redirect 302 de /releases/latest, sem API/rate-limit) e pula se
  # já estiver na mais recente. Falha de rede aqui não bloqueia — cai no instalador.
  local effective tag latest
  effective="$(curl -fsSL -o /dev/null -w '%{url_effective}' \
                 "https://github.com/ollama/ollama/releases/latest" 2>/dev/null || true)"
  tag="${effective##*/}"; latest="${tag#v}"
  if [[ -n "$latest" && -n "$before" ]] && ! version_is_outdated "$before" "$latest"; then
    log "  ollama já está na versão mais recente (${before}); pulando instalador."
    return 0
  fi

  log "  Baixando e executando o instalador oficial do Ollama..."
  local script rc
  script="$(fetch_network_text https://ollama.com/install.sh)"
  rc=$?
  if (( rc == RC_WARN )); then
    log "  Ollama: falha de rede ao baixar o instalador."
    STEP_REASON="rede indisponível para o instalador do Ollama"
    return "$RC_WARN"
  fi
  if (( rc != 0 )) || [[ $script != *[![:space:]]* ]]; then
    log "  Ollama: não foi possível obter o instalador."
    STEP_REASON="instalador do Ollama indisponível"
    return "$RC_WARN"
  fi
  if printf '%s' "$script" | sh; then
    local after
    after="$(ollama --version 2>/dev/null | parse_ollama_version)"
    log "  ollama agora: ${after:-?}"
    return 0
  fi
  log "  Ollama: instalador retornou erro."
  STEP_REASON="instalador do Ollama falhou"
  return "$RC_WARN"
}


# H1 — atualiza o opencode, instalado fora do npm (~/.opencode/bin) via seu
# subcomando próprio `opencode upgrade`. Falha de rede → RC_WARN; outra falha do
# upgrade também → RC_WARN (não-fatal, não derruba o run). Loga versão antes/depois.
#
# kilo (~/.kilo) e mimo (~/.mimocode) são forks do opencode com o mesmo
# `<bin> upgrade`. Esse upgrade imprime "Upgrade failed" e ainda sai com 0 quando
# o instalador falha (visto no kilo 7.3.16: a URL do instalador devolvia HTML e o
# bash quebrava no `<!DOCTYPE`), então o texto também decide, não só o rc.
_opencode_style_upgrade() {
  local label="$1" bin="$2"
  if ! has "$bin"; then
    log "  ${label} não encontrado no PATH."
    return 0
  fi
  local before after out rc
  before="$("$bin" --version 2>/dev/null | head -1)"
  log "  ${label} atual: ${before:-?}"
  out="$(run_network_cmd "$bin" upgrade)"
  rc=$?
  # A linha é cortada na tela: o erro do kilo despejava 200KB de HTML numa só
  # linha. O log já tem a saída íntegra (run_network_cmd).
  printf '%s\n' "$out" | _strip_ansi | grep -v '^[[:space:]│]*$' | awk '{ print substr($0, 1, 300) }' | log_out || true
  if (( rc == RC_WARN )); then
    log "  ${label}: falha de rede ao atualizar."
    STEP_REASON="rede indisponível para ${bin} upgrade"
    return "$RC_WARN"
  fi
  if (( rc != 0 )) || grep -qi 'upgrade failed' <<<"$out"; then
    log "  ${label}: falha ao atualizar (rc=${rc})."
    STEP_REASON="${bin} upgrade falhou"
    return "$RC_WARN"
  fi
  after="$("$bin" --version 2>/dev/null | head -1)"
  log "  ${label} agora: ${after:-?}"
  return 0
}

update_opencode() { _opencode_style_upgrade opencode opencode; }
# O `kilo upgrade` do 7.3.x baixa o instalador de kilo.ai/install, que virou a
# página do site; o script oficial agora está em kilo.ai/cli/install e instala
# no mesmo ~/.kilo/bin. Se o upgrade nativo falhar, cai para esse script, desde
# que o download seja de fato um script bash (nunca executa HTML).
KILO_INSTALLER_URL="${KILO_INSTALLER_URL:-https://kilo.ai/cli/install}"
update_kilo() {
  local rc before script
  _opencode_style_upgrade "kilo (Kilo Code CLI)" kilo
  rc=$?
  ((rc == RC_WARN)) && [[ "$STEP_REASON" == "kilo upgrade falhou" ]] || return "$rc"

  log "  Tentando o instalador oficial (${KILO_INSTALLER_URL})…"
  script="$(fetch_network_text "$KILO_INSTALLER_URL")" || return "$RC_WARN"
  if [[ "$script" != '#!'*bash* ]]; then
    log "  ${KILO_INSTALLER_URL} não devolveu um script bash; mantendo o kilo atual."
    return "$RC_WARN"
  fi
  before="$(kilo --version 2>/dev/null | head -1)"
  if ! bash -s -- --no-modify-path <<<"$script" 2>&1 | _strip_ansi | grep -v '^[[:space:]]*$' | tail -5 | log_out; then
    log "  Instalador oficial do kilo falhou."
    return "$RC_WARN"
  fi
  hash -r 2>/dev/null || true
  STEP_REASON=""
  log "  kilo (Kilo Code CLI): ${before:-?} → $(kilo --version 2>/dev/null | head -1)"
  return 0
}
# MIMO_BIN (autodetectado em load_config) cobre o ~/.mimocode/bin/mimo fora do PATH.
update_mimo() { _opencode_style_upgrade "mimo (MiMo Code)" "${MIMO_BIN:-mimo}"; }


# H1 — atualiza o pi (pi-coding-agent, pacote npm @earendil-works/pi-coding-agent).
# Como o pi tem self-update nativo (`pi update`, que reexecuta o npm por baixo dos
# panos e nunca pede confiança de projeto), usamos o updater oficial em vez de
# deferir para o step 'Atualizar npm global' — mesma filosofia do opencode/claude.
#
# São três fases, porque `pi update` sozinho cobre só o binário e o próprio pi
# avisa "Extensions are skipped. Run pi update --extensions":
#   1) `pi update`              — self-update do binário;
#   2) `pi update --extensions` — pacotes/extensões instalados no pi;
#   3) `pi update --models`     — catálogos de modelos (a "lista de IA": modelos
#                                 com ferramentas de cada provedor).
# Idempotente (reporta "already up to date" quando nada muda). Falha de rede =>
# RC_WARN; outra falha do updater => RC_WARN (não derruba o run). As fases 2 e 3
# não abortam uma à outra: o binário já foi atualizado na fase 1, então um
# provedor fora do ar não pode mascarar o sucesso do self-update. Loga a versão
# antes/depois.
update_pi() {
  if ! has pi; then
    log "  pi não encontrado no PATH."
    return 0
  fi
  local before after out rc
  before="$(pi --version 2>/dev/null | head -1)"
  log "  pi atual: ${before:-?}"

  # 1) Self-update do binário (reinstala o pacote npm internamente).
  out="$(run_node_network_cmd pi update)"
  rc=$?
  printf '%s\n' "$out" | grep -v '^$' | log_out || true
  if (( rc == RC_WARN )); then
    log "  pi: falha de rede ao atualizar."
    STEP_REASON="rede indisponível para pi update"
    return "$RC_WARN"
  fi
  if (( rc != 0 )); then
    log "  pi: falha ao atualizar (rc=${rc})."
    STEP_REASON="pi update falhou"
    return "$RC_WARN"
  fi

  # 2) Extensões/pacotes instalados no pi. O `pi update` acima NÃO as toca (ele
  # mesmo imprime "Extensions are skipped"), então sem esta fase as extensões
  # ficariam permanentemente defasadas. Best-effort: registra o motivo mas não
  # retorna ainda, para a fase 3 rodar mesmo assim.
  local degraded="" auth_pending=0
  log "  Atualizando extensões do pi via 'pi update --extensions'…"
  out="$(run_node_network_cmd pi update --extensions)"
  rc=$?
  printf '%s\n' "$out" | grep -v '^$' | log_out || true
  if (( rc == RC_WARN )); then
    log "  pi: falha de rede ao atualizar extensões."
    degraded="rede indisponível para pi update --extensions"
  elif (( rc != 0 )); then
    log "  pi: falha ao atualizar extensões (rc=${rc}); binário atualizado."
    degraded="pi update --extensions falhou"
  fi

  # 3) Refresca a "lista de IA" — catálogos de modelos com ferramentas por
  # provedor (OpenAI, Anthropic, Google…). Idempotente; falha aqui não derruba o
  # run (o binário já foi atualizado acima).
  log "  Refrescando catálogos de modelos (lista de IA) via 'pi update --models'…"
  out="$(run_node_network_cmd pi update --models)"
  rc=$?
  printf '%s\n' "$out" | grep -v '^$' | log_out || true
  if (( rc == RC_WARN )); then
    log "  pi: falha de rede ao refrescar catálogos de modelos (lista de IA)."
    degraded="rede indisponível para pi update --models"
  elif (( rc != 0 )); then
    # O pi reporta timeout do refresh como "Model catalog refresh timed out" —
    # texto que NÃO casa com NETWORK_TRANSIENT_RE (que exige "connection/operation
    # /request timed out"), então run_network_cmd não o classifica como rede.
    # Não é transitório nem de rede: é o limite interno de 15s hardcoded do
    # 'pi update --models' (package-manager-cli.js do pi, AbortController) para
    # refrescar TODOS os catálogos de provedores — máquinas com vários provedores
    # estouram sempre. Binário e extensões já foram atualizados acima; o catálogo
    # fica levemente defasado até o upstream do pi subir o limite.
    if grep -qiE 'invalid_grant|refresh token expired' <<<"$out"; then
      degraded="autenticação do pi expirada; abra pi, execute /login e depois pi update --models"
      auth_pending=1
      log "  pi: credencial de renovação expirada; requer novo login interativo."
    elif grep -qiE 'timed out|timeout|tempo esgotado' <<<"$out"; then
      log "  pi: timeout ao refrescar catálogos de modelos (limite interno de 15s do pi); binário atualizado."
      degraded="timeout no refresh de catálogos do pi (limite interno de 15s do pi; conhecido upstream)"
    else
      log "  pi: falha ao refrescar catálogos de modelos (rc=${rc}); binário atualizado."
      degraded="pi update --models falhou"
    fi
  fi

  after="$(pi --version 2>/dev/null | head -1)"
  log "  pi agora: ${after:-?}"

  if [[ -n "$degraded" ]]; then
    STEP_REASON="$degraded"
    (( auth_pending )) && return "$RC_TODO"
    return "$RC_WARN"
  fi
  return 0
}


# Diretório de versões do instalador nativo do Claude Code. O updater baixa o
# binário completo (~300 MB) para <dir>/<versão> e só no fim move o symlink
# ~/.local/bin/claude. Parametrizável para teste.
CLAUDE_NATIVE_VERSIONS_DIR="${CLAUDE_NATIVE_VERSIONS_DIR:-${HOME}/.local/share/claude/versions}"


# Remove binários de versão truncados (vazios ou sem bit de execução) deixados
# por um download interrompido. Quando o timeout do catálogo mata o step no meio
# do download, o arquivo parcial sobrevive — e o instalador nativo passa a ver a
# versão como "já baixada", nunca retentando: o CLI congela na versão antiga
# enquanto o step reporta apenas o timeout. Varrer antes e depois torna o step
# idempotente mesmo tendo sido morto com SIGKILL (quando nenhum trap roda).
# Parâmetro: $1 = diretório de versões (default: CLAUDE_NATIVE_VERSIONS_DIR).
claude_prune_partial_versions() {
  local dir="${1:-$CLAUDE_NATIVE_VERSIONS_DIR}"
  local f pruned=0
  [[ -d "$dir" ]] || return 0
  for f in "$dir"/*; do
    [[ -f "$f" ]] || continue
    # -s cobre o stub de 0 byte; -x cobre o download que morreu antes do chmod.
    if [[ ! -s "$f" || ! -x "$f" ]]; then
      rm -f -- "$f" && pruned=$((pruned + 1))
    fi
  done
  if ((pruned > 0)); then
    log "  Removido(s) ${pruned} binário(s) truncado(s) em ${dir} (download interrompido)."
  fi
  return 0
}


# Toda invocação do CLI do Claude Code — inclusive `claude update` e
# `claude plugin …` — dispara os hooks do usuário (SessionStart/SessionEnd das
# settings e dos plugins). Num run real o hook de SessionEnd (sync de dotfiles +
# export de memória + git push) custava ~9s por chamada: cada `plugin update`
# levava ~11s contra ~2,4s sem hooks, 24 plugins somavam 4–7min e um run estourou
# o limite de 600s. Pior, cada chamada fazia um push no repositório do hook.
# Chamadas não interativas do full-upgrade nunca devem rodar hooks de sessão.
CLAUDE_CLI_NOHOOKS=(claude --settings '{"disableAllHooks":true}')

# Limite de cada `claude plugin update` (um plugin travado em rede não pode
# consumir o orçamento do step inteiro) e folga mínima para começar o próximo.
CLAUDE_PLUGIN_UPDATE_TIMEOUT_S=90
CLAUDE_PLUGIN_MIN_LEFT_S=30

# H1 — atualiza o Claude Code CLI pelo instalador nativo (`claude update`).
# Falha de rede => RC_WARN e falha do updater => RC_WARN, alinhado aos steps
# irmãos (opencode/pi/ollama): uma queda de rede transitória não pode marcar o
# run inteiro como falho. Varre binários truncados antes e depois e valida o
# symlink no fim (ver claude_prune_partial_versions).
update_claude_code() {
  local claude_bin
  claude_bin="$(command -v claude || true)"
  if [[ -z "$claude_bin" ]]; then
    log "  claude não encontrado no PATH."
    return 0
  fi

  # Limpa o lixo de um run anterior interrompido antes de tentar de novo; sem
  # isso o updater nativo pula o download e o CLI nunca sai da versão velha.
  # O diretório vai explícito (e não pelo default do parâmetro) para o step
  # continuar legível sobre o que está varrendo.
  claude_prune_partial_versions "$CLAUDE_NATIVE_VERSIONS_DIR"

  local output rc
  output="$(run_network_cmd "${CLAUDE_CLI_NOHOOKS[@]}" update)"
  rc=$?
  printf '%s\n' "$output" | grep -v '^$' | log_out || true

  claude_prune_partial_versions "$CLAUDE_NATIVE_VERSIONS_DIR"

  # Pós-condição barata: confere o symlink no filesystem em vez de executar o
  # binário de ~300 MB só para ler a versão. Se a varredura acima apagou o alvo,
  # o symlink fica pendurado e cai aqui como aviso acionável.
  local target
  target="$(readlink -f -- "$claude_bin" 2>/dev/null || true)"
  if [[ "$target" == "$CLAUDE_NATIVE_VERSIONS_DIR"/* ]] && [[ ! -s "$target" || ! -x "$target" ]]; then
    log "  Instalação do Claude Code incompleta: ${claude_bin} não aponta para um binário utilizável."
    STEP_REASON="download do Claude Code ficou incompleto; rode 'claude update' novamente"
    return "$RC_WARN"
  fi

  # O instalador nativo falha por rede com ECONNREFUSED/fetch failed cru; o
  # run_network_cmd já traduz isso em RC_WARN. Qualquer outra falha do updater
  # também vira aviso: o CLI antigo continua utilizável.
  if (( rc == RC_WARN )); then
    log "  claude: falha de rede ao atualizar."
    STEP_REASON="rede indisponível para claude update"
    return "$RC_WARN"
  fi
  if (( rc != 0 )); then
    log "  claude: falha ao atualizar (rc=${rc})."
    STEP_REASON="claude update falhou"
    return "$RC_WARN"
  fi

  return 0
}


# H5 — detecta se o kimi (bin) é um pacote npm global do prefixo npm ATIVO (o
# que `npm ls -g` enxerga — tipicamente o node gerenciado pelo nvm). Retorna o
# spec npm ("@moonshot-ai/kimi-code") ou vazio. Impuro (consulta `npm ls -g`).
kimi_npm_package() {
  npm ls -g --depth=0 2>/dev/null | grep -oE '@moonshot-ai/kimi-code' | head -1
}


# H5 — detecta instalação npm global em prefixo ESTRANGEIRO ao npm ativo.
# `npm ls -g` só enxerga o prefixo do npm em uso; uma instalação em
# ~/.npm-global (prefixo próprio, comum com NPM_CONFIG_PREFIX) passa
# despercebida e o kimi ficava parado para sempre (o updater oficial `kimi
# update` detecta esse layout como "unsupported package manager or layout").
# Resolve o caminho real do bin: se vive em
# <prefixo>/lib/node_modules/@moonshot-ai/kimi-code/…, emite o prefixo;
# caso contrário, vazio. Impuro (command -v + readlink).
kimi_foreign_npm_prefix() {
  local bin real
  bin="$(command -v kimi 2>/dev/null)" || return 0
  real="$(readlink -f "$bin" 2>/dev/null)" || return 0
  [[ "$real" =~ ^(.*)/lib/node_modules/@moonshot-ai/kimi-code/ ]] || return 0
  printf '%s\n' "${BASH_REMATCH[1]}"
}


# Extrai, da saída de `npm install -g`, os pacotes cujos scripts de install
# foram bloqueados pelo allowScripts (linhas "npm warn install-scripts
# <pkg>@<ver> (script: …)"). Um por linha, sem a versão. Entrada: stdin.
_npm_blocked_script_pkgs() {
  grep -oE 'install-scripts[[:space:]]+[^ ]+@[0-9][^ ]*' \
    | awk '{print $2}' | sed -E 's/@[^/@]+$//' | sort -u
}


# H5 — atualiza o kimi (Moonshot Kimi Code CLI). O kimi é publicado no npm como
# @moonshot-ai/kimi-code (bin "kimi"), então quando instalado via npm global
# no prefixo ATIVO já é coberto por 'Atualizar npm global' — este step evita
# duplicar o 'npm install' e apenas confirma a cobertura. Instalações em OUTRO
# prefixo npm (ex.: ~/.npm-global) não são vistas pelo npm do run: são
# atualizadas aqui com 'npm install -g --prefix' — exatamente o que o próprio
# `kimi update` recomenda quando não reconhece o layout. Instalações
# standalone caem no updater oficial `kimi update`; se ele também não souber
# como foi instalado, RC_TODO com remediação manual.
update_kimi() {
  if ! has kimi; then
    log "  kimi não encontrado no PATH."
    return 0
  fi
  local before after
  before="$(kimi --version 2>/dev/null | head -1)"
  log "  kimi atual: ${before:-?}"
  if [[ -n "$(kimi_npm_package)" ]]; then
    log "  kimi é pacote npm global (@moonshot-ai/kimi-code); já coberto por 'Atualizar npm global'."
    return 0
  fi

  local foreign_prefix out rc
  foreign_prefix="$(kimi_foreign_npm_prefix)"
  # ~/.npm-global e o prefixo do Node do nvm já são atualizados por 'Atualizar
  # npm global secundário' (npm_secondary_prefix_candidates); repetir o npm
  # install aqui reinstalava o mesmo pacote duas vezes no run.
  if [[ -n "$foreign_prefix" ]] && declare -F npm_secondary_prefix_candidates >/dev/null \
     && grep -qxF -- "$foreign_prefix" <<<"$(npm_secondary_prefix_candidates)"; then
    log "  kimi é npm global em ${foreign_prefix}; já coberto por 'Atualizar npm global secundário'."
    return 0
  fi
  if [[ -n "$foreign_prefix" ]]; then
    log "  kimi é npm global no prefixo ${foreign_prefix} (fora do npm ativo); verificando registry…"
    # No-op quando já está na latest: `npm install -g pkg@latest` REINSTALA
    # mesmo na mesma versão (re-download + postinstall bloqueável pelo
    # allowScripts) — sem este short-circuito o step reinstalaria a cada run.
    local latest
    latest="$(npm view @moonshot-ai/kimi-code version 2>/dev/null | head -1)"
    if [[ -n "$latest" && "${before//[[:space:]]/}" == "${latest//[[:space:]]/}" ]]; then
      log "  kimi já na versão mais recente (${latest}); nada a fazer."
      return 0
    fi
    log "  atualizando ${before:-?} → ${latest:-latest}"
    out="$(run_network_cmd npm install -g --prefix "$foreign_prefix" @moonshot-ai/kimi-code@latest)"
    rc=$?
    printf '%s\n' "$out" | grep -v '^$' | log_out || true
    if (( rc == RC_WARN )); then
      log "  kimi: falha de rede ao atualizar."
      STEP_REASON="rede indisponível para npm install do kimi"
      return "$RC_WARN"
    fi
    if (( rc != 0 )); then
      log "  kimi: falha ao atualizar (rc=${rc})."
      STEP_REASON="npm install do kimi falhou"
      return "$RC_WARN"
    fi
    # allowScripts pode bloquear o postinstall (node-pty fica sem binding
    # nativo). Igual ao step 'Atualizar npm global': reporta e deixa a decisão
    # de --allow-scripts para o usuário.
    local -a blocked=()
    mapfile -t blocked < <(printf '%s\n' "$out" | _npm_blocked_script_pkgs)
    if (( ${#blocked[@]} > 0 )); then
      local blocked_csv
      # Junta com vírgula sem mexer no IFS (evita efeito colateral de escopo).
      blocked_csv="$(printf '%s\n' "${blocked[@]}" | paste -sd, -)"
      log "  npm bloqueou script(s) de install em: ${blocked[*]}"
      remediation "npm install -g --prefix ${foreign_prefix} --allow-scripts=${blocked_csv} @moonshot-ai/kimi-code@latest  # revise antes; executa scripts do pacote"
      STEP_REASON="script(s) de install do kimi bloqueado(s) pelo allowScripts"
      after="$(kimi --version 2>/dev/null | head -1)"
      log "  kimi agora: ${after:-?} (rebuild manual recomendado)"
      return "$RC_TODO"
    fi
    after="$(kimi --version 2>/dev/null | head -1)"
    log "  kimi agora: ${after:-?}"
    return 0
  fi

  log "  kimi instalado fora do npm; usando updater oficial 'kimi update'."
  out="$(run_network_cmd kimi update)"
  rc=$?
  printf '%s\n' "$out" | grep -v '^$' | log_out || true
  if (( rc == RC_WARN )); then
    log "  kimi: falha de rede ao atualizar."
    STEP_REASON="rede indisponível para kimi update"
    return "$RC_WARN"
  fi
  if (( rc != 0 )); then
    log "  kimi: falha ao atualizar (rc=${rc})."
    STEP_REASON="kimi update falhou"
    return "$RC_WARN"
  fi
  # O updater sai 0 mesmo quando não reconhece a instalação ("unsupported
  # package manager or layout") — trata como pendência manual, não como ok.
  if grep -qiE 'unsupported (package manager|install)|to update manually' <<<"$out"; then
    log "  kimi update não reconhece esta instalação; método de update manual necessário."
    remediation "reinstale com o instalador oficial ou: npm install -g @moonshot-ai/kimi-code@latest"
    STEP_REASON="updater do kimi não suporta este layout de instalação"
    return "$RC_TODO"
  fi
  after="$(kimi --version 2>/dev/null | head -1)"
  log "  kimi agora: ${after:-?}"
  return 0
}




# Atualiza as "agent skills" globais via o CLI `skills` (rodado por npx). As
# skills ficam em ~/.agents/skills e são compartilhadas entre agentes (Claude
# Code, Codex, Cline, Amp…); o conjunto é o que cada máquina instalou, então o
# step não presume nenhuma skill específica: trabalha com o que o lock do CLI
# rastreia. Roda por presença de npx + do diretório de skills ou do lock; é
# idempotente (reporta "up to date" quando nada muda). Falha de rede => RC_WARN.
update_agent_skills() {
  has npx || { log "  npx não encontrado; pulando update de agent skills."; return 0; }
  local skills_dir="${HOME}/.agents/skills" lock tracked
  lock="$(agent_skills_lock_file)"
  if [[ ! -d "$skills_dir" && ! -f "$lock" ]]; then
    log "  Nenhuma agent skill global instalada (sem ${skills_dir} nem lock do skills CLI)."
    return 0
  fi

  tracked="$(agent_skills_tracked_count "$lock")"
  if ((tracked > 0)); then
    log "  Atualizando ${tracked} agent skill(s) globais rastreada(s) via 'npx skills update --global'…"
  else
    log "  Atualizando agent skills globais via 'npx skills update --global'…"
  fi
  local heads="" heads_file
  heads_file="$(agent_skills_heads_file)"
  if heads="$(agent_skills_source_heads "$lock")"; then
    if [[ -r "$heads_file" && "$(agent_skills_fingerprint "$heads" "$lock")" == "$(<"$heads_file")" ]]; then
      log "  Nenhuma das $(grep -c . <<<"$heads") fonte(s) mudou desde o último update (git ls-remote); skills CLI não precisa rodar."
      agent_skills_git_ff "$skills_dir"
      return
    fi
  else
    heads=""
  fi

  local output rc
  # Versão do CLI: a mais nova, salvo se ela já foi marcada como lenta (ver
  # agent_skills_cli_pick). O skills 1.7.5 passou a varrer os diretórios de
  # todos os agentes de forma quadrática: 5s na 1.7.4 contra 71s na 1.7.5, e um
  # run real estourou os 300s do catálogo.
  local latest spec version budget="${AGENT_SKILLS_TIMEOUT_S:-60}"
  latest="$(timeout 20 npm view skills version 2>/dev/null || true)"
  [[ "$latest" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || latest=""
  spec="$(agent_skills_cli_pick "$latest")"
  version="${spec#skills@}"
  [[ "$version" == "$spec" ]] && version=""
  if [[ -n "$latest" && "$version" != "$latest" ]]; then
    log "  skills@${latest} já excedeu ${budget}s antes (regressão de desempenho); usando ${spec}."
  fi

  # Orçamento de uma tentativa: AGENT_SKILLS_TIMEOUT_S, mas nunca além do que
  # sobra do limite do catálogo (com folga para fechar o step). Sem esse teto,
  # um orçamento de 300s num catálogo de 360s fazia o fallback abaixo nascer
  # morto: o run_step matava o step no meio da segunda tentativa.
  _agent_skills_budget() {
    local left b="$budget"
    left="$(step_time_left)"
    if [[ -n "$left" ]]; then
      left=$(( left - 15 ))
      (( left < b )) && b=$left
    fi
    (( b < 0 )) && b=0
    printf '%d\n' "$b"
  }

  _agent_skills_run() {
    # O CLI lista cada fonte pela API do GitHub e só autentica com GITHUB_TOKEN.
    # Anônimo, o limite de 60/h por IP esgotava e ele caía em "GitHub API
    # unavailable; checking via Git clone", clonando os 7 repositórios de origem.
    output="$(with_updater_github_token timeout "$2" npx --yes "$1" update --global 2>&1)"
    rc=$?
    printf '%s\n' "$output" | _strip_ansi >> "$LOG_FILE"
  }
  local run_budget
  run_budget="$(_agent_skills_budget)"
  # `timeout 0` desligaria o teto; sem tempo nenhum, nem tenta.
  if (( run_budget <= 0 )); then
    STEP_REASON="sem tempo no limite do catálogo para rodar o skills CLI"
    return "$RC_WARN"
  fi
  _agent_skills_run "$spec" "$run_budget"

  if (( rc == 124 )); then
    local slow_version="${version:-$latest}" slow_spec="$spec" good
    good="$(agent_skills_cli_state_get good)"
    # Primeira vez sem versão boa registrada: a release anterior à lenta.
    [[ -n "$good" && "$good" != "$slow_version" ]] \
      || good="$(agent_skills_cli_previous_version "$slow_version")"
    if [[ -z "$good" || "$good" == "$slow_version" ]]; then
      log "  ${slow_spec} excedeu ${run_budget}s sem versão anterior conhecida para fallback."
      STEP_REASON="skills CLI excedeu ${run_budget}s (${slow_spec}); skills mantidas na versão atual"
      return "$RC_WARN"
    fi
    run_budget="$(_agent_skills_budget)"
    # Menos de 30s não basta nem para o npx baixar o CLI: tentar só gastaria o
    # resto do limite e terminaria morto pelo run_step.
    if (( run_budget < 30 )); then
      log "  ${slow_spec} excedeu o orçamento; sem tempo no limite do catálogo para repetir com skills@${good}."
      STEP_REASON="skills CLI excedeu o orçamento (${slow_spec}); sem tempo para repetir com skills@${good}"
      return "$RC_WARN"
    fi
    log "  ${slow_spec} excedeu o orçamento; repetindo com a última versão boa (skills@${good})."
    spec="skills@${good}" version="$good"
    _agent_skills_run "$spec" "$run_budget"
    if (( rc == 124 )); then
      # As duas versões estouraram: a lentidão é da máquina ou da rede, não
      # regressão do CLI. Marcar a nova como lenta aqui a congelaria numa versão
      # antiga por causa de um run com a máquina sobrecarregada.
      log "  skills@${good} também excedeu ${run_budget}s: lentidão da máquina/rede, não do CLI; nenhuma versão marcada como lenta."
      STEP_REASON="skills CLI excedeu ${budget}s com ${slow_spec} e skills@${good} (máquina/rede lenta); skills mantidas na versão atual"
      return "$RC_WARN"
    fi
    # Só agora há prova de regressão: a anterior coube onde a nova não coube.
    (( rc == 0 )) && agent_skills_cli_state_set slow "$slow_version"
  fi
  (( rc == 0 )) && [[ -n "${version:-$latest}" ]] && agent_skills_cli_state_set good "${version:-$latest}"

  # Resumo limpo no terminal: descarta ruído ("Checking…") e linhas vazias.
  local clean
  clean="$(printf '%s\n' "$output" | _strip_ansi | grep -ivE '^[[:space:]]*$|Checking skills from source|Checking for skill updates' | tail -6)"
  if [[ $clean == *[![:space:]]* ]]; then
    while IFS= read -r _l; do [[ $_l == *[![:space:]]* ]] && log "  ${_l}"; done <<< "$clean"
  fi

  if (( rc != 0 )); then
    if [[ "$output" == *SKILLS_AUDIT_BLOCKED* ]]; then
      STEP_REASON="skills CLI bloqueou a atualização por achados críticos de segurança (SKILLS_AUDIT_BLOCKED)"
    else
      STEP_REASON="skills CLI falhou (rc=${rc})"
    fi
    log "  ${STEP_REASON}"
    return "$RC_WARN"
  fi

  # O lock reescrito pelo update entra no fingerprint salvo: o próximo run só
  # chama o CLI se alguma fonte ganhar commit ou o lock mudar por fora.
  if [[ -n "$heads" ]] && mkdir -p "$(dirname "$heads_file")" 2>/dev/null; then
    agent_skills_fingerprint "$heads" "$lock" >"$heads_file" 2>/dev/null || true
  fi

  # Skill removida do upstream não é apagada em modo não-interativo e some da
  # atualização para sempre; o aviso ficava cortado pelo tail acima.
  local orphans
  orphans="$(agent_skills_upstream_deleted <<<"$output")"
  if [[ -n "$orphans" ]]; then
    log "  Skills sem upstream (não recebem mais update, mantidas): ${orphans}."
    log "  Para removê-las: npx skills remove --global ${orphans}"
  fi
  agent_skills_git_ff "$skills_dir"
}

# Estado do CLI `skills` entre runs: `good=<versão>` (último update que coube
# no orçamento) e `slow=<versão>` (versão que o excedeu). Arquivo de estado,
# não config: é aprendido sozinho e volta a testar a mais nova assim que o
# upstream publica outra versão.
# ── Pular o skills CLI quando nada mudou (U16) ──────────────────────────────────
# `npx skills update --global` clona/consulta as fontes em todo run (54–98s),
# mesmo sem commit novo em nenhuma. O lock lista o sourceUrl de cada skill; se
# o HEAD de todas as fontes (git ls-remote, ~0,4s cada) e o próprio lock estão
# iguais aos do último update bem-sucedido, não há o que atualizar.
agent_skills_heads_file() {
  printf '%s/full-upgrade/agent-skills-heads\n' "${XDG_STATE_HOME:-${HOME}/.local/state}"
}

# URLs git únicas do lock ($1), ordenadas. Vazio se o lock não é legível.
agent_skills_source_urls() {
  [[ -r "$1" ]] && has jq || return 0
  jq -r '.skills // {} | to_entries[] | .value.sourceUrl // empty' "$1" 2>/dev/null | LC_ALL=C sort -u
}

# "url sha" do HEAD de cada fonte. rc 1 se alguma fonte não responde ou se
# alguma skill não tem sourceUrl (aí o fingerprint não prova nada).
agent_skills_source_heads() {
  local lock="$1" url sha total with_url
  [[ -r "$lock" ]] && has jq && has git || return 1
  total="$(jq -r '.skills // {} | length' "$lock" 2>/dev/null)"
  with_url="$(jq -r '[.skills // {} | .[] | select(.sourceUrl)] | length' "$lock" 2>/dev/null)"
  [[ -n "$total" && "$total" == "$with_url" && "$total" -gt 0 ]] || return 1
  while IFS= read -r url; do
    sha="$(GIT_TERMINAL_PROMPT=0 timeout 15 git ls-remote "$url" HEAD 2>/dev/null | awk 'NR==1{print $1}')"
    [[ "$sha" =~ ^[0-9a-f]{40,64}$ ]] || return 1
    printf '%s %s\n' "$url" "$sha"
  done < <(agent_skills_source_urls "$lock")
}

# sha256 de (HEADs + conteúdo do lock). Puro sobre as entradas.
agent_skills_fingerprint() {
  { printf '%s\n' "$1"; cat -- "$2" 2>/dev/null; } | sha256sum | cut -d' ' -f1
}

agent_skills_cli_state_file() {
  printf '%s/full-upgrade/agent-skills-cli\n' "${XDG_STATE_HOME:-${HOME}/.local/state}"
}

agent_skills_cli_state_get() {
  local file
  file="$(agent_skills_cli_state_file)"
  [[ -r "$file" ]] || return 0
  sed -n "s/^$1=//p" "$file" | tail -1
}

agent_skills_cli_state_set() {
  local key="$1" value="$2" file tmp
  [[ "$value" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 0
  file="$(agent_skills_cli_state_file)"
  mkdir -p "$(dirname "$file")" 2>/dev/null || return 0
  tmp="$(mktemp "${file}.XXXXXX" 2>/dev/null)" || return 0
  { [[ -r "$file" ]] && grep -v "^${key}=" "$file"; printf '%s=%s\n' "$key" "$value"; } > "$tmp" 2>/dev/null
  mv -f -- "$tmp" "$file" 2>/dev/null || rm -f -- "$tmp"
}

# Release estável imediatamente anterior a <versão> no registro npm (vazio se
# indisponível). Fallback quando a versão nova é lenta e nenhuma boa foi vista.
agent_skills_cli_previous_version() {
  local target="$1"
  [[ -n "$target" ]] || return 0
  timeout 20 npm view skills versions --json 2>/dev/null | python3 -c '
  # kcov-excl-start (programa embutido, não é Bash)
import json, re, sys
target = sys.argv[1]
try:
    versions = json.load(sys.stdin)
except Exception:
    raise SystemExit(0)
if isinstance(versions, str):
    versions = [versions]
stable = [v for v in versions if re.fullmatch(r"\d+\.\d+\.\d+", v)]
key = lambda v: tuple(map(int, v.split(".")))
older = sorted((v for v in stable if key(v) < key(target)), key=key)
if older:
    print(older[-1])
' "$target" 2>/dev/null || true
# kcov-excl-stop
}

# Spec do npx a usar: `skills@<latest>`; se a latest é a versão marcada como
# lenta e há uma boa conhecida, `skills@<good>`. Sem latest conhecida (registro
# fora do ar), `skills` puro, como antes.
agent_skills_cli_pick() {
  local latest="$1" slow good
  [[ -n "$latest" ]] || { printf 'skills\n'; return 0; }
  slow="$(agent_skills_cli_state_get slow)"
  good="$(agent_skills_cli_state_get good)"
  if [[ "$latest" == "$slow" && -n "$good" && "$good" != "$slow" ]]; then
    printf 'skills@%s\n' "$good"
  else
    printf 'skills@%s\n' "$latest"
  fi
}

# Lock global do CLI `skills` (XDG state): registra cada skill instalada com
# --global, de qualquer origem, independentemente do diretório de destino.
agent_skills_lock_file() {
  printf '%s/skills/.skill-lock.json\n' "${XDG_STATE_HOME:-${HOME}/.local/state}"
}

# Quantas skills o lock rastreia (0 se ausente, ilegível ou sem python3).
agent_skills_tracked_count() {
  local lock="$1" n=""
  if [[ -r "$lock" ]] && has python3; then
    n="$(python3 -c '
import json, sys
try:
    skills = json.load(open(sys.argv[1])).get("skills")
except Exception:
    skills = None
print(len(skills) if isinstance(skills, dict) else 0)
' "$lock" 2>/dev/null)"
  fi
  [[ "$n" =~ ^[0-9]+$ ]] || n=0
  printf '%s\n' "$n"
}

# Nomes únicos (espaço) das skills que o `skills update` diz terem sido
# apagadas no upstream: bullets "• nome" após "deleted upstream". Puro.
agent_skills_upstream_deleted() {
  _strip_ansi | awk '
    # kcov-excl-start (programa embutido, não é Bash)
    /deleted upstream/ { grab = 1; next }
    grab && /^[[:space:]]*•/ { sub(/^[[:space:]]*•[[:space:]]*/, ""); if (!seen[$0]++) out = out (out ? " " : "") $0; next }
    { grab = 0 }
    END { print out }'
  # kcov-excl-stop
}

# ~/.agents/skills pode ser um clone git (ex.: anthropics/skills) com as skills
# do CLI ao lado. `skills update` não toca o clone, que ficava para trás do
# upstream. Só faz fast-forward de árvore limpa; divergência ou conflito viram
# TODO, nunca reset. rc: 0 ok/sem clone · RC_WARN rede · RC_TODO intervenção.
agent_skills_git_ff() {
  local dir="$1" out ref behind
  [[ -d "${dir}/.git" ]] || return 0
  if git_has_unmerged "$dir" || [[ -n "$(git -C "$dir" status --porcelain --untracked-files=no 2>/dev/null)" ]]; then
    STEP_REASON="clone de skills em ${dir} tem alterações locais; atualize à mão"
    return "$RC_TODO"
  fi
  if ! out="$(git_fetch_full "$dir")"; then
    log_raw "$out"
    if git_remote_gone "$out"; then
      STEP_REASON="upstream do clone de skills em ${dir} inacessível"
      return "$RC_TODO"
    fi
    STEP_REASON="fetch do clone de skills em ${dir} falhou"
    return "$RC_WARN"
  fi
  ref="$(git_tracking_ref "$dir")"
  behind="$(git -C "$dir" rev-list --count "HEAD..${ref}" 2>/dev/null || echo 0)"
  ((behind > 0)) || return 0
  # merge --ff-only contra o ref já verificado: o clone pode não ter upstream
  # configurado (git_tracking_ref cai para origin/HEAD), e aí `pull origin`
  # recusa por não saber o branch.
  if ! git -C "$dir" merge-base --is-ancestor HEAD "$ref" 2>/dev/null \
    || ! git -C "$dir" -c merge.autostash=false merge --ff-only --quiet "$ref" 2>>"${LOG_FILE:-/dev/null}"; then
    STEP_REASON="clone de skills em ${dir} divergiu de ${ref}; atualize à mão"
    return "$RC_TODO"
  fi
  log "  Clone de skills em ${dir}: +${behind} commit(s) de ${ref}."
  return 0
}


# ── Plugins do Claude Code ─────────────────────────────────────────────────────
# O Claude Code só atualiza sozinho o marketplace oficial; marketplaces de
# terceiros (qualquer um que o usuário tenha adicionado) ficam sem autoUpdate e os
# plugins deles paravam na versão instalada (visto em 2026-09-25: 16 dias sem
# refresh). Fluxo: `plugin marketplace update` (todos), depois `plugin update
# <id> --scope user --json` para cada plugin de escopo user. Escopos
# project/local pertencem a um projeto e synced é gerido pelo claude.ai: ficam
# de fora. Nunca passa -y: plugin cujo comando de instalação mudou exige
# confirmação humana e vira TODO. rc: 0 ok · RC_WARN rede/falha · RC_TODO.
# Plugins `@builtin` (desde o Claude Code 2.1.332: cc-plugin-agents-md,
# cc-plugin-privacy...) aparecem no `plugin list --json` com scope user e
# version "unknown", mas vêm dentro do binário: `plugin update` responde
# 'Plugin "x" not found' e o step virava warn em todo run. Sobem junto com a CLI.
claude_plugin_user_ids() {
  python3 -c '
  # kcov-excl-start (programa embutido, não é Bash)
import json, sys
try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(0)
seen = set()
for p in data if isinstance(data, list) else []:
    pid = p.get("id") or ""
    if pid.endswith("@builtin"):
        continue
    if p.get("scope") == "user" and pid and pid not in seen:
        seen.add(pid)
        print(pid)
'
# kcov-excl-stop
}

# Lê as linhas JSON de `plugin update --json` (uma por plugin, prefixadas por
# "<id>\t") e imprime "<classe>\t<id>\t<detalhe>": updated, current, confirm
# (comando declarado mudou) ou fail.
claude_plugin_update_classify() {
  python3 -c '
  # kcov-excl-start (programa embutido, não é Bash)
import json, sys
for line in sys.stdin:
    pid, _, raw = line.rstrip("\n").partition("\t")
    try:
        r = json.loads(raw)
    except Exception:
        print("fail\t%s\t%s" % (pid, raw.strip()[:160]))
        continue
    if r.get("outcome") == "deferred":
        print("deferred\t%s\t" % pid)
    elif not r:
        print("fail\t%s\tsem resposta JSON (timeout ou erro do CLI)" % pid)
    elif r.get("shownCommand"):
        print("confirm\t%s\t" % pid)
    elif r.get("outcome") == "ok" and r.get("updateOutcome") == "updated":
        print("updated\t%s\t%s → %s" % (pid, r.get("oldVersion", "?"), r.get("newVersion", "?")))
    elif r.get("outcome") == "ok":
        print("current\t%s\t" % pid)
    else:
        print("fail\t%s\t%s" % (pid, (r.get("message") or r.get("error") or "")[:160]))
'
# kcov-excl-stop
}

# ── Blocklist de plugins de agentes ────────────────────────────────────────────
# AI_PLUGIN_BLOCKLIST lista nomes de plugin ou de marketplace (espaço ou
# vírgula) que nunca devem ficar instalados no Codex nem no Claude Code.
# Desligar a skill por caminho em ~/.codex/config.toml não basta: o caminho
# inclui a versão (…/cache/<mkt>/<plugin>/<versão>/skills/…), e o próximo
# `codex plugin marketplace upgrade` instala a versão nova num caminho que a
# regra não cobre. Num caso real, um plugin desligado assim voltou a carregar
# as skills numa sessão do Codex após o upgrade. Por isso os steps de plugins
# desinstalam o que estiver bloqueado ANTES de renovar os marketplaces.

# Lê o JSON de um `plugin list --json`/`plugin marketplace list --json` no
# stdin e imprime os ids a remover. Modos: codex-plugins, codex-marketplaces,
# claude-plugins (só escopo user), claude-marketplaces. Os nomes vêm em argv.
ai_plugin_blocked() {
  local mode="$1"
  shift
  (($# > 0)) || return 0
  python3 -c '
  # kcov-excl-start (programa embutido, não é Bash)
import json, sys
mode, blocked = sys.argv[1], {b.lower() for b in sys.argv[2:] if b}
try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(0)
def hit(*names):
    return any((n or "").lower() in blocked for n in names)
out = []
if mode == "codex-plugins":
    for p in (data.get("installed") or []) if isinstance(data, dict) else []:
        if hit(p.get("name"), p.get("marketplaceName")) and p.get("pluginId"):
            out.append(p["pluginId"])
elif mode == "codex-marketplaces":
    for m in (data.get("marketplaces") or []) if isinstance(data, dict) else []:
        if hit(m.get("name")):
            out.append(m["name"])
elif mode == "claude-plugins":
    for p in data if isinstance(data, list) else []:
        pid = p.get("id") or ""
        name, _, mkt = pid.partition("@")
        if p.get("scope") == "user" and pid and hit(name, mkt):
            out.append(pid)
elif mode == "claude-marketplaces":
    for m in data if isinstance(data, list) else []:
        if hit(m.get("name")):
            out.append(m["name"])
for x in dict.fromkeys(out):
    print(x)
' "$mode" "$@"
# kcov-excl-stop
}

# Desinstala do CLI ($1 = codex|claude) os plugins e marketplaces bloqueados.
# Nunca falha o step: o que não sair fica registrado no log e é tentado de novo
# no próximo run.
ai_plugin_purge_blocked() {
  local cli="$1" id
  local -a names=() removed=()
  read -ra names <<<"${AI_PLUGIN_BLOCKLIST//,/ }"
  ((${#names[@]} > 0)) || return 0
  local -a list_p list_m rm_p rm_m
  case "$cli" in
    codex)
      list_p=(codex plugin list --json) list_m=(codex plugin marketplace list --json)
      rm_p=(codex plugin remove) rm_m=(codex plugin marketplace remove)
      ;;
    claude)
      list_p=("${CLAUDE_CLI_NOHOOKS[@]}" plugin list --json)
      list_m=("${CLAUDE_CLI_NOHOOKS[@]}" plugin marketplace list --json)
      rm_p=("${CLAUDE_CLI_NOHOOKS[@]}" plugin uninstall --scope user)
      rm_m=("${CLAUDE_CLI_NOHOOKS[@]}" plugin marketplace remove)
      ;;
    *) return 0 ;;
  esac
  while IFS= read -r id; do
    [[ -n "$id" ]] || continue
    if timeout 60 "${rm_p[@]}" "$id" </dev/null >>"$LOG_FILE" 2>&1; then
      removed+=("plugin ${id}")
    else
      log "  Falha ao remover o plugin bloqueado ${id} (${cli}); nova tentativa no próximo run."
    fi
  done < <(timeout 30 "${list_p[@]}" </dev/null 2>/dev/null | ai_plugin_blocked "${cli}-plugins" "${names[@]}")
  while IFS= read -r id; do
    [[ -n "$id" ]] || continue
    if timeout 60 "${rm_m[@]}" "$id" </dev/null >>"$LOG_FILE" 2>&1; then
      removed+=("marketplace ${id}")
    else
      log "  Falha ao remover o marketplace bloqueado ${id} (${cli}); nova tentativa no próximo run."
    fi
  done < <(timeout 30 "${list_m[@]}" </dev/null 2>/dev/null | ai_plugin_blocked "${cli}-marketplaces" "${names[@]}")
  if ((${#removed[@]} > 0)); then
    local msg
    printf -v msg '%s, ' "${removed[@]}"
    log "  AI_PLUGIN_BLOCKLIST: removido(s) do ${cli}: ${msg%, }."
  fi
  return 0
}

# ── Pré-filtro dos plugins do Claude Code (U15) ─────────────────────────────────
# Cada `claude plugin update` sobe a CLI (~2,5–5,6s); com 24 plugins o step
# levava 62–135s, quase sempre para ouvir "já na última". Depois do `marketplace
# update`, o clone local de cada marketplace já diz qual versão o update
# instalaria, na mesma regra da CLI:
#   - `version` explícita na entrada do marketplace.json;
#   - fonte relativa (./plugins/x): `version` do plugin.json; sem ela, a CLI
#     versiona pelo HEAD do marketplace (12 primeiros caracteres do sha);
#   - fonte git com `sha` fixado: compara com o gitCommitSha instalado.
# Qualquer dado ausente ou ilegível manda chamar o update (nunca pula às cegas).
claude_plugins_dir() { printf '%s/plugins\n' "${CLAUDE_CONFIG_DIR:-${HOME}/.claude}"; }

# rc 0 = chamar `claude plugin update` · 1 = idêntico ao marketplace.
claude_plugin_maybe_outdated() {
  local id="$1" dir name mk loc entry inst inst_ver inst_sha cand src
  has jq || return 0
  dir="$(claude_plugins_dir)"
  name="${id%@*}"
  mk="${id#*@}"
  inst="$(jq -c --arg id "$id" '[.plugins[$id][]? | select(.scope == "user")][0] // empty' \
    "${dir}/installed_plugins.json" 2>/dev/null)"
  [[ -n "$inst" ]] || return 0
  inst_ver="$(jq -r '.version // empty' <<<"$inst")"
  inst_sha="$(jq -r '.gitCommitSha // empty' <<<"$inst")"
  [[ -n "$inst_ver" ]] || return 0
  loc="$(jq -r --arg m "$mk" '.[$m].installLocation // empty' "${dir}/known_marketplaces.json" 2>/dev/null)"
  [[ -n "$loc" && -r "${loc}/.claude-plugin/marketplace.json" ]] || return 0
  entry="$(jq -c --arg n "$name" '[.plugins[]? | select(.name == $n)][0] // empty' \
    "${loc}/.claude-plugin/marketplace.json" 2>/dev/null)"
  [[ -n "$entry" ]] || return 0

  cand="$(jq -r '.version // empty' <<<"$entry")"
  if [[ -n "$cand" ]]; then
    [[ "$cand" == "$inst_ver" ]] && return 1
    return 0
  fi
  src="$(jq -r 'if (.source | type) == "string" then .source else empty end' <<<"$entry")"
  if [[ -n "$src" ]]; then
    cand="$(jq -r '.version // empty' "${loc}/${src#./}/.claude-plugin/plugin.json" 2>/dev/null)"
    if [[ -n "$cand" ]]; then
      [[ "$cand" == "$inst_ver" ]] && return 1
      return 0
    fi
    cand="$(git -C "$loc" rev-parse HEAD 2>/dev/null)"
    ((${#inst_ver} >= 7)) && [[ -n "$cand" && "$inst_ver" == "${cand:0:${#inst_ver}}" ]] && return 1
    return 0
  fi
  cand="$(jq -r '.source.sha // empty' <<<"$entry")"
  [[ -n "$cand" && "$cand" == "$inst_sha" ]] && return 1
  return 0
}

update_claude_plugins() {
  has claude || { log "  claude não encontrado."; return 0; }
  ai_plugin_purge_blocked claude
  local mk_out mk_rc
  mk_out="$(run_network_cmd "${CLAUDE_CLI_NOHOOKS[@]}" plugin marketplace update </dev/null)"
  mk_rc=$?
  printf '%s\n' "$mk_out" | log_out
  if ((mk_rc != 0)); then
    log "  Falha ao atualizar os marketplaces de plugins do Claude Code."
    STEP_REASON="claude plugin marketplace update falhou"
    return "$RC_WARN"
  fi

  local -a ids=()
  mapfile -t ids < <("${CLAUDE_CLI_NOHOOKS[@]}" plugin list --json </dev/null 2>/dev/null | claude_plugin_user_ids)
  if ((${#ids[@]} == 0)); then
    log "  Nenhum plugin do Claude Code em escopo user."
    return 0
  fi

  local id
  local -a same=() pending=()
  if ((${CLAUDE_PLUGIN_PREFILTER:-1})); then
    for id in "${ids[@]}"; do
      if claude_plugin_maybe_outdated "$id"; then pending+=("$id"); else same+=("$id"); fi
    done
    log "  Pré-filtro: ${#same[@]} plugin(s) idêntico(s) ao marketplace; ${#pending[@]} para conferir com a CLI."
    ids=("${pending[@]}")
  fi

  # Sequencial de propósito: updates paralelos disputariam a escrita de
  # ~/.claude/plugins/installed_plugins.json. O que não couber no orçamento do
  # step fica para o próximo run (RC_WARN), em vez de o step inteiro estourar.
  local raw results left
  local -a deferred=()
  results="$(for id in "${ids[@]}"; do
    left="$(step_time_left)"
    if [[ -n "$left" ]] && ((left < CLAUDE_PLUGIN_MIN_LEFT_S)); then
      printf '%s\t%s\n' "$id" '{"outcome":"deferred"}'
      continue
    fi
    raw="$(timeout "$CLAUDE_PLUGIN_UPDATE_TIMEOUT_S" "${CLAUDE_CLI_NOHOOKS[@]}" plugin update "$id" --scope user --json </dev/null 2>&1 | grep -m1 '^{')"
    printf '%s\t%s\n' "$id" "${raw:-{\}}"
  done | claude_plugin_update_classify)"
  log_raw "$results"

  local cls detail n_updated=0 n_current=${#same[@]}
  local -a confirm=() failed=()
  while IFS=$'\t' read -r cls id detail; do
    case "$cls" in
      updated) ((++n_updated)); log "  ${id}: ${detail}" ;;
      current) ((++n_current)) ;;
      confirm) confirm+=("$id") ;;
      fail) failed+=("$id"); log "  ${id}: falhou ${detail}" ;;
      deferred) deferred+=("$id") ;;
    esac
  done <<<"$results"
  log "  Plugins do Claude Code: ${n_updated} atualizado(s), ${n_current} já na última versão ($(( ${#ids[@]} + ${#same[@]} )) em escopo user)."
  ((n_updated > 0)) && log "  Reinicie as sessões do Claude Code para carregar os plugins novos."

  if ((${#deferred[@]} > 0)); then
    log "  Sem tempo no step para: ${deferred[*]}; ficam para o próximo run."
  fi
  if ((${#failed[@]} > 0 || ${#deferred[@]} > 0)); then
    local -a why=()
    ((${#failed[@]} > 0)) && why+=("falha ao atualizar plugin(s): ${failed[*]}")
    ((${#deferred[@]} > 0)) && why+=("adiado(s) por tempo: ${deferred[*]}")
    printf -v STEP_REASON '%s; ' "${why[@]}"
    STEP_REASON="${STEP_REASON%; }"
    return "$RC_WARN"
  fi
  if ((${#confirm[@]} > 0)); then
    remediation "revise e confirme: claude plugin update <plugin> --scope user (${confirm[*]})"
    STEP_REASON="comando de instalação mudou em: ${confirm[*]}"
    return "$RC_TODO"
  fi
  return 0
}


# ── Plugins do Codex ────────────────────────────────────────────────────────────
# Plugins do Codex leem direto do snapshot git do marketplace em
# ~/.codex/.tmp/marketplaces; `codex plugin marketplace upgrade` renova todos os
# snapshots. Ele sai 0 mesmo quando um marketplace falha, então o texto decide.
# Nome divergente entre plugin.json e o marketplace ("does not match marketplace
# plugin name") é inconsistência do upstream: o Codex recusa aquele marketplace
# até o autor corrigir. Preserve o snapshot, mas registre a atualização parcial.
update_codex_plugins() {
  has codex || { log "  codex não encontrado."; return 0; }
  ai_plugin_purge_blocked codex
  local out rc line upstream=() failed=()
  out="$(run_network_cmd codex plugin marketplace upgrade </dev/null)"
  rc=$?
  while IFS= read -r line; do
    [[ "$line" == *"Failed to upgrade marketplace"* ]] || continue
    local mk="${line#*\`}"; mk="${mk%%\`*}"
    if [[ "$line" == *"does not match marketplace plugin name"* ]]; then
      upstream+=("$mk")
      log "  ${mk}: inconsistência no upstream (${line##*: }); snapshot anterior mantido."
    else
      failed+=("$mk")
      log "  ${line}"
    fi
  done <<<"$out"
  if ((rc == RC_WARN)); then
    STEP_REASON="rede indisponível para codex plugin marketplace upgrade"
    return "$RC_WARN"
  fi
  if (( ${#upstream[@]} > 0 )); then
    STEP_REASON="marketplace(s) do Codex com manifesto incompatível: ${upstream[*]}${failed[*]:+; outras falhas: ${failed[*]}}"
    return "$RC_WARN"
  fi
  if ((rc != 0 || ${#failed[@]} > 0)); then
    STEP_REASON="falha ao renovar marketplace(s) do Codex: ${failed[*]:-rc=${rc}}"
    return "$RC_WARN"
  fi
  log "  Marketplaces de plugins do Codex renovados${upstream[*]:+ (exceto ${upstream[*]}, pendente no upstream)}."
  return 0
}


# ── Factory droid ───────────────────────────────────────────────────────────────
# CLI de IA da Factory, instalada via instalador próprio em ~/.local/bin (sem
# pacote). Possui self-update nativo: `droid update` (e `--check` só verifica).
update_droid() {
  has droid || { log "  droid não encontrado."; return 0; }

  local current
  current="$(droid --version 2>/dev/null | awk 'NR==1{print $NF}' || true)"
  log "  droid versão atual: ${current:-desconhecida}"

  # `droid update --check` é read-only: evita o download/instalação quando já
  # está atualizado (e poupa rede). rc 0 + saída sem "update" => já atual.
  local check
  check="$(run_network_cmd droid update --check 2>&1)"
  local check_rc=$?
  if (( check_rc != 0 )); then
    log "  Não foi possível verificar atualização do droid (rede/Factory indisponível)."
    return "$RC_WARN"
  fi
  if grep -qiE 'up[- ]?to[- ]?date|already[^[:cntrl:]]*latest|no updates?|nenhuma atualiza' <<<"$check"; then
    log "  droid já está na versão mais recente (${current:-?})."
    return 0
  fi

  log "  Atualizando droid…"
  if ! run_network_cmd droid update | log_out; then
    log "  Falha ao atualizar o droid."
    return "$RC_WARN"
  fi

  hash -r 2>/dev/null || true
  local newver
  newver="$(droid --version 2>/dev/null | awk 'NR==1{print $NF}' || true)"
  log "  droid atualizado para ${newver:-?}."
  return 0
}


# ── CodeRabbit CLI ──────────────────────────────────────────────────────────────
# Binário standalone em ~/.local/bin (sem pacote), com self-update nativo:
# `coderabbit update` checa e instala a última versão no lugar. Sem sudo (destino
# escrevível pelo usuário). Falha de rede vira RC_WARN.
update_coderabbit() {
  has coderabbit || { log "  coderabbit não encontrado."; return 0; }

  local current
  current="$(coderabbit --version 2>/dev/null | awk 'NR==1{print $NF}' || true)"
  log "  coderabbit versão atual: ${current:-desconhecida}"

  log "  Verificando atualização do CodeRabbit CLI…"
  local out rc
  out="$(run_network_cmd coderabbit update 2>&1)"; rc=$?
  if (( rc != 0 )); then
    log "  Falha ao atualizar o coderabbit."
    return "$RC_WARN"
  fi

  hash -r 2>/dev/null || true
  local newver
  newver="$(coderabbit --version 2>/dev/null | awk 'NR==1{print $NF}' || true)"
  if [[ -n "$newver" && "$newver" != "$current" ]]; then
    log "  coderabbit atualizado: ${current:-?} → ${newver}."
  else
    log "  coderabbit já está na versão mais recente (${newver:-${current:-?}})."
  fi
  return 0
}


# ── Amazon Kiro CLI ─────────────────────────────────────────────────────────────
# CLI da IDE Kiro (Amazon), instalada fora de pacote em ~/.local/bin. Tem
# self-update nativo: `kiro-cli update --non-interactive` (sem prompt). Não
# confundir com 'Atualizar Kimi CLI' (Moonshot). Falha de rede vira RC_WARN.
update_kiro_cli() {
  has kiro-cli || { log "  kiro-cli não encontrado."; return 0; }

  local current
  current="$(kiro-cli --version 2>/dev/null | awk 'NR==1{print $NF}' || true)"
  log "  kiro-cli versão atual: ${current:-desconhecida}"

  log "  Atualizando Kiro CLI…"
  local out rc
  out="$(run_network_cmd kiro-cli update --non-interactive 2>&1)"; rc=$?
  if (( rc != 0 )); then
    log "  Falha ao atualizar o kiro-cli."
    return "$RC_WARN"
  fi

  hash -r 2>/dev/null || true
  local newver
  newver="$(kiro-cli --version 2>/dev/null | awk 'NR==1{print $NF}' || true)"
  if [[ -n "$newver" && "$newver" != "$current" ]]; then
    log "  kiro-cli atualizado: ${current:-?} → ${newver}."
  else
    log "  kiro-cli já está na versão mais recente (${newver:-${current:-?}})."
  fi
  return 0
}


# ── Helper genérico p/ CLIs self-download com "update --check" textual ───────────
# Muitos CLIs de IA instalados por instalador próprio em ~/.<tool> seguem o mesmo
# contrato: `<bin> update --check` (read-only) diz se há versão nova; `<bin> update`
# aplica. Centraliza o fluxo check→apply e a conversão de falha de rede em RC_WARN.
# Args: <label> <bin> [update_arg...]  — os update_arg extras (ex.: --force) vão só
# no apply, nunca no --check. rc: 0 ok · RC_WARN rede/falha.
_selfupdate_check_apply() {
  local label="$1" bin="$2"
  shift 2
  has "$bin" || { log "  ${label} não encontrado."; return 0; }

  local current
  current="$("$bin" --version 2>/dev/null | grep -oE 'v?[0-9]+(\.[0-9]+){1,3}' | head -1 | sed 's/^v//' || true)"
  log "  ${label} versão atual: ${current:-desconhecida}"

  local check check_rc
  check="$(run_network_cmd "$bin" update --check 2>&1)"
  check_rc=$?
  if ((check_rc != 0)); then
    log "  Não foi possível verificar atualização do ${label} (rede/upstream indisponível)."
    return "$RC_WARN"
  fi
  local check_latest
  check_latest="$(printf '%s' "$check" | sed -nE 's/.*latest:[[:space:]]*v?([0-9]+(\.[0-9]+){1,3}).*/\1/p' | head -1)"
  if grep -qiE 'up[- ]?to[- ]?date|already[^[:cntrl:]]*latest|no updates?|nenhuma atualiza' <<<"$check" \
    || [[ -n "$current" && -n "$check_latest" && "$current" == "$check_latest" ]]; then
    log "  ${label} já está na versão mais recente (${current:-?})."
    return 0
  fi

  log "  Atualizando ${label}…"
  if ! run_network_cmd "$bin" update "$@" | log_out; then
    log "  Falha ao atualizar o ${label}."
    return "$RC_WARN"
  fi
  hash -r 2>/dev/null || true
  local newver
  newver="$("$bin" --version 2>/dev/null | grep -oE 'v?[0-9]+(\.[0-9]+){1,3}' | head -1 | sed 's/^v//' || true)"
  log "  ${label} atualizado para ${newver:-?}."
  return 0
}


# ── pool (Poolside) ─────────────────────────────────────────────────────────────
# CLI de agente self-download em ~/.local/bin/pool; helper em manual_apps.sh.
update_pool() { _selfupdate_direct "pool (Poolside)" pool; }

# ── muse (Muse Code, Meta) ──────────────────────────────────────────────────────
# `muse` em ~/.local/bin é um launcher bash que baixa o binário real
# (muse-bin-<versão>) e só se atualiza em background ao ser aberto, no máximo
# de hora em hora. Sem uso, ficava parado na versão instalada (0.1.0 por um mês,
# com a 1.4.0 disponível). MUSE_LAUNCHER_INSTALL=1 é o modo do próprio
# instalador: atualiza o binário e sai sem abrir a TUI. As leituras de versão
# usam MUSE_NO_AUTO_UPDATE=1 para não disparar o update em background.
update_muse() {
  has muse || { log "  muse não encontrado."; return 0; }
  local before after out rc
  before="$(MUSE_NO_AUTO_UPDATE=1 muse --version 2>/dev/null | head -1)"
  log "  muse atual: ${before:-?}"
  out="$(MUSE_LAUNCHER_INSTALL=1 run_network_cmd muse </dev/null)"
  rc=$?
  printf '%s\n' "$out" | grep -v '^[[:space:]]*$' | log_out
  if ((rc != 0)); then
    log "  Falha ao atualizar o muse."
    STEP_REASON="muse (MUSE_LAUNCHER_INSTALL=1) falhou (rc=${rc})"
    return "$RC_WARN"
  fi
  after="$(MUSE_NO_AUTO_UPDATE=1 muse --version 2>/dev/null | head -1)"
  log "  muse agora: ${after:-?}"
  return 0
}

# ── grok (xAI CLI) ──────────────────────────────────────────────────────────────
# Instalada via instalador próprio em ~/.grok (self-download). `grok update --check`
# é read-only; `grok update` aplica. Falha de rede vira RC_WARN.
update_grok() { _selfupdate_check_apply "grok" grok; }

# ── jcode ───────────────────────────────────────────────────────────────────────
# CLI de IA self-download em ~/.jcode/builds. Diferente de grok/qoder, o `jcode
# update` atual não possui `--check`; por isso fazemos o check read-only contra a
# última release do GitHub e só chamamos `jcode update` quando a versão local está
# atrasada. Falha de rede → RC_WARN.

update_jcode() {
  has jcode || { log "  jcode não encontrado."; return 0; }
  has curl || { log "  curl ausente; não é possível verificar atualização do jcode."; return 0; }

  local current latest meta
  current="$(jcode version --json 2>/dev/null | sed -nE 's/.*"semver"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' | head -1)"
  [[ -n "$current" ]] || current="$(jcode --version 2>/dev/null | grep -oE '[0-9]+(\.[0-9]+){2}' | head -1 || true)"
  log "  jcode versão atual: ${current:-desconhecida}"

  meta="$(run_network_cmd github_api_get https://api.github.com/repos/1jehuang/jcode/releases/latest 2>/dev/null)"
  if [[ -z "$meta" ]]; then
    log "  Não foi possível consultar a última release do jcode (rede/GitHub indisponível)."
    return "$RC_WARN"
  fi
  latest="$(printf '%s\n' "$meta" | sed -nE 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v?([0-9][^"]*)".*/\1/p' | head -1)"
  if [[ -z "$latest" ]]; then
    log "  Não foi possível parsear a versão mais recente do jcode."
    return "$RC_WARN"
  fi

  if [[ -z "$current" ]]; then
    log "  Não foi possível determinar a versão local do jcode; não vou executar update mutante sem confirmação de atraso."
    return "$RC_WARN"
  fi

  if ! version_is_outdated "$current" "$latest"; then
    log "  jcode já está na versão mais recente (${current})."
    return 0
  fi

  log "  Atualizando jcode: ${current:-?} → ${latest}…"
  if ! run_network_cmd jcode update | log_out; then
    log "  Falha ao atualizar o jcode."
    return "$RC_WARN"
  fi
  hash -r 2>/dev/null || true
  local newver
  newver="$(jcode version --json 2>/dev/null | sed -nE 's/.*"semver"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' | head -1)"
  log "  jcode atualizado para ${newver:-$latest}."
  return 0
}


# ── goose (AAIF, antes Block) ───────────────────────────────────────────────────
# Binário solto (~/.local/bin/goose) baixado pelo download_cli.sh do projeto.
# `goose update` reexecuta esse script; com CONFIGURE=false ele não abre o
# `goose configure` interativo. Só chama o updater quando a release estável do
# GitHub é mais nova que a local: o script baixa ~200 MB a cada chamada.
GOOSE_GITHUB_REPO="aaif-goose/goose"

# Puro: versão x.y.z da saída de `goose --version` (" 1.63.0").
goose_parse_version() {
  grep -oE '[0-9]+\.[0-9]+\.[0-9]+' <<<"$1" | head -1
}

update_goose() {
  local bin current latest out rc newver
  bin="$(manual_bin_path goose "${HOME}/.local/bin/goose")"
  [[ -n "$bin" ]] || { log "  goose não encontrado."; return 0; }
  current="$(goose_parse_version "$("$bin" --version 2>/dev/null </dev/null)")"
  if [[ -z "$current" ]]; then
    STEP_REASON="goose: versão local ilegível; update não executado"
    return "$RC_WARN"
  fi
  latest="$(run_network_cmd github_latest_release_version "$GOOSE_GITHUB_REPO" 2>/dev/null)"
  if [[ -z "$latest" ]]; then
    log "  Não foi possível consultar a última release do goose (rede/GitHub indisponível)."
    STEP_REASON="goose: release mais recente indisponível"
    return "$RC_WARN"
  fi
  if ! version_is_outdated "$current" "$latest"; then
    log "  goose já está na versão mais recente (${current})."
    return 0
  fi
  log "  Atualizando goose: ${current} → ${latest}…"
  out="$(CONFIGURE=false GOOSE_BIN_DIR="$(dirname "$bin")" run_network_cmd "$bin" update </dev/null 2>&1)"
  rc=$?
  printf '%s\n' "$out" | log_stream
  if (( rc != 0 )); then
    STEP_REASON="goose: update falhou (rc=${rc})"
    return "$RC_WARN"
  fi
  hash -r 2>/dev/null || true
  newver="$(goose_parse_version "$("$bin" --version 2>/dev/null </dev/null)")"
  if [[ -z "$newver" ]] || version_is_outdated "$newver" "$latest"; then
    STEP_REASON="goose: update rodou mas a versão segue ${newver:-ilegível} (esperado ${latest})"
    return "$RC_WARN"
  fi
  log "  goose atualizado para ${newver}."
  return 0
}


# ── qodercli (Qoder) ────────────────────────────────────────────────────────────
# CLI self-download em ~/.qoder/bin. `qodercli update --check` verifica; sem flag
# aplica. Falha de rede → RC_WARN.
update_qodercli() { _selfupdate_check_apply "qodercli" qodercli; }

# ── qoderwake ───────────────────────────────────────────────────────────────────
# Daemon/CLI companheiro do Qoder, self-download em ~/.qoderwake. Mesmo contrato:
# `qoderwake update --check` verifica; `qoderwake update` aplica. Rede → RC_WARN.

update_qoderwake() { _selfupdate_check_apply "qoderwake" qoderwake; }

# ── kimchi ──────────────────────────────────────────────────────────────────────
# CLI self-download em ~/.local/bin. Atualização do próprio binário: `kimchi update
# self` (com `--dry-run` p/ checar e `--force` p/ pular confirmação). Usamos o
# subcomando `self` (não mexe em extensões/pacotes do usuário). Rede → RC_WARN.

update_kimchi() {
  has kimchi || { log "  kimchi não encontrado."; return 0; }
  local kimchi_config="${XDG_CONFIG_HOME:-${HOME}/.config}/kimchi/config.json" mode
  if [[ -f "$kimchi_config" ]]; then
    mode="$(stat -c '%a' "$kimchi_config" 2>/dev/null || true)"
    if [[ "$mode" =~ ^[0-7]{3,4}$ && "${mode: -2}" != "00" ]]; then
      if chmod 600 -- "$kimchi_config" 2>/dev/null; then
        log "  Permissões do config Kimchi endurecidas: ${mode} → 600 (protege chaves de API)."
      else
        log "  Não foi possível restringir ${kimchi_config}; aplique chmod 600."
        STEP_REASON="config Kimchi expõe chaves para grupo/outros (${mode})"
        return "$RC_WARN"
      fi
    fi
  fi
  local current
  current="$(kimchi --version 2>/dev/null | awk 'NR==1{print $NF}' || true)"
  log "  kimchi versão atual: ${current:-desconhecida}"

  local check check_rc latest
  check="$(run_network_cmd kimchi update self --dry-run 2>&1)"
  check_rc=$?
  # O updater nativo não autentica latestRelease com GITHUB_TOKEN. Consultar
  # diretamente pelo gh já configurado; nunca copiar sua credencial ao Kimchi.
  # Só declarar OK com versão estável válida e sem atualização disponível.
  if (( check_rc != 0 )) && grep -qiE 'github API returned 403|API rate limit exceeded' <<<"$check" \
      && has gh; then
    latest="$(gh api repos/getkimchi/kimchi/releases/latest --jq .tag_name 2>/dev/null)" || latest=''
    latest="${latest#v}"
    if [[ "$latest" =~ ^[0-9]+(\.[0-9]+){1,3}$ && "$current" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]]; then
      if ! version_is_outdated "$current" "$latest"; then
        STEP_REASON="kimchi ${current}: versão confirmada pela API GitHub via gh (fallback HTTP 403)"
        log "  ${STEP_REASON}"
        return 0
      fi
      STEP_REASON="kimchi: ${latest} disponível (instalado ${current}); updater bloqueado por HTTP 403"
      log "  ${STEP_REASON}"
      return "$RC_WARN"
    fi
  fi
  if ((check_rc != 0)); then
    STEP_REASON="kimchi: não foi possível verificar atualizações (rc=${check_rc}); consulte o log"
    log "  ${STEP_REASON}"
    return "$RC_WARN"
  fi
  if grep -qiE 'up[- ]?to[- ]?date|already[^[:cntrl:]]*latest|no updates?|nenhuma atualiza' <<<"$check"; then
    log "  kimchi já está na versão mais recente (${current:-?})."
    return 0
  fi

  log "  Atualizando kimchi…"
  if ! run_network_cmd kimchi update self --force | log_out; then
    STEP_REASON="kimchi: falha ao instalar atualização; consulte o log"
    log "  ${STEP_REASON}"
    return "$RC_WARN"
  fi
  hash -r 2>/dev/null || true
  local newver
  newver="$(kimchi --version 2>/dev/null | awk 'NR==1{print $NF}' || true)"
  log "  kimchi atualizado para ${newver:-?}."
  return 0
}


# ── qodo (Qodo Command) ─────────────────────────────────────────────────────────
# Instalado pelo script de get.qodo.ai em ~/.qodo/bin, fora do PATH do run. O
# auto-update em background só roda quando a CLI é aberta. `qodo update --check`
# ("qodo X is available (you have Y…)") e `qodo update` aplicam o contrato do
# helper de check→apply.
qodo_bin() { manual_bin_path qodo "${HOME}/.qodo/bin/qodo"; }
update_qodo() {
  local b
  b="$(qodo_bin)"
  [[ -n "$b" ]] || { log "  qodo não encontrado."; return 0; }
  _selfupdate_check_apply "qodo" "$b"
}

# ── ori (OpenRouter) ────────────────────────────────────────────────────────────
# Agente de código da OpenRouter, binário em ~/.local/bin. `ori update --check`
# devolve JSON com "updateAvailable"; `ori update` instala no canal salvo
# (stable/alpha) e não mexe nos artefatos de deploy sem --sync-*.
# rc: 0 ok · RC_WARN rede/resposta inesperada/falha do update.
ori_update_available() {
  # 0 = há versão nova · 1 = atualizado · 2 = resposta sem o campo. Puro.
  if grep -qE '"updateAvailable"[[:space:]]*:[[:space:]]*true' <<<"$1"; then
    return 0
  elif grep -qE '"updateAvailable"[[:space:]]*:[[:space:]]*false' <<<"$1"; then
    return 1
  fi
  return 2
}

update_ori() {
  has ori || { log "  ori não encontrado."; return 0; }
  local check rc state=0
  check="$(run_network_cmd ori update --check </dev/null 2>&1)"
  rc=$?
  if ((rc != 0)); then
    log "  Não foi possível verificar atualização do ori."
    STEP_REASON="ori update --check falhou (rc=${rc})"
    return "$RC_WARN"
  fi
  ori_update_available "$check" || state=$?
  local cur latest
  cur="$(sed -nE 's/.*"currentVersion"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' <<<"$check" | head -1)"
  latest="$(sed -nE 's/.*"latestVersion"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' <<<"$check" | head -1)"
  case "$state" in
    1) log "  ori já na versão mais recente (${cur:-?})."; return 0 ;;
    2)
      printf '%s\n' "$check" | log_raw
      log "  Resposta inesperada de 'ori update --check'; mantendo a versão atual."
      STEP_REASON="ori update --check sem o campo updateAvailable"
      return "$RC_WARN"
      ;;
  esac
  log "  Atualizando ori: ${cur:-?} → ${latest:-?}"
  local out
  out="$(run_network_cmd ori update </dev/null 2>&1)"
  rc=$?
  printf '%s\n' "$out" | _strip_ansi | grep -v '^[[:space:]]*$' | tail -5 | log_out || true
  if ((rc != 0)); then
    log "  Falha ao atualizar o ori."
    STEP_REASON="ori update falhou (rc=${rc})"
    return "$RC_WARN"
  fi
  hash -r 2>/dev/null || true
  log "  ori agora: $(ori --version 2>/dev/null | head -1)"
  return 0
}

# ── spawn (OpenRouter) ──────────────────────────────────────────────────────────
# Lança agentes de código em VMs de nuvem; binário Bun em ~/.local/bin. `spawn
# update` é idempotente ("Already up to date (vX)") e baixa a release nova
# sozinho. O nome é genérico, então o gate confere que é o spawn da OpenRouter.
spawn_is_openrouter() {
  local out
  out="$(spawn --version 2>/dev/null)" || return 1
  grep -q 'OpenRouterLabs/spawn' <<<"$out"
}
update_spawn() { _selfupdate_direct "spawn (OpenRouter)" spawn; }


# ── Modelos do Ollama ───────────────────────────────────────────────────────────
# O step "Atualizar Ollama" cuida do binário; os modelos baixados nunca são
# renovados (uma quantização corrigida no registry não chega sozinha). `ollama
# pull` só baixa as camadas que mudaram. Opt-in (OLLAMA_MODELS_UPDATE=1): um
# modelo novo pode ter dezenas de GB. Modelo criado localmente (Modelfile) não
# existe no registry e é pulado sem erro.
OLLAMA_LOCAL_MODEL_RE='(file does not exist|not found|pull model manifest: 404)'

# Puro: nomes da 1ª coluna de `ollama list`, sem o cabeçalho.
ollama_model_names() { awk 'NR > 1 && NF { print $1 }' <<<"$1"; }

update_ollama_models() {
  if [[ "${OLLAMA_MODELS_UPDATE:-0}" != 1 ]]; then
    log "  OLLAMA_MODELS_UPDATE=0: modelos não são renovados (cada pull pode ter dezenas de GB)."
    return 0
  fi
  local list models m out rc n_ok=0 n_local=0 n_net=0 n_fail=0
  if ! list="$(ollama list 2>&1)"; then
    log_raw "$list"
    STEP_REASON="ollama list falhou (servidor do Ollama parado?)"
    return "$RC_WARN"
  fi
  models="$(ollama_model_names "$list")"
  [[ -n "$models" ]] || { log "  Nenhum modelo do Ollama instalado."; return 0; }
  while IFS= read -r m; do
    out="$(run_network_cmd ollama pull "$m")"
    rc=$?
    if ((rc == 0)); then
      n_ok=$((n_ok + 1))
      log "  ${m}: em dia."
    elif grep -qiE "$OLLAMA_LOCAL_MODEL_RE" <<<"$out"; then
      n_local=$((n_local + 1))
      log "  ${m}: modelo local (sem registro); pulado."
    elif ((rc == RC_WARN)); then
      n_net=$((n_net + 1))
      log "  ${m}: rede indisponível."
    else
      n_fail=$((n_fail + 1))
      log "  ${m}: ollama pull falhou (rc=${rc})."
    fi
  done <<<"$models"
  log "  Modelos: ${n_ok} renovado(s)/em dia, ${n_local} local(is), ${n_net} sem rede, ${n_fail} falha(s)."
  if ((n_fail > 0)); then
    STEP_REASON="${n_fail} modelo(s) do Ollama não renovado(s)"
    return 1
  fi
  if ((n_net > 0)); then
    STEP_REASON="${n_net} modelo(s) do Ollama sem rede"
    return "$RC_WARN"
  fi
  return 0
}
