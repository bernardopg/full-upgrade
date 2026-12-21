# Configuração

O full-upgrade funciona sem configuração. Para personalizar, use o TUI ou edite
`~/.config/full-upgrade/config`. Para usar outro arquivo, exporte
`FU_CONFIG_FILE` (ou `FU_CONFIG_DIR`, que também muda onde ficam os
`steps.d/` do usuário) antes de rodar.

## TUI interativo (recomendado)

```bash
full-upgrade --config-tui
```

- TUI em Bash puro, sem dependências: liga e desliga steps do catálogo e edita
  **todas** as chaves da referência abaixo (bool, enum, número, texto, caminho,
  lista) com filtro e popup de detalhe. A exceção é `FULL_UPGRADE_SKIP`, que
  a tela Steps edita.
- Cada parâmetro mostra a seção entre colchetes (`[Backup homelab]`,
  `[Doctor]`…); o filtro `/` casa chave, descrição e seção, então `/backup`
  lista só os parâmetros de backup.
- No prompt de edição, Enter vazio cancela e `-` limpa a chave (volta ao
  padrão ou à autodetecção).
- As alterações de **Steps** e **Parâmetros** valem juntas durante a sessão,
  mesmo ao trocar de tela.
- Todo salvamento passa por uma revisão com diff, paginada para terminais
  baixos.
- A gravação consolida chaves duplicadas, preserva comentários e guarda os 5
  configs anteriores em `config.bak.<timestamp>`.
- O TUI grava só no arquivo: skips vindos do ambiente não aparecem nele.

Teclas em `full-upgrade --help tui`.

## Arquivo de config

```bash
mkdir -p ~/.config/full-upgrade
full-upgrade --config-example > ~/.config/full-upgrade/config
$EDITOR ~/.config/full-upgrade/config
full-upgrade --config    # valores efetivos (config + defaults + autodetecção)
```

O arquivo é carregado com `source`: use sintaxe Bash válida. O `--config`
também aponta chaves com cara de erro de digitação e sugere a correta.

## Referência das chaves

### Geral e filtros

| Chave | Default | Descrição |
| --- | --- | --- |
| `FULL_UPGRADE_SKIP` | vazio | Nomes exatos de steps a pular, separados por vírgula. Ambiente e config são unidos. |
| `FULL_UPGRADE_DISABLED_INTEGRATIONS` | vazio | IDs estáveis de integrações desligadas: `openclaw`, `coderabbit`, `artcraft`, `cua-driver`, `t3code`. |
| `ENABLE_CUSTOM_TOOLS` | `0` | Liga Burp/Wireshark (que instalam pacote) e os plugins de `~/.config/full-upgrade/steps.d/`. |
| `AUR_HELPER` | auto | `paru`, `yay` ou `pikaur`; vazio autodetecta nessa ordem. |
| `PRIV_CMD` | auto | `sudo`, `doas`, `run0` ou `sudo-rs`; vazio usa `sudo`. |
| `LANG_OVERRIDE` | `auto` | Reservado (`auto`, `pt`, `en`); a saída é majoritariamente PT-BR. |
| `REPORT_ON_FINISH` | `0` | `1` grava o relatório Markdown do run ao final. |
| `NOTIFY_ON_FINISH` | `0` | `1` envia notificação desktop com o resumo ao final. |
| `GITHUB_TOKEN_FILE` | `~/.config/full-upgrade/github-token` | Token GitHub dedicado (modo `600`). Evita o rate limit de 60 req/h da API anônima. Sem ele, usa `GITHUB_TOKEN`/`GH_TOKEN` ou `gh auth token`. Recomendado: fine-grained, só leitura de repos públicos. |
| `GITHUB_UPDATER_TOKEN_FROM_GH` | `0` | `1` entrega o token do `gh` também aos updaters de terceiros. Prefira o token dedicado. |

### Preflight, snapshots e backup

