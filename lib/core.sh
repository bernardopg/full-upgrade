#!/usr/bin/env bash
# lib/core.sh — helpers, logging, framework de steps (run_step)
# Sourced por full-upgrade.sh. Não executar direto.
# shellcheck shell=bash
# shellcheck disable=SC2034  # globais cross-module setadas/usadas entre arquivos

has() {
  command -v "$1" >/dev/null 2>&1
}

# Pertinência exata em array: array_contains <agulha> "${palheiro[@]}".
# Substitui `printf '%s\n' "${arr[@]}" | grep -qx` — sob `set -o pipefail` esse
# pipeline devolve 141 quando o grep casa e sai antes de o printf terminar de
# escrever, ou seja, um "não encontrado" falso. Sem fork, comparação exata.
array_contains() {
  local needle="$1"
  shift
  local item
  for item in "$@"; do
    [[ "$item" == "$needle" ]] && return 0
  done
  return 1
}

# Dependência de comando do catálogo satisfeita?
# Aceita o comando no PATH ou um override <CMD>_BIN apontando para executável
# (ex.: GCLOUD_BIN p/ gcloud, OPENCLAW_BIN p/ openclaw) — o mesmo contrato que
# os gates de run_all_steps já honram; sem isso o dep check do catálogo pulava
# o step com "cmd-ausente" mesmo com o override configurado.
dep_satisfied() {
  local dep="$1"
  has "$dep" && return 0
  local ovr="${dep//[^a-zA-Z0-9]/_}"
  ovr="${ovr^^}_BIN"
  [[ -n "${!ovr:-}" && -x "${!ovr}" ]]
}

# Remove sequências de escape ANSI (cores/estilo) de stdin.
# Usado para manter o arquivo de log legível mesmo quando comandos externos
# (ex.: fwupdmgr) emitem escapes crus.
_strip_ansi() {
  # 1) remove sequências CSI (cores, cursor, `\e[?25l`, `\e[J` de spinners);
  # 2) colapsa atualizações in-place via carriage return (\r) — barras de
  #    progresso do curl/wget reescrevem a mesma linha com \r e, sem isso,
  #    cada quadro vira uma linha gigante ilegível no log. Mantém só o
  #    último estado de cada linha (texto após o último \r).
  # 3) remove sequências OSC (\e]…BEL ou \e]…ST) — títulos de janela e os
  #    marcadores de sessão que ferramentas modernas emitem; sem isso viravam
  #    lixo de uma linha só no meio do log.
  sed -E 's/\x1b\][^\x07\x1b]*(\x07|\x1b\\)?//g; s/\x1b\[[0-9;?]*[A-Za-z]//g; s/.*\r([^\r])/\1/g; s/\r$//'
}

# Grava conteúdo SOMENTE no arquivo de log (não no terminal), removendo ANSI.
# Use para gravar a saída crua de comandos externos no log de auditoria, no
# lugar de 'printf ... >> "$LOG_FILE"', que preservaria escapes de cor.
log_raw() {
  local _lf="${LOG_FILE:-/dev/null}"
  [[ -z "$_lf" ]] && _lf="/dev/null"
  printf '%s\n' "$*" | _strip_ansi >> "$_lf"
}

# Mata uma árvore de processos (filhos primeiro, depois o pai) com o sinal dado.
# Usado pelo timeout de run_step: matar só o subshell deixaria os processos
# netos (paru, npm, nvim...) órfãos, rodando em paralelo com os steps seguintes.
_kill_tree() {
  local pid="$1" sig="${2:-TERM}" child
  local -a _children=()
  if has pgrep; then
    mapfile -t _children < <(pgrep -P "$pid" 2>/dev/null || true)
    for child in "${_children[@]}"; do
      [[ -n "$child" ]] && _kill_tree "$child" "$sig"
    done
  fi
  kill -s "$sig" "$pid" 2>/dev/null || true
}

