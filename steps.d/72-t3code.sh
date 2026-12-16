#!/usr/bin/env bash
# steps.d/t3code — integração T3 Code: app desktop (pacote do AUR) e serviço em
# segundo plano (`t3 service`). Roda por presença; inofensivo sem o T3 Code.
#
# São duas instalações independentes, e atualizar uma não atualiza a outra:
#   - App desktop: pacote `t3code-nightly-bin` (AUR, canal nightly),
#     `t3code-bin` (AUR, canal estável) ou `t3code-bin` reconstruído localmente
#     sobre uma nightly (pkgver com "nightly"). Os dois primeiros o step de
#     pacotes do sistema já atualiza; aqui só conferimos. O terceiro nenhum
#     helper do AUR atualiza (o AUR só publica a estável), então o step
#     reconstrói o pacote com a receita do AUR apontada para a nightly.
#   - Serviço: cópia própria em $T3CODE_SERVICE_HOME/runtime/versions, trocada
#     por `t3 update`. Reiniciar o serviço derruba turnos de agentes, terminais
#     e clientes remotos — e o próprio full-upgrade quando ele roda dentro de um
#     agente do T3. Sem `--yes` e fora de um terminal, o `t3 update` baixa e
#     valida a versão nova mas mantém o serviço na atual ("Not a terminal, so
#     the service keeps running its current version"); é assim que o step adia
#     o reinício quando ele não é seguro.
# shellcheck shell=bash
# shellcheck disable=SC2034  # STEP_REASON é global cross-module (lida em core.sh)

T3CODE_REPO="${T3CODE_REPO:-pingdotgg/t3code}"
T3CODE_AUR_RECIPE_URL="${T3CODE_AUR_RECIPE_URL:-https://aur.archlinux.org/t3code-bin.git}"
T3CODE_SERVICE_UNIT="${T3CODE_SERVICE_UNIT:-t3code.service}"
T3CODE_AGENTS_SLICE="${T3CODE_AGENTS_SLICE:-app-t3code-agents.slice}"

# ── Helpers puros ─────────────────────────────────────────────────────────────

# Versão do T3 Code em forma só numérica e comparável. Aceita tag
# (v0.1.17-nightly.20261214.6183), versão do upstream e pkgver de pacote
# (0.1.17.nightly.20261214.6183-1, 0.1.17_nightly.20261214.6183-1, 1:0.1.16-2).
# Sem isto o normalize_version do core corta tudo depois do primeiro '-' e duas
# nightlies diferentes da mesma base compararam iguais.
t3code_version_norm() {
  local v="${1#v}"
  [[ "$v" =~ ^[0-9]+: ]] && v="${v#*:}"
  # pkgrel de pacote: o último '-' seguido só de dígitos. No upstream o '-'
  # vem antes de "nightly."/"preview.", então nunca casa aqui.
  [[ "$v" =~ ^(.+)-[0-9]+$ ]] && v="${BASH_REMATCH[1]}"
  v="${v//-nightly./.}"; v="${v//_nightly./.}"; v="${v//.nightly./.}"
  v="${v//-preview./.}"; v="${v//_preview./.}"; v="${v//.preview./.}"
  printf '%s' "$v"
}

# rc 0 se a versão $1 é mais antiga que $2 (ambas normalizadas acima).
t3code_is_outdated() {
  [[ -n "$1" && -n "$2" ]] || return 1
  version_is_outdated "$(t3code_version_norm "$1")" "$(t3code_version_norm "$2")"
}

# rc 0 se a versão é de um canal de pré-lançamento (nightly/preview).
t3code_is_nightly() { [[ "$1" == *nightly* ]]; }

# Canal efetivo: T3CODE_CHANNEL explícito, ou o canal das versões instaladas
# ($@: versões do app e do serviço). Qualquer nightly instalada => nightly.
t3code_resolve_channel() {
  local configured="${T3CODE_CHANNEL:-auto}" v
  case "$configured" in
    nightly | stable | preview) printf '%s' "$configured"; return 0 ;;
  esac
  for v in "$@"; do
    [[ "$v" == *preview* ]] && { printf 'preview'; return 0; }
    t3code_is_nightly "$v" && { printf 'nightly'; return 0; }
  done
  printf 'stable'
}