| Chave | Default | Descrição |
| --- | --- | --- |
| `MIN_FREE_GIB` | `2` | Espaço mínimo livre em `/`. |
| `MIN_BOOT_FREE_MIB` | `200` | Espaço mínimo livre em `/boot`. |
| `SNAPSHOT_TOOL` | `auto` | `auto`, `snapper`, `timeshift` ou `none`. |
| `SNAPSHOT_MIN_FREE_GIB` | `2` | Abaixo disso o snapshot é pulado com aviso; `0` desliga a checagem. |
| `SNAPSHOT_KEEP` | `5` | Snapshots `full-upgrade pré-upgrade` mantidos na limpeza. |
| `BACKUP_CONFIGS` | `1` | Arquiva configs críticas de `/etc` em `tar.zst` antes das mutações. |
| `BACKUP_KEEP` | `5` | Tarballs mantidos (mínimo 1 com o backup ligado). |
| `BACKUP_PATHS` | lista de `/etc` | Caminhos arquivados, separados por espaço. |
| `TIMESHIFT_CLOUD_BACKUP` | `0` | `1` replica o snapshot Timeshift mais recente (`@` + `@home`) num repositório Restic criptografado. |
| `TIMESHIFT_CLOUD_KEEP` | `3` | Versões mantidas no repositório remoto. |
| `TIMESHIFT_CLOUD_REPOSITORY` | `rclone:onedrive:full-upgrade/timeshift` | Repositório Restic (qualquer backend Restic/rclone). |
| `TIMESHIFT_CLOUD_PASSWORD_FILE` | `~/.config/full-upgrade/restic-timeshift-password` | Senha do Restic. Perdê-la torna o backup irrecuperável. |
| `TIMESHIFT_CLOUD_RCLONE_CONFIG` | `~/.config/rclone/rclone.conf` | Config do rclone com o remote. |
| `TIMESHIFT_CLOUD_EXCLUDE_FILE` | `~/.config/full-upgrade/restic-timeshift-excludes` | Padrões Restic para omitir caches e artefatos. |
| `TIMESHIFT_CLOUD_PROGRESS_INTERVAL` | `60` | Segundos entre heartbeats do upload. |
| `TIMESHIFT_CLOUD_COOLDOWN_DAYS` | `7` | Dias mínimos entre envios; dentro da janela o step vira `skip`. `0` envia em todo run. O carimbo do último envio fica em `~/.local/state/full-upgrade/timeshift-cloud-last-ok`. |
| `HOMELAB_BACKUP` | `0` | `1` replica o mesmo snapshot (`@` + `@home`) num repositório Restic de um servidor da rede local, via SFTP. Ver [Salvaguardas](safeguards.md#backup-no-homelab). |
| `HOMELAB_BACKUP_REPOSITORY` | vazio | Repositório Restic, ex.: `sftp:homelab-backup:/srv/nas/backups/meu-host-timeshift`. O host pode ser alias do `~/.ssh/config`, de preferência com uma chave só-SFTP. |
| `HOMELAB_BACKUP_PASSWORD_FILE` | `~/.config/full-upgrade/restic-homelab-password` | Senha do Restic. Perdê-la torna o backup irrecuperável. |
| `HOMELAB_BACKUP_EXCLUDE_FILE` | o mesmo da nuvem | Padrões Restic para omitir caches e artefatos. |
| `HOMELAB_BACKUP_KEEP` | `7` | Versões mantidas no servidor. |
| `HOMELAB_BACKUP_COOLDOWN_DAYS` | `1` | Dias mínimos entre envios; `0` envia em todo run. Carimbo em `~/.local/state/full-upgrade/homelab-backup-last-ok`. |
| `HOMELAB_BACKUP_KEEP_DAILY` | `7` | Versões diárias mantidas, além das últimas (`0` desliga). |
| `HOMELAB_BACKUP_KEEP_WEEKLY` | `4` | Versões semanais mantidas (`0` desliga). |
| `HOMELAB_BACKUP_KEEP_MONTHLY` | `6` | Versões mensais mantidas (`0` desliga). |
| `HOMELAB_BACKUP_PRUNE_DAYS` | `7` | Dias entre `restic prune`; o `forget` roda em todo envio. `0` faz prune em todo envio. |
| `HOMELAB_BACKUP_CHECK_DAYS` | `30` | Dias entre `restic check` do repositório, rodado pelo cliente (`0` desliga). Repositório com erro vira `todo`. |
| `HOMELAB_BACKUP_CHECK_SUBSET` | `5%` | Fração dos dados lida e conferida a cada `check` (`--read-data-subset`). |
| `HOMELAB_BACKUP_STALE_DAYS` | `7` | Com o servidor fora ou o envio falhando, o `warn` vira `todo` quando o último envio passou de N dias (`0` desliga). |
| `HOMELAB_BACKUP_PROGRESS_INTERVAL` | `60` | Segundos entre linhas de progresso do envio. |

### Pacotes e limpeza

| Chave | Default | Descrição |
| --- | --- | --- |
| `MIRROR_TOOL` | `auto` | `auto`, `reflector`, `rate-mirrors` ou `none`. |
| `MIRROR_MAX_AGE_DAYS` | `7` | Pula o refresh se a mirrorlist for mais nova que isso. |
| `FULL_UPGRADE_AUR_IGNORE` | vazio | Pacotes AUR fora do update automático. |
| `ORPHAN_CLEANUP_MAX_ROUNDS` | `5` | Rodadas de remoção de órfãos; sobrou item, vira `todo`. |
| `ORPHAN_KEEP_DEBUG` | `1` | Não remove como órfão o pacote `-debug` que o makepkg gera (`OPTIONS=(debug)`) e o yay/paru instala como dependência, enquanto o pacote base estiver instalado. `0` volta a removê-lo. |
| `COREDUMP_KEEP_DAYS` | `7` | Retenção de dumps em `/var/lib/systemd/coredump`. |
| `CODEX_TMP_KEEP_DAYS` | `1` | Retenção dos temp dirs do Codex em `~/.codex/.tmp`. |
| `UV_PYTHON_SCAN_DIRS` | `~/development` | Árvores varridas atrás de `pyvenv.cfg` antes de desinstalar um Python do uv superado; patch citado ali fica. |
| `DOCKER_INFO_TIMEOUT_S` | `5` | Timeout para detectar daemon Docker inacessível. |
| `DOCKER_PULL_JOBS` | `4` | Pulls simultâneos; `1` volta ao modo em série. |

### Linguagens

| Chave | Default | Descrição |
| --- | --- | --- |
| `FULL_UPGRADE_PIP_USER_IGNORE` | vazio | Pacotes `pip --user` fora do update. `poetry-core` entra sozinho quando o Poetry o fixa. |
| `FULL_UPGRADE_UV_TOOL_HOLD_IGNORE` | vazio | Ferramentas uv fixadas de propósito: o step não acusa que estão atrás do PyPI. |
| `RUST_CVE_REBUILD_TTL_D` | `7` | Dias antes de repetir um rebuild cargo que não corrigiu a CVE. Uma advisory nova para o binário força o rebuild antes disso. |
| `GCLOUD_BIN`, `COPILOT_BIN`, `MIMO_BIN`, `CLIPROXYAPI_BIN`, `OPENCLAW_BIN`, `RTK_BIN`, `ORCA_IDE_BIN`, `ANTIGRAVITY_BIN`, `ANTIGRAVITY_IDE_BIN` | auto | Overrides de binário para ferramentas fora do `PATH` da execução. |
| `BURPSUITE_JAVA_BIN` | auto | Java do fallback de instalação do Burp. |

### IA, IDE e plugins

| Chave | Default | Descrição |
| --- | --- | --- |
| `AI_PLUGIN_BLOCKLIST` | vazio | Plugins ou marketplaces que os steps do Codex e do Claude Code desinstalam antes de renovar. |
| `CLAUDE_PLUGIN_PREFILTER` | `1` | Só chama `claude plugin update` nos plugins cuja versão mudou no marketplace; `0` chama em todos. |
| `CLAUDE_NATIVE_VERSIONS_DIR` | `~/.local/share/claude/versions` | Versões do instalador nativo do Claude Code (varridas em busca de downloads truncados). |
| `AGENT_SKILLS_TIMEOUT_S` | `60` | Orçamento do `npx skills update --global`; versão lenta do CLI cai para a última boa. |
| `AI_CLI_VERSION_TIMEOUT_S` | `5` | Limite de cada `<cli> --version` no Doctor. |
| `OLLAMA_SELF_UPDATE` | `0` | `1` reexecuta o instalador oficial do Ollama. |
| `CLIPROXYAPI_KEEP_VERSIONS` | `2` | Versões do CLIProxyAPI mantidas em `<home>/versions` (a em uso e a de rollback); mínimo 1. |
| `CLIPROXYAPI_RESTART_SERVICE` | `1` | Reinicia o serviço de usuário depois do update; se ele não volta ativo, o binário anterior é restaurado. `0` só troca o binário. |
| `CLIPROXYAPI_SERVICE` | `cliproxyapi.service` | Unit `systemctl --user` do CLIProxyAPI. |
| `T3CODE_CHANNEL` | `auto` | Canal do T3 Code: `auto` segue o das versões instaladas (qualquer nightly instalada = `nightly`); `nightly`, `stable` ou `preview` fixam. Vale para o app desktop e para o `t3 update` do serviço. |
| `T3CODE_SERVICE_RESTART` | `auto` | Reinício do serviço no update. `auto` só reinicia sem agentes ativos (`app-t3code-agents.slice` vazia) e fora do próprio T3; senão a versão nova é baixada e entra no próximo start do serviço (o step fecha `ok` com a nota; `t3 service restart` aplica na hora). `always` reinicia mesmo com agentes; `never` nunca reinicia. Com o full-upgrade rodando dentro do T3, nunca reinicia. |
| `T3CODE_DESKTOP_REBUILD` | `1` | Com o `t3code-bin` instalado numa nightly (pacote local, fora do AUR), reconstrói o pacote com a receita do AUR apontada para a nightly mais nova e instala com `pacman -U`. `0` só deixa um `todo`. |
| `T3CODE_SERVICE_HOME` | `~/.t3` | T3 home do serviço em segundo plano (`runtime/service-state.json`). |
| `T3CODE_BIN` | vazio | CLI `t3`; vazio procura `$T3CODE_SERVICE_HOME/bin/t3` e depois o `PATH`. |
| `OLLAMA_MODELS_UPDATE` | `0` | `1` renova os modelos baixados do Ollama (`ollama pull` só traz as camadas que mudaram, mas um modelo pode ter dezenas de GB). |
| `MCP_AUTO_UPDATE` | `0` | `1` renova o cache uv dos servidores MCP uvx. |
| `MCP_HUB_RENDER` | `1` | Realinha as configs MCP de todos os harnesses ao hub `mcp/servers.json` do claude-env. |
| Integração opcional do T3 Code | desativada | Se o renderer do claude-env aceitar `~/.config/claude-env/t3-mcp-webhook`, a etapa do hub solicita uma reconciliação assíncrona. O T3 confirma a leitura do cadastro global em `~/.local/state/claude-env/t3-verified`. A entrega do evento pode anteceder a confirmação. |
| `HEADROOM_MEMORY_SYNC` | `1` | Depois do hub MCP, roda o `agent-memory-sync` do claude-env: um store de memória Headroom por repositório em todos os harnesses (remove hooks `headroom init hook ensure`, estaciona perfis `init-*`, mantém `headroom_memory` no wrapper `headroom-memory-mcp`, liga os stores do proxy a `<repo>/.headroom`). `0` deixa só o `Doctor: memória Headroom` (`--check`). |
| `AGENT_MEMORY_SYNC_BIN` | auto | Caminho do `agent-memory-sync` (vazio: `~/.local/bin` ou `$CLAUDE_ENV_DIR/scripts`). |
| `CLAUDE_ENV_DIR` | `~/claude-env` | Repositório claude-env (hub MCP e renderer). |
| `IDE_EXT_CLIS` | auto | CLIs da família VSCode para atualizar extensões. |
| `FULL_UPGRADE_DMS_PLUGINS_IGNORE` | vazio | Plugins DankMaterialShell fixados (globs permitidos): nunca sofrem fetch, pull nem reset. |
| `DMS_PLUGINS_DIR` | `~/.config/dms/plugins` | Diretório dos plugins DankMaterialShell/Dux Shell. O `dms plugins lock` só é regravado quando ele é o diretório que o próprio `dms` gerencia. |
| `PROTON_GE_KEEP` | `0` | GE-Proton mantidos em `compatibilitytools.d` depois de instalar um novo. `0` nunca remove (o Steam fixa a versão por jogo). |
| `PROTON_GE_DIR` | auto | `compatibilitytools.d` do Steam; vazio usa o que já tem algum GE-Proton. |
| `APPIMAGE_DIRS` | auto | Diretórios com AppImages (espaço ou vírgula). Vazio: `~/Applications`, `~/AppImages`, `~/.local/bin`, `~/.local/opt`. |
| `NERD_FONTS_DIR` | `~/.local/share/fonts/NerdFonts` | Raiz das famílias Nerd Fonts gerenciadas, uma pasta por família com o nome do asset do release (`JetBrainsMono`, `FiraCode`…). |
| `EXPLOITDB_DIR` | auto | Clone git do Exploit-DB; vazio procura `/opt/exploitdb` e `~/exploitdb`. |
| `ZSH_STANDALONE_PLUGIN_DIRS` | auto | Clones git de plugins Zsh fora do Oh My Zsh (espaço ou vírgula; globs e `~` aceitos). Vazio detecta `~/.local/share/zsh-*`, `~/.zsh/plugins/*`, `$ZDOTDIR/plugins/*` e `~/.config/zsh/plugins/*`. |
| `ARTCRAFT_DIR` | `~/development/artcraft` | Inventário da suíte Artcraft. |

### Doctor

| Chave | Default | Descrição |
| --- | --- | --- |
| `BTRFS_SCRUB_MAX_DAYS` | `30` | Alerta se o último scrub de `/` for mais antigo. |
| `BTRFS_DEVICE_STATS_ACK_SHA256` | vazio | Reconhece o estado exato de UUID e contadores por device; qualquer mudança volta a alertar. |
| `BOOT_TIME_WARN_S` | `60` | Alerta se o boot exceder N segundos. |
| `BOOT_LOADER_WARN_S` | `10` | Alerta se o segmento do bootloader (menu GRUB/systemd-boot) exceder N segundos. |
| `SECURE_BOOT_STRICT` | `0` | `1` faz o `--audit` classificar Secure Boot desligado como severidade média; `0` deixa informativo. |
| `FWUPD_HSI_MIN` | `2` | Avisa se o nível HSI ficar abaixo. `1` ou `0` silencia máquina já avaliada. |
| `FWUPD_RUNTIME_ACCEPT` | vazio | Falhas de runtime do HSI (sufixo `!`) aceitas nesta máquina, pelo ID do fwupd (`fwupdmgr security --json`): `Uefi.SecureBoot`, `Kernel.Lockdown`, `Kernel.Swap`… O aviso só some se todas as falhas atuais estiverem na lista; uma falha nova volta a avisar. Requer `jq`. |
| `ARCH_AUDIT_UNFIXED_POLICY` | `new` | `warn` avisa sempre que há CVE sem versão corrigida no tracker. `new` avisa só na primeira vez que um par pacote+CVEs aparece (estado em `~/.cache/system-upgrade/arch-audit-unfixed-seen.txt`). CVE já corrigível nos repos avisa nos dois modos. |
| `KNOWN_FINDINGS_POLICY` | `new` | Achados sem ação local avisam só no primeiro run em que aparecem; depois o step fecha `ok` com uma nota. `always` avisa em todo run. Veja [Achados externos](doctor.md#achados-externos-avisam-uma-vez). |
| `STALE_SERVICES_IGNORE` | vazio | Units (globs) fora da auditoria de libs antigas e do `--restart-services`. |
| `COREDUMP_IGNORE_EXE` | vazio | Executáveis (globs) cujos crashes recorrentes são esperados. Também silencia a linha "dumped core" no Doctor de journal, que mostra o nome cortado em 15 caracteres. |

### Auto-remediação (opt-in)

| Chave | Default | Descrição |
| --- | --- | --- |
| `AUTO_FIX_RUST_CVES` | `0` | `1` remedia CVEs de toolchain Rust. |
| `AUTO_BTRFS_SCRUB` | `0` | `1` inicia o scrub quando vencido. |
| `AUTO_MERGE_PACNEW` | `0` | `1` mescla os `.pacnew` cujo merge preserva exatamente a config ativa (com backup). `sudoers`, `passwd`, `shadow`, `group`, `gshadow`, `fstab` e `crypttab` nunca entram. |
| `AUTO_FIX_PIP_DEPS` | `0` | `1` instala dependências **ausentes** apontadas pelo `pip check`: com `pip install --user` para pacotes pip `--user`; para pacotes do pacman, só a dependência que o PKGBUILD não declarou e que existe no repositório (`pacman -S python-<dep>`, explícito para a limpeza de órfãos não removê-lo; requer sudo sem prompt). |
| `AUTO_RECREATE_STALE_CONTAINERS` | `0` | `1` recria serviços Compose que seguem com imagem antiga (volumes preservados). |
| `AUTO_FIX_FINAL_PENDING` | `0` | `1` aplica `pacman -Syu` (e tenta de novo o AUR) quando a verificação final acha pendências acionáveis. |
| `AUTO_FIX_CODEX_MCP` | `1` | `1` remove do `~/.codex/config.toml` uma tabela MCP duplicada idêntica, com backup e rollback; `0` só reporta. |

### Rede

| Chave | Default | Descrição |
| --- | --- | --- |
| `NETWORK_GATE` | `1` | Espera a conectividade antes dos steps com tag `network`. |
| `NETWORK_GATE_HOST` | `archlinux.org` | Host usado na sonda de DNS. |
| `NETWORK_GATE_PROBE_TIMEOUT_S` | `2` | Limite de cada sonda de conectividade. |
| `NETWORK_GATE_WAIT_S` | `20` | Espera máxima pela volta da rede antes de fechar o step como `warn`. |

### Systray

| Chave | Default | Descrição |
| --- | --- | --- |
| `TRAY_CHECK_INTERVAL_M` | `30` | Minutos entre checagens (mínimo efetivo: 1). |
| `TRAY_TERMINAL` | auto | Terminal usado pelas ações do menu. |
| `TRAY_NOTIFICATIONS` | `1` | `0` só troca o ícone, sem notificar. |
| `TRAY_BADGE` | `1` | `0` esconde o contador ao lado do ícone. |
| `TRAY_ICON_COLOR` | `auto` | Cor dos ícones: `auto` (texto do tema GTK) ou `#rrggbb`. |

### Atualização do full-upgrade

| Chave | Default | Descrição |
| --- | --- | --- |
| `FULL_UPGRADE_REPO` | `bernardopg/full-upgrade` | Origem das releases. |
| `FULL_UPGRADE_UPDATE_CHANNEL` | `release` | `release` ou `main`. |

## Ferramentas instaladas diretamente do upstream

As sete etapas entram na execução normal. Para rodar só esse grupo com as verificações
do FU, use `full-upgrade --only upstream`. Para excluir uma, use o nome completo,
por exemplo `--skip "Atualizar x86sim"`. As etapas não instalam ferramentas ausentes.

| Ferramenta | Origem e condição de atualização |
| --- | --- |
| ipsw, Hostinger CLI, rcodesign | Releases estáveis de `blacktop/ipsw`, `hostinger/api-cli` e `indygreg/apple-platform-rs` para Linux x86_64 em `~/.local/bin`. |
| Lightpanda | `lightpanda-io/browser` no canal instalado. O nightly é comparado por SHA-256, inclusive no link para o devcache. |
| xtool | A instalação em `~/.local/lib/omarchy-apple-dev` acompanha `x86sim/xtool`, branch `omarchy-platforms`. Só avança em linha direta. O build usa a toolchain Swift do x86sim-dev e patchelf. O diretório anterior é preservado. |
| x86sim | Usa o atualizador nativo. Confere duas vezes o JSON de dispositivos, antes da consulta e imediatamente antes da atualização. Todos precisam estar desligados, sem processos, inicializações, relógios ativos ou reservas. Estado desconhecido impede a troca. O FU não desliga aparelhos nem altera limites. |
| UxPlay | Para `uxplay-git` com paru, compara a revisão instalada com HEAD de `FDH2/UxPlay` mesmo com `DEVEL_UPDATE=0`. Respeita `FULL_UPGRADE_AUR_IGNORE`, recompila quando necessário e confere a revisão resultante. |

Os downloads de releases exigem o digest SHA-256 publicado pelo GitHub e a validação
de versão antes da troca atômica. A cópia anterior fica em
`~/.local/state/full-upgrade/upstream/<nome>.previous`. Para o x86sim, confira
`x86sim check` após mudança do tradutor. A pré-tradução AOT é separada da atualização.

A etapa Go acompanha o módulo instalado em GOPATH/bin, incluindo shfmt e
golangci-lint/v2. Mudanças de versão principal que trocam o caminho do módulo
exigem migração explícita. A etapa pip do usuário resolve pytest, coverage e
pytest-cov juntos quando pytest-cov é pacote de nível superior e nenhum dos
três está em `FULL_UPGRADE_PIP_USER_IGNORE`.
