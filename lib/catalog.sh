#!/usr/bin/env bash
# lib/catalog.sh — registry de steps + parser + filtros
# Sourced por full-upgrade.sh. Não executar direto.
# shellcheck shell=bash

step_catalog() {
  # formato: nome|categoria|tags|efeito|timeout|cmd_deps|func_name|descrição
 # CATEGORIAS (conjunto fechado; guard-rail em tests/catalog_integrity.bats):
 #   core|backup|packages|repair|security|firmware|lang-js|lang-py|lang-rust|
 #   lang-other|ai|tools|ide|editor|shell|cleanup|autofix|doctor|final
 # Regras: doctor é SEMPRE read-only (steps mutantes vivem em autofix);
 # toda categoria tem >= 2 steps; tags mutating/read são proibidas
 # (redundantes com o campo efeito); identidades antigas de filtro
 # (lang, pacman, flatpak, snap, docker, ai) sobrevivem como tags.
  # timeout: segundos (0 = sem limite); cmd_deps: binários separados por vírgula (vazio = nenhum)
  # func_name: nome exato da função Bash que implementa o step (vazio = sem função direta)
  # ATENÇÃO: timeout>0 roda o step em SUBSHELL (run_step). Steps que mutam estado
  # do shell pai (acquire_run_lock segura o FD do flock; start_sudo_keepalive)
  # DEVEM ter timeout 0 para rodar no shell atual — senão o estado se perde.
  cat <<'EOF'
Adquirir lock de execução|core|lock,preflight|read|0||acquire_run_lock|Impede instâncias concorrentes do full-upgrade via flock.
Validar sudo|core|sudo,preflight|read|0||start_sudo_keepalive|Valida sudo e mantém a credencial ativa durante a execução.
Pré-flight: espaço em disco|core|disk,preflight|read|30||preflight_disk_space|Verifica espaço livre mínimo em / e /boot antes de mutações.
Pré-flight: sistemas de arquivos|core|disk,preflight|read|30||preflight_filesystems|Detecta sistemas de arquivos que o kernel forçou para read-only após erro de I/O e diretórios ilegíveis no PATH.
Atualizar archlinux-keyring|core|keyring,sudo,preflight,network|mutating|120|pacman|update_archlinux_keyring|Atualiza archlinux-keyring antes do upgrade principal.
Backup de configs críticas|backup|backup,config,sudo,preflight|mutating|300|tar|backup_critical_configs|Arquiva configs essenciais de /etc em tar.zst com rotação antes das mutações.
Snapshot pré-upgrade|backup|snapshot,btrfs,sudo|mutating|300||preupgrade_snapshot|Cria snapshot btrfs (snapper/timeshift) antes do upgrade.
Backup Timeshift em nuvem|backup|snapshot,backup,cloud,onedrive,network,slow,sudo|mutating|172800|restic,rclone,timeshift|backup_timeshift_cloud|Replica o snapshot Timeshift mais recente (@ e @home) para um repositório Restic criptografado via rclone e aplica retenção remota; respeita TIMESHIFT_CLOUD_COOLDOWN_DAYS entre envios.
Backup Timeshift no homelab|backup|snapshot,backup,homelab,lan,slow,sudo|mutating|86400|restic,timeshift,ssh,sftp|backup_timeshift_homelab|Replica o snapshot Timeshift mais recente (@ e @home) para um repositório Restic no servidor da rede local via SFTP, aplica retenção por quantidade e calendário e roda restic check periódico; respeita HOMELAB_BACKUP_COOLDOWN_DAYS entre envios.
Checar notícias do Arch Linux|packages|news,network,pacman|read|45|curl|check_arch_news|Baixa o feed de notícias do Arch e avisa (todo) se houver notícia nova com cara de intervenção manual antes do upgrade.
Atualizar mirrors|packages|mirror,network,sudo,pacman|mutating|120||refresh_mirrors|Atualiza mirrorlist via reflector/rate-mirrors com backup.
Limpar lock stale do pacman|repair|pacman|mutating|30||ensure_pacman_lock_is_clean|Remove lock obsoleto do pacman quando nenhum gerenciador está rodando.
Reparar ambiente GnuPG/AUR|repair|aur,gnupg|mutating|60||repair_gnupg_runtime|Corrige permissões de GnuPG e reinicia dirmngr para evitar falhas no AUR.
Atualizar pacotes do sistema e AUR|packages|update,network,slow,system,aur,pacman|mutating|1800||update_system_aur|Atualiza pacotes oficiais e AUR com AUR_HELPER (paru/yay/pikaur detectados) ou pacman.
Recompilar dux-qt-runtime após update do Qt|packages|dux,qt,aur,rebuild,sudo,network|mutating|1800|pacman|rebuild_dux_qt_runtime_after_qt|Recompila (--rebuild do helper AUR) o dux-qt-runtime instalado do AUR quando qt6-base, qt6-declarative ou qt6-wayland foi instalado depois dele: o runtime usa APIs privadas do Qt e, sem rebuild, o Dux Modular Shell, o Dux Files e o greeter podem não abrir. Confere a biblioteca nova com `dms qs --version`; variante -bin vira todo.
Garantir Wireshark|security|security,wireshark,network|mutating|180||ensure_wireshark|Garante/atualiza o pacote oficial wireshark-qt.
Garantir Burp Suite|security|security,burp,aur,network|mutating|300|paru|ensure_burpsuite|Garante/atualiza o Burp Suite e usa fallback oficial PortSwigger quando necessário.
Reparar comandos locais conflitantes|repair|shadowing|mutating|30||repair_known_command_shadowing|Move binários manuais em /usr/local/bin que sombreiam pacotes gerenciados.
Reparar portais XDG falhados|repair|systemd,user,desktop|mutating|30|systemctl|repair_failed_xdg_portals|Reativa portais XDG do usuário (xdg-document-portal, xdg-desktop-portal*, xdg-permission-store) presos em failed, com reset-failed + start; sem eles o acesso a arquivos dos Flatpaks quebra até o próximo login.
Limpar scopes transitórios de apps|repair|systemd,user,desktop|mutating|15|systemctl|repair_stale_user_app_scopes|Limpa o estado failed obsoleto de scopes *.scope já encerrados (app-*.scope do desktop e os de systemd-run, como t3code-*.scope); journal e coredump permanecem para auditoria.
Reparar configuração de coredump|repair|systemd,coredump,config,sudo|mutating|30|awk|repair_coredump_obsolete_keys|Remove apenas MaxAge/Keep inválidos de coredump.conf, com backup reversível.
Reparar sombra local do full-upgrade|repair|shadowing,self,pacman|mutating|30|pacman|repair_full_upgrade_shadow|Remove cópia standalone em ~/.local/bin que sombreia a instalação pacman/AUR do full-upgrade (preserva symlink de desenvolvimento).
Reparar unit stale do full-upgrade tray|repair|shadowing,self,systemd,tray,pacman|mutating|30|pacman|repair_full_upgrade_tray_unit|Reescreve unit systemd --user antiga cujo ExecStart aponta para ~/.local/bin/full-upgrade ou usa o nome sem caminho, quando a instalação ativa é pacman/AUR.
Reparar permissões de captura do Wireshark|repair|security,wireshark|mutating|30|wireshark|repair_wireshark_capture_permissions|Ajusta grupo, modo e capabilities do dumpcap.
Reparar atalhos antigos do Burp|repair|desktop|mutating|30||repair_broken_burpsuite_desktop_entries|Move atalhos locais do Burp que apontam para executáveis inexistentes.
Atualizar Flatpak|packages|update,network,slow,flatpak|mutating|600|flatpak|update_flatpak|Atualiza metadados e aplicações Flatpak.
Atualizar pacotes Snap|packages|snap,update,network,slow|mutating|600|snap|update_snap|Atualiza pacotes Snap instalados.
Atualizar imagens Docker|packages|update,network,slow,docker|mutating|600|docker|update_docker_images|Puxa imagens remotas locais e alerta containers usando imagem antiga (com AUTO_RECREATE_STALE_CONTAINERS=1, recria os de Compose).
Atualizar bases de arquivos (pacman -F e pkgfile)|packages|pacman,pkgfile,update,network,sudo|mutating|600||update_file_databases|Sincroniza os bancos .files do pacman (pacman -Fy) quando a máquina já os usa e a base do pkgfile quando o pkgfile-update.timer não está ativo; o -Syu não toca em nenhum dos dois.
Atualizar Arduino (cores/libs)|lang-other|arduino,update,network,lang|mutating|300|arduino-cli|update_arduino|Atualiza índices, cores e bibliotecas do arduino-cli.
Atualizar firmware (fwupd)|firmware|update,network,slow,sudo|mutating|300|fwupdmgr|update_fwupd|Atualiza metadados e firmware via fwupd.
Atualizar systemd-boot (bootctl)|firmware|boot,sudo|mutating|60|bootctl|update_bootctl|Atualiza systemd-boot quando instalado no ESP.
Atualizar Node.js (nvm)|lang-js|javascript,nvm,update,network,slow,lang|mutating|600|git|update_node_nvm|Atualiza o nvm (tag de release) e o Node.js do alias default para a última versão da mesma major, reinstalando os globais do prefixo antigo; nova major LTS só é anunciada.
Atualizar npm (self)|lang-js|javascript,npm,update,network,lang|mutating|120|npm|update_npm_self|Atualiza o próprio npm global.
Atualizar npm global|lang-js|javascript,npm,update,network,slow,lang|mutating|300|npm|update_npm_globals|Atualiza pacotes npm globais com tratamento de links e deps locais.
Atualizar npm global secundário|lang-js|javascript,npm,update,network,slow,lang|mutating|900|npm|update_npm_globals_secondary|Atualiza os prefixos npm globais fora do ativo: ~/.npm-global (ou $NPM_CONFIG_PREFIX) e o prefixo do Node em uso (ex.: nvm), onde moram o npm/npx/corepack que o PATH realmente executa; avisa pacote duplicado nos dois prefixos.
Atualizar corepack|lang-js|javascript,corepack,update,network,lang|mutating|120|npm|update_corepack|Atualiza corepack via npm.
Atualizar pnpm (self)|lang-js|javascript,pnpm,update,network,lang|mutating|120|pnpm|update_pnpm_self|Atualiza o próprio pnpm.
Atualizar pnpm global|lang-js|javascript,pnpm,update,network,lang|mutating|300|pnpm|update_pnpm_globals|Atualiza pacotes pnpm globais e remove deps locais quebradas.
Atualizar Bun|lang-js|javascript,bun,update,network,lang|mutating|120|bun|update_bun|Atualiza o runtime Bun via bun upgrade (pula se gerenciado pelo sistema).
Atualizar Deno|lang-js|javascript,deno,update,network,lang|mutating|120|deno|update_deno|Atualiza o runtime Deno via deno upgrade (pula se gerenciado pelo sistema).
Atualizar vite-plus (vp)|lang-js|javascript,vite-plus,update,network,lang|mutating|300||update_vite_plus|Atualiza o vite-plus (toolchain JS da VoidZero em ~/.local/share/vite-plus, fora do PATH do run) via vp upgrade, só quando vp upgrade --check aponta versão nova.
Atualizar pacotes pip --user|lang-py|python,pip,update,network,lang|mutating|300|pip|update_pip_user|Atualiza pacotes Python instalados no usuário.
Atualizar pacotes pipx|lang-py|python,pipx,update,network,lang|mutating|300|pipx|update_pipx|Atualiza aplicações gerenciadas pelo pipx.
Atualizar uv (self)|lang-py|python,uv,update,network,lang|mutating|120|uv|update_uv_self|Atualiza o binário uv.
Atualizar Python gerenciado pelo uv|lang-py|python,uv,update,network,slow,lang|mutating|300|uv|update_uv_python|Atualiza versões Python gerenciadas pelo uv.
Atualizar ferramentas uv|lang-py|python,uv,update,network,lang|mutating|300|uv|update_uv_tools|Atualiza ferramentas instaladas pelo uv.
Atualizar Poetry|lang-py|python,poetry,update,network,lang|mutating|120|pip|update_poetry|Atualiza Poetry instalado via pip --user.
Atualizar Rust (rustup)|lang-rust|rust,rustup,update,network,slow,lang|mutating|600|rustup|update_rustup|Atualiza toolchains Rust quando rustup reporta update disponível.
Atualizar bins do cargo|lang-rust|rust,cargo,update,network,slow,lang|mutating|600|cargo-install-update|update_cargo_bins|Atualiza binários Cargo usando cargo-install-update.
Auditar binários cargo (CVEs)|lang-rust|rust,cargo,security,network,lang|read|120|cargo-audit|audit_cargo_bins|Audita binários Cargo contra advisories conhecidos.
Auto-remediar CVEs de toolchain Rust|autofix|rust,cargo,security,update,network,slow|mutating|1800|cargo-audit|autofix_rust_cves|Sob AUTO_FIX_RUST_CVES=1 e confirmação/--yes, aplica rustup self update/update e cargo install-update para CVEs corrigíveis, rebuilda bins com CVE pinada no build (cargo install --force) e re-audita.
Atualizar ferramentas Go|lang-other|go,update,network,lang|mutating|300|go|update_go_tools|Atualiza ferramentas Go instaladas por go install em GOPATH/bin e ~/.local/bin (reinstala no mesmo diretório).
Atualizar ferramentas .NET|lang-other|dotnet,update,network,lang|mutating|300|dotnet|update_dotnet_tools|Atualiza ferramentas .NET globais.
Atualizar Google Cloud SDK|lang-other|gcloud,update,network,slow,lang|mutating|600|gcloud|update_gcloud|Atualiza componentes do Google Cloud SDK.
Atualizar gems de usuário|lang-other|ruby,gem,update,network,lang|mutating|300|gem|update_gem_user|Atualiza gems instaladas no usuário.
Atualizar ghcup|lang-other|haskell,ghcup,update,network,lang|mutating|300|ghcup|update_ghcup|Atualiza ghcup.
Atualizar ferramentas mise|lang-other|mise,update,network,lang|mutating|600|mise,jq|update_mise_tools|Atualiza as ferramentas instaladas pelo mise (node, php, python…) dentro do intervalo do config via mise upgrade, só quando mise outdated aponta versão nova; renova antes os plugins asdf/vfox; major nova (--bump) fica com o usuário.
Atualizar gerenciadores de toolchain (juliaup/elan/coursier/SDKMAN!)|lang-other|toolchain,update,network,lang|mutating|900||update_toolchain_managers|Atualiza juliaup, elan, coursier e SDKMAN! (self-update só quando instalados no $HOME) e os toolchains que eles gerenciam; sdk upgrade (troca de major do Java) fica com o usuário.
Atualizar pacotes globais do Composer|lang-other|composer,update,network,lang|mutating|300|composer|update_composer_global|Atualiza as ferramentas PHP instaladas com composer global require (composer global update), que nenhum gerenciador acompanha.
Checar ESP-IDF (EIM)|lang-other|esp-idf,network,lang|read|60|jq|check_esp_idf|Compara as versões do ESP-IDF em ~/.espressif com o índice oficial: patch novo na mesma série vira todo com o comando do EIM; série nova só é informada.
Atualizar cache do tldr|shell|tldr,reference,cache,update,network|mutating|120|tldr|update_tldr_cache|Atualiza o cache local de páginas do Tealdeer (tldr); falhas preservam o cache anterior e viram aviso.
Atualizar Hermes|ai|hermes,update,network|mutating|420|hermes|update_hermes|Atualiza Hermes CLI quando disponível.
Atualizar RTK|ai|rtk,update,network|mutating|180|curl|update_rtk|Atualiza o RTK (Rust Token Killer) para a última release publicada no GitHub.
Atualizar TokenSave|ai|tokensave,code-intelligence,update,network|mutating|300|tokensave|update_tokensave|Atualiza o TokenSave pelo self-updater oficial, preservando a instalação atual em caso de falha.
Atualizar T3 Code (app e serviço)|ai|t3code,update,network,sudo,slow|mutating|1200||update_t3code|Mantém o T3 Code no canal instalado (nightly/stable): reconstrói o t3code-bin local sobre a nightly com a receita do AUR (t3code-nightly-bin e a estável ficam com o step de pacotes) e troca o serviço em segundo plano com t3 update, adiando o reinício enquanto houver agentes ativos.
Atualizar OpenClaw|ai|openclaw,update,network|mutating|120|openclaw|update_openclaw|Atualiza OpenClaw quando disponível.
Atualizar Claude Code CLI|ai|claude,update,network,slow|mutating|600|claude|update_claude_code|Atualiza Claude Code CLI (o instalador nativo baixa ~300 MB por release).
Atualizar opencode|ai|opencode,update,network|mutating|180|opencode|update_opencode|Atualiza opencode (instalador próprio) via opencode upgrade.
Atualizar kilo (Kilo Code CLI)|ai|ai,opencode,update,network|mutating|180|kilo|update_kilo|Atualiza a CLI kilo (fork do opencode, instalador próprio em ~/.kilo) via kilo upgrade; 'Upgrade failed' com rc 0 vira aviso.
Atualizar mimo (MiMo Code)|ai|ai,opencode,update,network|mutating|600|mimo|update_mimo|Atualiza a CLI mimo (fork do opencode, instalador próprio em ~/.mimocode) via mimo upgrade.
Atualizar Ollama|ai|ollama,update,network|mutating|600|ollama|update_ollama|Sob OLLAMA_SELF_UPDATE=1 reexecuta o instalador oficial do Ollama; senão só reporta a versão.
Atualizar modelos do Ollama|ai|ai,ollama,update,network,slow|mutating|3600|ollama|update_ollama_models|Sob OLLAMA_MODELS_UPDATE=1 renova os modelos baixados (ollama pull só traz camadas que mudaram); modelos locais (Modelfile) são pulados.
Atualizar GitHub Copilot CLI|ai|copilot,update,network|mutating|120||update_copilot_cli|Atualiza GitHub Copilot CLI local.
Atualizar plugins do Claude Code|ai|ai,claude,plugins,update,network|mutating|600|claude,python3|update_claude_plugins|Desinstala os plugins de AI_PLUGIN_BLOCKLIST e atualiza os marketplaces de plugins do Claude Code e cada plugin de escopo user (plugin update --json, 90s por plugin, sem hooks de sessão do usuário); comando de instalação alterado vira TODO, nunca é aceito sozinho; o que não couber no limite do step fica para o próximo run.
Atualizar plugins do Codex|ai|ai,codex,plugins,update,network|mutating|300|codex|update_codex_plugins|Desinstala os plugins de AI_PLUGIN_BLOCKLIST e renova os snapshots git dos marketplaces de plugins do Codex (codex plugin marketplace upgrade); inconsistência do upstream é registrada sem aviso.
Atualizar agent skills (skills CLI)|ai|skills,npm,update,network|mutating|660|npx|update_agent_skills|Atualiza as agent skills globais instaladas nesta máquina (lock do skills CLI / ~/.agents/skills) via 'npx skills update --global'.
Atualizar servidores MCP|ai|mcp,update,network|mutating|180||mcp_update_servers|Sob MCP_AUTO_UPDATE=1 refresca o cache uv dos servers MCP uvx (rebuild da última no próximo launch); versão fixada atrás da última release vira TODO; npx/externo/remoto são reportados.
Atualizar suíte Artcraft|tools|artcraft,desktop,manual,update,network|mutating|1200|python3,git,desktop-file-validate,update-mime-database,update-desktop-database|update_artcraft|Atualiza as releases oficiais dos sete apps Artcraft com SHA-256, teste MCP, fontes, atalhos, MIME e rollback por aplicativo.
Garantir Orca IDE|ide|orca,ide,desktop,aur,network,ai|mutating|300||ensure_orca_ide|Instala/garante Orca IDE e repara .desktop com ícone hicolor de usuário.
Garantir Antigravity|ide|antigravity,ide,desktop,aur,network,ai|mutating|600||ensure_antigravity|Instala/atualiza Google Antigravity e Antigravity IDE via AUR, validando manifests oficiais e launchers.
Atualizar Kimi CLI|ai|kimi,update,network,slow|mutating|300|kimi|update_kimi|Kimi (Moonshot): npm global no prefixo ativo é coberto por 'Atualizar npm global'; npm global em outro prefixo (ex.: ~/.npm-global) => npm install -g --prefix; standalone => updater oficial 'kimi update' (RC_TODO se layout não suportado).
Atualizar pi (pi-coding-agent)|ai|pi,update,network,slow|mutating|600|pi|update_pi|Atualiza o pi (pi-coding-agent, npm) via self-update nativo 'pi update', as extensões instaladas ('pi update --extensions') e os catálogos de modelos (lista de IA por provedor) com 'pi update --models'.
Atualizar Factory droid|ai|ai,droid,update,network|mutating|180|droid|update_droid|Atualiza o Factory droid (instalado fora de pacote) via self-update nativo (droid update).
Atualizar OBS (plugins e extensões)|tools|obs,git,update,network|mutating|120|git|update_obs_plugins|Atualiza plugins user-scope do OBS (~/.config/obs-studio/plugins) via git e inventaria os manuais; pacotes obs-* do repo/AUR atualizam no step do sistema.
Atualizar CodeRabbit CLI|ai|coderabbit,update,network,ai|mutating|180|coderabbit|update_coderabbit|Atualiza o CodeRabbit CLI (binário standalone) via self-update nativo (coderabbit update).
Atualizar Kiro CLI (Amazon)|ai|ai,kiro,update,network|mutating|300|kiro-cli|update_kiro_cli|Atualiza a Kiro CLI (Amazon, fora de pacote) via self-update nativo (kiro-cli update --non-interactive).
Atualizar Snyk CLI|security|security,snyk,update,network|mutating|180|snyk,curl|update_snyk|Atualiza o Snyk CLI (binário standalone static.snyk.io) com verificação obrigatória de sha256.
Atualizar OWASP ZAP (core e add-ons)|security|security,zap,update,network|mutating|1200|zap,curl,tar,sha256sum,python3|update_zap|Atualiza o core manual do OWASP ZAP pelo release oficial verificado e depois os add-ons via Marketplace headless.
Atualizar gitleaks|security|security,secrets,update,network|mutating|180|gitleaks|update_gitleaks|Atualiza o gitleaks (release do GitHub em ~/.local/bin) com verificação de sha256.
Atualizar trufflehog|security|security,secrets,update,network|mutating|180|trufflehog|update_trufflehog|Atualiza o trufflehog (release do GitHub em ~/.local/bin) com verificação de sha256.
Atualizar assinaturas do ClamAV (freshclam)|security|security,clamav,update,network,sudo|mutating|900|freshclam|update_clamav_signatures|Baixa as assinaturas do ClamAV com freshclam quando nem clamav-freshclam.service nem clamav-freshclam-once.timer estão ativos (no Arch vêm desabilitados e a base fica parada ou vazia); cool-down do CDN vira aviso.
Atualizar templates do nuclei|security|security,nuclei,update,network|mutating|300|nuclei|update_nuclei_templates|Atualiza os templates do nuclei (nuclei -update-templates); o pacote ou release traz só o binário.
Atualizar Exploit-DB (searchsploit)|security|security,exploitdb,update,network|mutating|600|searchsploit|update_exploitdb|Atualiza o Exploit-DB instalado como clone git (searchsploit -u, com sudo quando o clone é de root); o pacote exploitdb fica com o update do sistema.
Atualizar rkhunter (base e propriedades)|security|security,rkhunter,update,network,sudo|mutating|300|rkhunter|update_rkhunter|Baixa as bases do rkhunter (--update) e regrava as propriedades dos arquivos (--propupd) depois do upgrade, para o próximo scan não acusar os binários que o pacman trocou.
Atualizar GitKraken CLI (gk)|tools|git,gk,update,network|mutating|180|gk,curl,unzip|update_gk|Atualiza o GitKraken CLI via releases do GitHub com verificação obrigatória de sha256.
Atualizar grok (xAI CLI)|ai|ai,grok,update,network|mutating|300|grok|update_grok|Atualiza a CLI grok (xAI, self-download em ~/.grok) via update nativo com check prévio (grok update --check).
Atualizar jcode|ai|ai,jcode,update,network|mutating|300|jcode,curl|update_jcode|Atualiza a CLI jcode (self-download em ~/.jcode) via update nativo após comparar com a release mais recente no GitHub.
Atualizar goose|ai|ai,goose,update,network|mutating|300|curl|update_goose|Atualiza a CLI goose (binário solto em ~/.local/bin, baixado pelo download_cli.sh do projeto) via `goose update` com CONFIGURE=false, só quando a release estável do GitHub é mais nova que a local.
Atualizar qodercli (Qoder)|ai|ai,qoder,update,network|mutating|300|qodercli|update_qodercli|Atualiza a CLI qodercli (Qoder, self-download em ~/.qoder) via update nativo com check prévio (qodercli update --check).
Atualizar qoderwake|ai|ai,qoder,update,network|mutating|180|qoderwake|update_qoderwake|Atualiza o qoderwake (companheiro do Qoder, self-download em ~/.qoderwake) via update nativo com check prévio.
Atualizar kimchi|ai|ai,kimchi,update,network|mutating|300|kimchi|update_kimchi|Atualiza a CLI kimchi (self-download) via 'kimchi update self' com dry-run prévio; não mexe em extensões do usuário.
Atualizar muse (Muse Code)|ai|ai,muse,update,network|mutating|300|muse|update_muse|Atualiza o Muse Code (Meta) pelo launcher em ~/.local/bin com MUSE_LAUNCHER_INSTALL=1, sem abrir a TUI.
Atualizar qodo|ai|ai,qodo,update,network|mutating|180||update_qodo|Atualiza a CLI qodo (Qodo Command, ~/.qodo/bin) via qodo update --check e qodo update.
Atualizar ori (OpenRouter)|ai|ai,ori,update,network|mutating|300|ori|update_ori|Atualiza o ori (agente da OpenRouter) via ori update quando ori update --check devolve updateAvailable=true; respeita o canal salvo.
Atualizar spawn (OpenRouter)|ai|ai,spawn,update,network|mutating|180|spawn|update_spawn|Atualiza o spawn (lança agentes em VMs de nuvem, OpenRouter) via spawn update, que só baixa release nova.
Atualizar pool (Poolside)|ai|ai,pool,update,network|mutating|180|pool|update_pool|Atualiza a CLI pool (agente Poolside, self-download em ~/.local/bin) via pool update, que só baixa release nova.
Atualizar cua-driver|tools|automation,cua,update,network|mutating|300|cua-driver|update_cua_driver|Atualiza o cua-driver (trycua, self-download em ~/.cua-driver) só quando check-update --json indica nova versão; também atualiza as skills.
Atualizar purple (cliente SSH)|tools|purple,update,network|mutating|180|purple|update_purple|Atualiza o purple (cliente SSH de terminal, self-download em ~/.local/bin) via purple update, com checksum.
Atualizar ipsw|tools|upstream,update,network|mutating|600|python3|update_ipsw|Atualiza ipsw pelo canal de origem da instalação.
Atualizar Hostinger CLI|tools|upstream,update,network|mutating|600|python3|update_hostinger|Atualiza Hostinger CLI pelo canal de origem da instalação.
Atualizar rcodesign|tools|upstream,update,network|mutating|600|python3|update_rcodesign|Atualiza rcodesign pelo canal de origem da instalação.
Atualizar Lightpanda|tools|upstream,update,network|mutating|600|python3|update_lightpanda|Atualiza Lightpanda pelo canal de origem da instalação.
Atualizar xtool|tools|upstream,update,network|mutating|1800|python3|update_xtool|Atualiza xtool pelo canal de origem da instalação.
Atualizar x86sim|tools|upstream,update,network|mutating|600|python3|update_x86sim|Atualiza x86sim pelo canal de origem da instalação.
Atualizar UxPlay git|tools|upstream,update,network|mutating|1800|python3|update_uxplay|Atualiza UxPlay git pelo canal de origem da instalação.
Atualizar Android CLI|tools|android,update,network|mutating|900|android|update_android_cli|Atualiza a Android CLI (android update), as skills instaladas (android skills update --all) e os pacotes do Android SDK (android sdk update).
Atualizar Herdr (core e app)|tools|herdr,update,network|mutating|300||update_herdr|Atualiza o herdr-core (herdr-core update, só com versão nova no manifest; terminais continuam) e o herdr-app (download com sha256 e troca atômica de ~/.local/share/herdr-app).
Atualizar cloudflared|tools|cloudflared,update,network|mutating|180||update_cloudflared|Atualiza cópias do cloudflared fora de pacote (~/.9router/bin, ~/.local/bin) via cloudflared update; rc 11 do upstream significa atualizado.
Atualizar CLIProxyAPI|tools|cliproxyapi,ai,update,network|mutating|300|curl,tar,sha256sum|update_cliproxyapi|Atualiza o CLIProxyAPI (cli-proxy-api, release do GitHub fora de pacote) com sha256 obrigatório, troca atômica do symlink de versão e restart do serviço de usuário com rollback se ele não subir; mantém CLIPROXYAPI_KEEP_VERSIONS versões.
Atualizar extensões do gh (GitHub CLI)|tools|gh,git,update,network|mutating|300|gh|update_gh_extensions|Atualiza as extensões do GitHub CLI (gh extension upgrade --all), que o pacote github-cli não toca; fixadas e locais ficam como estão; repositório sumido vira TODO.
Atualizar Proton-GE|tools|proton,update,network,slow|mutating|1200|curl,tar,sha512sum|update_proton_ge|Instala o GE-Proton mais novo ao lado dos existentes em compatibilitytools.d (sha512 conferido); PROTON_GE_KEEP > 0 poda os mais velhos. Só roda onde já existe algum GE-Proton.
Reaplicar Spicetify|tools|spicetify,update,network|mutating|180|spicetify|update_spicetify|Reaplica o Spicetify depois de update do Spotify (apply; backup apply quando a versão mudou) e atualiza o CLI quando instalado no $HOME (spicetify upgrade).
Atualizar plugins do kubectl (krew)|tools|kubernetes,krew,update,network|mutating|300|kubectl|update_krew_plugins|Atualiza o índice, o krew e os plugins do kubectl instalados por ele (kubectl krew upgrade).
Atualizar plugins do Helm|tools|kubernetes,helm,update,network|mutating|300|helm|update_helm_plugins|Atualiza cada plugin listado em helm plugin list (helm plugin update).
Atualizar AppImages (zsync)|tools|appimage,update,network,slow|mutating|1200|appimageupdatetool|update_appimages|Atualiza por delta os AppImages com update information embutida (appimageupdatetool) em ~/Applications, ~/AppImages, ~/.local/bin e ~/.local/opt ou APPIMAGE_DIRS; os sem update info só são listados.
Atualizar Nerd Fonts|tools|fonts,update,network|mutating|900|curl,tar,sha256sum|update_nerd_fonts|Atualiza as famílias Nerd Fonts em NERD_FONTS_DIR/<Família> pelo release do GitHub (SHA-256.txt conferido, troca atômica e fc-cache).
Checar plugins do KiCad (PCM)|tools|kicad,plugins,network|read|120|jq|check_kicad_plugins|Compara os pacotes do Plugin and Content Manager do KiCad (installed_packages.json) com o índice atual de cada repositório; versão nova vira todo para atualizar pela GUI do PCM.
Atualizar arkenfox (user.js do Firefox)|tools|firefox,arkenfox,update,network|mutating|180||update_arkenfox|Roda o updater.sh do arkenfox (-s -u) em cada perfil do Firefox/LibreWolf que tem o user.js do projeto; vale no próximo start do navegador.
Atualizar Oh My Zsh|shell|zsh,update,network|mutating|120||update_omz|Atualiza Oh My Zsh.
Atualizar plugins customizados do Zsh|shell|zsh,git,update,network|mutating|120|git|update_omz_custom_plugins|Atualiza plugins customizados do Oh My Zsh.
Atualizar plugins Zsh avulsos (git)|shell|zsh,git,update,network|mutating|120|git|update_zsh_standalone_plugins|Atualiza clones git de plugins Zsh carregados direto pelo .zshrc fora do Oh My Zsh (~/.local/share/zsh-*, ~/.zsh/plugins, $ZDOTDIR/plugins ou ZSH_STANDALONE_PLUGIN_DIRS) com a mesma política dos plugins customizados.
Atualizar gerenciadores de plugin Zsh (zinit/antidote/sheldon)|shell|zsh,update,network|mutating|300||update_zsh_plugin_managers|Atualiza os plugins (e o próprio gerenciador) de zinit (self-update e update --all), antidote (update) e sheldon (lock --update).
Atualizar plugins do tmux (tpm)|shell|tmux,plugins,update,network|mutating|300|tmux|update_tmux_plugins|Atualiza os plugins do tmux e o próprio tpm de fora do tmux (tpm/bin/update_plugins all).
Atualizar plugins do fish (fisher)|shell|fish,plugins,update,network|mutating|300|fish|update_fisher_plugins|Atualiza os plugins do fish e o próprio fisher (fisher update).
Atualizar plugins DankMaterialShell|shell|dms,git,update,network|mutating|120|git|update_dms_plugins|Atualiza os plugins do DankMaterialShell/Dux Shell (clones git e monorepos .repos do registry), regrava o plugins.lock.json com 'dms plugins lock' e avisa que o código novo só vale após reiniciar o shell.
Atualizar plugins Yazi|shell|yazi,plugins,update,network|mutating|120|ya|update_yazi_plugins|Atualiza plugins do Yazi via ya pkg upgrade.
Atualizar plugins Neovim (Lazy)|editor|nvim,lazy,update,network,slow|mutating|300|nvim|update_nvim_lazy|Sincroniza plugins Lazy.nvim.
Atualizar LSPs Neovim (Mason)|editor|nvim,mason,update,network|mutating|300|nvim|update_nvim_mason|Atualiza registros e ferramentas Mason.nvim.
Atualizar parsers do nvim-treesitter|editor|nvim,treesitter,update,network|mutating|900|nvim|update_treesitter_parsers|Recompila os parsers do nvim-treesitter headless (:TSUpdateSync no branch master, update():wait() no main), que o Lazy não toca ao subir o plugin.
Atualizar extensões de IDE (VSCode/Cursor)|ide|vscode,cursor,extensions,update,network,slow|mutating|600||update_ide_extensions|Atualiza extensões instaladas de IDEs da família VSCode (code/cursor/codium) via --update-extensions.
Atualizar plugins Hyprland (hyprpm)|shell|hyprpm,update,network|mutating|120|hyprpm|update_hyprpm|Atualiza plugins Hyprland via hyprpm.
Limpar cache do pacman|cleanup|pacman,sudo|mutating|60||cleanup_paccache|Remove versões antigas do cache pacman mantendo duas.
Limpar cache de build do AUR|cleanup|aur,cache|mutating|120||cleanup_aur_cache|Remove artefatos de build/clone do AUR (paru/yay) que crescem sem limite.
Limpar temp dirs de plugins do Codex|cleanup|codex,cache|mutating|120||cleanup_codex_plugin_tmp|Remove temp dirs git-* e stagings marketplace-upgrade-*/marketplace-plugin-source-* que o Codex vaza em ~/.codex a cada refresh de marketplace, mantendo os mais novos que CODEX_TMP_KEEP_DAYS.
Limpar Pythons do uv superados|cleanup|python,uv,cache|mutating|120|uv,jq|cleanup_uv_python_superseded|Desinstala os patches de Python do uv que `uv python upgrade` deixou para trás (há patch mais novo do mesmo minor), mantendo o alvo de cada link de minor e qualquer patch citado num pyvenv.cfg das ferramentas uv, do pipx ou de UV_PYTHON_SCAN_DIRS.
Limpar snapshots full-upgrade antigos|cleanup|snapshot,sudo|mutating|1800||cleanup_old_snapshots|Remove snapshots antigos criados pelo full-upgrade mantendo SNAPSHOT_KEEP.
Remover pacotes órfãos|cleanup|pacman,sudo|mutating|120||cleanup_orphans|Remove pacotes órfãos somente com confirmação ou --yes; mantém o pacote -debug (símbolos do makepkg) enquanto o pacote base estiver instalado (ORPHAN_KEEP_DEBUG=1).
Verificar arquivos .pacnew/.pacsave|packages|pacman,config,repair,sudo|read|30||check_pacnew_files|Lista arquivos pendentes e, com AUTO_MERGE_PACNEW=1, mescla casos seguros fora de doctor/dry-run/no-repair.
Limpar symlinks quebrados (~/.local/bin)|cleanup|local-bin|mutating|30||cleanup_broken_symlinks_local_bin|Remove symlinks quebrados em ~/.local/bin.
Limpar journal do sistema|cleanup|journal,sudo|mutating|60||cleanup_journal|Executa vacuum do journal mantendo limites de tempo e tamanho.
Limpar coredumps antigos|cleanup|coredump,systemd,sudo|mutating|120|coredumpctl|cleanup_old_coredumps|Remove dumps de crash em /var/lib/systemd/coredump mais antigos que COREDUMP_KEEP_DAYS; o journal preserva os metadados para auditoria.
Limpar logs/relatórios antigos|cleanup|logs,reports|mutating|30||cleanup_old_reports|Remove logs/jsonl/relatórios .md além de MAX_LOGS em ~/.cache/system-upgrade.
Verificação final de pendências|final|pacman,aur,network|read|60||final_check_pending|Confere se ainda há updates pendentes em pacman/AUR.
Verificação final de gerenciadores|final|npm,pnpm,cargo,gem,flatpak,network|read|180||final_check_managers|Confere se sobrou update pendente nos gerenciadores de linguagem (npm/pnpm global, cargo, gem, flatpak) depois dos steps de update.
Auto-remediar pendências finais|autofix|pacman,aur,npm,update,network,sudo|mutating|900||autofix_final_pending|Sob AUTO_FIX_FINAL_PENDING=1, aplica pacman -Syu (e retry paru -Sua) e sobe pacotes npm globais publicados durante o run, para pendências acionáveis detectadas na verificação final.
Checar atualização do full-upgrade|final|self-update,network|read|30|curl|self_update_notice|Avisa se há uma versão mais nova do próprio full-upgrade no GitHub.
Doctor: reboot pendente|doctor|kernel|read|15||doctor_reboot_pending|Compara kernel em execução com pacote linux instalado.
Doctor: units systemd falhadas|doctor|systemd|read|15||doctor_failed_systemd_units|Lista units systemd falhadas no sistema e usuário e as em loop de restart (Restart= rearmando, várias falhas no boot), que nunca ficam failed.
Doctor: configuração paru Devel|doctor|paru,aur|read|10|paru|doctor_paru_devel_mode|Detecta configuração global Devel no paru.
Doctor: journal erros críticos|doctor|journal,systemd|read|30||doctor_journal_errors|Mostra erros críticos do boot atual com limite de linhas.
Doctor: crashes recorrentes (coredump)|doctor|coredump,systemd|read|30|coredumpctl|doctor_recurrent_coredumps|Agrupa coredumps dos últimos 14 dias por programa e aponta crash recorrente ainda ativo (>=3x com ocorrência nas últimas 48 h).
Doctor: fwupd security|doctor|fwupd,firmware,security|read|60|fwupdmgr|doctor_fwupd_security|Executa auditoria de segurança de firmware via fwupdmgr.
Doctor: Flatpak repair dry-run|doctor|flatpak|read|180|flatpak|doctor_flatpak_repair_dry_run|Executa flatpak repair --user --dry-run (prioridade de I/O ociosa) para detectar inconsistências; repete a verificação completa só quando os refs mudaram ou a última limpa tem mais de FLATPAK_REPAIR_MAX_AGE_DAYS (7) dias.
Doctor: saúde de disco|doctor|disk|read|15||doctor_disk_health|Verifica uso de espaço e inodes em mounts essenciais.
Doctor: saúde de boot|doctor|boot,systemd,sudo|read|30|bootctl|doctor_boot_health|Verifica systemd-boot, kernel/initrd no ESP e espaço livre.
Doctor: saúde de rede|doctor|network|read|30||doctor_network_health|Verifica DNS e conectividade HTTPS para mirrors Arch.
Doctor: serviços com libs antigas|doctor|systemd,sudo|read|60||doctor_stale_services|Detecta serviços usando bibliotecas atualizadas sem restart (needrestart/checkservices).
Reiniciar serviços com libs antigas|autofix|systemd,sudo|mutating|120||restart_stale_services|Sob --restart-services, reinicia units apontadas por checkservices, com confirmação salvo --yes.
Doctor: saúde do pacman|doctor|pacman|read|120||doctor_pacman_health|Verifica pacotes com arquivos faltando via pacman -Qkq.
Doctor: CVEs de pacotes oficiais (arch-audit)|doctor|pacman,security,cve,network|read|120|arch-audit|doctor_arch_audit_cves|Lista pacotes oficiais com CVE conhecida via arch-audit; warn se corrigível por pacman -Syu, todo se sem correção.
Doctor: arquivos .pacnew/.pacsave|doctor|pacman,config|read|60||doctor_pacfiles|Lista arquivos .pacnew/.pacsave pendentes de mesclagem (sugere pacdiff); todo se houver.
Doctor: hooks ALPM com falha|doctor|pacman,journal|read|15||doctor_pacman_hooks|Detecta hooks ALPM com erro no journal do boot atual.
Doctor: SMART e NVMe|doctor|disk,smart,sudo|read|60||doctor_smart_health|Verifica saúde de discos via smartctl e nvme smart-log.
Doctor: saúde da sessão desktop|doctor|desktop|read|15||doctor_desktop_health|Verifica xdg-desktop-portal, PipeWire e WirePlumber.
Doctor: suíte Artcraft|doctor|artcraft,desktop,manual|read|60|python3|doctor_artcraft|Confere versões, binários GUI/CLI, symlinks e launchers da instalação Artcraft sem rede nem alterações.
Doctor: pacotes locais fora do AUR|doctor|pacman,aur,network|read|120||doctor_foreign_pkgs_upstream|Lista pacotes estrangeiros (pacman -Qm) que o AUR não conhece (PKGBUILD local, nunca atualizados pelo helper) e compara com o último release do GitHub do campo URL; todo quando há versão nova.
Doctor: apps manuais (fora de pacote)|doctor|manual,inventory|read|60||doctor_manual_apps|Mapeia programas instalados fora de gerenciador de pacotes (binários e symlinks em /usr/local/bin e ~/.local/bin, /opt, ~/.local/opt; pip --user é coberto) e quais têm step de atualização dedicado.
Doctor: módulos OBS|doctor|obs|read|30||doctor_obs_modules|Lê o log da última sessão do OBS e aponta módulos que falharam o load (ABI antiga pós-upgrade) e crashes recentes.
Doctor: AI CLIs|doctor|ai|read|90||doctor_ai_clis|Inventário read-only de versões das CLIs de IA e otimização (Claude, Codex, OpenCode, Pi, Hermes, Headroom, TokenSave e demais CLIs conhecidas).
Sincronizar hub MCP (claude-env)|autofix|mcp,ai,config|mutating|150|python3|mcp_render_hub|Sob MCP_HUB_RENDER=1 (padrão), roda $CLAUDE_ENV_DIR/scripts/mcp_render.py e realinha as configs MCP de todos os harnesses (Claude, Codex, opencode, Cursor, Gemini, pi, Droid, Grok…) ao hub mcp/servers.json, que os updates de IA reescrevem; idempotente, com backup, sem segredos.
Sincronizar memória Headroom|autofix|mcp,ai,config,headroom|mutating|600||autofix_headroom_memory|Sob HEADROOM_MEMORY_SYNC=1 (padrão), roda o agent-memory-sync do claude-env depois do hub MCP: remove hooks 'headroom init hook ensure', estaciona perfis init-* (2º proxy sem memória na porta 8791), mantém o headroom_memory no wrapper headroom-memory-mcp (hub, Claude, Codex, Copilot) e liga o store do proxy de cada repositório a <repo>/.headroom; idempotente, com backup.
Auto-remediar config MCP do Codex|autofix|mcp,ai,config|mutating|60||autofix_codex_mcp_toml|Sob AUTO_FIX_CODEX_MCP=1 (padrão), remove de ~/.codex/config.toml tabelas duplicadas cujo conteúdo é idêntico à primeira ocorrência (caso típico: [mcp_servers.headroom_memory] reanexado por 'headroom init codex'), com backup e rollback; duplicata divergente vira todo.
Doctor: servidores MCP|doctor|mcp,ai|read|30||doctor_mcp_servers|Enumera e valida MCPs de Claude, Codex, OpenCode, hub central e Hermes, incluindo runtime, comandos e env obrigatórias.
Doctor: memória Headroom|doctor|mcp,ai,headroom|read|180||doctor_headroom_memory|Roda agent-memory-sync --check (read-only): headroom_memory fora do wrapper no hub ou em algum harness, hooks 'headroom init hook ensure', perfis init-*, stores de repositório não ligados a <repo>/.headroom e porta 8791 fora do headroom.service.
Doctor: ambiente Python|doctor|python,pipx,uv|read|30||doctor_python_env|Detecta dependências pip quebradas, pipx venvs quebradas e uv tools com interpreter ausente.
Auto-remediar deps Python ausentes|autofix|python,pip,pacman,sudo,update,network|mutating|180||autofix_pip_user_deps|Sob AUTO_FIX_PIP_DEPS=1, instala com 'pip install --user' as dependências AUSENTES de pacotes pip --user apontadas pelo pip check e, para pacotes do pacman, instala do repositório (explícita, para a limpeza de órfãos não removê-la) a dependência que o PKGBUILD não declarou (conflitos de versão seguem manuais; pip nunca toca pacote de origem system).
Doctor: conflitos JavaScript global|doctor|javascript,npm,pnpm|read|30|npm|doctor_js_conflicts|Audita prefixo npm global e detecta pacotes duplicados entre npm e pnpm global.
Doctor: gems do usuário sombreando o sistema|doctor|ruby,gem|read|30|gem|doctor_gem_shadow|Detecta gems do usuário que sombreiam uma gem real do Arch com versão divergente (ex.: rdoc); sugere gem uninstall.
Doctor: saúde do btrfs|doctor|btrfs,disk,sudo|read|60|btrfs|doctor_btrfs_health|Verifica erros de device acumulados e idade do último scrub em raiz btrfs.
Auto-remediar scrub btrfs|autofix|btrfs,disk,scrub,sudo|mutating|300|btrfs|autofix_btrfs_scrub|Sob AUTO_BTRFS_SCRUB=1 e confirmação/--yes, inicia btrfs scrub start em cada filesystem btrfs montado (não só /) com scrub vencido ou ausente.
Doctor: tempo de boot|doctor|boot,systemd|read|30||doctor_boot_time|Reporta tempo total de boot (systemd-analyze) e as piores units.
Doctor: TRIM de SSD|doctor|disk,ssd,trim|read|15||doctor_trim_health|Verifica se há mecanismo de TRIM ativo (fstrim.timer periódico ou discard= contínuo) em máquinas com SSD/NVMe.
EOF
}