# Tag da release mais nova do canal $2 na lista de releases (JSON do endpoint
# /releases, mais nova primeiro) recebida no stdin. Ignora rascunhos.
t3code_pick_release_tag() {
  local channel="$1"
  jq -r --arg ch "$channel" '
    [ .[] | select(.draft | not)
      | select(
          if $ch == "nightly" then (.tag_name | test("nightly"))
          elif $ch == "preview" then (.tag_name | test("preview"))
          else ((.tag_name | test("nightly|preview") | not) and (.prerelease | not))
          end) ][0].tag_name // empty' 2>/dev/null
}

# Asset AppImage e sha256 da release $1 (tag) para a arquitetura $2 (uname -m),
# com a lista de releases no stdin. Saída: "<asset> <sha256>". A partir da
# nightly 20261115 o upstream publica o AppImage sem versão no nome
# (T3-Code-Nightly-x86_64.AppImage); as anteriores usavam
# T3-Code-<versão>-x86_64. Aceita os dois e os da estável, nessa ordem.
t3code_release_asset() {
  local tag="$1" arch="${2:-x86_64}" version suffix
  version="${tag#v}"
  case "$arch" in
    x86_64) suffix=x86_64 ;;
    aarch64 | arm64) suffix=arm64 ;;
    *) return 1 ;;
  esac
  jq -r --arg tag "$tag" --arg a1 "T3-Code-${version}-${suffix}.AppImage" \
    --arg a2 "T3-Code-Nightly-${suffix}.AppImage" --arg a3 "T3-Code-${suffix}.AppImage" '
    (.[] | select(.tag_name == $tag) | .assets) as $assets
    | [$a1, $a2, $a3][] as $want
    | $assets[] | select(.name == $want)
    | select((.digest // "") | test("^sha256:[0-9a-f]{64}$"))
    | "\(.name) \(.digest | sub("^sha256:"; ""))"' 2>/dev/null | head -n1 | grep .
}

# Aponta a receita do AUR `t3code-bin` (PKGBUILD em $1) para a release $2
# (versão do upstream, sem o v), asset $3 e sha256 $4, na arquitetura $5.
# O pkgver vira a versão com pontos (o makepkg recusa '-' no pkgver); o
# download usa a tag original. O sha256 do LICENSE da receita é o da estável,
# por isso vira SKIP. rc 1 = formato do PKGBUILD não reconhecido (o checksum
# não entrou): falha clara em vez de um download que o makepkg recusaria.
t3code_patch_pkgbuild() {
  local file="$1" version="$2" asset="$3" checksum="$4" arch="${5:-x86_64}"
  local pkgver="${version//-/.}"
  [[ -f "$file" && -n "$version" && -n "$asset" && "$checksum" =~ ^[0-9a-f]{64}$ ]] || return 1
  [[ "$arch" == arm64 ]] && arch=aarch64
  grep -q "^source_${arch}=" "$file" || return 1
  # shellcheck disable=SC2016  # ${pkgver}/${_asset} são texto do PKGBUILD, não do shell
  sed -i \
    -e "s/^pkgver=.*/pkgver=${pkgver}/" \
    -e "s/^pkgrel=.*/pkgrel=1\n_upstream_version='${version}'\n_asset='${asset}'/" \
    -e 's/v\${pkgver}/v${_upstream_version}/g' \
    -e "/^source_${arch}=/s|/\\\$_asset_${arch}\")|/\${_asset}\")|" \
    -e "s/^sha256sums_${arch}=('[0-9a-f]\{64\}')/sha256sums_${arch}=('${checksum}')/" \
    -e "s/^sha256sums=('[0-9a-f]\{64\}')\( *#.*\)\?$/sha256sums=('SKIP') # LICENSE da tag do canal/" \
    "$file" || return 1
  # shellcheck disable=SC2016
  grep -q "^sha256sums_${arch}=('${checksum}')" "$file" \
    && grep -q '/\${_asset}")' "$file" \
    && grep -q "^_upstream_version='${version}'" "$file"
}

# Classifica a saída do `t3 update`: current (nada a fazer), staged (versão
# nova baixada, serviço ainda na anterior), updated (trocou) ou unknown.
t3code_update_state() {
  local out="$1"
  if [[ "$out" == *"keeps running its current version"* || "$out" == *"still running the version before"* ]] \
    && [[ "$out" != *"Restarted the T3 Code service"* ]]; then
    printf 'staged'
  elif [[ "$out" == *"already on "* ]]; then
    printf 'current'
  elif [[ "$out" == *"Restarted the T3 Code service"* || "$out" == *"Updating"* || "$out" == *"Switching T3 Code"* ]]; then
    printf 'updated'
  else
    printf 'unknown'
  fi
}

# Junta dois rc do contrato num só, mantendo o mais grave: fail > todo > warn > ok.
t3code_rc_severity() {
  case "$1" in
    0) printf 0 ;;
    "$RC_WARN") printf 1 ;;
    "$RC_TODO") printf 2 ;;
    *) printf 3 ;;
  esac
}

