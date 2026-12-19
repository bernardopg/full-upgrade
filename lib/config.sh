#!/usr/bin/env bash
# lib/config.sh — carregamento de configuração do usuário + auto-detecção.
# Sourced por full-upgrade.sh. Não executar direto.
# shellcheck shell=bash

# Diretório de config (XDG). Exposto para o entrypoint achar steps.d/ do usuário.
# FU_CONFIG_DIR/FU_CONFIG_FILE no ambiente têm precedência (testes e configs
# alternativos rodam sem tocar no config do usuário).
FU_CONFIG_DIR="${FU_CONFIG_DIR:-${XDG_CONFIG_HOME:-${HOME}/.config}/full-upgrade}"
FU_CONFIG_FILE="${FU_CONFIG_FILE:-${FU_CONFIG_DIR}/config}"
export FU_CONFIG_DIR FU_CONFIG_FILE

# Defaults de config (zero-config funciona). Sobrescritos pelo arquivo se existir.
: "${ENABLE_CUSTOM_TOOLS:=0}"
: "${LANG_OVERRIDE:=auto}"          # auto|pt|en
: "${SNAPSHOT_TOOL:=auto}"          # auto|snapper|timeshift|none
: "${MIRROR_TOOL:=auto}"            # auto|reflector|rate-mirrors|none
: "${MIRROR_MAX_AGE_DAYS:=7}"       # pula refresh de mirrors se o mirrorlist tem < N dias (0 = sempre rotear)
: "${AUR_HELPER:=}"                 # auto = detecta (paru > yay > pikaur); ou nome explícito
: "${PRIV_CMD:=}"                   # auto = detecta (sudo > doas > sudo-rs > run0); ou nome explícito
: "${MIN_FREE_GIB:=2}"              # espaço livre mínimo em / (GiB)
: "${MIN_BOOT_FREE_MIB:=200}"       # espaço livre mínimo em /boot (MiB; ESP é pequeno)
: "${SNAPSHOT_MIN_FREE_GIB:=2}"     # mínimo de livre em / p/ criar snapshot (0 = desliga)
: "${SNAPSHOT_KEEP:=5}"             # snapshots full-upgrade antigos a manter
# Réplica off-site do snapshot Timeshift via Restic+rclone (criptografada).
: "${TIMESHIFT_CLOUD_BACKUP:=0}"  # 1 = envia o snapshot mais recente após criá-lo
: "${TIMESHIFT_CLOUD_KEEP:=3}"    # versões remotas mais recentes a manter
: "${TIMESHIFT_CLOUD_REPOSITORY:=rclone:onedrive:full-upgrade/timeshift}"
: "${TIMESHIFT_CLOUD_PASSWORD_FILE:=${FU_CONFIG_DIR}/restic-timeshift-password}"
: "${TIMESHIFT_CLOUD_RCLONE_CONFIG:=${XDG_CONFIG_HOME:-${HOME}/.config}/rclone/rclone.conf}"
: "${TIMESHIFT_CLOUD_EXCLUDE_FILE:=${FU_CONFIG_DIR}/restic-timeshift-excludes}"
: "${TIMESHIFT_CLOUD_PROGRESS_INTERVAL:=60}"  # segundos entre heartbeats do upload
: "${TIMESHIFT_CLOUD_COOLDOWN_DAYS:=7}"  # dias mínimos entre envios (0 = todo run)
# Réplica Timeshift num servidor da rede local (Restic via SFTP)
: "${HOMELAB_BACKUP:=0}"
: "${HOMELAB_BACKUP_REPOSITORY:=}"   # ex.: sftp:homelab-backup:/srv/nas/backups/<host>-timeshift
: "${HOMELAB_BACKUP_PASSWORD_FILE:=${FU_CONFIG_DIR}/restic-homelab-password}"
: "${HOMELAB_BACKUP_EXCLUDE_FILE:=${TIMESHIFT_CLOUD_EXCLUDE_FILE}}"
: "${HOMELAB_BACKUP_KEEP:=7}"
: "${HOMELAB_BACKUP_COOLDOWN_DAYS:=1}"  # dias mínimos entre envios (0 = todo run)
: "${HOMELAB_BACKUP_KEEP_DAILY:=7}"  # versões diárias mantidas (0 desliga)
: "${HOMELAB_BACKUP_KEEP_WEEKLY:=4}"  # versões semanais mantidas (0 desliga)
: "${HOMELAB_BACKUP_KEEP_MONTHLY:=6}"  # versões mensais mantidas (0 desliga)
: "${HOMELAB_BACKUP_PRUNE_DAYS:=7}"  # dias entre prunes; o forget roda em todo envio (0 = todo envio)
: "${HOMELAB_BACKUP_CHECK_DAYS:=30}"  # dias entre `restic check` (0 desliga)
: "${HOMELAB_BACKUP_CHECK_SUBSET:=5%}"  # fração dos dados lida pelo check
: "${HOMELAB_BACKUP_STALE_DAYS:=7}"  # sem envio há N dias, o warn vira todo (0 desliga)
: "${HOMELAB_BACKUP_PROGRESS_INTERVAL:=60}"  # segundos entre linhas de progresso do envio
# Doctor: limiares de saúde
: "${BTRFS_DEVICE_STATS_ACK_SHA256:=}" # fingerprint opcional do histórico Btrfs reconhecido
: "${BTRFS_SCRUB_MAX_DAYS:=30}"     # alerta se o último scrub btrfs em / for mais antigo que isso
: "${BOOT_TIME_WARN_S:=60}"         # alerta se o boot (systemd-analyze) exceder N segundos
: "${BOOT_LOADER_WARN_S:=10}"       # alerta se o segmento loader (menu GRUB/sd-boot) exceder N segundos
: "${FWUPD_HSI_MIN:=2}"            # alerta se o nível HSI do fwupd ficar abaixo disso (0 desliga)
: "${FWUPD_RUNTIME_ACCEPT:=}"      # falhas de runtime do HSI (IDs fwupd, ex.: Uefi.SecureBoot) aceitas nesta máquina
: "${ARCH_AUDIT_UNFIXED_POLICY:=new}" # new = só avisa CVE sem correção ainda não reportada; warn = sempre
: "${KNOWN_FINDINGS_POLICY:=new}"   # new = achado externo (sem ação local) avisa só na 1ª vez; always = todo run
: "${DOCKER_INFO_TIMEOUT_S:=5}"     # timeout curto para detectar daemon Docker inacessível
: "${DOCKER_PULL_JOBS:=4}"          # pulls Docker simultâneos no step de imagens (1 = em série)
: "${CLAUDE_PLUGIN_PREFILTER:=1}"   # 1 = só chama `claude plugin update` nos plugins cuja versão/sha mudou no marketplace
: "${FULL_UPGRADE_UV_TOOL_HOLD_IGNORE:=}" # ferramentas uv fixadas de propósito por restrição no receipt (espaço ou vírgula)
: "${ORPHAN_CLEANUP_MAX_ROUNDS:=5}" # rodadas máximas para remover órfãos recursivos
: "${ORPHAN_KEEP_DEBUG:=1}"        # 1 = não remove o pacote -debug órfão enquanto o pacote base estiver instalado
: "${COREDUMP_KEEP_DAYS:=7}"        # dias de retenção de dumps em /var/lib/systemd/coredump (0/inválido = 7)
: "${CODEX_TMP_KEEP_DAYS:=1}"       # dias de retenção de temp dirs git-* em ~/.codex/.tmp (0/inválido = 1)
: "${UV_PYTHON_SCAN_DIRS:=$HOME/development}" # árvores com venvs que podem apontar um patch exato de Python do uv (espaço ou vírgula)
: "${AUTO_FIX_RUST_CVES:=0}"        # 1 = oferece remediar CVEs de toolchain Rust (rustup self update/update + cargo install-update) sob --yes/confirmação; 0 = só reporta
: "${RUST_CVE_REBUILD_TTL_D:=7}"    # dias antes de repetir um `cargo install --force` que já não corrigiu a CVE
: "${AUTO_BTRFS_SCRUB:=0}"          # 1 = oferece iniciar `btrfs scrub start` quando o scrub estiver vencido/ausente sob --yes/confirmação; 0 = só reporta
: "${AUTO_FIX_FINAL_PENDING:=0}"    # 1 = aplica pacman -Syu (e retry paru -Sua) quando a verificação final achar pendências acionáveis; 0 = só reporta
: "${AUTO_FIX_PIP_DEPS:=0}"          # 1 = instala com 'pip install --user' as deps AUSENTES de pacotes pip --user apontadas pelo pip check; 0 = só reporta
: "${AUTO_FIX_CODEX_MCP:=1}"        # 1 = remove tabela duplicada IDÊNTICA do ~/.codex/config.toml (com backup/rollback); 0 = só reporta
: "${AUTO_MERGE_PACNEW:=0}"        # 1 = mescla sozinho os .pacnew cujo merge preserva 100% das linhas ativas do arquivo atual (com backup); 0 = só reporta
: "${AUTO_RECREATE_STALE_CONTAINERS:=0}" # 1 = recria via Compose (--force-recreate, volumes preservados) containers rodando com imagem antiga após o pull; 0 = só reporta
: "${SECURE_BOOT_STRICT:=0}"        # 1 = --audit classifica Secure Boot desabilitado como média severidade; 0 = postura informativa
: "${REPORT_ON_FINISH:=0}"          # 1 = grava relatório Markdown do run em ~/.cache/system-upgrade/full-upgrade-<run_id>.md ao final; 0 = desliga