# Une duas listas de skip (CSV de nomes de step) preservando a ordem e
# descartando duplicatas e entradas vazias. Pura: usada por load_config para
# somar o FULL_UPGRADE_SKIP do config ao que veio do ambiente, em vez de deixar
# um sobrescrever o outro.
merge_skip_lists() {
  local -a items=()
  local -A seen=()
  local list item out=""
  for list in "$@"; do
    [[ $list != *[![:space:]]* ]] && continue
    IFS=',' read -ra items <<< "$list"
    for item in "${items[@]}"; do
      item="${item#"${item%%[![:space:]]*}"}"
      item="${item%"${item##*[![:space:]]}"}"
      [[ -n "$item" ]] || continue
      [[ -n "${seen[$item]+x}" ]] && continue
      seen["$item"]=1
      if [[ -z "$out" ]]; then out="$item"; else out="${out},${item}"; fi
    done
  done
  printf '%s' "$out"
}

add_skip_step() {
  local name="$1"
  if [[ $FULL_UPGRADE_SKIP != *[![:space:]]* ]]; then
    FULL_UPGRADE_SKIP="$name"
  else
    FULL_UPGRADE_SKIP="${FULL_UPGRADE_SKIP},${name}"
  fi
}

skip_step_count() {
  local item
  local count=0
  local -a _skip_count_items=()
  local -A _skip_count_seen=()
  [[ $FULL_UPGRADE_SKIP != *[![:space:]]* ]] && { printf '0'; return 0; }
  IFS=',' read -ra _skip_count_items <<< "$FULL_UPGRADE_SKIP"
  for item in "${_skip_count_items[@]}"; do
    item="${item#"${item%%[![:space:]]*}"}"
    item="${item%"${item##*[![:space:]]}"}"
    if [[ -n "$item" && -z "${_skip_count_seen[$item]+x}" ]]; then
      _skip_count_seen["$item"]=1
      ((count++))
    fi
  done
  printf '%d' "$count"
}

# Imprime no terminal aplicando %b e quebrando na largura do terminal, para que
# mensagens longas (listas de serviços, caminhos, explicações) não estourem a
# tela com uma quebra crua no meio da palavra. O arquivo de log continua
# recebendo a linha inteira, que é o que mantém o `grep` no log utilizável.
# Caminho rápido: o comprimento cru (com ANSI) já superestima a largura de
# exibição, então quem passa nele com certeza cabe e sai sem trabalho extra.
_log_to_terminal() {
  local _w; _w="$(ui_width)"
  # Largura VISÍVEL (ANSI não conta): o caminho rápido por comprimento cru
  # falhava para qualquer linha colorida perto da largura do terminal (os
  # escapes somam bytes), mandando-a para o ui_wrap — que re-tokeniza e colapsa
  # espaços deliberados de alinhamento (o "→  " do rodapé virava "→ ").
  local _vis; _vis="$(ui_strip_ansi "$1")"
  if (( ${#_vis} <= _w )); then
    printf '%b\n' "$1"
    return 0
  fi
  local _s; _s="$(printf '%b' "$1")"
  # Mensagem com quebra de linha embutida sai como sempre saiu: o wrap trabalha
  # por token e juntaria as linhas.
  if [[ "$_s" == *$'\n'* ]]; then
    printf '%s\n' "$_s"
    return 0
  fi
  ui_wrap "$_s" "$_w"
}

log() {
  # Antes de setup_logging (ex.: --update), LOG_FILE ainda é vazio.
  local _lf="${LOG_FILE:-/dev/null}"
  [[ -z "$_lf" ]] && _lf="/dev/null"
  if (( QUIET )); then
    printf '%s\n' "$*" | _strip_ansi >> "$_lf"
  else
    _log_to_terminal "$*"                       # terminal: mantém cores
    printf '%s\n' "$*" | _strip_ansi >> "$_lf"  # arquivo: sem ANSI
  fi
}

# Sempre imprime no terminal (mesmo em --quiet): use para resumo e erros críticos.
log_always() {
  local _lf="${LOG_FILE:-/dev/null}"
  [[ -z "$_lf" ]] && _lf="/dev/null"
  _log_to_terminal "$*"                         # terminal: mantém cores
  printf '%s\n' "$*" | _strip_ansi >> "$_lf"    # arquivo: sem ANSI
}

run_logged() {
  # Terminal recebe saída indentada com ruído de build allow-listed colapsado;
  # arquivo mantém a saída bruta sem ANSI para auditoria completa. Em --quiet,
  # log_stream manda tudo só para o arquivo.
  "$@" 2>&1 | log_stream
  return "${PIPESTATUS[0]}"
}

# Ecoa um bloco de saída já capturado: terminal recebe a versão indentada (e com
# o ruído de build colapsado), arquivo recebe a versão crua sem ANSI. Substitui
# o antigo `| tee >(_strip_ansi >> "$LOG_FILE")`, que jogava a saída de comandos
# externos na coluna 0 — a mesma coluna das linhas de status do full-upgrade —
# e ainda vazava para o terminal sob --quiet. Uso: cmd | log_stream
log_stream() {
  local _lf="${LOG_FILE:-/dev/null}"
  [[ -z "$_lf" ]] && _lf="/dev/null"
  if (( QUIET )); then
    _strip_ansi >> "$_lf"
  else
    tee >(_strip_ansi >> "$_lf") | build_warning_filter
  fi
}

# Só terminal: indenta e colapsa ruído de build, SEM gravar no arquivo. Use
# quando a saída crua já foi para o log via log_raw e a pipeline seguinte existe
# só para mostrar um recorte ao usuário. Silencioso sob --quiet, que essas
# pipelines de exibição ignoravam.
log_out() {
  if (( QUIET )); then
    cat >/dev/null
  else
    build_warning_filter
  fi
}

# Formata MiB para leitura humana. Sem isso, uma ESP com 756MiB livres saía como
# "0GiB (756MiB)" e o limiar de /boot como "< 0GiB".
fmt_mib() {
  local mib="$1"
  [[ "$mib" =~ ^[0-9]+$ ]] || { printf '%s' "$mib"; return 0; }
  if (( mib < 1024 )); then
    printf '%dMiB' "$mib"
  else
    printf '%d.%dGiB' $(( mib / 1024 )) $(( (mib % 1024) * 10 / 1024 ))
  fi
}

# A remediação é justamente a parte que o usuário vai reler depois, no log ou
# no relatório — então precisa passar por `log`. Com `printf` cru ela só existia
# no terminal: nunca chegou ao LOG_FILE e ainda vazava sob --quiet.
remediation() {
  log "  Remediação: $*"
}

_pacfiles_todo_marker_file() {
  [[ -n "${RUN_ID:-}" ]] || return 1
  printf '%s/full-upgrade-%s.pacfiles-todo' "${LOG_DIR:-${XDG_CACHE_HOME:-${HOME}/.cache}/system-upgrade}" "$RUN_ID"
}

mark_pacfiles_todo_reported() {
  FULL_UPGRADE_PACFILES_TODO_REPORTED=1
  local marker
  marker="$(_pacfiles_todo_marker_file 2>/dev/null || true)"
  [[ -n "$marker" ]] || return 0
  mkdir -p "$(dirname "$marker")" 2>/dev/null || return 0
  : > "$marker" 2>/dev/null || true
}

pacfiles_todo_already_reported() {
  (( ${FULL_UPGRADE_PACFILES_TODO_REPORTED:-0} )) && return 0
  local marker
  marker="$(_pacfiles_todo_marker_file 2>/dev/null || true)"
  [[ -n "$marker" && -e "$marker" ]]
}

# Baixa um corpo de texto (instalador, JSON de versão) com curl, mantendo o
# stderr FORA do conteúdo e o corpo FORA do log. run_network_cmd junta 2>&1 e
# grava tudo via log_raw: o instalador inteiro do Ollama ia parar no log a cada
# run, e um aviso do curl em stderr viraria parte do script executado por `sh`.
# Só o stderr de uma falha vai ao log. Falha de rede → RC_WARN, como no helper
# irmão. Uso: body="$(fetch_network_text https://exemplo/install.sh)"
fetch_network_text() {
  local _err _body _rc
  _err="$(mktemp)" || return 1
  _body="$(curl -fsSL "$@" 2>"$_err")"
  _rc=$?
  if (( _rc != 0 )); then
    log_raw "$(<"$_err")"
    # 6/7/28/35/52/56: DNS, conexão, timeout, TLS, resposta vazia, recv.
    local _transient=0
    [[ " 6 7 28 35 52 56 " == *" $_rc "* ]] && _transient=1
    grep -qiE "$NETWORK_TRANSIENT_RE" "$_err" && _transient=1
    if (( _transient )); then
      rm -f -- "$_err"
      log "  Falha de rede transitória detectada (DNS/conectividade). Marcando como aviso."
      return "$RC_WARN"
    fi
  fi
  rm -f -- "$_err"
  printf '%s\n' "$_body"
  return "$_rc"
}

# Executa comando de rede; se falhar por DNS/conectividade retorna RC_WARN.
# Uso: run_network_cmd curl -sf https://example.com
run_network_cmd() {
  local _out _rc
  _out="$("$@" 2>&1)"
  _rc=$?
  printf '%s\n' "$_out"
  log_raw "$_out"
  if (( _rc != 0 )); then
    if grep -qiE "$NETWORK_TRANSIENT_RE" <<<"$_out"; then
      log "  Falha de rede transitória detectada (DNS/conectividade). Marcando como aviso."
      return "$RC_WARN"
    fi
  fi
  return "$_rc"
}

# Token para a REST API do GitHub. Sem token o limite é 60 requisições/hora por
# IP, e um run completo consulta várias releases: num run real o ZAP e a suíte
# Artcraft caíram em `HTTP 403: rate limit exceeded` (remaining 0) enquanto o
# `gh` autenticado tinha 4950 de 5000 livres. Ordem: GITHUB_TOKEN, GH_TOKEN,
# arquivo GITHUB_TOKEN_FILE, `gh auth token`. Falha (rc 1) quando não há token —
# o chamador segue anônimo.
github_api_token() {
  local token="${GITHUB_TOKEN:-${GH_TOKEN:-}}"
  [[ -n "$token" ]] || token="$(github_token_from_file 2>/dev/null || true)"
  if [[ -z "$token" ]] && has gh; then
    token="$(timeout 5 gh auth token 2>/dev/null || true)"
  fi
  [[ -n "$token" ]] || return 1
  printf '%s' "$token"
}

# Token dedicado em arquivo (GITHUB_TOKEN_FILE, padrão
# ~/.config/full-upgrade/github-token). O recomendado é um token fine-grained
# só com acesso de leitura a repositórios públicos e nenhuma permissão: tira o
# limite de 60/h e, vazado, não dá acesso a nada. Arquivo legível por grupo ou
# outros é recusado (rc 2), como o ssh faz com chave privada.
github_token_from_file() {
  local file="${GITHUB_TOKEN_FILE:-${XDG_CONFIG_HOME:-$HOME/.config}/full-upgrade/github-token}"
  [[ -f "$file" && -r "$file" ]] || return 1
  local mode
  mode="$(stat -c '%a' -- "$file" 2>/dev/null)" || return 1
  [[ "$mode" =~ ^[0-7]*[0-7]00$ ]] || return 2
  local token
  token="$(head -n1 -- "$file" 2>/dev/null)"
  # Tokens do GitHub são só [A-Za-z0-9_]. Filtrar pelo alfabeto (em LC_ALL=C,
  # byte a byte) e não por [[:space:]]: colado num editor, o token veio com um
  # NBSP (c2 a0) na frente, que [[:space:]] não pega em locale UTF-8.
  token="$(LC_ALL=C; printf '%s' "${token//[^A-Za-z0-9_]/}")"
  [[ -n "$token" ]] || return 1
  printf '%s' "$token"
}

# Token entregue a updaters nativos de TERCEIROS (bun upgrade, hermes update),
# que consultam o GitHub sozinhos e só autenticam por variável de ambiente.
# Diferente de github_api_token, NÃO usa o `gh auth token` por padrão: o token
# do gh costuma ter escopos `repo`/`workflow`/`delete_repo`, e um updater
# comprometido poderia usá-lo contra os seus repositórios. Fontes: GITHUB_TOKEN/
# GH_TOKEN já exportados pelo usuário, o arquivo dedicado e, só com
# GITHUB_UPDATER_TOKEN_FROM_GH=1 (decisão explícita), o token do gh.
github_updater_token() {
  local token="${GITHUB_TOKEN:-${GH_TOKEN:-}}"
  [[ -n "$token" ]] || token="$(github_token_from_file 2>/dev/null || true)"
  if [[ -z "$token" ]] && (( ${GITHUB_UPDATER_TOKEN_FROM_GH:-0} )) && has gh; then
    token="$(timeout 5 gh auth token 2>/dev/null || true)"
  fi
  [[ -n "$token" ]] || return 1
  printf '%s' "$token"
}

# Roda um updater nativo com GITHUB_TOKEN/GITHUB_ACCESS_TOKEN no ambiente SÓ
# desse processo (nunca exportado para o run inteiro: builds do AUR e scripts
# de install do npm rodam código de terceiros). Sem token, roda anônimo.
# Uso: with_updater_github_token bun upgrade
with_updater_github_token() {
  local token
  if token="$(github_updater_token)"; then
    GITHUB_TOKEN="$token" GITHUB_ACCESS_TOKEN="$token" "$@"
  else
    "$@"
  fi
}

# GET na REST API do GitHub, autenticado quando há token; corpo no stdout.
# O header vai por `curl -K -` (stdin) para o token nunca aparecer em argv/`ps`.
# Token inválido/expirado (401) não pode derrubar a consulta: refaz anônimo.
# Uso: github_api_get https://api.github.com/repos/<owner>/<repo>/releases/latest
github_api_get() {
  local url="$1" token
  [[ "$url" == https://api.github.com/* ]] || return 2
  local -a opts=(-fsSL --connect-timeout 15 --max-time 30 -H 'Accept: application/vnd.github+json')
  if token="$(github_api_token)"; then
    printf 'header = "Authorization: Bearer %s"\n' "$token" \
      | curl "${opts[@]}" -K - "$url" && return 0
  fi
  curl "${opts[@]}" "$url"
}

# Versão x.y.z da última release estável de <owner/repo> (tag `v1.2.3`,
# `bun-v1.2.3`…), consultada pela API autenticada acima. Serve de pré-checagem
# para updaters nativos que consultam o GitHub anonimamente (bun, hermes,
# tokensave): com o limite de 60/h por IP esgotado eles falhavam com 403 mesmo
# sem haver update. Já atualizado = nem chama o updater. Não entrega o token a
# esses updaters (mesma regra do Kimchi em ai.sh). rc 1 = indisponível.
github_latest_release_version() {
  local body
  body="$(github_api_get "https://api.github.com/repos/$1/releases/latest" 2>/dev/null)" || return 1
  [[ "$body" =~ \"tag_name\"[[:space:]]*:[[:space:]]*\"[^\"0-9]*([0-9]+\.[0-9]+\.[0-9]+)\" ]] || return 1
  printf '%s\n' "${BASH_REMATCH[1]}"
}

# Saída de updater nativo que bateu no limite anônimo da API do GitHub. Não é
# rede caída nem defeito: some sozinho em até 1h (ou com GITHUB_TOKEN).
GITHUB_RATE_LIMIT_RE='rate limit|HTTPForbidden|http status: 403|HTTP 403|returned 403|403 Forbidden'
is_github_rate_limited() {
  grep -qiE "$GITHUB_RATE_LIMIT_RE" <<<"$1"
}

# Executa uma CLI Node/Electron em rede. Node 24 pode selecionar IPv6 mesmo
# quando a interface ativa não tem rota IPv6; em ETIMEDOUT, repete uma vez sem
# a auto-seleção de família. O primeiro comando preserva o comportamento normal
# (inclusive em redes somente IPv6); o fallback só é aplicado ao timeout.
run_node_network_cmd() {
  local _out _rc _node_options
  _out="$(run_network_cmd "$@")"
  _rc=$?

  if (( _rc == RC_WARN )) && grep -qiE 'ETIMEDOUT' <<<"$_out"; then
    _node_options="${NODE_OPTIONS:-}"
    if [[ " $_node_options " != *' --no-network-family-autoselection '* ]]; then
      _node_options="${_node_options:+${_node_options} }--no-network-family-autoselection"
    fi
    log "  Timeout Node/Electron; repetindo sem auto-seleção IPv6/IPv4..."
    _out="$(NODE_OPTIONS="$_node_options" run_network_cmd "$@")"
    _rc=$?
  fi

  printf '%s\n' "$_out"
  return "$_rc"
}

# Diretórios do PATH que existem mas não podem ser listados (erro de I/O). O
# pré-flight `Pré-flight: sistemas de arquivos` os reporta.
PATH_UNREADABLE_DIRS=()

# 0 quando o diretório existe mas a leitura dele falha. Caminho rápido sem fork:
# glob com algum resultado prova que a leitura funciona. Só um diretório vazio
# ou ilegível chega ao `ls`, resolvido pelo próprio bash (que já pula o
# diretório quebrado na busca do PATH).
path_dir_unreadable() {
  local d="$1"
  [[ -d "$d" ]] || return 1
  compgen -G "${d}/*" >/dev/null 2>&1 && return 1
  compgen -G "${d}/.[!.]*" >/dev/null 2>&1 && return 1
  command ls -f -- "$d" >/dev/null 2>&1 && return 1
  return 0
}

# Tira do PATH os diretórios ilegíveis. `timeout`, `env`, `xargs`, `flock` e
# todo programa que usa execvp param no PRIMEIRO diretório do PATH que responde
# erro diferente de "não existe": um run real com ~/Android/Sdk/.../bin num
# disco externo que o btrfs forçou para read-only (EIO) antes de ~/.local/bin
# viu `timeout 15 hermes` sair com 126 e a sonda de rede declarar a máquina
# offline. O bash pula esse diretório; os outros programas, não.
sanitize_path_unreadable() {
  local -a parts=() keep=()
  local d
  PATH_UNREADABLE_DIRS=()
  IFS=: read -ra parts <<<"$PATH"
  for d in "${parts[@]}"; do
    if [[ -n "$d" ]] && path_dir_unreadable "$d"; then
      PATH_UNREADABLE_DIRS+=("$d")
      continue
    fi
    keep+=("$d")
  done
  (( ${#PATH_UNREADABLE_DIRS[@]} )) || return 0
  local joined="" i
  for i in "${!keep[@]}"; do
    (( i > 0 )) && joined+=":"
    joined+="${keep[$i]}"
  done
  PATH="$joined"
  export PATH
  hash -r
  return 0
}

# Sonda de conectividade barata e SEMPRE limitada no tempo — uma sonda que
# pendura seria o próprio bug que o portão existe para evitar. Duas camadas:
#   1) rota: `ip route get` não gera tráfego e responde em ~1ms. Testa IPv4 e
#      IPv6 (só-IPv6 é rede legítima) e só reprova se NENHUMA das duas tem rota,
#      que é o estado durante um restart do NetworkManager;
#   2) resolução: com rota de pé, um DNS quebrado (systemd-resolved reiniciando,
#      dnscrypt-proxy fora) ainda pendura qualquer step de rede. Resolve um nome
#      sob `timeout` para a sonda jamais bloquear além do teto configurado.
# Cada camada só reprova se a ferramenta existir: sem `ip`, sem `timeout` ou sem
# `getent`, a camada é pulada em vez de inventar um veredito.
# Retorna 0 se a rede parece utilizável, 1 caso contrário.
network_probe() {
  local _t="${NETWORK_GATE_PROBE_TIMEOUT_S:-2}"

  if has ip; then
    if ! ip route get 1.1.1.1 >/dev/null 2>&1 \
      && ! ip route get 2606:4700:4700::1111 >/dev/null 2>&1; then
      return 1
    fi
  fi

  # Caminho absoluto, resolvido pelo bash: o `timeout` busca o comando no PATH
  # com execvp, que ABORTA no primeiro diretório que responde erro diferente de
  # "não existe" (ex.: EIO de um disco externo que caiu para read-only). Um run
  # real com ~/Android/Sdk/.../bin num btrfs em erro antes de /usr/bin teve a
  # sonda morta com rc 126 e 90 steps de rede fechados como "sem conectividade"
  # com a rede perfeita. `type -P` pula esse diretório e acha /usr/bin/getent.
  local _getent _rc
  _getent="$(type -P getent 2>/dev/null)"
  if has timeout && [[ -n "$_getent" ]]; then
    timeout "$_t" "$_getent" ahosts "${NETWORK_GATE_HOST:-archlinux.org}" >/dev/null 2>&1
    _rc=$?
    # 125-127: o timeout/getent nem rodou. Isso diz algo da máquina, não da
    # rede — pula a camada em vez de inventar um "sem conectividade".
    if (( _rc != 0 && (_rc < 125 || _rc > 127) )); then
      return 1
    fi
  fi

  return 0
}

# Portão de conectividade dos steps com tag `network` (ver globals.sh).
# Retorna 0 quando a rede está utilizável e 1 quando desistiu de esperar.
#
# Guarda o veredito por pouco tempo: sem isso cada step de rede pagaria a sonda
# e, com a rede fora, a espera inteira — uma queda de rede viraria dezenas de
# esperas em série. "up" vale mais tempo por ser o caso normal; "down" vale
# pouco, para a volta da rede ser percebida já no step seguinte.
#
# O veredito "down" recente dispensa só a ESPERA, nunca a sonda: cada step ainda
# sonda uma vez (custa no máximo NETWORK_GATE_PROBE_TIMEOUT_S). Um run real
# perdeu 11 steps de linguagens seguidos por um soluço de DNS de segundos (o
# systemd-resolved saturado, "Failed to generate query object: Device or
# resource busy"): como cada step fechava em <1s, todos caíram dentro dos 10s
# do cache "down" sem testar a rede, que já tinha voltado.
#
# Roda no processo PAI (antes do subshell de timeout do run_step), que é o que
# permite o cache sobreviver de um step para o outro.
network_gate_ready() {
  (( ${NETWORK_GATE:-1} == 1 )) || return 0

  # Segundos esperados NESTA chamada; o motivo do warn no run_step o lê. Sem
  # zerar, um step barrado pelo cache herdava o "aguardou 20s" do anterior.
  NETWORK_GATE_WAITED=0

  local now=$SECONDS
  case "$NETWORK_GATE_CACHE_STATE" in
    up)   (( now - NETWORK_GATE_CACHE_AT < ${NETWORK_GATE_UP_TTL_S:-30} ))   && return 0 ;;
    down)
      if (( now - NETWORK_GATE_CACHE_AT < ${NETWORK_GATE_DOWN_TTL_S:-10} )); then
        if network_probe; then
          log "  Conectividade restabelecida."
          NETWORK_GATE_CACHE_STATE="up"; NETWORK_GATE_CACHE_AT=$SECONDS
          return 0
        fi
        return 1
      fi
      ;;
  esac

  if network_probe; then
    NETWORK_GATE_CACHE_STATE="up"; NETWORK_GATE_CACHE_AT=$SECONDS
    return 0
  fi

  # Rede fora: um serviço de rede reiniciado reconecta em poucos segundos, então
  # vale esperar um pouco antes de desistir do step.
  local waited=0 wait_max="${NETWORK_GATE_WAIT_S:-20}"
  log "  ${C_YELLOW}Sem conectividade; aguardando até ${wait_max}s antes de seguir...${C_RESET}"
  while (( waited < wait_max )); do
    sleep 2
    waited=$(( waited + 2 ))
    if network_probe; then
      log "  Conectividade restabelecida após ${waited}s."
      NETWORK_GATE_CACHE_STATE="up"; NETWORK_GATE_CACHE_AT=$SECONDS
      NETWORK_GATE_WAITED=$waited
      return 0
    fi
  done

  NETWORK_GATE_CACHE_STATE="down"; NETWORK_GATE_CACHE_AT=$SECONDS
  NETWORK_GATE_WAITED=$waited
  return 1
}

# Segundos que ainda restam até o limite do catálogo do step em execução, ou
# vazio quando o step roda sem limite. $SECONDS é herdado pelo subshell do
# run_step, então a conta vale de dentro da função do step.
step_time_left() {
  (( ${STEP_DEADLINE:-0} > 0 )) || return 0
  local left=$(( STEP_DEADLINE - SECONDS ))
  (( left < 0 )) && left=0
  printf '%d\n' "$left"
}

# Tenta comando N vezes com delay de 5s entre tentativas.
# Retorna RC_WARN (não fail) se toda tentativa falhar por erro de rede.
# Uso: _retry 2 cargo audit bin
_retry() {
  local n="$1"; shift
  local attempt out rc last_rc=1
  local _network_re="$NETWORK_TRANSIENT_RE"
  for (( attempt=1; attempt<=n; attempt++ )); do
    out="$("$@" 2>&1)"
    rc=$?
    printf '%s\n' "$out"
    log_raw "$out"
    if (( rc == 0 )); then
      return 0
    fi
    last_rc=$rc
    if (( attempt < n )); then
      log "  Tentativa ${attempt}/${n} falhou (rc=${rc}); aguardando 5s..."
      sleep 5
    fi
  done
  if grep -qiE "$_network_re" <<<"$out"; then
    log "  Todas as ${n} tentativas falharam por erro de rede — marcando como aviso."
    return "$RC_WARN"
  fi
  return "$last_rc"
}

aur_ignore_args() {
  local item
  [[ $FULL_UPGRADE_AUR_IGNORE == *[![:space:]]* ]] || return 0

  for item in $FULL_UPGRADE_AUR_IGNORE; do
    [[ -n "$item" ]] || continue
    printf '%s\n' "--ignore=${item}"
  done
}

# ── Helpers git compartilhados por steps que atualizam plugins clonados ───────
# (plugins Zsh em lib/steps/shell.sh, DMS em steps.d/40-dms.sh, OBS em
# steps.d/85-obs.sh). Os três repetiam o mesmo par fetch/pull e por isso os
# mesmos dois bugs; centralizar aqui é o que impede a terceira cópia divergir.

# Repo com merge/stash-pop pendente tem paths "unmerged" (UU). Nesse estado o git
# recusa fetch/pull/stash, então toda tentativa de update vira fail em TODO run
# seguinte até alguém resolver à mão. Detectar antes é o que quebra esse laço.
git_has_unmerged() {
  [[ -n "$(git -C "$1" ls-files --unmerged 2>/dev/null)" ]]
}

# Fetch que garante história completa.
#
# `fetch --depth=1` num repo com história cria um novo graft point a cada
# execução: a ponta remota fica sem ancestralidade conectada ao HEAD local, então
# `merge-base --is-ancestor HEAD origin/HEAD` é FALSO mesmo sem nenhum commit
# local. Observado em máquina real: `pull --ff-only` nunca conseguia fast-forward
# e todo update caía no caminho de "divergência" (stash + reset --hard), que por
# sua vez podia conflitar e travar o plugin permanentemente. Repo raso é desraso
# uma única vez; depois o fast-forward volta a ser real. Ecoa stdout+stderr para
# o chamador classificar erro de rede.
# `--prune` não é cosmético: sem ele, um branch apagado no remoto sobrevive para
# sempre como remote-tracking ref local. O step então mede "behind" contra uma
# ref morta, tenta o pull (que falha com "no such ref was fetched"), cai na
# recuperação por reset --hard — e no run seguinte encontra a MESMA ref morta e
# repete tudo. Caso real: homeAssistantMonitor em
# agent/dms-1-5-homeassistant-stability (branch de PR já mergeado e apagado
# upstream) "atualizava" em todo run, para sempre. Prune fecha o laço.
git_fetch_full() {
  local dir="$1" git_dir
  git_dir="$(git -C "$dir" rev-parse --absolute-git-dir 2>/dev/null || true)"
  if [[ -n "$git_dir" && -f "${git_dir}/shallow" ]]; then
    git -C "$dir" fetch --quiet --prune --unshallow origin 2>&1 && return 0
    # --unshallow falha se o remoto não suporta ou se já foi desraso em corrida;
    # cair para fetch completo normal (sem --depth) preserva a correção.
  fi
  git -C "$dir" fetch --quiet --prune origin 2>&1
}

# Classifica a saída de um fetch que falhou como "upstream morto" (permanente).
#
# Existem TRÊS classes de falha de fetch, não duas: transitória (rede caiu →
# warn), permanente do lado do remoto (repo deletado/privado/renomeado, credencial
# revogada → pendência do usuário) e falha operacional real (→ fail). Sem esta
# terceira classe, um clone órfão apontando para um repo apagado no GitHub fazia
# o step falhar em TODO run, indefinidamente, sem nenhuma ação possível pelo
# próprio full-upgrade — exatamente o laço que o contrato de RC existe para evitar.
git_remote_gone() {
  grep -qiE "$GIT_REMOTE_GONE_RE" <<<"${1-}"
}

# Fast-forward determinístico, imune à config global do usuário.
#
# `git pull --ff-only` NÃO é determinístico: com `pull.rebase=true` ele vira
# rebase e, com `rebase.autostash=true` (combo comum em dotfiles), guarda as
# mudanças locais, rebaseia e tenta reaplicar. Se a reaplicação conflita, o git
# deixa marcadores de conflito no working tree e ainda assim SAI COM 0 — o step
# reportaria "atualizado" com o plugin quebrado (um .qml/.zsh com marcadores não
# parseia) e o repo travado para todos os updates seguintes. Forçar merge sem
# autostash mantém o contrato: ou fast-forward limpo, ou falha — e aí o caminho
# controlado de stash/reset do chamador assume.
git_pull_ff_only() {
  git -C "$1" \
    -c pull.rebase=false -c rebase.autostash=false -c merge.autostash=false \
    pull --ff-only --quiet origin 2>>"${LOG_FILE:-/dev/null}"
}

# Ref que um repo de plugin deve acompanhar: o upstream do branch em checkout
# (branch.<name>.remote/merge) quando configurado, senão o HEAD do origin.
# Medir "behind" — e puxar — contra esta ref, em vez de sempre contra
# origin/HEAD, evita anunciar "9 commits atrás" para um repo deliberadamente
# mantido num branch próprio já sincronizado com o seu upstream (forks de
# monorepos DMS são o caso real: o branch relevante não é o default do origin).
#
# A ref do upstream precisa EXISTIR de fato: com `fetch --prune`, um branch
# apagado no remoto some das remote-tracking refs, mas branch.<name>.merge
# continua na config apontando para o fantasma. Sem verificar, o "behind" era
# medido contra uma ref inexistente (rev-list falha → 0) e o plugin ficava
# congelado, sem nunca mais atualizar e sem nenhum aviso. Cair para origin/HEAD
# nesse caso é o que devolve o repo ao branch vivo.
git_tracking_ref() {
  local ref
  ref="$(git -C "$1" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || true)"
  if [[ -n "$ref" && "$ref" != "@{u}" ]] && \
     git -C "$1" rev-parse --verify --quiet "${ref}^{commit}" >/dev/null 2>&1; then
    printf '%s' "$ref"
    return 0
  fi
  ref="$(git -C "$1" symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null || echo "origin/HEAD")"
  printf '%s' "${ref#refs/remotes/}"
}

# Recuperação de divergência para repos de plugins/monorepos atualizados pelos
# steps (DMS, Zsh, OBS): o pull --ff-only falhou — o branch local divergiu do
# remoto (commits locais não-fast-forward, tipicamente um HEAD deixado num
# branch de PR depois mergeado upstream, ou um branch sem upstream configurado,
# onde o próprio `git pull origin` recusa por não saber o que mergear).
# Auto-recuperação: stash INCONDICIONAL (no-op em tree limpo) -> reset --hard
# para o HEAD do origin -> pop se algo foi guardado. O stash incondicional
# elimina a janela TOCTOU entre "checar se há mudanças" e "agir": o que
# existir no momento do stash é exatamente o que será restaurado.
#
# Centralizada aqui porque DMS (plugins E monorepos de .repos/) repetia este
# fluxo em duas cópias que já divergiram uma vez — o loop de monorepos não tinha
# recuperação nenhuma e transformava divergência em fail duro do step.
#
# Imprime no stdout "<status> <remote_ref>", onde status é:
#   clean    — nada estava sujo; repo realinhado ao HEAD do origin
#   restored — mudanças locais realinhadas e restauradas por cima
#   conflict — o pop conflitou; árvore restaurada ao upstream (funcional) e as
#             mudanças do usuário seguem intactas no stash (o git preserva a
#             entrada quando o pop conflita)
# Retorna 0 nos quatro casos; 1 apenas em falha operacional (stash/reset falhou).
#
# Arquivos não rastreados sozinhos não contam como trabalho em andamento: o
# stash --include-untracked os devolve intactos (status restored).
#   local    — trabalho em andamento (arquivos rastreados modificados ou commits
#             que não existem em nenhum remote): NADA foi alterado. Um clone
#             que o usuário está desenvolvendo não pode ser realinhado: o
#             reset --hard movia a branch de trabalho para o upstream e tirava
#             as edições da árvore no meio da sessão (visto num plugin DMS em
#             desenvolvimento, numa branch de feature com 11 arquivos editados).
git_recover_plugin_repo() {
  local dir="$1" label="$2" remote_ref stash_before stash_after status
  remote_ref="$(git -C "$dir" symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null || echo "origin/HEAD")"
  remote_ref="${remote_ref#refs/remotes/}"

  if git_has_local_work "$dir"; then
    printf 'local %s\n' "$remote_ref"
    return 0
  fi

  stash_before="$(git -C "$dir" rev-parse -q --verify refs/stash 2>/dev/null || true)"
  if ! git -C "$dir" stash push --quiet --include-untracked \
       -m "full-upgrade: auto-stash ${label}" 2>>"${LOG_FILE:-/dev/null}"; then
    return 1
  fi
  stash_after="$(git -C "$dir" rev-parse -q --verify refs/stash 2>/dev/null || true)"

  if ! git -C "$dir" reset --hard --quiet "$remote_ref" 2>>"${LOG_FILE:-/dev/null}"; then
    # pop com stdout redirecionado: em conflito o git imprime "The stash entry
    # is kept..." no STDOUT, e este helper só pode emitir "<status> <ref>".
    if [[ "$stash_after" != "$stash_before" ]]; then
      git -C "$dir" stash pop --quiet >>"${LOG_FILE:-/dev/null}" 2>&1 || true
    fi
    return 1
  fi

  if [[ "$stash_after" == "$stash_before" ]]; then
    status="clean"
  elif git -C "$dir" stash pop --quiet >>"${LOG_FILE:-/dev/null}" 2>&1; then
    status="restored"
  else
    # O pop conflitado deixa marcadores de conflito no working tree. Num plugin
    # QML isso não é só sujeira: o arquivo não parseia e o plugin quebra em
    # runtime, além de travar todos os updates futuros deste repo. Como o git
    # preserva a entrada do stash quando o pop conflita, dá para restaurar a
    # árvore para o upstream (plugin funcional) sem perder nada.
    git -C "$dir" checkout -f HEAD -- . 2>>"${LOG_FILE:-/dev/null}" || true
    git -C "$dir" reset --quiet HEAD -- . 2>>"${LOG_FILE:-/dev/null}" || true
    status="conflict"
  fi
  printf '%s %s\n' "$status" "$remote_ref"
  return 0
}

# Verdadeiro se o clone tem trabalho do usuário que um realinhamento ao upstream
# destruiria ou esconderia: arquivos rastreados modificados (staged ou não) ou
# commits do HEAD que não estão em nenhum ref remoto. Branch de PR já mergeada
# upstream tem os commits em origin/* e continua recuperável.
git_has_local_work() {
  local dir="$1" ahead
  [[ -n "$(git -C "$dir" status --porcelain --untracked-files=no 2>/dev/null)" ]] && return 0
  ahead="$(git -C "$dir" rev-list --count HEAD --not --remotes 2>/dev/null || echo 0)"
  ((ahead > 0))
}

# Caminho do sidecar com os pacotes AUR que falharam build()/download NESTE run.
# Steps rodam em subshell (veja run_step), então estado global não propaga entre
# eles — arquivo por RUN_ID é o idioma do projeto para estado cross-step
# (mesma forma de .aur-out-of-date e .pacfiles-todo). A rotação em lib/json.sh é
# agnóstica de extensão, então este artefato é limpo junto com o resto do run.
aur_build_failed_file() {
  printf '%s/full-upgrade-%s.aur-build-failed' \
    "${LOG_DIR:-${XDG_CACHE_HOME:-${HOME}/.cache}/system-upgrade}" "${RUN_ID:-unknown}"
}

# Marcador de que o upgrade dos repositórios oficiais concluiu NESTE run (escrito
# por update_system_aur e pelo `pacman -Syu` de autofix_final_pending). Com ele, a
# verificação final sabe que a base de sync do sistema reflete este run e pode
# separar "pacote publicado depois do sync" (entra no próximo run) de pendência
# real. Sem ele (--mode doctor, upgrade pulado ou falho), nada muda.
pacman_synced_file() {
  printf '%s/full-upgrade-%s.pacman-synced' \
    "${LOG_DIR:-${XDG_CACHE_HOME:-${HOME}/.cache}/system-upgrade}" "${RUN_ID:-unknown}"
}

pacman_mark_synced() {
  [[ -n "${RUN_ID:-}" ]] || return 0
  : >"$(pacman_synced_file)" 2>/dev/null || true
}

# Extrai pacotes AUR marcados pelo mantenedor como out-of-date da saída de
# helpers (paru/yay). Isso não significa update aplicável; é sinal informativo.
aur_out_of_date_pkgs() {
  sed -nE \
    -e 's/^.*marcado(s)? como desatualizado(s)?:[[:space:]]*//Ip' \
    -e 's/^.*marked (as )?out[- ]of[- ]date:[[:space:]]*//Ip' \
    -e 's/^.*flagged out[- ]of[- ]date:[[:space:]]*//Ip' \
    | tr '[:space:]' '\n' \
    | sed -E 's/^[[:punct:]]+//; s/[[:punct:]]+$//' \
    | grep -E '^[A-Za-z0-9@._+-]+$' \
    | sort -u
}

# ── Parsers puros (sem I/O; testáveis via bats) ────────────────────────────────

# Normaliza uma versão "vX.Y.Z" ou "X.Y.Z[-N-gHASH]" para "X.Y.Z".
normalize_version() {
  local v="$1"
  v="${v#v}"
  v="${v%%-*}"
  printf '%s' "$v"
}

# Compara duas versões semver. Imprime: 0 (iguais), 1 (a > b), 2 (a < b).
version_compare() {
  local a b
  a="$(normalize_version "$1")"
  b="$(normalize_version "$2")"

  [[ "$a" == "$b" ]] && { printf '0'; return 0; }

  local -a pa pb
  IFS='.' read -ra pa <<< "$a"
  IFS='.' read -ra pb <<< "$b"

  local i max=${#pa[@]}
  (( ${#pb[@]} > max )) && max=${#pb[@]}

  for (( i = 0; i < max; i++ )); do
    local na="${pa[i]:-0}" nb="${pb[i]:-0}"
    [[ "$na" =~ ^[0-9]+$ ]] || na=0
    [[ "$nb" =~ ^[0-9]+$ ]] || nb=0
    if (( na > nb )); then printf '1'; return 0; fi
    if (( na < nb )); then printf '2'; return 0; fi
  done
  printf '0'
}

version_is_outdated() {
  [[ "$(version_compare "$1" "$2")" == "2" ]]
}

# Também indenta a saída em 2 espaços: sem isso, a saída de um comando externo
# sai encostada na coluna 0, exatamente como as linhas de status do próprio
# script, e um `→ Syncing…` de um updater qualquer se confunde com um step em
# todo. Com a indentação, coluna 0 pertence só ao full-upgrade.
build_warning_filter() {
  local suppressed=0 line
  while IFS= read -r line; do
    case "$line" in
      *SetuptoolsDeprecationWarning*|*'setup.py install is deprecated'*|*'already initialized constant RDoc::'*)
        ((suppressed++))
        ;;
      '')
        printf '\n'
        ;;
      *)
        printf '  %s\n' "$line"
        ;;
    esac
  done
  if (( suppressed > 0 )); then
    printf '  %s warning(s) de build suprimido(s); veja o log completo.\n' "$suppressed"
  fi
}

# Lê a saída crua do `checkservices` em stdin e emite, uma por linha, apenas as
# units systemd que ele recomenda reiniciar (extraídas de "systemctl restart
# '<unit>'"), deduplicadas. Ignora contadores ("Found: N"), delimitadores
# ("---8<---"), avisos de pacnew e prompts. Saída vazia = nada a reiniciar.
parse_checkservices_units() {
  sed -nE \
    -e "s/^.*systemctl restart '([^']+)'.*$/\1/p" \
    -e "s/^[[:space:]]*'([^']+\.service)'[[:space:]]*$/\1/p" \
    -e 's/^[[:space:]]*([A-Za-z0-9_.@:-]+\.service)[[:space:]]*$/\1/p' \
    | sort -u
}

# Retorna sucesso para units que sustentam o login, a sessão gráfica ou a
# conectividade atual e, portanto, nunca devem ser reiniciadas automaticamente
# durante um upgrade.
# O segundo argumento contém os aliases expostos por
# `systemctl show display-manager.service -p Names --value`; isso cobre display
# managers desconhecidos sem depender somente de uma lista de nomes conhecidos.
#
# O grupo de rede entrou depois de um run real: com NetworkManager e
# wpa_supplicant reiniciados no meio do run, os steps de rede que vêm logo
# depois ficam sem conectividade — o `Doctor: CVEs de pacotes oficiais
# (arch-audit)`, que roda em ~2s, travou até estourar o timeout de 120s. Fora
# isso, derrubar a rede desconecta quem estiver rodando o upgrade por SSH.
# Assim como os display managers, essas units ficam para o logout/reboot.
service_restart_is_session_critical() {
  local unit="${1:-}" display_manager_units="${2:-}" alias

  # Um grupo por braço, sem continuação "\": o kcov não mede padrão quebrado.
  case "$unit" in
    # Sessão gráfica, login e barramento do sistema.
    display-manager.service | greetd.service | gdm.service | gdm3.service) return 0 ;;
    sddm.service | lightdm.service | ly.service | lxdm.service | xdm.service) return 0 ;;
    cosmic-greeter.service | lemurs.service | systemd-logind.service) return 0 ;;
    systemd-user-sessions.service | dbus.service | dbus-broker.service) return 0 ;;
    user@*.service | user-runtime-dir@*.service | getty@*.service) return 0 ;;
    autovt@*.service | serial-getty@*.service) return 0 ;;
    # Runtimes de containers podem interromper jobs e demorar além do orçamento
    # do step. Reinício pertence à janela de manutenção dos workloads.
    docker.service | containerd.service | podman.service) return 0 ;;
    # Rede.
    NetworkManager.service | systemd-networkd.service | systemd-resolved.service) return 0 ;;
    wpa_supplicant.service | iwd.service | connman.service | netctl.service) return 0 ;;
    netctl@*.service | dhcpcd.service | dhcpcd@*.service) return 0 ;;
  esac

  for alias in $display_manager_units; do
    [[ "$unit" == "$alias" ]] && return 0
  done
  return 1
}

# ── Achados externos: avisa só na primeira vez ──────────────────────────────────
# Parte dos warn/todo/fail de um run não tem ação local: CVE numa crate
# vendorizada no binário oficial do rustup, URL quebrada no registro do Mason,
# crash de um app de terceiro, assinatura nova no journal. Reportar o mesmo
# achado em todo run treina o usuário a ignorar o resumo e esconde o achado
# novo no meio dos velhos. Cada step que detecta esse tipo de achado passa as
# chaves atuais por known_findings_filter: as chaves inéditas voltam para o
# step avisar, e todas ficam gravadas na lista do escopo
# ($LOG_DIR/known-findings/<escopo>.tsv, ou KNOWN_FINDINGS_DIR; linhas
# "chave<TAB>epoch da 1ª vez"). Nos runs seguintes o step fecha ok com uma
# nota. Uma chave nova (advisory novo, outro pacote, outra URL) volta a avisar.
#
# Modo replace (padrão): a lista guarda só as chaves atuais, então um achado
# que sumiu e voltou avisa de novo (regressão). Modo merge: a lista só cresce,
# para detectores que enxergam uma janela (journal do run, coredumps
# recentes), em que a ausência num run não prova que o problema acabou.
#
# KNOWN_FINDINGS_POLICY=always devolve todas as chaves sem gravar nada (avisa
# em todo run). Para voltar a ser avisado de um escopo, apague o arquivo.
known_findings_file() {
  printf '%s/%s.tsv' "${KNOWN_FINDINGS_DIR:-${LOG_DIR:-$HOME/.cache/system-upgrade}/known-findings}" "$1"
}

# Puro: chaves de $1 (atuais, uma por linha) ausentes da 1ª coluna de $2
# (conteúdo do arquivo do escopo). Sem repetição, na ordem de $1.
known_findings_new_keys() {
  awk -F'\t' '
    NR == FNR { if ($1 != "") s[$1] = 1; next }
    $0 != "" && !($0 in s) && !(d[$0]++)
  ' <(printf '%s\n' "$2") <(printf '%s\n' "$1")
}

# Puro: novo conteúdo do arquivo do escopo. $1=replace|merge $2=chaves atuais
# $3=conteúdo antigo $4=epoch de agora. Preserva a data da 1ª vez.
known_findings_merge() {
  local mode="$1" cur="$2" old="$3" now="$4"
  awk -F'\t' -v mode="$mode" -v now="$now" '
    NR == FNR { if ($1 != "") { ts[$1] = ($2 ~ /^[0-9]+$/ ? $2 : now); ord[++n] = $1 } next }
    $0 != "" && !($0 in out) { out[$0] = ($0 in ts ? ts[$0] : now); keep[++m] = $0 }
    END {
      if (mode == "merge")
        for (i = 1; i <= n; i++) if (!(ord[i] in out)) { out[ord[i]] = ts[ord[i]]; keep[++m] = ord[i] }
      for (i = 1; i <= m; i++) print keep[i] "\t" out[keep[i]]
    }
  ' <(printf '%s\n' "$3") <(printf '%s\n' "$2") | sort
}

# known_findings_filter <escopo> <chaves atuais> [replace|merge]
# Imprime as chaves ainda não reportadas e grava a lista do escopo. Falha ao
# gravar não esconde nada: a lista antiga fica, e o próximo run avisa de novo.
known_findings_filter() {
  local scope="$1" cur="$2" mode="${3:-replace}" file old="" fresh
  cur="$(printf '%s\n' "$cur" | tr -d '\t' | sed '/^[[:space:]]*$/d' | sort -u)"
  if [[ "${KNOWN_FINDINGS_POLICY:-new}" == always ]]; then
    [[ -n "$cur" ]] && printf '%s\n' "$cur"
    return 0
  fi
  file="$(known_findings_file "$scope")"
  [[ -r "$file" ]] && old="$(<"$file")"
  fresh="$(known_findings_new_keys "$cur" "$old")"
  if mkdir -p -- "${file%/*}" 2>/dev/null &&
    known_findings_merge "$mode" "$cur" "$old" "$(date +%s)" >"${file}.tmp" 2>/dev/null; then
    mv -f -- "${file}.tmp" "$file" 2>/dev/null || rm -f -- "${file}.tmp"
  else
    rm -f -- "${file}.tmp" 2>/dev/null
  fi
  [[ -n "$fresh" ]] && printf '%s\n' "$fresh"
  return 0
}

# Conveniência para os steps: rc 0 quando há chaves e nenhuma é inédita (o
# step fecha ok, com uma nota no log); rc 1 quando alguma é nova ou não há
# chave nenhuma (o step avisa, como antes: na dúvida, avisa). As chaves novas
# ficam em KNOWN_FINDINGS_FRESH para o step listar só elas.
known_findings_all_reported() {
  local scope="$1" keys="$2" mode="${3:-replace}" n
  KNOWN_FINDINGS_FRESH="$(known_findings_filter "$scope" "$keys" "$mode")"
  [[ -n "$keys" && -z "$KNOWN_FINDINGS_FRESH" ]] || return 1
  n="$(grep -c '[^[:space:]]' <<<"$keys" || true)"
  log "  ${n} achado(s) já reportado(s) em run anterior; dependem de correção externa, sem ação local (lista: $(known_findings_file "$scope"))."
  return 0
}

# Units que o usuário saciou explicitamente da auditoria de libs antigas via
# STALE_SERVICES_IGNORE (config; globs permitidos, ex. '*.service'). Caso de uso
# canônico: NetworkManager.service num upgrade rodado por SSH — reiniciar derruba
# a conexão no meio do run, e a unidade fica segurando libs velhas até reboot
# por decisão do usuário, não por pendência esquecida. Sem esta válvula, o
# Doctor e o step de restart reportam TODO eterno para uma unidade que o usuário
# decidiu conscientemente não tocar (service_restart_is_session_critical já a
# protege do reinício; isto além disso a tira da contagem/reporte).
stale_service_is_ignored() {
  local unit="$1" pat
  [[ -n "${STALE_SERVICES_IGNORE:-}" ]] || return 1
  for pat in $STALE_SERVICES_IGNORE; do
    # shellcheck disable=SC2053  # glob matching é intencional (padrões tipo '*.service')
    [[ "$unit" == $pat ]] && return 0
  done
  return 1
}

# Executáveis saciados do Doctor de crash recorrente (coredump) via
# COREDUMP_IGNORE_EXE (config; globs permitidos, ex. 'ffmpeg'). Caso de uso
# canônico: um probe ativo próprio que sonda deliberadamente streams hostis
# (ex.: IPTV) e cujo alvo já derruba o ffmpeg com SIGSEGV/SIGABRT de propósito
# — o processo já roda sob prlimit --core=0 para não gravar coredump, mas o
# systemd-coredump ainda registra a entrada no journal (metadados independem
# de RLIMIT_CORE), então o crash "esperado" continuava virando TODO eterno.
coredump_exe_is_ignored() {
  local exe="$1" pat
  [[ -n "${COREDUMP_IGNORE_EXE:-}" ]] || return 1
  for pat in $COREDUMP_IGNORE_EXE; do
    # shellcheck disable=SC2053  # glob matching é intencional (padrões tipo 'ffmpeg*')
    [[ "$exe" == $pat ]] && return 0
  done
  return 1
}

# Motivo de um step que deixou units críticas sem reiniciar. Nomeia as units:
# "2 unit(s) protegida(s)" não diz ao usuário o que reiniciar, e este texto vira
# também o rodapé "Reboot recomendado: …" do resumo (ver step_todo).
protected_units_reason() {
  (( $# > 0 )) || return 1
  printf '%d unit(s) crítica(s) com libs novas no próximo reboot/logout: %s' "$#" "$*"
}

# Lê a saída crua do `cargo audit bin` em stdin e emite, um por linha, o
# basename de cada binário com vulnerabilidade ("... found in /path/bin/<nome>"),
# deduplicado.
parse_cargo_vuln_bins() {
  grep -oiE 'vulnerabilit(y|ies) found in [^[:space:]]+' \
    | grep -oE '/[^[:space:]]+$' \
    | xargs -r -n1 basename 2>/dev/null \
    | sort -u
}

# Inclui unsound, mesmo quando cargo-audit permite o aviso e retorna zero.
# A linha de resumo identifica o binário; não mistura yanked/unmaintained.
parse_cargo_risk_bins() {
  awk '
    # kcov-excl-start (programa embutido, não é Bash)
    /^Warning:[[:space:]]+unsound/ { unsound=1 }
    tolower($0) ~ /vulnerabilit(y|ies) found in / || (tolower($0) ~ /allowed warnings? found in / && unsound) {
      bin=$NF; sub(/^.*\//, "", bin); print bin
    }
    /found in / { unsound=0 }
  ' | sort -u
  # kcov-excl-stop
}

# Advisories por binário na saída de `cargo audit bin`: uma linha
# "<bin>\t<ID1,ID2,…>" (IDs ordenados, sem repetição). O cargo-audit imprime os
# blocos "ID: RUSTSEC-…" de um binário antes das linhas "… found in <path>"
# dele, então os IDs acumulados até essa linha pertencem àquele binário.
parse_cargo_risk_ids() {
  awk '
    # kcov-excl-start (programa embutido, não é Bash)
    $1 == "ID:" && $2 ~ /^RUSTSEC-/ { pending[$2] = 1; next }
    / found in / {
      bin = $NF; sub(/^.*\//, "", bin)
      for (id in pending) { if (!((bin, id) in seen)) { seen[bin, id] = 1; ids[bin] = ids[bin] "," id } }
      split("", pending)
    }
    END {
      for (bin in ids) {
        n = split(substr(ids[bin], 2), a, ",")
        for (i = 2; i <= n; i++) { v = a[i]; for (j = i - 1; j >= 1 && a[j] > v; j--) a[j + 1] = a[j]; a[j + 1] = v }
        out = a[1]; for (i = 2; i <= n; i++) out = out "," a[i]
        print bin "\t" out
      }
    }
  ' | sort
  # kcov-excl-stop
}

# Chaves dos achados de `cargo audit bin`, uma por linha: "<bin>|<crate>@<versão>|<ID>"
# (ou o tipo do aviso quando o bloco não tem ID, como yanked) e
# "<bin>|relatório incompleto" para binário sem dados do cargo auditable. Alimenta
# known_findings_filter: o mesmo achado só avisa no primeiro run.
parse_cargo_audit_findings() {
  awk '
    # kcov-excl-start (programa embutido, não é Bash)
    function flush() {
      if (crate != "") pend[++np] = crate "@" ver "|" (id != "" ? id : (warn != "" ? warn : "advisory"))
      crate = ""; ver = ""; id = ""; warn = ""
    }
    $1 == "Crate:" { flush(); crate = $2; next }
    $1 == "Version:" { ver = $2; next }
    $1 == "Warning:" { warn = $2; next }
    $1 == "ID:" { id = $2; next }
    /was not built with .cargo auditable./ { b = $2; sub(/^.*\//, "", b); print b "|relatório incompleto"; next }
    / found in / {
      flush(); bin = $NF; sub(/^.*\//, "", bin)
      for (i = 1; i <= np; i++) print bin "|" pend[i]
      np = 0
    }
  ' | sort -u
  # kcov-excl-stop
}

# Classifica um binário cargo: imprime "toolchain" (gerenciado por rustup/pacman,
# NÃO por `cargo install-update`) ou "cargo" (instalado via `cargo install`).
classify_cargo_bin() {
  case "$1" in
    rustup|cargo|rustc|rustfmt|cargo-clippy|clippy-driver|rust-*)
      printf 'toolchain' ;;
    *)
      printf 'cargo' ;;
  esac
}

# Mapeia o basename de um binário de $CARGO_HOME/bin para o crate que o
# instalou, lendo a saída de `cargo install --list` (passada como $2): linhas
# "crate vX.Y.Z:" seguidas dos binários indentados. Um crate pode instalar
# binários com nome diferente do seu (ex.: ripgrep → rg). Saída vazia se o
# binário não pertence a nenhum crate cargo-installed.
cargo_crate_for_bin() {
  local bin="$1" list="$2"
  printf '%s\n' "$list" | awk -v bin="$bin" '
    # kcov-excl-start (programa embutido, não é Bash)
    /^[^[:space:]]/ { crate = $1 }
    /^[[:space:]]/  { name = $0; gsub(/^[[:space:]]+|[[:space:]]+$/, "", name)
                      if (name == bin) { print crate; exit } }
  '
  # kcov-excl-stop
}

# Versão instalada de um crate na saída de `cargo install --list` (linhas
# "crate vX.Y.Z:"). Vazio quando o crate não aparece na lista.
cargo_crate_version() {
  local crate="$1" list="$2"
  printf '%s\n' "$list" | awk -v c="$crate" '
    # kcov-excl-start (programa embutido, não é Bash)
    /^[^[:space:]]/ { if ($1 == c) { v = $2; sub(/^v/, "", v); sub(/:$/, "", v); print v; exit } }
  '
  # kcov-excl-stop
}

# Espaço suficiente? Recebe KiB disponíveis (coluna do `df -k`) e o mínimo em
# GiB. Retorna 0 (suficiente) se avail_kib >= min_gib*1048576, senão 1.
# Aritmética inteira pura — sem I/O, testável. min_gib<=0 sempre suficiente.
space_is_sufficient() {
  local avail_kib="$1" min_gib="$2"
  [[ "$avail_kib" =~ ^[0-9]+$ ]] || return 1
  [[ "$min_gib" =~ ^[0-9]+$ ]] || min_gib=0
  (( min_gib <= 0 )) && return 0
  (( avail_kib >= min_gib * 1048576 ))
}

# KiB disponíveis no filesystem que contém <path>. Emite o inteiro em stdout,
# vazio se não der pra determinar. Isola o I/O do `df` para o step testar a
# lógica via space_is_sufficient.
avail_kib_for_path() {
  local path="$1"
  df -Pk "$path" 2>/dev/null | awk 'NR==2 { print $4 }'
}

# Extrai o primeiro campo (hash hex) de uma linha no formato `sha256sum`
# ("<hash>  <arquivo>"). Aceita também uma linha só com o hash. Normaliza para
# minúsculas. Vazio se não parecer um hash SHA-256 (64 hex). Puro, testável.
parse_sha256_field() {
  local line="$1" hash
  hash="${line%%[[:space:]]*}"   # primeiro token
  hash="${hash,,}"               # minúsculas
  [[ "$hash" =~ ^[0-9a-f]{64}$ ]] || return 1
  printf '%s' "$hash"
}

# Calcula o SHA-256 de um arquivo, abstraindo o utilitário disponível
# (sha256sum no Linux, `shasum -a 256` como fallback). Emite o hash hex
# minúsculo, ou nada (rc≠0) se nenhum utilitário existir / arquivo ausente.
file_sha256() {
  local f="$1"
  [[ -f "$f" ]] || return 1
  local out
  if has sha256sum; then
    out="$(sha256sum -- "$f" 2>/dev/null)"
  elif has shasum; then
    out="$(shasum -a 256 -- "$f" 2>/dev/null)"
  else
    return 1
  fi
  parse_sha256_field "$out"
}

# Verifica que o SHA-256 de <arquivo> bate com <hash_esperado>.
# Retorna 0 se igual, 1 caso contrário (inclui erro de cálculo / hash inválido).
# Comparação case-insensitive. Sem efeitos colaterais além de ler o arquivo.
verify_sha256() {
  local file="$1" expected="$2" actual
  expected="$(parse_sha256_field "$expected" 2>/dev/null)" || return 1
  actual="$(file_sha256 "$file" 2>/dev/null)" || return 1
  [[ "$actual" == "$expected" ]]
}

# Soma todos os contadores *_errs de uma saída de `btrfs device stats` (lida em
# stdin). Emite o total inteiro (0 se nenhum erro). Linhas têm o formato
# "[/dev/x].write_io_errs   0". Puro, testável.
sum_btrfs_dev_errors() {
  awk '
    # kcov-excl-start (programa embutido, não é Bash)
    /_errs/ {
      v = $NF
      if (v ~ /^[0-9]+$/) total += v
    }
    END { print total + 0 }
  '
  # kcov-excl-stop
}

# Converte uma duração estilo systemd ("1min 23.456s", "2min 5s", "45.6s",
# "1h 2min 3s") em segundos inteiros (arredonda pra baixo). Lê o texto de $1.
# Emite o inteiro; 0 se não casar nada. Puro, testável.
systemd_time_to_seconds() {
  local s="$1"
  awk -v str="$s" '
    # kcov-excl-start (programa embutido, não é Bash)
    BEGIN {
      total = 0
      n = split(str, toks, /[[:space:]]+/)
      for (i = 1; i <= n; i++) {
        t = toks[i]
        if (t ~ /h$/)        { sub(/h$/, "", t);   total += t * 3600 }
        else if (t ~ /min$/) { sub(/min$/, "", t); total += t * 60 }
        else if (t ~ /ms$/)  { sub(/ms$/, "", t);  total += t / 1000 }
        else if (t ~ /s$/)   { sub(/s$/, "", t);   total += t }
      }
      printf "%d", total
    }'
  # kcov-excl-stop
}

elapsed() {
  local secs="$1"
  if (( secs >= 60 )); then
    printf '%dm %02ds' $((secs / 60)) $((secs % 60))
  else
    printf '%ds' "$secs"
  fi
}


_step_counter() {
  # número de steps executados, excluindo skips
  local count=0
  local r
  for r in "${STEP_RESULTS[@]}"; do
    [[ "$r" == "ok" || "$r" == "warn" || "$r" == "todo" || "$r" == "fail" ]] && ((count++))
  done
  printf '%d' "$count"
}

_step_skip_requested() {
  local name="$1"
  [[ $FULL_UPGRADE_SKIP != *[![:space:]]* ]] && return 1
  local item
  IFS=',' read -ra _skip_items <<< "$FULL_UPGRADE_SKIP"
  for item in "${_skip_items[@]}"; do
    item="${item#"${item%%[![:space:]]*}"}"  # ltrim
    item="${item%"${item##*[![:space:]]}"}"  # rtrim
    [[ "$item" == "$name" ]] && return 0
  done
  return 1
}

# Puro/testável: entradas de FULL_UPGRADE_SKIP que não correspondem a nenhum
# nome de step do catálogo. Recebe os nomes válidos pela stdin (um por linha)
# e imprime as entradas órfãs (uma por linha, já normalizadas de espaços).
# Motivo: config renomeado/removido no catálogo silenciosamente deixa de pular
# o que o usuário esperava — o aviso de preflight pega isso cedo.
skip_list_unknown_entries() {
  local -A known=()
  local s item
  while IFS= read -r s; do
    [[ -n "$s" ]] && known["$s"]=1
  done
  [[ $FULL_UPGRADE_SKIP == *[![:space:]]* ]] || return 0
  local -a items=()
  IFS=',' read -ra items <<< "$FULL_UPGRADE_SKIP"
  for item in "${items[@]}"; do
    item="${item#"${item%%[![:space:]]*}"}"
    item="${item%"${item##*[![:space:]]}"}"
    [[ -n "$item" ]] || continue
    [[ -n "${known[$item]:-}" ]] || printf '%s\n' "$item"
  done
}

# IDs estáveis para integrações opcionais. Ao contrário de FULL_UPGRADE_SKIP,
# não dependem do texto apresentado ao usuário e sobrevivem a traduções/renomes.
integration_disabled() {
  local id="$1" item
  [[ -n "$id" && $FULL_UPGRADE_DISABLED_INTEGRATIONS == *[![:space:]]* ]] || return 1
  IFS=',' read -ra _disabled_integrations <<< "$FULL_UPGRADE_DISABLED_INTEGRATIONS"
  for item in "${_disabled_integrations[@]}"; do
    item="${item#"${item%%[![:space:]]*}"}"
    item="${item%"${item##*[![:space:]]}"}"
    [[ "$item" == "$id" ]] && return 0
  done
  return 1
}

_ts() {
  # timestamp relativo MM:SS desde início do script
  local secs=$((SECONDS - TOTAL_START))
  printf '%02d:%02d' $((secs / 60)) $((secs % 60))
}

# Largura da coluna de nome p/ alinhar as linhas de status ao vivo. Memoizada:
# derivada do maior nome do catálogo (limitada a [24,50]), igual ao resumo, para
# que as durações/motivos fiquem numa coluna consistente em toda a execução.
STEP_NAME_W=0
_step_name_width() {
  if (( STEP_NAME_W == 0 )); then
    local w=0 n _rest l
    while IFS='|' read -r n _rest; do
      [[ -n "$n" ]] || continue
      l=${#n}; (( l > w )) && w=$l
    done < <(step_catalog)
    (( w > 50 )) && w=50
    (( w < 24 )) && w=24
    STEP_NAME_W=$w
  fi
  printf '%d' "$STEP_NAME_W"
}

_step_display_name() {
  local width
  width="$(_step_name_width)"
  ui_fit "$1" "$width"
}

_log_step_reason() {
  local reason="$1" available shown
  [[ $reason == *[![:space:]]* ]] || return 0
  available=$(( $(ui_width) - 6 ))
  (( available < 12 )) && available=12
  shown="$(ui_truncate "$reason" "$available")"
  log "  ${C_DIM}↳ ${shown}${C_RESET}"
  [[ "$shown" == "$reason" ]] || log_raw "  Motivo completo: ${reason}"
}

# Resolve a categoria de um step pelo catálogo (vazio se não-catalogado).
_category_of() {
  local name="$1" category rest
  IFS='|' read -r category rest < <(catalog_info_for_step "$name")
  printf '%s' "$category"
}

# Imprime um cabeçalho de seção ao vivo quando o grupo do step muda em relação
# ao último impresso. Reaproveita o agrupamento do resumo (summary_group_specs)
# para que a execução fique visualmente dividida nos mesmos blocos do resumo.
_maybe_print_section() {
  local category="$1" group
  group="$(_group_label_for_category "$category")"
  [[ "$group" == "${LAST_SECTION_GROUP}" ]] && return 0
  LAST_SECTION_GROUP="$group"
  LAST_OUTPUT_KIND="section"
  log ""
  log "${C_DIM}$(ui_hr "$HR_LIGHT")${C_RESET}"
  log "${C_BOLD}${C_CYAN}${SYM_ARROW}${SYM_ARROW} ${group}${C_RESET}"
}

step_start() {
  local name="$1"
  local _cat; _cat="$(_category_of "$name")"
  _maybe_print_section "$_cat"
  STEP_NAMES+=("$name")
  STEP_CATEGORIES+=("$_cat")
  # Previsto como skip, mas a dependência apareceu durante o run (instalada por
  # um step anterior): volta a contar no total, senão o contador passa dele.
  if (( ${TOTAL_STEPS:-0} > 0 )) && _step_skip_predicted "$name"; then
    TOTAL_STEPS=$((TOTAL_STEPS + 1))
    PREDICTED_SKIPS="$(grep -vxF -- "$name" <<<"$PREDICTED_SKIPS" || true)"
  fi
  STEP_START=$SECONDS
  STEP_START_ISO="$(date -Is)"
  STEP_REASON=""   # limpa motivo do step anterior; a função do step pode redefinir
  local done_count
  done_count="$(_step_counter)"
  # N = steps já concluídos + 1 (este)
  local step_n=$(( done_count + 1 ))
  local prefix="[${step_n}]"
  if (( ${TOTAL_STEPS:-0} > 0 )); then
    # Alinha o contador pela largura do total: sem isso o prefixo cresce em
    # [9]→[10]→[100] e o nome do step dança de coluna a cada dezena.
    prefix="[$(ui_pad_left "$step_n" "${#TOTAL_STEPS}")/${TOTAL_STEPS}] $(ui_progress "$step_n" "$TOTAL_STEPS")"
  fi
  local available=$(( $(ui_width) - ${#prefix} - 12 ))
  (( available < 12 )) && available=12
  LAST_OUTPUT_KIND="step"
  log ""
  log "${C_BLUE}${C_BOLD}${SYM_ARROW} ${prefix} $(ui_truncate "$name" "$available")${C_RESET}  ${C_DIM}+$(_ts)${C_RESET}"
}

step_ok() {
  local dur=$((SECONDS - STEP_START))
  STEP_RESULTS+=("ok")
  STEP_TIMES+=("$dur")
  STEP_REASONS+=("$STEP_REASON")
  write_step_event_json "${STEP_NAMES[-1]}" "ok" "$dur" "$STEP_LAST_RC" "$STEP_REASON"
  local time_color="$C_DIM"
  (( dur >= 30 )) && time_color="${C_YELLOW}${C_BOLD}"
  log "${C_GREEN}${SYM_OK}${C_RESET} $(_step_display_name "${STEP_NAMES[-1]}") ${time_color}($(elapsed "$dur"))${C_RESET}"
}

step_fail() {
  local dur=$((SECONDS - STEP_START))
  STEP_RESULTS+=("fail")
  STEP_TIMES+=("$dur")
  STEP_REASONS+=("$STEP_REASON")
  HAS_FAIL=1
  write_step_event_json "${STEP_NAMES[-1]}" "fail" "$dur" "$STEP_LAST_RC" "$STEP_REASON"
  log "${C_RED}${SYM_FAIL}${C_RESET} $(_step_display_name "${STEP_NAMES[-1]}") ${C_DIM}($(elapsed "$dur"))${C_RESET}"
  _log_step_reason "$STEP_REASON"
}

step_warn() {
  local dur=$((SECONDS - STEP_START))
  STEP_RESULTS+=("warn")
  STEP_TIMES+=("$dur")
  STEP_REASONS+=("$STEP_REASON")
  write_step_event_json "${STEP_NAMES[-1]}" "warn" "$dur" "$STEP_LAST_RC" "$STEP_REASON"
  log "${C_YELLOW}${SYM_WARN}${C_RESET} $(_step_display_name "${STEP_NAMES[-1]}") ${C_DIM}($(elapsed "$dur"))${C_RESET}"
  _log_step_reason "$STEP_REASON"
}

step_todo() {
  local dur=$((SECONDS - STEP_START))
  STEP_RESULTS+=("todo")
  STEP_TIMES+=("$dur")
  STEP_REASONS+=("$STEP_REASON")
  # Steps cujo TODO só se resolve com reboot alimentam o rodapé do resumo (e,
  # via JSONL, o tray). Units críticas que ficaram sem restart entram aqui: sem
  # isso a pendência viraria um TODO solto, sem dizer que o reboot é a saída.
  # Primeiro a registrar vence — `Doctor: reboot pendente` roda antes e costuma
  # ter o motivo mais forte (kernel novo).
  case "${STEP_NAMES[-1]}" in
    "Doctor: reboot pendente" | "Reiniciar serviços com libs antigas")
      if [[ $REBOOT_RECOMMENDATION != *[![:space:]]* && $STEP_REASON == *[![:space:]]* ]]; then
        REBOOT_RECOMMENDATION="$STEP_REASON"
      fi
      ;;
  esac
  write_step_event_json "${STEP_NAMES[-1]}" "todo" "$dur" "$STEP_LAST_RC" "$STEP_REASON"
  log "${C_CYAN}${SYM_TODO}${C_RESET} $(_step_display_name "${STEP_NAMES[-1]}") ${C_DIM}($(elapsed "$dur"))${C_RESET}"
  _log_step_reason "$STEP_REASON"
}

step_skip() {
  local name="$1"
  local reason="$2"
  local _cat; _cat="$(_category_of "$name")"
  # Tipo do bloco anterior, capturado ANTES do _maybe_print_section (que pode
  # sobrescrever LAST_OUTPUT_KIND com "section").
  local _prev_kind="${LAST_OUTPUT_KIND}"
  if (( ! ${COMPACT_SKIP_OUTPUT:-0} )); then
    _maybe_print_section "$_cat"
    _prev_kind="${LAST_OUTPUT_KIND}"
  fi
  # Skips pedidos e dependências já ausentes no início foram descontados em
  # plan_progress_total; só as ausências descobertas durante o run, não.
  if (( ${TOTAL_STEPS:-0} > 0 )) && ! _step_skip_requested "$name" \
    && ! _step_skip_predicted "$name"; then
    TOTAL_STEPS=$((TOTAL_STEPS - 1))
  fi
  STEP_NAMES+=("$name")
  STEP_CATEGORIES+=("$_cat")
  STEP_RESULTS+=("skip")
  STEP_TIMES+=(0)
  STEP_REASONS+=("$reason")
  STEP_START_ISO="$(date -Is)"
  write_step_event_json "$name" "skip" 0 0 "$reason"
  if (( ${COMPACT_SKIP_OUTPUT:-0} )); then
    log_raw "${SYM_SKIP} ${name} (${reason})"
  else
    # Linha em branco separando o skip do step ACIMA dele: sem ela o skip colava
    # na linha de resultado do step executado e o output virava um bloco
    # ilegível. Só vale quando o bloco anterior foi um step executado — depois de
    # um cabeçalho de seção (que já traz o próprio espaçamento) abriria um buraco
    # duplo, e entre skips consecutivos dobraria a altura de saídas como a do
    # --dry-run, onde todo step vira skip.
    [[ "$_prev_kind" == "step" ]] && log ""
    log "${C_YELLOW}${SYM_SKIP}${C_RESET} $(_step_display_name "$name") ${C_DIM}(${reason})${C_RESET}"
  fi
  LAST_OUTPUT_KIND="skip"
}

run_step() {
  local name="$1"
  shift
  # fail-fast: após o primeiro fail, os steps restantes viram skip sem rodar
  if (( ${RUN_ABORTED:-0} )); then
    step_skip "$name" "abortado por --fail-fast"
    return 0
  fi
  # pular se solicitado via FULL_UPGRADE_SKIP
  if _step_skip_requested "$name"; then
    step_skip "$name" "FULL_UPGRADE_SKIP"
    return 0
  fi
  # dry-run: registrar como skip sem executar
  if (( DRY_RUN )); then
    step_skip "$name" "dry-run"
    return 0
  fi

  # verificar dependências de comando do catálogo
  local _cat_category _cat_tags _cat_effect _cat_timeout _cat_cmd_deps _cat_func _cat_desc
  IFS='|' read -r _cat_category _cat_tags _cat_effect _cat_timeout _cat_cmd_deps _cat_func _cat_desc \
    < <(catalog_info_for_step "$name")

  if [[ -n "$_cat_cmd_deps" ]]; then
    local dep
    IFS=',' read -ra _deps_arr <<< "$_cat_cmd_deps"
    for dep in "${_deps_arr[@]}"; do
      dep="${dep#"${dep%%[![:space:]]*}"}"
      dep="${dep%"${dep##*[![:space:]]}"}"
      if [[ -n "$dep" ]] && ! dep_satisfied "$dep"; then
        step_skip "$name" "cmd-ausente: $dep"
        return 0
      fi
    done
  fi

  step_start "$name"

  # Portão de conectividade (ver network_gate_ready): sem rede, um step marcado
  # com a tag `network` não falharia — ele penduraria até queimar o timeout do
  # catálogo. Aqui ele vira um aviso imediato e legível, em segundos.
  if [[ ",${_cat_tags}," == *,network,* ]] && ! network_gate_ready; then
    if (( ${NETWORK_GATE_WAITED:-0} > 0 )); then
      STEP_REASON="sem conectividade (aguardou ${NETWORK_GATE_WAITED}s)"
    else
      STEP_REASON="sem conectividade (rede ainda fora; espera já feita em step anterior)"
    fi
    STEP_LAST_RC="$RC_WARN"
    step_warn
    return 0
  fi

  if (( VERBOSE )); then
    log "${C_DIM}  [verbose] func: ${_cat_func:-$2} | args: $*${C_RESET}"
  fi

  local rc
  local _to="${_cat_timeout:-0}"
  # Prazo do step visível para a função (ver step_time_left): um step que
  # tenta duas vezes precisa saber quanto do limite do catálogo ainda sobra.
  STEP_DEADLINE=0
  if [[ "$_to" == "0" || -z "$_to" ]]; then
    "$@"
    rc=$?
  else
    # timeout de função Bash: roda a função em subshell + poll de liveness.
    # Sem `wait -n` com PIDs (exige Bash 5.1) e sem race entre função e
    # sentinela: o veredito de timeout vem de kill -0, não do rc reaped.
    # IMPORTANTE: por rodar em subshell, estado global setado pela função
    # (exceto STEP_REASON, capturado via arquivo) NÃO propaga ao pai. Steps
    # que mutam estado do processo (flock, keepalive) usam timeout=0.
    local _reason_file
    _reason_file="$(mktemp 2>/dev/null || printf '')"
    STEP_DEADLINE=$(( SECONDS + _to ))
    ( "$@"; _rc=$?; [[ -n "$_reason_file" && -n "$STEP_REASON" ]] && printf '%s' "$STEP_REASON" > "$_reason_file"; exit "$_rc" ) &
    local _bg_pid=$!
    local _deadline=$STEP_DEADLINE
    local _timed_out=0
    while kill -0 "$_bg_pid" 2>/dev/null; do
      if (( SECONDS >= _deadline )); then
        _timed_out=1
        break
      fi
      sleep 0.25
    done

    if (( _timed_out )); then
      # Matar a árvore inteira: matar só o subshell deixaria os netos
      # (paru, npm, nvim...) órfãos rodando em paralelo com os próximos steps.
      _kill_tree "$_bg_pid" TERM
      local _grace_deadline=$(( SECONDS + 5 ))
      while kill -0 "$_bg_pid" 2>/dev/null && (( SECONDS < _grace_deadline )); do
        sleep 0.25
      done
      _kill_tree "$_bg_pid" KILL
      wait "$_bg_pid" 2>/dev/null
      rc=124
      # pacman morto deixa db.lck e derrubaria os próximos steps de pacote.
      if [[ ",${_cat_tags}," == *",pacman,"* ]] && declare -F pacman_release_stale_lock >/dev/null; then
        pacman_release_stale_lock
      fi
    else
      wait "$_bg_pid" 2>/dev/null
      rc=$?
    fi

    # Recupera o motivo definido dentro do subshell (se houver).
    if [[ -n "$_reason_file" && -s "$_reason_file" ]]; then
      STEP_REASON="$(cat "$_reason_file" 2>/dev/null)"
    fi
    [[ -n "$_reason_file" ]] && rm -f "$_reason_file"

    if (( _timed_out )); then
      # Fecha pelo mesmo caminho dos demais warns: antes esta linha imprimia um
      # "[warn] nome (timeout Ns excedido)" solto, com formato e símbolo
      # diferentes de todo o resto do TUI. O motivo em PT-BR também diz qual é
      # o limite, que é o botão que o usuário tem para mexer (catálogo).
      STEP_LAST_RC=$rc
      STEP_REASON="tempo esgotado: limite de ${_to}s do catálogo"
      step_warn
      return 0
    fi
  fi

  STEP_LAST_RC=$rc
  case "$rc" in
    0) step_ok ;;
    "$RC_WARN") step_warn ;;
    "$RC_TODO") step_todo ;;
    *)
      step_fail
      # Sob --fail-fast, marca o run como abortado: o gate no topo de run_step
      # transforma todos os steps seguintes em skip "abortado por --fail-fast".
      (( ${FAIL_FAST:-0} )) && RUN_ABORTED=1
      ;;
  esac
  return 0
}


# L3 — captura a lista de pacotes instalados (nome versão) ordenada em $1, para
# o diff "o que mudou" no resumo. No-op sob --dry-run ou sem pacman.
capture_installed_pkgs() {
  local out="$1"
  [[ -n "$out" ]] || return 0
  (( DRY_RUN )) && return 0
  has pacman || return 0
  pacman -Q 2>/dev/null | sort > "$out" 2>/dev/null || true
}

# L3 — diff puro entre dois snapshots de `pacman -Q` (nome versão por linha).
# Emite, uma por linha: "U nome velha nova" (atualizado), "I nome versão"
# (instalado), "R nome versão" (removido). rc 1 se algum arquivo não é legível.
pkg_diff() {
  local before="$1" after="$2"
  [[ -r "$before" && -r "$after" ]] || return 1
  awk '
    # kcov-excl-start (programa embutido, não é Bash)
    # `segundo` vira 1 entre os dois arquivos (atribuição na lista de args).
    # FNR == NR falhava com o "antes" vazio (todo pacote saía como removido) e
    # FILENAME == ARGV[1] falharia com os dois caminhos iguais.
    !segundo { b[$1] = $2; next }
    {
      a[$1] = $2
      if ($1 in b) { if (b[$1] != $2) print "U " $1 " " b[$1] " " $2 }
      else print "I " $1 " " $2
    }
    END { for (n in b) if (!(n in a)) print "R " n " " b[n] }
  ' "$before" segundo=1 "$after" | sort -k2
  # kcov-excl-stop
}