t3code_merge_rc() {
  if (( $(t3code_rc_severity "$2") > $(t3code_rc_severity "$1") )); then
    printf '%s' "$2"
  else
    printf '%s' "$1"
  fi
}

# ── Leitura do estado da máquina ──────────────────────────────────────────────

t3code_service_home() { printf '%s' "${T3CODE_SERVICE_HOME:-$HOME/.t3}"; }

# Pacote do app desktop instalado: "<nome> <versão>". rc 1 = nenhum.
t3code_desktop_package() {
  local pkg ver
  for pkg in t3code-nightly-bin t3code-bin; do
    ver="$(pacman -Q "$pkg" 2>/dev/null | awk '{print $2}')"
    [[ -n "$ver" ]] && { printf '%s %s\n' "$pkg" "$ver"; return 0; }
  done
  return 1
}

# CLI `t3`: T3CODE_BIN, o wrapper do serviço ($T3CODE_SERVICE_HOME/bin/t3) ou o
# do PATH. -x em cada um: ~/.local/bin/t3 pode ser symlink quebrado para um
# home que já não existe.
t3code_cli() {
  local candidate home
  home="$(t3code_service_home)"
  for candidate in "${T3CODE_BIN:-}" "${home}/bin/t3" "$(type -P t3 2>/dev/null || true)"; do
    [[ -n "$candidate" && -x "$candidate" ]] && { printf '%s' "$candidate"; return 0; }
  done
  return 1
}

# Versão ativa do serviço (service-state.json do T3). rc 1 = sem serviço.
t3code_service_version() {
  local state v
  state="$(t3code_service_home)/runtime/service-state.json"
  [[ -r "$state" ]] || return 1
  v="$(jq -r '.activeVersion // empty' "$state" 2>/dev/null)"
  [[ -n "$v" ]] || return 1
  printf '%s' "$v"
}

t3code_service_installed() {
  t3code_service_version >/dev/null && systemctl --user cat "$T3CODE_SERVICE_UNIT" >/dev/null 2>&1
}

# Processos vivos nas sessões de agentes do T3 (a slice fica ativa mesmo vazia,
# então conta tarefas de verdade).
t3code_agent_tasks() {
  local n
  n="$(systemctl --user show -P TasksCurrent "$T3CODE_AGENTS_SLICE" 2>/dev/null)"
  [[ "$n" =~ ^[0-9]+$ ]] || n=0
  printf '%s' "$n"
}