: "${NOTIFY_ON_FINISH:=0}"          # 1 = envia notificação desktop (notify-send) com o resumo ao fim do run; 0 = desliga
: "${TRAY_CHECK_INTERVAL_M:=30}"    # intervalo de checagem do systray daemon (minutos; mín. 1)
: "${TRAY_TERMINAL:=}"              # terminal emulator do systray (vazio = auto-detecta; ex.: kitty, alacritty)
: "${TRAY_NOTIFICATIONS:=1}"        # 1 = systray emite notificações desktop em transições de estado; 0 = desliga
: "${TRAY_BADGE:=1}"                # 1 = AppIndicator mostra contador (updates/todo/falhas) ao lado do ícone; 0 = desliga
: "${TRAY_ICON_COLOR:=auto}"        # cor dos ícones monocromáticos do AppIndicator: auto = texto do tema GTK; ou #rrggbb
: "${GITHUB_TOKEN_FILE:=${XDG_CONFIG_HOME:-$HOME/.config}/full-upgrade/github-token}" # token GitHub dedicado (modo 600): tira o limite anônimo de 60 req/h e é entregue aos updaters nativos (bun, hermes)
: "${GITHUB_UPDATER_TOKEN_FROM_GH:=0}" # 1 = sem token dedicado, entrega o token do `gh` (escopos amplos) aos updaters nativos; 0 = updaters seguem anônimos
: "${AI_PLUGIN_BLOCKLIST:=}"       # plugins/marketplaces (espaço ou vírgula) que os steps de plugins do Codex e do Claude Code desinstalam antes de renovar
: "${AGENT_SKILLS_TIMEOUT_S:=60}"  # orçamento de cada tentativa do `npx skills update`; estourou e a versão anterior coube => a nova é marcada lenta
: "${MCP_HUB_RENDER:=1}"            # 1 = step 'Sincronizar hub MCP (claude-env)' re-renderiza o hub nas configs de todos os harnesses após os updates; 0 = só doctor (drift)
: "${HEADROOM_MEMORY_SYNC:=1}"      # 1 = step 'Sincronizar memória Headroom' roda o agent-memory-sync do claude-env após o hub MCP; 0 = só doctor (--check)
: "${AGENT_MEMORY_SYNC_BIN:=}"      # caminho do agent-memory-sync (vazio = ~/.local/bin ou $CLAUDE_ENV_DIR/scripts)
: "${CLAUDE_ENV_DIR:=${HOME}/claude-env}" # repositório claude-env (hub MCP em mcp/servers.json, renderer em scripts/mcp_render.py)
: "${MCP_AUTO_UPDATE:=0}"           # 1 = step 'Atualizar servidores MCP' refresca o cache uv dos servers uvx (rebuild da última no próximo launch); 0 = só doctor read-only
: "${OLLAMA_SELF_UPDATE:=0}"        # 1 = reexecuta o instalador oficial do Ollama (curl|sh) no step; 0 = só reporta a versão
: "${CLIPROXYAPI_KEEP_VERSIONS:=2}"  # versões do CLIProxyAPI mantidas em <home>/versions (a em uso + rollback; mínimo 1)
: "${CLIPROXYAPI_RESTART_SERVICE:=1}" # 1 = reinicia o serviço de usuário do CLIProxyAPI após o update (rollback se não subir); 0 = só troca o binário
: "${CLIPROXYAPI_SERVICE:=cliproxyapi.service}" # unit systemd --user do CLIProxyAPI
: "${T3CODE_CHANNEL:=auto}"           # canal do T3 Code: auto (o das versões instaladas) | nightly | stable | preview
: "${T3CODE_SERVICE_RESTART:=auto}"   # reinício do serviço T3 no update: auto (só sem agentes ativos) | always | never
: "${T3CODE_DESKTOP_REBUILD:=1}"      # 1 = reconstrói o t3code-bin local sobre a nightly com a receita do AUR; 0 = só avisa (todo)
: "${T3CODE_SERVICE_HOME:=${HOME}/.t3}" # T3 home do serviço em segundo plano (runtime/service-state.json)
: "${T3CODE_BIN:=}"                   # CLI t3 (vazio = $T3CODE_SERVICE_HOME/bin/t3, depois o PATH)
: "${OLLAMA_MODELS_UPDATE:=0}"       # 1 = step 'Atualizar modelos do Ollama' renova os modelos baixados (ollama pull); 0 = só informa
: "${PROTON_GE_KEEP:=0}"             # GE-Proton mantidos em compatibilitytools.d após instalar um novo (0 = nunca remove)
: "${PROTON_GE_DIR:=}"               # compatibilitytools.d do Steam (vazio = detecta o que já tem GE-Proton)
: "${APPIMAGE_DIRS:=}"               # diretórios com AppImages (espaço/vírgula); vazio = ~/Applications ~/AppImages ~/.local/bin ~/.local/opt
: "${NERD_FONTS_DIR:=}"              # raiz das famílias Nerd Fonts gerenciadas (vazio = ~/.local/share/fonts/NerdFonts)
: "${EXPLOITDB_DIR:=}"               # clone git do Exploit-DB (vazio = /opt/exploitdb, ~/exploitdb)
: "${ZSH_STANDALONE_PLUGIN_DIRS:=}"  # clones git de plugins Zsh fora do OMZ (espaço/vírgula, globs); vazio = ~/.local/share/zsh-*, ~/.zsh/plugins/*, $ZDOTDIR/plugins/*
: "${IDE_EXT_CLIS:=}"               # lista (espaço) de CLIs VSCode-family p/ atualizar extensões; vazio = autodetect (code cursor codium ...)
: "${FULL_UPGRADE_DISABLED_INTEGRATIONS:=}" # IDs estáveis (ex.: openclaw,coderabbit)
# Backup de configs críticas antes das mutações (F1)
: "${BACKUP_CONFIGS:=1}"            # 1 = arquiva /etc críticas antes do update; 0 = desliga
: "${BACKUP_KEEP:=5}"               # quantos tarballs privados manter (mínimo 1 quando ativo)
# Lista de paths a arquivar (separados por espaço); default cobre o essencial p/ recuperar boot/pacman.
: "${BACKUP_PATHS:=/etc/pacman.conf /etc/pacman.d /etc/fstab /etc/mkinitcpio.conf /etc/mkinitcpio.d /etc/default/grub /etc/systemd/system /etc/environment /etc/hostname /etc/locale.conf}"
# Auto-atualização do próprio script
: "${FULL_UPGRADE_REPO:=bernardopg/full-upgrade}"   # slug owner/repo no GitHub
: "${FULL_UPGRADE_UPDATE_CHANNEL:=release}"         # release (última tag) | main (bleeding edge)
# Overrides de path (vazio = auto-detecta via command -v / locais conhecidos)
: "${GCLOUD_BIN:=}"
: "${COPILOT_BIN:=}"
: "${MIMO_BIN:=}"
: "${CLIPROXYAPI_BIN:=}"
: "${DMS_PLUGINS_DIR:=}"
: "${OPENCLAW_BIN:=}"
: "${ARTCRAFT_DIR:=$HOME/development/artcraft}"
: "${ORCA_IDE_BIN:=}"
: "${ANTIGRAVITY_BIN:=}"
: "${ANTIGRAVITY_IDE_BIN:=}"

# I3 — detecta o helper AUR a usar. Prioridade: AUR_HELPER explícito (se
# instalado) > paru > yay > pikaur. Emite o nome em stdout (rc 0) ou nada (rc 1).
detect_aur_helper() {
  local h
  if [[ -n "${AUR_HELPER:-}" ]] && has "$AUR_HELPER" 2>/dev/null; then
    printf '%s' "$AUR_HELPER"; return 0
  fi
  for h in paru yay pikaur; do
    has "$h" 2>/dev/null && { printf '%s' "$h"; return 0; }
  done
  return 1
}

# I3 — detecta o elevador de privilégio. Prioridade: PRIV_CMD explícito (se
# instalado) > sudo > doas > sudo-rs > run0. Emite o nome (rc 0) ou nada (rc 1).
detect_priv_cmd() {
  local c
  if [[ -n "${PRIV_CMD:-}" ]] && has "$PRIV_CMD" 2>/dev/null; then
    printf '%s' "$PRIV_CMD"; return 0
  fi
  for c in sudo doas sudo-rs run0; do
    has "$c" 2>/dev/null && { printf '%s' "$c"; return 0; }
  done
  return 1
}