catalog_match_token() {
  local category="$1"
  local tags="$2"
  local token="$3"
  [[ ",${category},${tags}," == *",${token},"* ]]
}

# Conta steps do catálogo que NÃO estão na lista de skip (FULL_UPGRADE_SKIP).
# Após apply_mode_and_early_exits, FULL_UPGRADE_SKIP já reflete --mode/--only/--skip-category,
# então isto é uma estimativa fiel do total de steps planejados (p/ a barra de progresso).
count_effective_steps() {
  local name category tags effect timeout cmd_deps func_name desc
  local total=0
  while IFS='|' read -r name category tags effect timeout cmd_deps func_name desc; do
    [[ -n "$name" ]] || continue
    _step_skip_requested "$name" && continue
    ((total++))
  done < <(step_catalog)
  printf '%d' "$total"
}

# Lista (um por linha) os steps planejados cuja dependência de comando do
# catálogo já falta antes do run. run_step os pula com "cmd-ausente", então
# descontá-los do total desde o início evita que o denominador da barra encolha
# a cada skip dinâmico — o run de 2026-12-18 começou em [1/186] e terminou em
# [/156], com a porcentagem saltando. Usa dep_satisfied, o mesmo teste do
# run_step, para que previsão e execução não divirjam.
predict_dependency_skips() {
  local name category tags effect timeout cmd_deps func_name desc dep
  local -a deps=()
  while IFS='|' read -r name category tags effect timeout cmd_deps func_name desc; do
    [[ -n "$name" && -n "$cmd_deps" ]] || continue
    _step_skip_requested "$name" && continue
    IFS=',' read -ra deps <<<"$cmd_deps"
    for dep in "${deps[@]}"; do
      dep="${dep#"${dep%%[![:space:]]*}"}"
      dep="${dep%"${dep##*[![:space:]]}"}"
      if [[ -n "$dep" ]] && ! dep_satisfied "$dep"; then
        printf '%s\n' "$name"
        break
      fi
    done
  done < <(step_catalog)
}

# Define TOTAL_STEPS e PREDICTED_SKIPS no processo pai (não chamar em $(...)).
plan_progress_total() {
  local total predicted
  total="$(count_effective_steps)"
  predicted="$(predict_dependency_skips)"
  PREDICTED_SKIPS="$predicted"
  if [[ -n "$predicted" ]]; then
    total=$((total - $(grep -c . <<<"$predicted")))
  fi
  # shellcheck disable=SC2034  # lido por step_start/step_skip (lib/core.sh)
  TOTAL_STEPS="$total"
}

_step_skip_predicted() {
  [[ -n "${PREDICTED_SKIPS:-}" ]] && grep -qxF -- "$1" <<<"$PREDICTED_SKIPS"
}

catalog_has_token() {
  local token="$1"
  local name category tags effect timeout cmd_deps func_name desc
  while IFS='|' read -r name category tags effect timeout cmd_deps func_name desc; do
    [[ -n "$name" ]] || continue
    if catalog_match_token "$category" "$tags" "$token"; then
      return 0
    fi
  done < <(step_catalog)
  return 1
}

add_skip_category() {
  local token="$1"
  local name category tags effect timeout cmd_deps func_name desc
  local matched=0

  while IFS='|' read -r name category tags effect timeout cmd_deps func_name desc; do
    [[ -n "$name" ]] || continue
    if catalog_match_token "$category" "$tags" "$token"; then
      add_skip_step "$name"
      matched=1
    fi
  done < <(step_catalog)

  (( matched == 1 ))
}

# Adiciona ao skip-list todo step com efeito 'mutating'. Usado pelo modo doctor
# para honrar a promessa de execução não-mutável: sem isto, steps core/final
# mutantes (keyring via pacman -Sy, backup de /etc) sobrevivem ao filtro por
# categoria e executam. Steps core/final com efeito 'read' continuam rodando.
add_skip_mutating_steps() {
  local name category tags effect rest
  while IFS='|' read -r name category tags effect rest; do
    [[ -n "$name" ]] || continue
    [[ "$effect" == "mutating" ]] && add_skip_step "$name"
  done < <(step_catalog)
  return 0
}

apply_only_category() {
  local token="$1"
  local name category tags effect timeout cmd_deps func_name desc

  catalog_has_token "$token" || return 1

  while IFS='|' read -r name category tags effect timeout cmd_deps func_name desc; do
    [[ -n "$name" ]] || continue
    [[ "$category" == "core" || "$category" == "final" ]] && continue
    if ! catalog_match_token "$category" "$tags" "$token"; then
      add_skip_step "$name"
    fi
  done < <(step_catalog)
}

# L1 — true se TOKEN é nome exato de um step do catálogo.
catalog_has_step_name() {
  local wanted="$1"
  local name rest
  while IFS='|' read -r name rest; do
    [[ "$name" == "$wanted" ]] && return 0
  done < <(step_catalog)
  return 1
}

# L1 — filtro --only generalizado: aceita lista (vírgula) de tokens, cada token
# casando como categoria/tag OU nome exato de step. Mantém core/final sempre.
# Retorna 1 se algum token não casar com nada (categoria/tag/nome) — o chamador
# emite erro. Permite, ex.: --only "Atualizar Ollama,doctor".
apply_only_filter() {
  local spec="$1"
  local -a tokens=() clean=()
  local _t
  IFS=',' read -ra tokens <<< "$spec"
  for _t in "${tokens[@]}"; do
    _t="${_t#"${_t%%[![:space:]]*}"}"; _t="${_t%"${_t##*[![:space:]]}"}"
    [[ -n "$_t" ]] || continue
    if ! catalog_has_token "$_t" && ! catalog_has_step_name "$_t"; then
      return 1
    fi
    clean+=("$_t")
  done
  (( ${#clean[@]} > 0 )) || return 1

  local name category tags effect timeout cmd_deps func_name desc keep
  while IFS='|' read -r name category tags effect timeout cmd_deps func_name desc; do
    [[ -n "$name" ]] || continue
    [[ "$category" == "core" || "$category" == "final" ]] && continue
    keep=0
    for _t in "${clean[@]}"; do
      if [[ "$name" == "$_t" ]] || catalog_match_token "$category" "$tags" "$_t"; then
        keep=1; break
      fi
    done
    (( keep == 0 )) && add_skip_step "$name"
  done < <(step_catalog)
  return 0
}

# L2 — mantém apenas os steps cujos nomes estão em "$@" (+ core/final), pulando
# o resto. Tolerante a nomes que não existem mais no catálogo (são ignorados).
apply_only_names() {
  local -A keep=()
  local n
  for n in "$@"; do keep["$n"]=1; done
  local name category tags rest
  while IFS='|' read -r name category tags rest; do
    [[ -n "$name" ]] || continue
    [[ "$category" == "core" || "$category" == "final" ]] && continue
    [[ -n "${keep[$name]:-}" ]] || add_skip_step "$name"
  done < <(step_catalog)
}

print_step_catalog() {
  local name category tags effect timeout cmd_deps func_name desc
  printf '%-48s  %-10s  %-32s  %-8s  %-7s  %-20s  %-30s  %s\n' "STEP" "CATEGORIA" "TAGS" "EFEITO" "TIMEOUT" "CMD_DEPS" "FUNÇÃO" "DESCRIÇÃO"
  printf '%-48s  %-10s  %-32s  %-8s  %-7s  %-20s  %-30s  %s\n' "----" "---------" "----" "------" "-------" "--------" "------" "---------"
  while IFS='|' read -r name category tags effect timeout cmd_deps func_name desc; do
    [[ -n "$name" ]] || continue
    local to_disp="${timeout}s"
    [[ "$timeout" == "0" || -z "$timeout" ]] && to_disp="∞"
    printf '%-48s  %-10s  %-32s  %-8s  %-7s  %-20s  %-30s  %s\n' "$name" "$category" "$tags" "$effect" "$to_disp" "${cmd_deps:--}" "${func_name:--}" "$desc"
  done < <(step_catalog)
}

explain_step() {
  local wanted="$1"
  local name category tags effect timeout cmd_deps func_name desc
  while IFS='|' read -r name category tags effect timeout cmd_deps func_name desc; do
    [[ "$name" == "$wanted" ]] || continue
    local to_disp="${timeout}s"
    [[ "$timeout" == "0" || -z "$timeout" ]] && to_disp="sem limite"
    printf 'Step: %s\n' "$name"
    printf 'Categoria: %s\n' "$category"
    printf 'Tags: %s\n' "$tags"
    printf 'Efeito: %s\n' "$effect"
    printf 'Timeout: %s\n' "$to_disp"
    printf 'Deps: %s\n' "${cmd_deps:-(nenhuma)}"
    printf 'Função: %s\n' "${func_name:-(sem função direta)}"
    printf 'Descrição: %s\n' "$desc"
    return 0
  done < <(step_catalog)

  printf 'Step não encontrado no catálogo: %s\n' "$wanted" >&2
  return 1
}

catalog_info_for_step() {
  local wanted="$1"
  local name category tags effect timeout cmd_deps func_name desc

  while IFS='|' read -r name category tags effect timeout cmd_deps func_name desc; do
    [[ "$name" == "$wanted" ]] || continue
    printf '%s|%s|%s|%s|%s|%s|%s\n' "$category" "$tags" "$effect" "$timeout" "$cmd_deps" "$func_name" "$desc"
    return 0
  done < <(step_catalog)

  printf 'unknown||||||\n'
}