# rc 0 se este processo roda dentro do serviço do T3 ou de um agente dele:
# reiniciar o serviço mataria o próprio run.
t3code_run_inside_t3() {
  local cg
  cg="$(cat "${T3CODE_CGROUP_FILE:-/proc/${BASHPID:-$$}/cgroup}" 2>/dev/null)"
  [[ "$cg" == *"/${T3CODE_SERVICE_UNIT}"* || "$cg" == *"/app-t3code"* ]]
}

# Lista de releases do upstream (JSON). rc != 0 = API indisponível.
t3code_fetch_releases() {
  github_api_get "https://api.github.com/repos/${T3CODE_REPO}/releases?per_page=30"
}

# ── App desktop ───────────────────────────────────────────────────────────────

# Reconstrói o pacote t3code-bin com a receita do AUR apontada para a release
# $1 (tag), usando a lista de releases em $2. rc no contrato.
_t3code_rebuild_desktop() {
  local tag="$1" releases="$2" version pkgver arch asset checksum workdir pkgfile out rc
  version="${tag#v}"
  pkgver="${version//-/.}"
  arch="$(uname -m)"
  read -r asset checksum < <(t3code_release_asset "$tag" "$arch" <<<"$releases") || {
    STEP_REASON="T3 Code ${tag}: sem AppImage ${arch} com sha256 na release"
    log "  ${STEP_REASON}."
    return "$RC_WARN"
  }
  if ! (( ${SUDO_READY:-0} )); then
    STEP_REASON="app T3 Code ${tag} disponível; sudo indisponível para instalar o pacote"
    log "  ${STEP_REASON}."
    return "$RC_TODO"
  fi
  if ! has makepkg || ! has git; then
    STEP_REASON="app T3 Code ${tag} disponível; reconstruir o t3code-bin exige makepkg e git"
    log "  ${STEP_REASON}."
    return "$RC_TODO"
  fi

  workdir="$(mktemp -d "${TMPDIR:-/tmp}/full-upgrade-t3code.XXXXXX")" || return 1
  log "  Reconstruindo t3code-bin ${pkgver} (asset ${asset}) com a receita do AUR…"
  out="$(_retry 2 git clone --quiet --depth 1 "$T3CODE_AUR_RECIPE_URL" "${workdir}/recipe")"
  rc=$?
  if (( rc != 0 )); then
    rm -rf -- "$workdir"
    STEP_REASON="receita do AUR t3code-bin indisponível (git clone rc=${rc})"
    log "  ${STEP_REASON}."
    return "$RC_WARN"
  fi
  log_raw "$out"
  if ! t3code_patch_pkgbuild "${workdir}/recipe/PKGBUILD" "$version" "$asset" "$checksum" "$arch"; then
    rm -rf -- "$workdir"
    STEP_REASON="formato do PKGBUILD do t3code-bin não reconhecido; atualize o app T3 Code manualmente ou migre para t3code-nightly-bin"
    log "  ${STEP_REASON}."
    return "$RC_TODO"
  fi

  out="$(cd "${workdir}/recipe" && makepkg --force --noconfirm --cleanbuild 2>&1)"
  rc=$?
  log_raw "$out"
  printf '%s\n' "$out" | grep -E '^==> (ERRO|ERROR|Compilação concluída|Finished making)' | log_out
  if (( rc != 0 )); then
    rm -rf -- "$workdir"
    if grep -qiE "$NETWORK_TRANSIENT_RE" <<<"$out"; then
      STEP_REASON="download do app T3 Code ${tag} falhou (rede)"
      log "  ${STEP_REASON}."
      return "$RC_WARN"
    fi
    STEP_REASON="makepkg do t3code-bin ${pkgver} falhou (rc=${rc})"
    log "  ${STEP_REASON}."
    return 1
  fi
  pkgfile="$(find "${workdir}/recipe" -maxdepth 1 -type f -name "t3code-bin-${pkgver}-*.pkg.tar.*" ! -name '*.sig' -print -quit)"
  if [[ -z "$pkgfile" ]]; then
    rm -rf -- "$workdir"
    STEP_REASON="makepkg não gerou t3code-bin-${pkgver}"
    log "  ${STEP_REASON}."
    return 1
  fi
  if pacman_db_is_locked; then
    rm -rf -- "$workdir"
    STEP_REASON="base do pacman bloqueada (db.lck); app T3 Code ${tag} não instalado"
    log "  ${STEP_REASON}."
    return "$RC_WARN"
  fi
  out="$(sudo -n pacman -U --noconfirm -- "$pkgfile" 2>&1)"
  rc=$?
  log_raw "$out"
  rm -rf -- "$workdir"
  if (( rc != 0 )); then
    STEP_REASON="pacman -U do t3code-bin ${pkgver} falhou (rc=${rc})"
    log "  ${STEP_REASON}."
    return 1
  fi
  log "  App desktop: t3code-bin → ${pkgver}."
  return 0
}