# L4 — chaves de config reconhecidas (uma por linha). Fonte de verdade do
# typo-guard: uma chave atribuída no config do usuário que NÃO está aqui mas é
# quase-igual a uma destas (Levenshtein 1..2) vira aviso "talvez você quis X?".
config_known_keys() {
  cat <<'EOF'
ENABLE_CUSTOM_TOOLS
LANG_OVERRIDE
SNAPSHOT_TOOL
SNAPSHOT_MIN_FREE_GIB
SNAPSHOT_KEEP
TIMESHIFT_CLOUD_BACKUP
TIMESHIFT_CLOUD_KEEP
TIMESHIFT_CLOUD_REPOSITORY
TIMESHIFT_CLOUD_PASSWORD_FILE
TIMESHIFT_CLOUD_RCLONE_CONFIG
TIMESHIFT_CLOUD_EXCLUDE_FILE
TIMESHIFT_CLOUD_PROGRESS_INTERVAL
TIMESHIFT_CLOUD_COOLDOWN_DAYS
HOMELAB_BACKUP
HOMELAB_BACKUP_REPOSITORY
HOMELAB_BACKUP_PASSWORD_FILE
HOMELAB_BACKUP_EXCLUDE_FILE
HOMELAB_BACKUP_KEEP
HOMELAB_BACKUP_COOLDOWN_DAYS
HOMELAB_BACKUP_KEEP_DAILY
HOMELAB_BACKUP_KEEP_WEEKLY
HOMELAB_BACKUP_KEEP_MONTHLY
HOMELAB_BACKUP_PRUNE_DAYS
HOMELAB_BACKUP_CHECK_DAYS
HOMELAB_BACKUP_CHECK_SUBSET
HOMELAB_BACKUP_STALE_DAYS
HOMELAB_BACKUP_PROGRESS_INTERVAL
MIRROR_TOOL
MIRROR_MAX_AGE_DAYS
AUR_HELPER
PRIV_CMD
MIN_FREE_GIB
MIN_BOOT_FREE_MIB
BACKUP_CONFIGS
BACKUP_KEEP
BACKUP_PATHS
BTRFS_SCRUB_MAX_DAYS
BTRFS_DEVICE_STATS_ACK_SHA256
BOOT_TIME_WARN_S
BOOT_LOADER_WARN_S
FWUPD_HSI_MIN
FWUPD_RUNTIME_ACCEPT
ARCH_AUDIT_UNFIXED_POLICY
KNOWN_FINDINGS_POLICY
NETWORK_GATE
NETWORK_GATE_HOST
NETWORK_GATE_WAIT_S
DOCKER_INFO_TIMEOUT_S
DOCKER_PULL_JOBS
CLAUDE_PLUGIN_PREFILTER
ORPHAN_CLEANUP_MAX_ROUNDS
ORPHAN_KEEP_DEBUG
COREDUMP_KEEP_DAYS
CODEX_TMP_KEEP_DAYS
UV_PYTHON_SCAN_DIRS
AUTO_FIX_RUST_CVES
RUST_CVE_REBUILD_TTL_D
AUTO_BTRFS_SCRUB
AUTO_FIX_FINAL_PENDING
AUTO_FIX_PIP_DEPS
AUTO_FIX_CODEX_MCP
AUTO_MERGE_PACNEW
AUTO_RECREATE_STALE_CONTAINERS
GITHUB_TOKEN_FILE
GITHUB_UPDATER_TOKEN_FROM_GH
SECURE_BOOT_STRICT
REPORT_ON_FINISH
NOTIFY_ON_FINISH
TRAY_CHECK_INTERVAL_M
TRAY_TERMINAL
TRAY_NOTIFICATIONS
TRAY_BADGE
TRAY_ICON_COLOR
AI_PLUGIN_BLOCKLIST
AGENT_SKILLS_TIMEOUT_S
MCP_HUB_RENDER
HEADROOM_MEMORY_SYNC
AGENT_MEMORY_SYNC_BIN
CLAUDE_ENV_DIR
MCP_AUTO_UPDATE
OLLAMA_SELF_UPDATE
CLIPROXYAPI_KEEP_VERSIONS
CLIPROXYAPI_RESTART_SERVICE
CLIPROXYAPI_SERVICE
T3CODE_CHANNEL
T3CODE_SERVICE_RESTART
T3CODE_DESKTOP_REBUILD
T3CODE_SERVICE_HOME
T3CODE_BIN
ZSH_STANDALONE_PLUGIN_DIRS
OLLAMA_MODELS_UPDATE
PROTON_GE_KEEP
PROTON_GE_DIR
APPIMAGE_DIRS
NERD_FONTS_DIR
EXPLOITDB_DIR
IDE_EXT_CLIS
FULL_UPGRADE_REPO
FULL_UPGRADE_UPDATE_CHANNEL
FULL_UPGRADE_AUR_IGNORE
FULL_UPGRADE_PIP_USER_IGNORE
FULL_UPGRADE_UV_TOOL_HOLD_IGNORE
FULL_UPGRADE_DMS_PLUGINS_IGNORE
FULL_UPGRADE_SKIP
FULL_UPGRADE_DISABLED_INTEGRATIONS
STALE_SERVICES_IGNORE
COREDUMP_IGNORE_EXE
GCLOUD_BIN
COPILOT_BIN
MIMO_BIN
CLIPROXYAPI_BIN
DMS_PLUGINS_DIR
OPENCLAW_BIN
ARTCRAFT_DIR
ORCA_IDE_BIN
ANTIGRAVITY_BIN
ANTIGRAVITY_IDE_BIN
RTK_BIN
AI_CLI_VERSION_TIMEOUT_S
BURPSUITE_JAVA_BIN
CLAUDE_NATIVE_VERSIONS_DIR
NETWORK_GATE_PROBE_TIMEOUT_S
EOF
}

# L4 — distância de edição (Levenshtein) entre $1 e $2. Pura; imprime o número.
# Base do typo-guard: mede o quão perto uma chave digitada está de uma válida.
levenshtein() {
  awk -v a="$1" -v b="$2" '
    # kcov-excl-start (programa embutido, não é Bash)
    BEGIN {
      la = length(a); lb = length(b)
      for (i = 0; i <= la; i++) d[i, 0] = i
      for (j = 0; j <= lb; j++) d[0, j] = j
      for (i = 1; i <= la; i++) {
        ai = substr(a, i, 1)
        for (j = 1; j <= lb; j++) {
          cost = (ai == substr(b, j, 1)) ? 0 : 1
          m = d[i-1, j] + 1
          x = d[i, j-1] + 1; if (x < m) m = x
          y = d[i-1, j-1] + cost; if (y < m) m = y
          d[i, j] = m
        }
      }
      print d[la, lb]
    }'
  # kcov-excl-stop
}

# L4 — nomes de variáveis atribuídas no topo de um config bash ($1). Captura
# `KEY=...` e `export KEY=...`; ignora comentários e nomes não-identificadores.
# Um por linha, deduplicado. Read-only.
config_assigned_keys() {
  local file="$1"
  [[ -r "$file" ]] || return 0
  grep -oE '^[[:space:]]*(export[[:space:]]+)?[A-Za-z_][A-Za-z0-9_]*=' "$file" 2>/dev/null \
    | sed -E 's/^[[:space:]]*(export[[:space:]]+)?//; s/=$//' \
    | awk '!seen[$0]++'
}