# Confere (pacote do AUR) ou atualiza (t3code-bin reconstruído) o app desktop.
# $1 = canal, $2 = lista de releases (vazia = API indisponível).
_t3code_update_desktop() {
  local channel="$1" releases="$2" pkg ver latest
  if ! read -r pkg ver < <(t3code_desktop_package); then
    log "  App desktop: nenhum pacote t3code-nightly-bin/t3code-bin instalado; nada a fazer."
    return 0
  fi
  log "  App desktop: ${pkg} ${ver}."

  if [[ -z "$releases" ]]; then
    log "  App desktop: lista de releases indisponível; conferência pulada."
    return 0
  fi

  if [[ "$pkg" == t3code-bin ]] && ! t3code_is_nightly "$ver"; then
    # Estável do AUR: quem atualiza é o step de pacotes do sistema.
    latest="$(t3code_pick_release_tag stable <<<"$releases")"
    if [[ -n "$latest" ]] && t3code_is_outdated "$ver" "$latest"; then
      log "  App desktop: release estável ${latest}; o AUR ainda não publicou (o próximo run pega)."
    fi
    [[ "$channel" != stable ]] && log "  App desktop segue o canal estável do AUR; o serviço segue o canal ${channel}."
    return 0
  fi

  latest="$(t3code_pick_release_tag "$( [[ "$ver" == *preview* ]] && echo preview || echo nightly)" <<<"$releases")"
  if [[ -z "$latest" ]]; then
    log "  App desktop: nenhuma nightly publicada na lista de releases."
    return 0
  fi
  if ! t3code_is_outdated "$ver" "$latest"; then
    log "  App desktop já na mais recente (${latest#v})."
    return 0
  fi

  if [[ "$pkg" == t3code-nightly-bin ]]; then
    log "  App desktop: nightly ${latest#v} publicada; o AUR (t3code-nightly-bin) ainda não acompanhou — o próximo run pega."
    return 0
  fi

  # t3code-bin reconstruído sobre nightly: nenhum helper do AUR o atualiza.
  if ! (( ${T3CODE_DESKTOP_REBUILD:-1} )); then
    STEP_REASON="app T3 Code ${ver} → ${latest#v} disponível (T3CODE_DESKTOP_REBUILD=0)"
    log "  ${STEP_REASON}."
    return "$RC_TODO"
  fi
  _t3code_rebuild_desktop "$latest" "$releases"
}

# ── Serviço ───────────────────────────────────────────────────────────────────

# Atualiza o serviço com `t3 update`. $1 = canal. rc no contrato.
_t3code_update_service() {
  local channel="$1" cli before after out rc state policy restart=1 why="" agents home
  if ! t3code_service_installed; then
    log "  Serviço em segundo plano: não instalado (${T3CODE_SERVICE_UNIT}); nada a fazer."
    return 0
  fi
  if ! cli="$(t3code_cli)"; then
    STEP_REASON="serviço T3 Code instalado, mas a CLI t3 não foi encontrada (defina T3CODE_BIN)"
    log "  ${STEP_REASON}."
    return "$RC_TODO"
  fi
  home="$(t3code_service_home)"
  before="$(t3code_service_version)"
  log "  Serviço: ${before} (CLI ${cli})."

  policy="${T3CODE_SERVICE_RESTART:-auto}"
  agents="$(t3code_agent_tasks)"
  if t3code_run_inside_t3; then
    restart=0; why="o full-upgrade roda dentro do T3 Code"
  elif [[ "$policy" == never ]]; then
    restart=0; why="T3CODE_SERVICE_RESTART=never"
  elif [[ "$policy" != always ]] && (( agents > 0 )); then
    restart=0; why="${agents} processo(s) de agentes ativos"
  fi

  local -a args=(update --channel "$channel")
  (( restart )) && args+=(--yes)
  out="$(T3CODE_HOME="$home" run_network_cmd "$cli" "${args[@]}" </dev/null)"
  rc=$?
  [[ $out == *[![:space:]]* ]] && printf '%s\n' "$out" | _strip_ansi | grep -v '^[[:space:]]*$' | tail -8 | log_out
  if (( rc == RC_WARN )); then
    STEP_REASON="t3 update: falha de rede"
    return "$RC_WARN"
  fi
  if (( rc != 0 )); then
    STEP_REASON="t3 update falhou (rc=${rc})"
    log "  ${STEP_REASON}."
    return 1
  fi

  after="$(t3code_service_version)"
  state="$(t3code_update_state "$out")"
  if [[ "$state" == current ]]; then
    log "  Serviço já na mais recente (${before})."
    return 0
  fi
  if [[ -n "$after" && "$after" != "$before" ]]; then
    log "  Serviço: ${before} → ${after}."
    return 0
  fi
  # Reinício adiado de propósito (run dentro do T3, agentes ativos, política
  # never): a versão baixada entra sozinha no próximo start do serviço (login,
  # reboot ou 't3 service restart'). É o caminho normal, não pendência: nota.
  if (( ! restart )); then
    STEP_REASON="serviço T3 Code em ${before}; versão nova baixada, entra no próximo restart do serviço (${why})"
    log "  ${STEP_REASON}; para aplicar agora: t3 service restart."
    return 0
  fi
  if [[ "$state" == staged ]]; then
    STEP_REASON="serviço T3 Code em ${before}; versão nova baixada, reinício recusado: rode 't3 service restart'"
    log "  ${STEP_REASON}."
    return "$RC_TODO"
  fi
  STEP_REASON="t3 update terminou sem trocar a versão do serviço (segue ${before})"
  log "  ${STEP_REASON}."
  return "$RC_WARN"
}

# ── Step ──────────────────────────────────────────────────────────────────────

# rc 0 se há algo do T3 Code nesta máquina (gate do main.sh).
t3code_present() {
  t3code_desktop_package >/dev/null || t3code_service_installed || t3code_cli >/dev/null
}

update_t3code() {
  local channel releases desktop_ver="" service_ver="" rc_desktop rc_service reason_desktop="" pkg
  read -r pkg desktop_ver < <(t3code_desktop_package) || true
  service_ver="$(t3code_service_version 2>/dev/null || true)"
  channel="$(t3code_resolve_channel "$desktop_ver" "$service_ver")"
  log "  Canal: ${channel}."

  releases="$(t3code_fetch_releases 2>/dev/null)" || releases=""

  STEP_REASON=""
  _t3code_update_desktop "$channel" "$releases"
  rc_desktop=$?
  reason_desktop="$STEP_REASON"

  STEP_REASON=""
  _t3code_update_service "$channel"
  rc_service=$?

  [[ -n "$reason_desktop" && -n "$STEP_REASON" ]] && STEP_REASON="${reason_desktop}; ${STEP_REASON}"
  [[ -n "$reason_desktop" && -z "$STEP_REASON" ]] && STEP_REASON="$reason_desktop"
  return "$(t3code_merge_rc "$rc_desktop" "$rc_service")"
}