# L4 — para cada chave atribuída no config ($1, default FU_CONFIG_FILE) que não
# é reconhecida MAS é quase-igual a uma reconhecida (Levenshtein 1..2), imprime
# `CHAVE_ERRADA|CHAVE_SUGERIDA`. Chaves curtas (<5) e vars sem near-miss são
# ignoradas para não acusar variáveis legítimas do usuário. Read-only.
config_lint_keys() {
  local file="${1:-$FU_CONFIG_FILE}"
  [[ -r "$file" ]] || return 0
  local -A known=()
  local k
  while IFS= read -r k; do [[ -n "$k" ]] && known["$k"]=1; done < <(config_known_keys)
  local key best_key best_dist d kk
  while IFS= read -r key; do
    [[ -n "$key" ]] || continue
    [[ -n "${known[$key]:-}" ]] && continue
    (( ${#key} >= 5 )) || continue
    best_dist=99; best_key=""
    for kk in "${!known[@]}"; do
      d="$(levenshtein "$key" "$kk")"
      (( d < best_dist )) && { best_dist=$d; best_key="$kk"; }
    done
    (( best_dist >= 1 && best_dist <= 2 )) && printf '%s|%s\n' "$key" "$best_key"
  done < <(config_assigned_keys "$file")
}

# L4 — emite avisos (stderr) sobre chaves do config com cara de erro de digitação.
# Chamado no fim de load_config; não-fatal, nunca bloqueia o run.
config_warn_typos() {
  [[ -f "$FU_CONFIG_FILE" ]] || return 0
  local key sug n=0
  while IFS='|' read -r key sug; do
    [[ -n "$key" && -n "$sug" ]] || continue
    if (( n++ == 0 )); then
      printf '%s%s  [CONFIG] Chave(s) não reconhecida(s) — possível erro de digitação:%s\n' "$C_YELLOW" "$C_BOLD" "$C_RESET" >&2
    fi
    printf '%s    %s → talvez %s?%s\n' "$C_YELLOW" "$key" "$sug" "$C_RESET" >&2
  done < <(config_lint_keys "$FU_CONFIG_FILE")
  (( n > 0 )) && printf '%s    (rode --config para ver as chaves válidas)%s\n' "$C_DIM" "$C_RESET" >&2
  return 0
}

# R2/R3 — valor de UMA chave conforme está no ARQUIVO de config (sem mesclar
# com ambiente nem aplicar defaults). Lê apenas atribuições simples; nunca
# executa o arquivo. Sem arquivo legível ou chave ausente => stdout vazio.
# Usado pelo healthcheck (TIMESHIFT_CLOUD_BACKUP) e pelo TUI (skip-list base).
config_file_value() {
  local key="$1" raw value i ch next out="" clean="" quote="" escaped=0 prev=""
  [[ -r "$FU_CONFIG_FILE" ]] || return 1
  raw="$(awk -v key="$key" '$0 ~ "^[[:space:]]*(export[[:space:]]+)?" key "[[:space:]]*=" { sub(/^[[:space:]]*(export[[:space:]]+)?[^=]*=[[:space:]]*/, ""); value=$0 } END { print value }' "$FU_CONFIG_FILE")"
  [[ -n "$raw" ]] || return 0
  for ((i=0; i<${#raw}; i++)); do
    ch="${raw:i:1}"
    if (( escaped )); then
      clean+="$ch"; escaped=0
    elif [[ "$ch" == "\\" && "$quote" != "'" ]]; then
      clean+="$ch"; escaped=1
    elif [[ -n "$quote" ]]; then
      clean+="$ch"
      [[ "$ch" == "$quote" ]] && quote=""
    elif [[ "$ch" == '"' || "$ch" == "'" ]]; then
      clean+="$ch"; quote="$ch"
    elif [[ "$ch" == "#" && -z "$quote" && ( -z "$prev" || "$prev" == [[:space:]] ) ]]; then
      break
    else
      clean+="$ch"
    fi
    prev="$ch"
  done
  clean="${clean#"${clean%%[![:space:]]*}"}"
  clean="${clean%"${clean##*[![:space:]]}"}"
  value="$clean"
  if [[ "$value" == \"*\" ]]; then
    value="${value:1:${#value}-2}"
    for ((i=0; i<${#value}; i++)); do
      ch="${value:i:1}"
      if [[ "$ch" == "\\" && $((i + 1)) -lt ${#value} ]]; then
        ((i++)); next="${value:i:1}"; out+="$next"
      else
        out+="$ch"
      fi
    done
    value="$out"
  elif [[ "$value" == \'*\' ]]; then
    value="${value:1:${#value}-2}"
  else
    value="${value%%[[:space:]]*}"
  fi
  printf '%s' "$value"
}

# O instalador do mimo (MiMo Code) põe o binário em ~/.mimocode/bin sem mexer no
# PATH: o step o dava como "não instalado" com o binário presente e parado.
default_mimo_bin() {
  local b
  if b="$(command -v mimo 2>/dev/null)" && [[ -n "$b" ]]; then
    printf '%s\n' "$b"
    return 0
  fi
  b="${HOME}/.mimocode/bin/mimo"
  [[ -x "$b" ]] && printf '%s\n' "$b"
  return 0
}

# Dux Shell 2.0 moveu ~/.config/DankMaterialShell para ~/.config/dms; o
# diretório legado só vale quando o novo ainda não existe (DMS < 2.0).
default_dms_plugins_dir() {
  local base="${XDG_CONFIG_HOME:-$HOME/.config}"
  if [[ ! -d "$base/dms/plugins" && -d "$base/DankMaterialShell/plugins" ]]; then
    printf '%s\n' "$base/DankMaterialShell/plugins"
  else
    printf '%s\n' "$base/dms/plugins"
  fi
}

load_config() {
  # O config é bash sourceado *depois* do ambiente, então uma atribuição direta
  # (FULL_UPGRADE_SKIP="a,b" no arquivo) apagava a lista vinda do ambiente — e a
  # interface documentada em --help (`FULL_UPGRADE_SKIP="X" full-upgrade`) virava
  # no-op silencioso em qualquer máquina que já tivesse a chave no config.
  # Guarda o valor do ambiente e reintroduz como união depois do source.
  local _skip_from_env="${FULL_UPGRADE_SKIP:-}"

  if [[ -f "$FU_CONFIG_FILE" ]]; then
    # Config é bash sourced. Validação leve: só permite num arquivo regular do usuário.
    if [[ -r "$FU_CONFIG_FILE" ]]; then
      # shellcheck source=/dev/null
      source "$FU_CONFIG_FILE"
    fi
  fi

  FULL_UPGRADE_SKIP="$(merge_skip_lists "${FULL_UPGRADE_SKIP:-}" "$_skip_from_env")"

  # Antes de qualquer detecção: um diretório do PATH com erro de I/O derruba
  # `timeout <cmd>` e afins (ver sanitize_path_unreadable).
  sanitize_path_unreadable

  # Auto-detecção de paths quando não definidos no config.
  [[ -z "$GCLOUD_BIN"  ]] && GCLOUD_BIN="$(command -v gcloud 2>/dev/null || true)"
  [[ -z "$COPILOT_BIN" ]] && COPILOT_BIN="$(command -v copilot 2>/dev/null || true)"
  [[ -z "$MIMO_BIN" ]] && MIMO_BIN="$(default_mimo_bin)"
  [[ -z "$OPENCLAW_BIN" ]] && OPENCLAW_BIN="$(command -v openclaw 2>/dev/null || true)"
  [[ -z "$ORCA_IDE_BIN" ]] && ORCA_IDE_BIN="$(command -v stably-orca 2>/dev/null || true)"
  [[ -z "$ANTIGRAVITY_BIN" ]] && ANTIGRAVITY_BIN="$(command -v antigravity 2>/dev/null || true)"
  [[ -z "$ANTIGRAVITY_IDE_BIN" ]] && ANTIGRAVITY_IDE_BIN="$(command -v antigravity-ide 2>/dev/null || true)"
  [[ -z "$DMS_PLUGINS_DIR" ]] && DMS_PLUGINS_DIR="$(default_dms_plugins_dir)"

  # I3 — auto-detecção de helper AUR e elevador de privilégio (depois do config
  # do usuário, que pode sobrescrever). Default final de PRIV_CMD é sempre sudo.
  [[ -z "${AUR_HELPER:-}" ]] && AUR_HELPER="$(detect_aur_helper 2>/dev/null || true)"
  [[ -z "${PRIV_CMD:-}"   ]] && PRIV_CMD="$(detect_priv_cmd 2>/dev/null || printf sudo)"
  # Shim: quando o elevador não é sudo (ex.: doas), expõe `sudo` como alias para
  # $PRIV_CMD. Assim todos os steps continuam chamando `sudo <cmd>` (incluindo os
  # diagnósticos do doctor) sem refactor. doas/sudo-rs suportam `-n` como sudo.
  if [[ "$PRIV_CMD" != sudo ]]; then
    # Invocada indiretamente pelos steps depois que load_config retorna.
    # shellcheck disable=SC2329
    sudo() { "$PRIV_CMD" "$@"; }
  fi

  export ENABLE_CUSTOM_TOOLS LANG_OVERRIDE SNAPSHOT_TOOL MIRROR_TOOL MIRROR_MAX_AGE_DAYS MIN_FREE_GIB MIN_BOOT_FREE_MIB
  export SNAPSHOT_MIN_FREE_GIB SNAPSHOT_KEEP TIMESHIFT_CLOUD_BACKUP TIMESHIFT_CLOUD_KEEP
  export TIMESHIFT_CLOUD_REPOSITORY TIMESHIFT_CLOUD_PASSWORD_FILE TIMESHIFT_CLOUD_RCLONE_CONFIG
  export TIMESHIFT_CLOUD_EXCLUDE_FILE TIMESHIFT_CLOUD_PROGRESS_INTERVAL TIMESHIFT_CLOUD_COOLDOWN_DAYS
  export HOMELAB_BACKUP HOMELAB_BACKUP_REPOSITORY HOMELAB_BACKUP_PASSWORD_FILE HOMELAB_BACKUP_EXCLUDE_FILE HOMELAB_BACKUP_KEEP HOMELAB_BACKUP_COOLDOWN_DAYS
  export HOMELAB_BACKUP_KEEP_DAILY HOMELAB_BACKUP_KEEP_WEEKLY HOMELAB_BACKUP_KEEP_MONTHLY HOMELAB_BACKUP_PRUNE_DAYS HOMELAB_BACKUP_CHECK_DAYS HOMELAB_BACKUP_CHECK_SUBSET HOMELAB_BACKUP_STALE_DAYS HOMELAB_BACKUP_PROGRESS_INTERVAL
  export BACKUP_CONFIGS BACKUP_KEEP BACKUP_PATHS
  export BTRFS_DEVICE_STATS_ACK_SHA256
  export BTRFS_SCRUB_MAX_DAYS BOOT_TIME_WARN_S FWUPD_HSI_MIN FWUPD_RUNTIME_ACCEPT ARCH_AUDIT_UNFIXED_POLICY KNOWN_FINDINGS_POLICY DOCKER_INFO_TIMEOUT_S ORPHAN_CLEANUP_MAX_ROUNDS ORPHAN_KEEP_DEBUG COREDUMP_KEEP_DAYS CODEX_TMP_KEEP_DAYS UV_PYTHON_SCAN_DIRS
  export AUTO_FIX_RUST_CVES RUST_CVE_REBUILD_TTL_D AUTO_BTRFS_SCRUB AUTO_FIX_FINAL_PENDING AUTO_FIX_PIP_DEPS AUTO_FIX_CODEX_MCP AUTO_MERGE_PACNEW AUTO_RECREATE_STALE_CONTAINERS SECURE_BOOT_STRICT REPORT_ON_FINISH IDE_EXT_CLIS NOTIFY_ON_FINISH OLLAMA_SELF_UPDATE MCP_AUTO_UPDATE MCP_HUB_RENDER HEADROOM_MEMORY_SYNC AGENT_MEMORY_SYNC_BIN CLAUDE_ENV_DIR
  export TRAY_CHECK_INTERVAL_M TRAY_TERMINAL TRAY_NOTIFICATIONS TRAY_BADGE TRAY_ICON_COLOR
  export AUR_HELPER PRIV_CMD
  export ARTCRAFT_DIR
  export GCLOUD_BIN COPILOT_BIN MIMO_BIN CLIPROXYAPI_BIN OPENCLAW_BIN ORCA_IDE_BIN ANTIGRAVITY_BIN ANTIGRAVITY_IDE_BIN DMS_PLUGINS_DIR
  export FULL_UPGRADE_REPO FULL_UPGRADE_UPDATE_CHANNEL FULL_UPGRADE_DISABLED_INTEGRATIONS STALE_SERVICES_IGNORE COREDUMP_IGNORE_EXE
  export FULL_UPGRADE_DMS_PLUGINS_IGNORE FULL_UPGRADE_UV_TOOL_HOLD_IGNORE DOCKER_PULL_JOBS CLAUDE_PLUGIN_PREFILTER
  export CLIPROXYAPI_KEEP_VERSIONS CLIPROXYAPI_RESTART_SERVICE CLIPROXYAPI_SERVICE ZSH_STANDALONE_PLUGIN_DIRS
  export T3CODE_CHANNEL T3CODE_SERVICE_RESTART T3CODE_DESKTOP_REBUILD T3CODE_SERVICE_HOME T3CODE_BIN
  export OLLAMA_MODELS_UPDATE PROTON_GE_KEEP PROTON_GE_DIR APPIMAGE_DIRS NERD_FONTS_DIR EXPLOITDB_DIR

  # L4 — typo-guard: avisa (não bloqueia) sobre chaves de config mal-digitadas.
  config_warn_typos
}

# ── Inspeção de configuração (--config / -c) ───────────────────────────────────
# Imprime: caminho do config, status, valores efetivos em uso, listas de ignore,
# locais de log/cache e um exemplo completo de config. Read-only; sai com 0.
# Requer load_config() já ter rodado (valores resolvidos/auto-detectados).

# Helper: imprime "  chave = valor" alinhado, valor vazio vira <auto>/<vazio>.
_cfg_kv() {
  local key="$1" val="$2" empty_label="${3:-<vazio>}"
  [[ -z "$val" ]] && val="${C_DIM}${empty_label}${C_RESET}"
  printf '  %s%-26s%s %s\n' "$C_CYAN" "$key" "$C_RESET" "$val"
}

# Imprime um exemplo completo de config. Prefere o arquivo config.example ao lado
# do projeto (instalação modular); cai para um heredoc embutido (standalone).
print_config_example() {
  local example=""
  if [[ -r "${FU_ROOT}/config.example" ]]; then
    example="${FU_ROOT}/config.example"
  elif [[ -r "${FU_CONFIG_DIR}/config.example" ]]; then
    example="${FU_CONFIG_DIR}/config.example"
  fi

  if [[ -n "$example" ]]; then
    cat "$example"
    return 0
  fi

  # Fallback embutido (build standalone não tem o arquivo ao lado).
  cat <<'EOF'
# full-upgrade — configuração do usuário
# Copie para ~/.config/full-upgrade/config e edite.
# É um arquivo bash sourced: use sintaxe shell (VAR=valor, arrays, etc).

# ── Idioma ── auto = detecta de $LANG | pt | en
LANG_OVERRIDE=auto

# ── Tools custom (steps.d/) ── 0 = só steps genéricos | 1 = habilita plugins
ENABLE_CUSTOM_TOOLS=0

# ── Snapshot pré-upgrade ── auto | snapper | timeshift | none
SNAPSHOT_TOOL=auto
SNAPSHOT_MIN_FREE_GIB=2
SNAPSHOT_KEEP=5

# ── Réplica Timeshift criptografada no OneDrive (Restic+rclone) ──
TIMESHIFT_CLOUD_BACKUP=0
TIMESHIFT_CLOUD_KEEP=3
TIMESHIFT_CLOUD_REPOSITORY="rclone:onedrive:full-upgrade/timeshift"
TIMESHIFT_CLOUD_PASSWORD_FILE="$HOME/.config/full-upgrade/restic-timeshift-password"
TIMESHIFT_CLOUD_RCLONE_CONFIG="$HOME/.config/rclone/rclone.conf"
TIMESHIFT_CLOUD_EXCLUDE_FILE="$HOME/.config/full-upgrade/restic-timeshift-excludes"
TIMESHIFT_CLOUD_PROGRESS_INTERVAL=60
TIMESHIFT_CLOUD_COOLDOWN_DAYS=7  # dias mínimos entre envios (0 = todo run)

# ── Réplica Timeshift no homelab (Restic via SFTP na rede local) ──
HOMELAB_BACKUP=0
HOMELAB_BACKUP_REPOSITORY=""  # ex.: "sftp:homelab-backup:/srv/nas/backups/meu-host-timeshift"
HOMELAB_BACKUP_PASSWORD_FILE="$HOME/.config/full-upgrade/restic-homelab-password"
HOMELAB_BACKUP_EXCLUDE_FILE="$HOME/.config/full-upgrade/restic-timeshift-excludes"
HOMELAB_BACKUP_KEEP=7
HOMELAB_BACKUP_COOLDOWN_DAYS=1  # dias mínimos entre envios (0 = todo run)
HOMELAB_BACKUP_KEEP_DAILY=7  # versões diárias mantidas (0 desliga)
HOMELAB_BACKUP_KEEP_WEEKLY=4  # versões semanais mantidas (0 desliga)
HOMELAB_BACKUP_KEEP_MONTHLY=6  # versões mensais mantidas (0 desliga)
HOMELAB_BACKUP_PRUNE_DAYS=7  # dias entre prunes; o forget roda em todo envio (0 = todo envio)
HOMELAB_BACKUP_CHECK_DAYS=30  # dias entre `restic check` (0 desliga)
HOMELAB_BACKUP_CHECK_SUBSET="5%"  # fração dos dados lida pelo check
HOMELAB_BACKUP_STALE_DAYS=7  # sem envio há N dias, o warn vira todo (0 desliga)
HOMELAB_BACKUP_PROGRESS_INTERVAL=60  # segundos entre linhas de progresso do envio

# ── Backup de configs críticas de /etc ──
BACKUP_CONFIGS=1
BACKUP_KEEP=5  # mínimo 1; use BACKUP_CONFIGS=0 para desligar
# BACKUP_PATHS="/etc/pacman.conf /etc/pacman.d /etc/fstab /etc/mkinitcpio.conf /etc/systemd/system"

# ── Portão de conectividade dos steps de rede ──
# Sem rede, um step de rede não falha rápido: ele pendura até estourar o timeout
# do catálogo. O portão sonda a conectividade antes desses steps, espera um
# pouco pela volta da rede e, se não voltar, fecha o step como aviso em vez de
# queimar o timeout inteiro. Use NETWORK_GATE=0 para desligar.
NETWORK_GATE=1
NETWORK_GATE_HOST=archlinux.org   # nome resolvido na sonda de DNS
NETWORK_GATE_WAIT_S=20            # espera máxima pela volta da rede

# ── Mirror refresh ── auto | reflector | rate-mirrors | none
MIRROR_TOOL=auto

# ── Helper AUR e elevador de privilégio (I3) ──
# Vazio = auto-detecta. AUR_HELPER: paru > yay > pikaur.
# PRIV_CMD: sudo > doas > sudo-rs > run0. Quando PRIV_CMD não é sudo, um shim
# faz todos os `sudo <cmd>` usarem o elevador configurado (doas/sudo-rs têm -n).
#AUR_HELPER=yay
#PRIV_CMD=doas

# ── Espaço mínimo livre ──
MIN_FREE_GIB=2
MIN_BOOT_FREE_MIB=200

# ── Limiares, timeouts e limites ──
BTRFS_SCRUB_MAX_DAYS=30
# Reconhecimento opcional do estado EXATO de device stats + UUID. Não é reparo.
# Qualquer alteração dos contadores volta a alertar; scrub continua auditado.
BTRFS_DEVICE_STATS_ACK_SHA256=""
BOOT_TIME_WARN_S=60
# HSI baixo costuma vir do hardware/UEFI e não ter correção local; use 1 ou 0
# para parar o aviso recorrente numa máquina já avaliada.
FWUPD_HSI_MIN=2
# Falhas de runtime do HSI (sufixo !) que são escolha desta máquina, por ID do
# fwupd (`fwupdmgr security --json`), ex.: "Uefi.SecureBoot Kernel.Lockdown".
# Só silencia se todas as falhas atuais estiverem aqui; uma nova volta a avisar.
FWUPD_RUNTIME_ACCEPT=""
# new = só avisa CVE sem versão corrigida no tracker ainda não reportada; warn = sempre.
ARCH_AUDIT_UNFIXED_POLICY=new
# Achados sem ação local (CVE em binário upstream, URL quebrada no registro,
# crash de app de terceiro): new = avisa só na 1ª vez; always = em todo run.
KNOWN_FINDINGS_POLICY=new
DOCKER_INFO_TIMEOUT_S=5
# Pulls Docker simultâneos no step de imagens (1 = em série)
DOCKER_PULL_JOBS=4
ORPHAN_CLEANUP_MAX_ROUNDS=5
# 1 = mantém o pacote -debug (símbolos do makepkg) enquanto o base estiver instalado
ORPHAN_KEEP_DEBUG=1

# ── Auto-remediação de CVEs de toolchain Rust (F7) ──
# 0 = só reporta (default). 1 = oferece aplicar rustup self update/update +
# cargo install-update quando a auditoria achar CVEs corrigíveis. A aplicação
# exige confirmação interativa ou --yes; nunca roda sob --mode doctor/--dry-run.
AUTO_FIX_RUST_CVES=0
RUST_CVE_REBUILD_TTL_D=7

# ── Auto-remediação de scrub btrfs (G1) ──
# 0 = só reporta (default). 1 = oferece iniciar `btrfs scrub start` quando o
# último scrub em / estiver ausente ou mais antigo que BTRFS_SCRUB_MAX_DAYS.
# Exige confirmação interativa ou --yes; nunca roda sob --mode doctor/--dry-run.
AUTO_BTRFS_SCRUB=0

# ── Auto-remediação de pendências finais ──
# 0 = só reporta (default). 1 = quando a "Verificação final de pendências"
# achar updates oficiais acionáveis (base sincronizada depois do upgrade) ou
# pendências AUR, aplica pacman -Syu --noconfirm (e retry paru -Sua).
# Nunca roda sob --mode doctor/--dry-run/--no-repair.
AUTO_FIX_FINAL_PENDING=0

# ── Auto-remediação de deps Python ausentes ──
# 0 = só reporta (default). 1 = o step 'Auto-remediar deps Python ausentes'
# instala com 'pip install --user' as dependências AUSENTES de pacotes pip
# --user apontadas pelo pip check (ex.: 'fvs requires orjson, which is not
# installed'). Aditivo — a dep não existe em nenhum site, nunca toca o pacman.
# Conflitos de versão ('requires X, but you have Y') seguem manuais.
# Nunca roda sob --mode doctor/--dry-run/--no-repair.
AUTO_FIX_PIP_DEPS=0

# ── Auto-remediação do config MCP do Codex ──
# 1 = ligado (default). O step 'Auto-remediar config MCP do Codex' remove de
# ~/.codex/config.toml tabelas declaradas duas vezes QUANDO o bloco duplicado,
# parseado isoladamente, é idêntico à primeira ocorrência. Caso recorrente:
# 'headroom init codex' reanexa [mcp_servers.headroom_memory] no fim do arquivo
# a cada atualização do headroom; o TOML passa a ser inválido e o Codex perde
# TODOS os mcp_servers de uma vez. Sempre grava backup .bak-<data>-dupfix e faz
# rollback se o arquivo não voltar a parsear. Duplicata com conteúdo divergente
# nunca é removida — vira todo para decisão humana.
# Nunca roda sob --mode doctor/--dry-run/--no-repair.
AUTO_FIX_CODEX_MCP=1

# ── Merge automático de .pacnew ──
# 0 = só reporta (default). 1 = mescla sozinho os .pacnew em que a configuração
# ATIVA do arquivo atual cabe inteira no .pacnew (o caso comum: o usuário só
# descomentou linhas e o pacote só mexeu em comentários/opções novas). O merge
# parte do .pacnew e reinsere as linhas ativas byte a byte; se qualquer diretiva
# em vigor mudasse, o arquivo é recusado e segue como decisão manual. Sempre
# grava backup <arquivo>.full-upgrade.bak.<timestamp>. /etc/sudoers, passwd,
# shadow, group, gshadow, fstab e crypttab nunca entram no merge automático.
# Nunca roda sob --mode doctor/--dry-run/--no-repair.
AUTO_MERGE_PACNEW=0

# Containers rodando com imagem antiga depois do pull (o restart não troca a
# imagem). 1 = recria só os serviços de Compose afetados com
# `docker compose ... up -d --no-deps --force-recreate`, usando projeto e
# arquivos gravados nos rótulos do container (volumes e configuração
# preservados) e reverifica a imagem; reinicia o serviço, então um job em
# andamento (ex.: gitlab-runner) é interrompido. Containers fora do Compose
# seguem como TODO. 0 = só reporta o comando.
AUTO_RECREATE_STALE_CONTAINERS=0

# API do GitHub. Anônima, ela limita a 60 requisições/hora por IP: num run
# completo o limite esgota e updaters nativos (bun, hermes, tokensave) caem em
# HTTP 403. O full-upgrade consulta a API com token de, nesta ordem:
# GITHUB_TOKEN/GH_TOKEN, este arquivo, `gh auth token`. Aos updaters de
# terceiros (bun, hermes) só vai o token deste arquivo (ou do ambiente).
# Recomendado: token fine-grained com "Public repositories (read-only)" e
# nenhuma permissão (github.com/settings/personal-access-tokens/new), gravado
# com: install -m600 /dev/stdin ~/.config/full-upgrade/github-token
# Arquivo legível por grupo/outros é ignorado.
GITHUB_TOKEN_FILE="$HOME/.config/full-upgrade/github-token"
# 1 = sem token dedicado, entrega o token do `gh` aos updaters de terceiros.
# Ele costuma ter escopos repo/workflow/delete_repo: um updater comprometido
# poderia usá-lo contra os seus repositórios. Prefira o token dedicado.
GITHUB_UPDATER_TOKEN_FROM_GH=0

# Plugins de agentes que nunca devem ficar instalados (nome do plugin ou do
# marketplace, separados por espaço ou vírgula). Os steps de plugins do Codex
# e do Claude Code os desinstalam antes de renovar os marketplaces. Desligar
# a skill por caminho no config.toml do Codex não basta: o caminho inclui a
# versão, e o upgrade seguinte instala outra. Ex.: AI_PLUGIN_BLOCKLIST="meu-plugin"
AI_PLUGIN_BLOCKLIST=""

# ── Política de Secure Boot no --audit ──
# 0 = Secure Boot desabilitado é postura informativa (default; nem toda máquina
# usa Secure Boot). 1 = classifica como severidade média em ambientes estritos.
SECURE_BOOT_STRICT=0

# ── Relatório automático ao fim do run (G3) ──
# 0 = desliga (default). 1 = grava o relatório Markdown do run concluído em
# ~/.cache/system-upgrade/full-upgrade-<run_id>.md (mesmo conteúdo de --report).
REPORT_ON_FINISH=0

# ── Notificação desktop ao fim do run (I4) ──
# 1 = envia resumo (ok/warn/todo/fail/skip) via notify-send ao final, com
# urgência conforme o pior status. 0 = desliga (default).
NOTIFY_ON_FINISH=0

# ── MCP servers (H6) ──
# 0 = só doctor read-only (default). 1 = reservado para futura atualização
# automática de MCP servers npm/uvx; ainda não muta nesta versão.
MCP_AUTO_UPDATE=0

# ── Hub MCP do claude-env ──
# 1 = ligado (default). O step 'Sincronizar hub MCP (claude-env)' roda
# scripts/mcp_render.py depois dos updates de IA: updates de CLIs, 'headroom init',
# 'tokensave install' etc. reescrevem configs de MCP e o render as realinha ao hub
# (CLAUDE_ENV_DIR/mcp/servers.json), sem segredos (só referências ${VAR}).
# Idempotente: só grava quando algo divergiu, sempre com backup.
MCP_HUB_RENDER=1
# 1 = ligado (default). O step 'Sincronizar memória Headroom' roda o
# agent-memory-sync do claude-env depois do hub: hooks 'headroom init hook
# ensure', perfis init-*, headroom_memory no wrapper e stores por repositório.
HEADROOM_MEMORY_SYNC=1
# 1 = só chama `claude plugin update` nos plugins cuja versão/sha mudou no marketplace
CLAUDE_PLUGIN_PREFILTER=1
CLAUDE_ENV_DIR="${HOME}/claude-env"

# ── Auto-update do Ollama (H2) ──
# 0 = só reporta a versão (default). 1 = reexecuta o instalador oficial
# (curl -fsSL https://ollama.com/install.sh | sh) no step "Atualizar Ollama".
OLLAMA_SELF_UPDATE=0

# ── CLIProxyAPI (release do GitHub fora de pacote) ──
# Versões mantidas em <home>/versions (a em uso + rollback; mínimo 1).
CLIPROXYAPI_KEEP_VERSIONS=2
# 1 = reinicia o serviço de usuário após o update; se não subir, volta o binário anterior.
CLIPROXYAPI_RESTART_SERVICE=1
CLIPROXYAPI_SERVICE="cliproxyapi.service"

# ── T3 Code (app desktop e serviço em segundo plano) ──
# Canal: auto (o das versões instaladas) | nightly | stable | preview.
T3CODE_CHANNEL="auto"
# Reinício do serviço no update: auto (só sem agentes ativos; senão baixa a
# versão e deixa um todo com 't3 service restart') | always | never.
T3CODE_SERVICE_RESTART="auto"
# 1 = reconstrói o t3code-bin local sobre a nightly com a receita do AUR.
T3CODE_DESKTOP_REBUILD=1
T3CODE_SERVICE_HOME="$HOME/.t3"
T3CODE_BIN=""            # vazio = $T3CODE_SERVICE_HOME/bin/t3, depois o PATH

# ── Plugins Zsh avulsos (clones git fora do Oh My Zsh) ──
# Vazio = detecta ~/.local/share/zsh-*, ~/.zsh/plugins/*, $ZDOTDIR/plugins/*.
ZSH_STANDALONE_PLUGIN_DIRS=""

# ── Componentes fora de gerenciador (Série W) ──
# 1 = renova os modelos baixados do Ollama (cada pull pode ter dezenas de GB).
OLLAMA_MODELS_UPDATE=0
# GE-Proton mantidos depois de instalar um novo (0 = nunca remove; o Steam fixa por jogo).
PROTON_GE_KEEP=0
#PROTON_GE_DIR="$HOME/.local/share/Steam/compatibilitytools.d"
# Diretórios com AppImages (vazio = ~/Applications ~/AppImages ~/.local/bin ~/.local/opt).
APPIMAGE_DIRS=""
# Famílias Nerd Fonts gerenciadas ficam em <dir>/<Família> (vazio = ~/.local/share/fonts/NerdFonts).
NERD_FONTS_DIR=""
#EXPLOITDB_DIR="/opt/exploitdb"

# ── Extensões de IDE (H3) ──
# Lista (separada por espaço) de CLIs VSCode-family cujas extensões atualizar.
# Vazio = autodetect (code cursor codium code-insiders vscodium).
IDE_EXT_CLIS=""

# ── Listas de ignore ──
FULL_UPGRADE_AUR_IGNORE=""
# Se Poetry fixa poetry-core, poetry-core entra no ignore efetivo automaticamente.
FULL_UPGRADE_PIP_USER_IGNORE=""
# Ferramentas uv fixadas de propósito por restrição no uv-receipt.toml: o step
# de ferramentas uv não acusa que ficaram atrás da última versão do PyPI.
FULL_UPGRADE_UV_TOOL_HOLD_IGNORE=""
# IDs estáveis de integrações opcionais desabilitadas (openclaw, coderabbit, artcraft, cua-driver, t3code).
FULL_UPGRADE_DISABLED_INTEGRATIONS=""
# Units systemd saciadas da auditoria de libs antigas (needrestart/checkservices):
# não são reportadas como pendência nem candidatas a reinício. Use para units cujo
# reinício quebraria sessão/rede (ex.: upgrade por SSH/Wi-Fi) e que ficarão com
# libs velhas até reboot por decisão consciente. Globs permitidos.
# Ex: STALE_SERVICES_IGNORE="NetworkManager.service"
STALE_SERVICES_IGNORE=""
# Executáveis saciados do Doctor de crash recorrente (coredump): já conhecidos
# como esperados (ex.: probe ativo que sonda streams hostis de propósito) não
# viram TODO mesmo crashando com frequência. Globs permitidos, separados por
# espaço. Compara pelo basename do executável (coluna EXE do coredumpctl list).
# Ex: COREDUMP_IGNORE_EXE="ffmpeg"
COREDUMP_IGNORE_EXE=""

# ── Overrides de path (vazio = auto-detecta) ──
# GCLOUD_BIN="$HOME/google-cloud-sdk/bin/gcloud"
# COPILOT_BIN="$HOME/.local/bin/copilot"
# MIMO_BIN="$HOME/.mimocode/bin/mimo"
# CLIPROXYAPI_BIN="$HOME/.local/bin/cli-proxy-api"
# DMS_PLUGINS_DIR="$HOME/.config/dms/plugins"
# OPENCLAW_BIN="/usr/local/bin/openclaw"
# ARTCRAFT_DIR="$HOME/development/artcraft"
# ORCA_IDE_BIN="$HOME/.local/bin/stably-orca"
# ANTIGRAVITY_BIN="/usr/bin/antigravity"
# ANTIGRAVITY_IDE_BIN="/usr/bin/antigravity-ide"

# ── Auto-atualização do próprio full-upgrade ──
FULL_UPGRADE_REPO="bernardopg/full-upgrade"
FULL_UPGRADE_UPDATE_CHANNEL="release"
EOF
}

show_config() {
  local cache_dir="${XDG_CACHE_HOME:-${HOME}/.cache}/system-upgrade"

  printf '%s%sConfiguração do full-upgrade%s\n' "$C_BOLD" "$C_CYAN" "$C_RESET"
  printf '%s%s%s\n' "$C_BOLD" "$(ui_hr "$HR_LIGHT")" "$C_RESET"

  # ── Caminhos ──
  printf '%sCaminhos%s\n' "$C_BOLD" "$C_RESET"
  if [[ -f "$FU_CONFIG_FILE" ]]; then
    _cfg_kv "config" "$FU_CONFIG_FILE ${C_GREEN}(${SYM_OK} carregado)${C_RESET}"
  else
    _cfg_kv "config" "$FU_CONFIG_FILE ${C_YELLOW}(${SYM_SKIP} não existe — usando defaults)${C_RESET}"
  fi
  _cfg_kv "steps.d (empacotado)" "${FU_ROOT}/steps.d"
  _cfg_kv "steps.d (usuário)" "${FU_CONFIG_DIR}/steps.d"
  _cfg_kv "logs/cache" "$cache_dir"
  printf '\n'

  # ── Validação de chaves (typo-guard, L4) ──
  if [[ -f "$FU_CONFIG_FILE" ]]; then
    local _lint _key _sug _n=0
    _lint="$(config_lint_keys "$FU_CONFIG_FILE")"
    if [[ -n "$_lint" ]]; then
      printf '%sChaves não reconhecidas%s %s(possível erro de digitação)%s\n' \
        "$C_BOLD" "$C_RESET" "$C_DIM" "$C_RESET"
      while IFS='|' read -r _key _sug; do
        [[ -n "$_key" && -n "$_sug" ]] || continue
        printf '  %s%s%s%s → talvez %s%s%s?%s\n' \
          "$C_YELLOW" "$SYM_WARN" "$C_RESET" " $_key" "$C_BOLD" "$_sug" "$C_RESET" ""
        _n=$((_n + 1))
      done <<< "$_lint"
      printf '\n'
    fi
  fi

  # ── Valores efetivos em uso ──
  printf '%sValores efetivos em uso%s %s(config + defaults + auto-detecção)%s\n' \
    "$C_BOLD" "$C_RESET" "$C_DIM" "$C_RESET"
  _cfg_kv "LANG_OVERRIDE" "$LANG_OVERRIDE"
  _cfg_kv "ENABLE_CUSTOM_TOOLS" "$ENABLE_CUSTOM_TOOLS"
  _cfg_kv "SNAPSHOT_TOOL" "$SNAPSHOT_TOOL"
  _cfg_kv "SNAPSHOT_MIN_FREE_GIB" "$SNAPSHOT_MIN_FREE_GIB"
  _cfg_kv "SNAPSHOT_KEEP" "$SNAPSHOT_KEEP"
  _cfg_kv "TIMESHIFT_CLOUD_BACKUP" "$TIMESHIFT_CLOUD_BACKUP"
  _cfg_kv "TIMESHIFT_CLOUD_KEEP" "$TIMESHIFT_CLOUD_KEEP"
  _cfg_kv "TIMESHIFT_CLOUD_REPOSITORY" "$TIMESHIFT_CLOUD_REPOSITORY"
  _cfg_kv "TIMESHIFT_CLOUD_PASSWORD_FILE" "$TIMESHIFT_CLOUD_PASSWORD_FILE"
  _cfg_kv "TIMESHIFT_CLOUD_RCLONE_CONFIG" "$TIMESHIFT_CLOUD_RCLONE_CONFIG"
  _cfg_kv "TIMESHIFT_CLOUD_EXCLUDE_FILE" "$TIMESHIFT_CLOUD_EXCLUDE_FILE"
  _cfg_kv "TIMESHIFT_CLOUD_PROGRESS_INTERVAL" "$TIMESHIFT_CLOUD_PROGRESS_INTERVAL"
  _cfg_kv "TIMESHIFT_CLOUD_COOLDOWN_DAYS" "$TIMESHIFT_CLOUD_COOLDOWN_DAYS"
  _cfg_kv "HOMELAB_BACKUP" "$HOMELAB_BACKUP"
  _cfg_kv "HOMELAB_BACKUP_REPOSITORY" "$HOMELAB_BACKUP_REPOSITORY"
  _cfg_kv "HOMELAB_BACKUP_PASSWORD_FILE" "$HOMELAB_BACKUP_PASSWORD_FILE"
  _cfg_kv "HOMELAB_BACKUP_EXCLUDE_FILE" "$HOMELAB_BACKUP_EXCLUDE_FILE"
  _cfg_kv "HOMELAB_BACKUP_KEEP" "$HOMELAB_BACKUP_KEEP"
  _cfg_kv "HOMELAB_BACKUP_COOLDOWN_DAYS" "$HOMELAB_BACKUP_COOLDOWN_DAYS"
  _cfg_kv "HOMELAB_BACKUP_KEEP_DAILY" "$HOMELAB_BACKUP_KEEP_DAILY"
  _cfg_kv "HOMELAB_BACKUP_KEEP_WEEKLY" "$HOMELAB_BACKUP_KEEP_WEEKLY"
  _cfg_kv "HOMELAB_BACKUP_KEEP_MONTHLY" "$HOMELAB_BACKUP_KEEP_MONTHLY"
  _cfg_kv "HOMELAB_BACKUP_PRUNE_DAYS" "$HOMELAB_BACKUP_PRUNE_DAYS"
  _cfg_kv "HOMELAB_BACKUP_CHECK_DAYS" "$HOMELAB_BACKUP_CHECK_DAYS"
  _cfg_kv "HOMELAB_BACKUP_CHECK_SUBSET" "$HOMELAB_BACKUP_CHECK_SUBSET"
  _cfg_kv "HOMELAB_BACKUP_STALE_DAYS" "$HOMELAB_BACKUP_STALE_DAYS"
  _cfg_kv "HOMELAB_BACKUP_PROGRESS_INTERVAL" "$HOMELAB_BACKUP_PROGRESS_INTERVAL"
  _cfg_kv "MIRROR_TOOL" "$MIRROR_TOOL"
  _cfg_kv "MIRROR_MAX_AGE_DAYS" "$MIRROR_MAX_AGE_DAYS"
  _cfg_kv "AUR_HELPER" "${AUR_HELPER:-(nenhum)}"
  _cfg_kv "PRIV_CMD" "${PRIV_CMD:-sudo}"
  _cfg_kv "MIN_FREE_GIB" "$MIN_FREE_GIB"
  _cfg_kv "MIN_BOOT_FREE_MIB" "$MIN_BOOT_FREE_MIB"
  _cfg_kv "BACKUP_CONFIGS" "$BACKUP_CONFIGS"
  _cfg_kv "BACKUP_KEEP" "$BACKUP_KEEP"
  _cfg_kv "BACKUP_PATHS" "$BACKUP_PATHS"
  _cfg_kv "BTRFS_SCRUB_MAX_DAYS" "$BTRFS_SCRUB_MAX_DAYS"
  _cfg_kv "BTRFS_DEVICE_STATS_ACK_SHA256" "$BTRFS_DEVICE_STATS_ACK_SHA256"
  _cfg_kv "BOOT_TIME_WARN_S" "$BOOT_TIME_WARN_S"
  _cfg_kv "FWUPD_HSI_MIN" "$FWUPD_HSI_MIN"
  _cfg_kv "FWUPD_RUNTIME_ACCEPT" "$FWUPD_RUNTIME_ACCEPT"
  _cfg_kv "ARCH_AUDIT_UNFIXED_POLICY" "$ARCH_AUDIT_UNFIXED_POLICY"
  _cfg_kv "KNOWN_FINDINGS_POLICY" "$KNOWN_FINDINGS_POLICY"
  _cfg_kv "NETWORK_GATE" "${NETWORK_GATE:-1}"
  _cfg_kv "NETWORK_GATE_HOST" "${NETWORK_GATE_HOST:-archlinux.org}"
  _cfg_kv "NETWORK_GATE_WAIT_S" "${NETWORK_GATE_WAIT_S:-20}"
  _cfg_kv "DOCKER_INFO_TIMEOUT_S" "$DOCKER_INFO_TIMEOUT_S"
  _cfg_kv "DOCKER_PULL_JOBS" "$DOCKER_PULL_JOBS"
  _cfg_kv "CLAUDE_PLUGIN_PREFILTER" "$CLAUDE_PLUGIN_PREFILTER"
  _cfg_kv "ORPHAN_CLEANUP_MAX_ROUNDS" "$ORPHAN_CLEANUP_MAX_ROUNDS"
  _cfg_kv "ORPHAN_KEEP_DEBUG" "$ORPHAN_KEEP_DEBUG"
  _cfg_kv "COREDUMP_KEEP_DAYS" "$COREDUMP_KEEP_DAYS"
  _cfg_kv "CODEX_TMP_KEEP_DAYS" "$CODEX_TMP_KEEP_DAYS"
  _cfg_kv "UV_PYTHON_SCAN_DIRS" "$UV_PYTHON_SCAN_DIRS"
  _cfg_kv "AUTO_FIX_RUST_CVES" "$AUTO_FIX_RUST_CVES"
  _cfg_kv "RUST_CVE_REBUILD_TTL_D" "$RUST_CVE_REBUILD_TTL_D"
  _cfg_kv "AUTO_BTRFS_SCRUB" "$AUTO_BTRFS_SCRUB"
  _cfg_kv "AUTO_FIX_FINAL_PENDING" "$AUTO_FIX_FINAL_PENDING"
  _cfg_kv "AUTO_FIX_PIP_DEPS" "$AUTO_FIX_PIP_DEPS"
  _cfg_kv "AUTO_FIX_CODEX_MCP" "$AUTO_FIX_CODEX_MCP"
  _cfg_kv "AUTO_MERGE_PACNEW" "$AUTO_MERGE_PACNEW"
  _cfg_kv "AUTO_RECREATE_STALE_CONTAINERS" "$AUTO_RECREATE_STALE_CONTAINERS"
  # Nunca imprime o token: só de onde ele viria.
  local _gh_tok_state="ausente"
  if [[ -n "${GITHUB_TOKEN:-${GH_TOKEN:-}}" ]]; then
    _gh_tok_state="via ambiente (GITHUB_TOKEN/GH_TOKEN)"
  else
    github_token_from_file >/dev/null 2>&1; case $? in
      0) _gh_tok_state="presente" ;;
      2) _gh_tok_state="IGNORADO: permissão aberta demais (use chmod 600)" ;;
    esac
  fi
  _cfg_kv "GITHUB_TOKEN_FILE" "${GITHUB_TOKEN_FILE} [${_gh_tok_state}]"
  _cfg_kv "GITHUB_UPDATER_TOKEN_FROM_GH" "$GITHUB_UPDATER_TOKEN_FROM_GH"
  _cfg_kv "SECURE_BOOT_STRICT" "$SECURE_BOOT_STRICT"
  _cfg_kv "REPORT_ON_FINISH" "$REPORT_ON_FINISH"
  _cfg_kv "NOTIFY_ON_FINISH" "$NOTIFY_ON_FINISH"
  _cfg_kv "TRAY_CHECK_INTERVAL_M" "$TRAY_CHECK_INTERVAL_M"
  _cfg_kv "TRAY_TERMINAL" "${TRAY_TERMINAL:-(auto)}"
  _cfg_kv "TRAY_NOTIFICATIONS" "$TRAY_NOTIFICATIONS"
  _cfg_kv "TRAY_BADGE" "$TRAY_BADGE"
  _cfg_kv "TRAY_ICON_COLOR" "$TRAY_ICON_COLOR"
  _cfg_kv "AI_PLUGIN_BLOCKLIST" "${AI_PLUGIN_BLOCKLIST:-(vazia)}"
  _cfg_kv "AGENT_SKILLS_TIMEOUT_S" "$AGENT_SKILLS_TIMEOUT_S"
  _cfg_kv "MCP_AUTO_UPDATE" "$MCP_AUTO_UPDATE"
  _cfg_kv "MCP_HUB_RENDER" "$MCP_HUB_RENDER"
  _cfg_kv "HEADROOM_MEMORY_SYNC" "$HEADROOM_MEMORY_SYNC"
  _cfg_kv "AGENT_MEMORY_SYNC_BIN" "${AGENT_MEMORY_SYNC_BIN:-(auto)}"
  _cfg_kv "CLAUDE_ENV_DIR" "$CLAUDE_ENV_DIR"
  _cfg_kv "OLLAMA_SELF_UPDATE" "$OLLAMA_SELF_UPDATE"
  _cfg_kv "CLIPROXYAPI_KEEP_VERSIONS" "$CLIPROXYAPI_KEEP_VERSIONS"
  _cfg_kv "CLIPROXYAPI_RESTART_SERVICE" "$CLIPROXYAPI_RESTART_SERVICE"
  _cfg_kv "CLIPROXYAPI_SERVICE" "$CLIPROXYAPI_SERVICE"
  _cfg_kv "T3CODE_CHANNEL" "$T3CODE_CHANNEL"
  _cfg_kv "T3CODE_SERVICE_RESTART" "$T3CODE_SERVICE_RESTART"
  _cfg_kv "T3CODE_DESKTOP_REBUILD" "$T3CODE_DESKTOP_REBUILD"
  _cfg_kv "T3CODE_SERVICE_HOME" "$T3CODE_SERVICE_HOME"
  _cfg_kv "T3CODE_BIN" "${T3CODE_BIN:-(auto)}"
  _cfg_kv "ZSH_STANDALONE_PLUGIN_DIRS" "${ZSH_STANDALONE_PLUGIN_DIRS:-(autodetect)}"
  _cfg_kv "OLLAMA_MODELS_UPDATE" "$OLLAMA_MODELS_UPDATE"
  _cfg_kv "PROTON_GE_KEEP" "$PROTON_GE_KEEP"
  _cfg_kv "PROTON_GE_DIR" "${PROTON_GE_DIR:-(autodetect)}"
  _cfg_kv "APPIMAGE_DIRS" "${APPIMAGE_DIRS:-(autodetect)}"
  _cfg_kv "NERD_FONTS_DIR" "${NERD_FONTS_DIR:-(~/.local/share/fonts/NerdFonts)}"
  _cfg_kv "EXPLOITDB_DIR" "${EXPLOITDB_DIR:-(autodetect)}"
  _cfg_kv "IDE_EXT_CLIS" "${IDE_EXT_CLIS:-(autodetect)}"
  _cfg_kv "FULL_UPGRADE_REPO" "$FULL_UPGRADE_REPO"
  _cfg_kv "FULL_UPGRADE_UPDATE_CHANNEL" "$FULL_UPGRADE_UPDATE_CHANNEL"
  printf '\n'

  # ── Listas de ignore (env + config) ──
  printf '%sListas de ignore%s\n' "$C_BOLD" "$C_RESET"
  _cfg_kv "FULL_UPGRADE_AUR_IGNORE" "$FULL_UPGRADE_AUR_IGNORE" "<nenhum>"
  _cfg_kv "FULL_UPGRADE_PIP_USER_IGNORE" "$FULL_UPGRADE_PIP_USER_IGNORE" "<nenhum>"
  _cfg_kv "FULL_UPGRADE_UV_TOOL_HOLD_IGNORE" "$FULL_UPGRADE_UV_TOOL_HOLD_IGNORE" "<nenhum>"
  _cfg_kv "FULL_UPGRADE_SKIP" "$FULL_UPGRADE_SKIP" "<nenhum>"
  _cfg_kv "FULL_UPGRADE_DISABLED_INTEGRATIONS" "$FULL_UPGRADE_DISABLED_INTEGRATIONS" "<nenhuma>"
  _cfg_kv "STALE_SERVICES_IGNORE" "$STALE_SERVICES_IGNORE" "<nenhum>"
  _cfg_kv "COREDUMP_IGNORE_EXE" "$COREDUMP_IGNORE_EXE" "<nenhum>"
  printf '\n'

  # ── Paths de tools (auto-detectados ou via override) ──
  printf '%sPaths de tools%s %s(vazio = não encontrado/desabilitado)%s\n' \
    "$C_BOLD" "$C_RESET" "$C_DIM" "$C_RESET"
  _cfg_kv "GCLOUD_BIN" "$GCLOUD_BIN" "<não encontrado>"
  _cfg_kv "COPILOT_BIN" "$COPILOT_BIN" "<não encontrado>"
  _cfg_kv "MIMO_BIN" "$MIMO_BIN" "<não encontrado>"
  _cfg_kv "CLIPROXYAPI_BIN" "$CLIPROXYAPI_BIN" "<auto>"
  _cfg_kv "OPENCLAW_BIN" "$OPENCLAW_BIN" "<não encontrado>"
  _cfg_kv "ARTCRAFT_DIR" "$ARTCRAFT_DIR"
  _cfg_kv "ORCA_IDE_BIN" "$ORCA_IDE_BIN" "<não encontrado>"
  _cfg_kv "ANTIGRAVITY_BIN" "$ANTIGRAVITY_BIN" "<não encontrado>"
  _cfg_kv "ANTIGRAVITY_IDE_BIN" "$ANTIGRAVITY_IDE_BIN" "<não encontrado>"
  _cfg_kv "DMS_PLUGINS_DIR" "$DMS_PLUGINS_DIR"
  printf '\n'

  # ── Config de exemplo ──
  printf '%sConfig de exemplo%s %s(copie para %s)%s\n' \
    "$C_BOLD" "$C_RESET" "$C_DIM" "$FU_CONFIG_FILE" "$C_RESET"
  printf '%s%s%s\n' "$C_DIM" "$(ui_hr "$HR_LIGHT")" "$C_RESET"
  print_config_example
  printf '%s%s%s\n' "$C_DIM" "$(ui_hr "$HR_LIGHT")" "$C_RESET"

  # ── Dica ──
  printf '\n'
  if [[ -f "$FU_CONFIG_FILE" ]]; then
    printf '%sDica:%s edite %s para sobrescrever os valores acima.\n' \
      "$C_BOLD" "$C_RESET" "$FU_CONFIG_FILE"
  else
    printf '%sDica:%s crie o config copiando o exemplo:\n' "$C_BOLD" "$C_RESET"
    printf '  mkdir -p %s\n' "$FU_CONFIG_DIR"
    if [[ -r "${FU_ROOT}/config.example" ]]; then
      printf '  cp %s %s\n' "${FU_ROOT}/config.example" "$FU_CONFIG_FILE"
    else
      printf '  full-upgrade --config-example > %s\n' "$FU_CONFIG_FILE"
    fi
  fi
}

# Step custom só roda se: tools custom habilitados E a função foi carregada de steps.d/.
# Uso: custom_step_or_skip "Nome do step" funcao_impl
custom_step_or_skip() {
  local name="$1" fn="$2"
  if (( ${ENABLE_CUSTOM_TOOLS:-0} == 0 )); then
    step_skip "$name" "requer ENABLE_CUSTOM_TOOLS=1"
  elif ! declare -F "$fn" >/dev/null 2>&1; then
    step_skip "$name" "função ${fn} não carregada de steps.d/"
  else
    run_step "$name" "$fn"
  fi
}
