#!/usr/bin/env bash
# lib/main.sh — dispatch dos steps + finalização. (Banner está em ui.sh.)
# shellcheck shell=bash

run_all_steps() {
    # ── Higiene do config: entradas órfãs em FULL_UPGRADE_SKIP ──────────────────
    # Config renomeado/removido do catálogo silenciosamente deixa de pular o que
    # o usuário esperava. Aviso no preflight (não bloqueia).
    local -a _unknown_skips=()
    mapfile -t _unknown_skips < <(step_catalog | awk -F'|' '/^[^#]/ && NF > 1 { print $1 }' | skip_list_unknown_entries)
    if (( ${#_unknown_skips[@]} > 0 )); then
        log "  ${C_YELLOW}Config: ${#_unknown_skips[@]} entrada(s) de FULL_UPGRADE_SKIP não correspondem a nenhum step: ${_unknown_skips[*]} (renomeadas/removidas? confira --list-steps).${C_RESET}"
    fi

    # ── Lock de execução ────────────────────────────────────────────────────────────
    
    run_step "Adquirir lock de execução" acquire_run_lock
    if [[ "${STEP_RESULTS[-1]}" == "todo" ]]; then
        # Outra instância segura o lock: prosseguir arriscaria dois pacman/paru
        # concorrentes no mesmo DB. Aborta com resumo e exit 2.
        log_always "${C_RED}Outra instância do full-upgrade está em execução — abortando.${C_RESET}"
        HAS_FAIL=1
        finalize
    fi

    # ── Sudo ──────────────────────────────────────────────────────────────────────
    
    if has "${PRIV_CMD:-sudo}"; then
        run_step "Validar sudo" start_sudo_keepalive
        if [[ "${STEP_RESULTS[-1]}" == "ok" || ( "${STEP_RESULTS[-1]}" == "skip" && "$DRY_RUN" -eq 1 ) ]]; then
            SUDO_READY=1
        fi
    else
        step_skip "Validar sudo" "${PRIV_CMD:-sudo} não instalado"
    fi
    
    # ── Pré-flight: disco + keyring ─────────────────────────────────────────────────
    run_step "Pré-flight: espaço em disco" preflight_disk_space
    run_step "Pré-flight: sistemas de arquivos" preflight_filesystems
    if has pacman; then
        run_step "Atualizar archlinux-keyring" update_archlinux_keyring
    else
        step_skip "Atualizar archlinux-keyring" "pacman não instalado"
    fi

    # ── Pacman / AUR ──────────────────────────────────────────────────────────────
    
    if has pacman || has yay || has paru || has pikaur; then
        if (( SUDO_READY )); then
            if (( NO_REPAIR )); then
                step_skip "Limpar lock stale do pacman"                 "--no-repair"
                step_skip "Reparar ambiente GnuPG/AUR"                  "--no-repair"
            else
                run_step "Limpar lock stale do pacman"                  ensure_pacman_lock_is_clean
                run_step "Reparar ambiente GnuPG/AUR"                   repair_gnupg_runtime
            fi

            if (( NO_REPAIR )); then
                step_skip "Reparar comandos locais conflitantes"        "--no-repair"
                step_skip "Limpar scopes transitórios de apps"          "--no-repair"
                step_skip "Reparar portais XDG falhados"                "--no-repair"
                step_skip "Reparar configuração de coredump"            "--no-repair"
                step_skip "Reparar sombra local do full-upgrade"        "--no-repair"
                step_skip "Reparar unit stale do full-upgrade tray"     "--no-repair"
                step_skip "Garantir Wireshark"                         "--no-repair"
                step_skip "Garantir Burp Suite"                        "--no-repair"
                step_skip "Reparar permissões de captura do Wireshark"  "--no-repair"
                step_skip "Reparar atalhos antigos do Burp"             "--no-repair"
            else
                # Shadowing é reparo genérico, útil p/ todos e deve acontecer
                # antes do update principal.
                run_step "Reparar comandos locais conflitantes"         repair_known_command_shadowing
                run_step "Limpar scopes transitórios de apps"           repair_stale_user_app_scopes
                run_step "Reparar portais XDG falhados"                 repair_failed_xdg_portals
                run_step "Reparar configuração de coredump"             repair_coredump_obsolete_keys
                run_step "Reparar sombra local do full-upgrade"          repair_full_upgrade_shadow
                run_step "Reparar unit stale do full-upgrade tray"       repair_full_upgrade_tray_unit
                # Wireshark/Burp ficam atrás de ENABLE_CUSTOM_TOOLS: instalam pacotes
                # se ausentes, então não devem rodar por padrão. Opt-in explícito.
                custom_step_or_skip "Garantir Wireshark"                ensure_wireshark
                custom_step_or_skip "Garantir Burp Suite"               ensure_burpsuite
                custom_step_or_skip "Reparar permissões de captura do Wireshark" repair_wireshark_capture_permissions
                custom_step_or_skip "Reparar atalhos antigos do Burp"   repair_broken_burpsuite_desktop_entries
            fi
            
            run_step "Backup de configs críticas" backup_critical_configs
            run_step "Snapshot pré-upgrade" preupgrade_snapshot
            run_step "Checar notícias do Arch Linux" check_arch_news
            write_news_json   # Q3: registra as notícias novas no JSONL p/ o relatório
            run_step "Atualizar mirrors" refresh_mirrors
            capture_installed_pkgs "$PKG_SNAP_BEFORE"   # L3: estado pré-upgrade
            run_step "Atualizar pacotes do sistema e AUR" update_system_aur
            if [[ -e "$DUX_QT_RUNTIME_LIB" ]]; then
                run_step "Recompilar dux-qt-runtime após update do Qt" rebuild_dux_qt_runtime_after_qt
            else
                step_skip "Recompilar dux-qt-runtime após update do Qt" "dux-qt-runtime não instalado"
            fi
        else
            for _s in \
            "Limpar lock stale do pacman" \
            "Reparar ambiente GnuPG/AUR" \
            "Backup de configs críticas" \
            "Checar notícias do Arch Linux" \
            "Atualizar pacotes do sistema e AUR" \
            "Recompilar dux-qt-runtime após update do Qt" \
            "Garantir Wireshark" \
            "Garantir Burp Suite" \
            "Reparar comandos locais conflitantes" \
            "Limpar scopes transitórios de apps" \
            "Reparar portais XDG falhados" \
            "Reparar configuração de coredump" \
            "Reparar permissões de captura do Wireshark" \
            "Reparar atalhos antigos do Burp"; do
                step_skip "$_s" "sudo indisponível"
            done
        fi
    else
        for _s in \
        "Backup de configs críticas" \
        "Checar notícias do Arch Linux" \
        "Atualizar pacotes do sistema e AUR" \
        "Recompilar dux-qt-runtime após update do Qt" \
        "Garantir Wireshark" \
        "Garantir Burp Suite" \
        "Reparar comandos locais conflitantes" \
        "Reparar permissões de captura do Wireshark" \
        "Reparar atalhos antigos do Burp"; do
            step_skip "$_s" "gerenciador Arch não encontrado"
        done
    fi

    # ── Flatpak ───────────────────────────────────────────────────────────────────
    
    if has flatpak; then
        run_step "Atualizar Flatpak" update_flatpak
    else
        step_skip "Atualizar Flatpak" "flatpak não instalado"
    fi
    
    if has snap; then
        run_step "Atualizar pacotes Snap" update_snap
    else
        step_skip "Atualizar pacotes Snap" "snap não instalado"
    fi
    
    # ── Docker ────────────────────────────────────────────────────────────────────
    
    if has docker; then
        run_step "Atualizar imagens Docker" update_docker_images
    else
        step_skip "Atualizar imagens Docker" "docker não instalado"
    fi

    if ! pacman_files_db_present && ! pkgfile_needs_update; then
        step_skip "Atualizar bases de arquivos (pacman -F e pkgfile)" "sem base .files nem pkgfile fora do timer"
    elif (( SUDO_READY )); then
        run_step "Atualizar bases de arquivos (pacman -F e pkgfile)" update_file_databases
    else
        step_skip "Atualizar bases de arquivos (pacman -F e pkgfile)" "sudo indisponível"
    fi
    
    if has arduino-cli; then
        run_step "Atualizar Arduino (cores/libs)" update_arduino
    else
        step_skip "Atualizar Arduino (cores/libs)" "arduino-cli não instalado"
    fi
    
    # ── JavaScript ────────────────────────────────────────────────────────────────
    
    if [[ -s "${NVM_DIR:-$HOME/.nvm}/nvm.sh" ]]; then
        run_step "Atualizar Node.js (nvm)" update_node_nvm
    else
        step_skip "Atualizar Node.js (nvm)" "nvm não instalado"
    fi

    if has npm; then
        run_step "Atualizar npm (self)" update_npm_self
        run_step "Atualizar npm global" update_npm_globals
        run_step "Atualizar npm global secundário" update_npm_globals_secondary
    else
        step_skip "Atualizar npm (self)" "npm não instalado"
        step_skip "Atualizar npm global" "npm não instalado"
        step_skip "Atualizar npm global secundário" "npm não instalado"
    fi
    
    if has corepack; then
        run_step "Atualizar corepack" update_corepack
    else
        step_skip "Atualizar corepack" "corepack não instalado"
    fi
    
    if has pnpm; then
        run_step "Atualizar pnpm (self)" update_pnpm_self
        run_step "Atualizar pnpm global" update_pnpm_globals
    else
        step_skip "Atualizar pnpm (self)" "pnpm não instalado"
        step_skip "Atualizar pnpm global" "pnpm não instalado"
    fi

    if has bun; then
        run_step "Atualizar Bun" update_bun
    else
        step_skip "Atualizar Bun" "bun não instalado"
    fi

    if has deno; then
        run_step "Atualizar Deno" update_deno
    else
        step_skip "Atualizar Deno" "deno não instalado"
    fi

    if [[ -n "$(vite_plus_bin)" ]]; then
        run_step "Atualizar vite-plus (vp)" update_vite_plus
    else
        step_skip "Atualizar vite-plus (vp)" "vite-plus não instalado"
    fi

    # ── Python ────────────────────────────────────────────────────────────────────
    
    if has python && python -m pip --version >/dev/null 2>&1; then
        run_step "Atualizar pacotes pip --user" update_pip_user
    else
        step_skip "Atualizar pacotes pip --user" "python/pip não disponível"
    fi
    
    if has pipx; then
        run_step "Atualizar pacotes pipx" update_pipx
    else
        step_skip "Atualizar pacotes pipx" "pipx não instalado"
    fi
    
    if has uv; then
        run_step "Atualizar uv (self)" update_uv_self
        run_step "Atualizar Python gerenciado pelo uv" update_uv_python
        run_step "Atualizar ferramentas uv" update_uv_tools
    else
        step_skip "Atualizar uv (self)" "uv não instalado"
        step_skip "Atualizar Python gerenciado pelo uv" "uv não instalado"
        step_skip "Atualizar ferramentas uv" "uv não instalado"
    fi
    
    if has poetry; then
        run_step "Atualizar Poetry" update_poetry
    else
        step_skip "Atualizar Poetry" "poetry não instalado"
    fi
    
    # ── Rust ──────────────────────────────────────────────────────────────────────
    
    if has rustup; then
        run_step "Atualizar Rust (rustup)" update_rustup
    else
        step_skip "Atualizar Rust (rustup)" "rustup não instalado"
    fi
    
    if has cargo-install-update; then
        run_step "Atualizar bins do cargo" update_cargo_bins
    elif has cargo; then
        step_skip "Atualizar bins do cargo" "instale cargo-update para habilitar"
    else
        step_skip "Atualizar bins do cargo" "cargo não instalado"
    fi

    if has cargo-audit && has cargo; then
        run_step "Auditar binários cargo (CVEs)" audit_cargo_bins
    elif has cargo; then
        step_skip "Auditar binários cargo (CVEs)" "instale cargo-audit para habilitar"
    else
        step_skip "Auditar binários cargo (CVEs)" "cargo não instalado"
    fi

    # Auto-remediação opcional (F7): só sob AUTO_FIX_RUST_CVES=1, e nunca sob
    # --no-repair (efeito mutating; --mode doctor/--dry-run já a pulam).
    if (( ${AUTO_FIX_RUST_CVES:-0} == 0 )); then
        step_skip "Auto-remediar CVEs de toolchain Rust" "AUTO_FIX_RUST_CVES=0"
    elif (( NO_REPAIR )); then
        step_skip "Auto-remediar CVEs de toolchain Rust" "--no-repair"
    elif has cargo-audit && has cargo; then
        run_step "Auto-remediar CVEs de toolchain Rust" autofix_rust_cves
    else
        step_skip "Auto-remediar CVEs de toolchain Rust" "cargo-audit não instalado"
    fi
    
    # ── Go ────────────────────────────────────────────────────────────────────────
    
    if has go; then
        run_step "Atualizar ferramentas Go" update_go_tools
    else
        step_skip "Atualizar ferramentas Go" "go não instalado"
    fi
    
    # ── .NET ──────────────────────────────────────────────────────────────────────
    
    if has dotnet; then
        run_step "Atualizar ferramentas .NET" update_dotnet_tools
    else
        step_skip "Atualizar ferramentas .NET" "dotnet não instalado"
    fi
    
    # ── Google Cloud SDK ──────────────────────────────────────────────────────────
    
    if [[ -n "${GCLOUD_BIN:-}" && -x "${GCLOUD_BIN}" ]]; then
        run_step "Atualizar Google Cloud SDK" update_gcloud
    else
        step_skip "Atualizar Google Cloud SDK" "gcloud não encontrado"
    fi
    
    # ── Ruby ──────────────────────────────────────────────────────────────────────
    
    if has gem; then
        run_step "Atualizar gems de usuário" update_gem_user
    else
        step_skip "Atualizar gems de usuário" "gem não instalado"
    fi
    
    # ── Haskell ───────────────────────────────────────────────────────────────────
    
    if has ghcup; then
        run_step "Atualizar ghcup" update_ghcup
    else
        step_skip "Atualizar ghcup" "ghcup não instalado"
    fi

    # ── mise ──────────────────────────────────────────────────────────────────────

    if has mise; then
        run_step "Atualizar ferramentas mise" update_mise_tools
    else
        step_skip "Atualizar ferramentas mise" "mise não instalado"
    fi

    if [[ -n "$(toolchain_managers)" ]]; then
        run_step "Atualizar gerenciadores de toolchain (juliaup/elan/coursier/SDKMAN!)" update_toolchain_managers
    else
        step_skip "Atualizar gerenciadores de toolchain (juliaup/elan/coursier/SDKMAN!)" "nenhum gerenciador de toolchain"
    fi

    if has composer && [[ -n "$(composer_global_json)" ]]; then
        run_step "Atualizar pacotes globais do Composer" update_composer_global
    else
        step_skip "Atualizar pacotes globais do Composer" "sem projeto global do Composer"
    fi

    if [[ -n "$(esp_idf_installed)" ]]; then
        run_step "Checar ESP-IDF (EIM)" check_esp_idf
    else
        step_skip "Checar ESP-IDF (EIM)" "ESP-IDF não instalado pelo EIM"
    fi

    # ── Referência ────────────────────────────────────────────────────────────────

    if has tldr; then
        run_step "Atualizar cache do tldr" update_tldr_cache
    else
        step_skip "Atualizar cache do tldr" "tldr não instalado"
    fi
    
    # ── Firmware / Boot ───────────────────────────────────────────────────────────

    if has fwupdmgr; then
        if (( SUDO_READY )); then
            run_step "Atualizar firmware (fwupd)" update_fwupd
        else
            step_skip "Atualizar firmware (fwupd)" "sudo indisponível"
        fi
    else
        step_skip "Atualizar firmware (fwupd)" "fwupdmgr não instalado"
    fi

    if has bootctl; then
        if (( SUDO_READY )); then
            run_step "Atualizar systemd-boot (bootctl)" update_bootctl
        else
            step_skip "Atualizar systemd-boot (bootctl)" "sudo indisponível"
        fi
    else
        step_skip "Atualizar systemd-boot (bootctl)" "bootctl não instalado"
    fi
    
    # ── Integrações de ferramentas (rodam por presença, como os steps core) ──────

    if has hermes; then
        run_step "Atualizar Hermes" update_hermes
    else
        step_skip "Atualizar Hermes" "hermes não instalado"
    fi

    if has rtk || [[ -x "${RTK_BIN:-}" ]]; then
        run_step "Atualizar RTK" update_rtk
    else
        step_skip "Atualizar RTK" "rtk não instalado"
    fi

    if has tokensave || [[ -x "${TOKENSAVE_BIN:-}" ]]; then
        run_step "Atualizar TokenSave" update_tokensave
    else
        step_skip "Atualizar TokenSave" "tokensave não instalado"
    fi

    if integration_disabled t3code; then
        step_skip "Atualizar T3 Code (app e serviço)" "integração desabilitada: t3code"
    elif t3code_present; then
        run_step "Atualizar T3 Code (app e serviço)" update_t3code
    else
        step_skip "Atualizar T3 Code (app e serviço)" "T3 Code não instalado"
    fi

    if integration_disabled openclaw; then
        step_skip "Atualizar OpenClaw" "integração desabilitada: openclaw"
    elif has openclaw || [[ -x "${OPENCLAW_BIN:-}" ]]; then
        run_step "Atualizar OpenClaw" update_openclaw
    else
        step_skip "Atualizar OpenClaw" "openclaw não instalado"
    fi

    # ── AI CLIs ──────────────────────────────────────────────────────────────────

    if has claude; then
        run_step "Atualizar Claude Code CLI" update_claude_code
    else
        step_skip "Atualizar Claude Code CLI" "claude não instalado"
    fi

    if has copilot || [[ -x "${COPILOT_BIN:-}" ]]; then
        run_step "Atualizar GitHub Copilot CLI" update_copilot_cli
    else
        step_skip "Atualizar GitHub Copilot CLI" "copilot não instalado"
    fi

    if has opencode; then
        run_step "Atualizar opencode" update_opencode
    else
        step_skip "Atualizar opencode" "opencode não instalado"
    fi

    if has kilo; then
        run_step "Atualizar kilo (Kilo Code CLI)" update_kilo
    else
        step_skip "Atualizar kilo (Kilo Code CLI)" "kilo não instalado"
    fi

    if has mimo || [[ -x "${MIMO_BIN:-}" ]]; then
        run_step "Atualizar mimo (MiMo Code)" update_mimo
    else
        step_skip "Atualizar mimo (MiMo Code)" "mimo não instalado"
    fi

    if has pi; then
        run_step "Atualizar pi (pi-coding-agent)" update_pi
    else
        step_skip "Atualizar pi (pi-coding-agent)" "pi não instalado"
    fi

    if has ollama; then
        run_step "Atualizar Ollama" update_ollama
    else
        step_skip "Atualizar Ollama" "ollama não instalado"
    fi

    if has ollama; then
        run_step "Atualizar modelos do Ollama" update_ollama_models
    else
        step_skip "Atualizar modelos do Ollama" "ollama não instalado"
    fi

    if has claude; then
        run_step "Atualizar plugins do Claude Code" update_claude_plugins
    else
        step_skip "Atualizar plugins do Claude Code" "claude não instalado"
    fi

    if has codex; then
        run_step "Atualizar plugins do Codex" update_codex_plugins
    else
        step_skip "Atualizar plugins do Codex" "codex não instalado"
    fi

    if has npx && [[ -d "${HOME}/.agents/skills" ]]; then
        run_step "Atualizar agent skills (skills CLI)" update_agent_skills
    else
        step_skip "Atualizar agent skills (skills CLI)" "npx ou ~/.agents/skills ausente"
    fi

    if (( ${MCP_AUTO_UPDATE:-0} == 1 )) \
       && { [[ -r "${HOME}/.claude.json" ]] \
         || [[ -r "${HOME}/.codex/config.toml" ]] \
         || [[ -r "${XDG_CONFIG_HOME:-${HOME}/.config}/opencode/opencode.json" ]] \
         || [[ -r "$(mcp_hub_json)" ]] \
         || [[ -r "${HOME}/.pi/agent/mcp.json" ]] \
         || [[ -r "${HOME}/.cursor/mcp.json" ]]; }; then
        run_step "Atualizar servidores MCP" mcp_update_servers
    else
        step_skip "Atualizar servidores MCP" "MCP_AUTO_UPDATE!=1 ou sem fonte MCP"
    fi

    if integration_disabled artcraft; then
        step_skip "Atualizar suíte Artcraft" "integração desabilitada: artcraft"
    elif artcraft_installed; then
        run_step "Atualizar suíte Artcraft" update_artcraft
    else
        step_skip "Atualizar suíte Artcraft" "suíte Artcraft não instalada"
    fi

    if declare -F orca_ide_installed >/dev/null 2>&1 && orca_ide_installed; then
        run_step "Garantir Orca IDE" ensure_orca_ide
    elif (( ${ENABLE_CUSTOM_TOOLS:-0} == 1 )); then
        run_step "Garantir Orca IDE" ensure_orca_ide
    else
        step_skip "Garantir Orca IDE" "orca não instalado e ENABLE_CUSTOM_TOOLS=0"
    fi

    if declare -F antigravity_installed >/dev/null 2>&1 && antigravity_installed; then
        run_step "Garantir Antigravity" ensure_antigravity
    elif (( ${ENABLE_CUSTOM_TOOLS:-0} == 1 )); then
        run_step "Garantir Antigravity" ensure_antigravity
    else
        step_skip "Garantir Antigravity" "antigravity não instalado e ENABLE_CUSTOM_TOOLS=0"
    fi

    if has kimi; then
        run_step "Atualizar Kimi CLI" update_kimi
    else
        step_skip "Atualizar Kimi CLI" "kimi não instalado"
    fi

    # ── Apps manuais (fora de qualquer gerenciador de pacotes) ───────────────────
    # Cada programa instalado por instalador próprio/binário avulso tem seu step
    # dedicado; rodam por presença e usam o self-update nativo de cada um.

    if has droid; then
        run_step "Atualizar Factory droid" update_droid
    else
        step_skip "Atualizar Factory droid" "droid não instalado"
    fi

    if has obs || pacman -Q obs-studio >/dev/null 2>&1; then
        run_step "Atualizar OBS (plugins e extensões)" update_obs_plugins
    else
        step_skip "Atualizar OBS (plugins e extensões)" "OBS Studio não instalado"
    fi

    if integration_disabled coderabbit; then
        step_skip "Atualizar CodeRabbit CLI" "integração desabilitada: coderabbit"
    elif has coderabbit; then
        run_step "Atualizar CodeRabbit CLI" update_coderabbit
    else
        step_skip "Atualizar CodeRabbit CLI" "coderabbit não instalado"
    fi

    if has kiro-cli; then
        run_step "Atualizar Kiro CLI (Amazon)" update_kiro_cli
    else
        step_skip "Atualizar Kiro CLI (Amazon)" "kiro-cli não instalado"
    fi

    if has snyk; then
        run_step "Atualizar Snyk CLI" update_snyk
    else
        step_skip "Atualizar Snyk CLI" "snyk não instalado"
    fi

    # CLIs self-download (instalador próprio em ~/.<tool>): update nativo com check prévio.
    if has grok; then
        run_step "Atualizar grok (xAI CLI)" update_grok
    else
        step_skip "Atualizar grok (xAI CLI)" "grok não instalado"
    fi

    if has jcode; then
        run_step "Atualizar jcode" update_jcode
    else
        step_skip "Atualizar jcode" "jcode não instalado"
    fi

    if [[ -n "$(manual_bin_path goose "${HOME}/.local/bin/goose")" ]]; then
        run_step "Atualizar goose" update_goose
    else
        step_skip "Atualizar goose" "goose não instalado"
    fi

    if has qodercli; then
        run_step "Atualizar qodercli (Qoder)" update_qodercli
    else
        step_skip "Atualizar qodercli (Qoder)" "qodercli não instalado"
    fi

    if has qoderwake; then
        run_step "Atualizar qoderwake" update_qoderwake
    else
        step_skip "Atualizar qoderwake" "qoderwake não instalado"
    fi

    if has kimchi; then
        run_step "Atualizar kimchi" update_kimchi
    else
        step_skip "Atualizar kimchi" "kimchi não instalado"
    fi

    if has muse; then
        run_step "Atualizar muse (Muse Code)" update_muse
    else
        step_skip "Atualizar muse (Muse Code)" "muse não instalado"
    fi

    if [[ -n "$(qodo_bin)" ]]; then
        run_step "Atualizar qodo" update_qodo
    else
        step_skip "Atualizar qodo" "qodo não instalado"
    fi

    if has ori; then
        run_step "Atualizar ori (OpenRouter)" update_ori
    else
        step_skip "Atualizar ori (OpenRouter)" "ori não instalado"
    fi

    if has spawn && spawn_is_openrouter; then
        run_step "Atualizar spawn (OpenRouter)" update_spawn
    else
        step_skip "Atualizar spawn (OpenRouter)" "spawn (OpenRouter) não instalado"
    fi

    if has pool; then
        run_step "Atualizar pool (Poolside)" update_pool
    else
        step_skip "Atualizar pool (Poolside)" "pool não instalado"
    fi

    if integration_disabled cua-driver; then
        step_skip "Atualizar cua-driver" "integração desabilitada: cua-driver"
    elif has cua-driver; then
        run_step "Atualizar cua-driver" update_cua_driver
    else
        step_skip "Atualizar cua-driver" "cua-driver não instalado"
    fi

    if has purple; then
        run_step "Atualizar purple (cliente SSH)" update_purple
    else
        step_skip "Atualizar purple (cliente SSH)" "purple não instalado"
    fi

    if [[ -x "$HOME/.local/bin/ipsw" ]]; then
        run_step "Atualizar ipsw" update_ipsw
    else
        step_skip "Atualizar ipsw" "instalação compatível ausente ou ignorada"
    fi

    if [[ -x "$HOME/.local/bin/hostinger" ]]; then
        run_step "Atualizar Hostinger CLI" update_hostinger
    else
        step_skip "Atualizar Hostinger CLI" "instalação compatível ausente ou ignorada"
    fi

    if [[ -x "$HOME/.local/bin/rcodesign" ]]; then
        run_step "Atualizar rcodesign" update_rcodesign
    else
        step_skip "Atualizar rcodesign" "instalação compatível ausente ou ignorada"
    fi

    if [[ -x "$HOME/.local/bin/lightpanda" ]]; then
        run_step "Atualizar Lightpanda" update_lightpanda
    else
        step_skip "Atualizar Lightpanda" "instalação compatível ausente ou ignorada"
    fi

    if [[ -x "$HOME/.local/bin/xtool" ]]; then
        run_step "Atualizar xtool" update_xtool
    else
        step_skip "Atualizar xtool" "instalação compatível ausente ou ignorada"
    fi

    if has x86sim; then
        run_step "Atualizar x86sim" update_x86sim
    else
        step_skip "Atualizar x86sim" "instalação compatível ausente ou ignorada"
    fi

    if has paru && pacman -Q uxplay-git &>/dev/null && [[ " ${FULL_UPGRADE_AUR_IGNORE:-} " != *" uxplay-git "* ]]; then
        run_step "Atualizar UxPlay git" update_uxplay
    else
        step_skip "Atualizar UxPlay git" "instalação compatível ausente ou ignorada"
    fi

    if has android; then
        run_step "Atualizar Android CLI" update_android_cli
    else
        step_skip "Atualizar Android CLI" "android não instalado"
    fi

    if herdr_installed; then
        run_step "Atualizar Herdr (core e app)" update_herdr
    else
        step_skip "Atualizar Herdr (core e app)" "Herdr não instalado"
    fi

    if [[ -n "$(cloudflared_manual_bins)" ]]; then
        run_step "Atualizar cloudflared" update_cloudflared
    else
        step_skip "Atualizar cloudflared" "nenhum cloudflared fora de pacote"
    fi

    if [[ -n "$(cliproxyapi_bin)" ]]; then
        run_step "Atualizar CLIProxyAPI" update_cliproxyapi
    else
        step_skip "Atualizar CLIProxyAPI" "cli-proxy-api não instalado"
    fi

    if has gh; then
        run_step "Atualizar extensões do gh (GitHub CLI)" update_gh_extensions
    else
        step_skip "Atualizar extensões do gh (GitHub CLI)" "gh não instalado"
    fi

    if [[ -n "$(proton_ge_dir)" ]]; then
        run_step "Atualizar Proton-GE" update_proton_ge
    else
        step_skip "Atualizar Proton-GE" "nenhum GE-Proton em compatibilitytools.d"
    fi

    if has spicetify; then
        run_step "Reaplicar Spicetify" update_spicetify
    else
        step_skip "Reaplicar Spicetify" "spicetify não instalado"
    fi

    if krew_installed; then
        run_step "Atualizar plugins do kubectl (krew)" update_krew_plugins
    else
        step_skip "Atualizar plugins do kubectl (krew)" "krew não instalado"
    fi

    if has helm; then
        run_step "Atualizar plugins do Helm" update_helm_plugins
    else
        step_skip "Atualizar plugins do Helm" "helm não instalado"
    fi

    if has appimageupdatetool && [[ -n "$(appimage_files)" ]]; then
        run_step "Atualizar AppImages (zsync)" update_appimages
    else
        step_skip "Atualizar AppImages (zsync)" "sem AppImage ou sem appimageupdatetool"
    fi

    if [[ -n "$(nerd_font_families)" ]]; then
        run_step "Atualizar Nerd Fonts" update_nerd_fonts
    else
        step_skip "Atualizar Nerd Fonts" "nenhuma família em NERD_FONTS_DIR"
    fi

    if [[ -n "$(kicad_pcm_config_dir)" ]]; then
        run_step "Checar plugins do KiCad (PCM)" check_kicad_plugins
    else
        step_skip "Checar plugins do KiCad (PCM)" "sem pacotes do PCM do KiCad"
    fi

    if [[ -n "$(arkenfox_profiles)" ]]; then
        run_step "Atualizar arkenfox (user.js do Firefox)" update_arkenfox
    else
        step_skip "Atualizar arkenfox (user.js do Firefox)" "nenhum perfil com arkenfox"
    fi

    if has zap || has zap.sh; then
        run_step "Atualizar OWASP ZAP (core e add-ons)" update_zap
    else
        step_skip "Atualizar OWASP ZAP (core e add-ons)" "zap não instalado"
    fi

    if has gitleaks; then
        run_step "Atualizar gitleaks" update_gitleaks
    else
        step_skip "Atualizar gitleaks" "gitleaks não instalado"
    fi

    if has trufflehog; then
        run_step "Atualizar trufflehog" update_trufflehog
    else
        step_skip "Atualizar trufflehog" "trufflehog não instalado"
    fi

    if ! has freshclam; then
        step_skip "Atualizar assinaturas do ClamAV (freshclam)" "clamav não instalado"
    elif (( SUDO_READY )); then
        run_step "Atualizar assinaturas do ClamAV (freshclam)" update_clamav_signatures
    else
        step_skip "Atualizar assinaturas do ClamAV (freshclam)" "sudo indisponível"
    fi

    if has nuclei; then
        run_step "Atualizar templates do nuclei" update_nuclei_templates
    else
        step_skip "Atualizar templates do nuclei" "nuclei não instalado"
    fi

    if has searchsploit && [[ -n "$(exploitdb_git_dir)" ]]; then
        run_step "Atualizar Exploit-DB (searchsploit)" update_exploitdb
    else
        step_skip "Atualizar Exploit-DB (searchsploit)" "Exploit-DB ausente ou de pacote"
    fi

    if ! has rkhunter; then
        step_skip "Atualizar rkhunter (base e propriedades)" "rkhunter não instalado"
    elif (( SUDO_READY )); then
        run_step "Atualizar rkhunter (base e propriedades)" update_rkhunter
    else
        step_skip "Atualizar rkhunter (base e propriedades)" "sudo indisponível"
    fi

    if has gk; then
        run_step "Atualizar GitKraken CLI (gk)" update_gk
    else
        step_skip "Atualizar GitKraken CLI (gk)" "gk não instalado"
    fi

    # ── Shell ─────────────────────────────────────────────────────────────────────
    
    if [[ -f "${ZSH:-$HOME/.oh-my-zsh}/tools/upgrade.sh" ]]; then
        run_step "Atualizar Oh My Zsh" update_omz
        run_step "Atualizar plugins customizados do Zsh" update_omz_custom_plugins
    else
        step_skip "Atualizar Oh My Zsh" "oh-my-zsh não encontrado"
        step_skip "Atualizar plugins customizados do Zsh" "oh-my-zsh não encontrado"
    fi

    if [[ -n "$(zsh_standalone_plugin_dirs)" ]]; then
        run_step "Atualizar plugins Zsh avulsos (git)" update_zsh_standalone_plugins
    else
        step_skip "Atualizar plugins Zsh avulsos (git)" "nenhum clone de plugin Zsh fora do Oh My Zsh"
    fi

    if [[ -n "$(zsh_plugin_managers)" ]]; then
        run_step "Atualizar gerenciadores de plugin Zsh (zinit/antidote/sheldon)" update_zsh_plugin_managers
    else
        step_skip "Atualizar gerenciadores de plugin Zsh (zinit/antidote/sheldon)" "nenhum gerenciador de plugin Zsh"
    fi

    if has tmux && [[ -n "$(tpm_dir)" ]]; then
        run_step "Atualizar plugins do tmux (tpm)" update_tmux_plugins
    else
        step_skip "Atualizar plugins do tmux (tpm)" "tpm não instalado"
    fi

    if fisher_installed; then
        run_step "Atualizar plugins do fish (fisher)" update_fisher_plugins
    else
        step_skip "Atualizar plugins do fish (fisher)" "fisher não instalado"
    fi
    
    if [[ -d "${DMS_PLUGINS_DIR:-$HOME/.config/dms/plugins}" ]]; then
        run_step "Atualizar plugins DankMaterialShell" update_dms_plugins
    else
        step_skip "Atualizar plugins DankMaterialShell" "DankMaterialShell não encontrado"
    fi

    if has ya && has yazi; then
        run_step "Atualizar plugins Yazi" update_yazi_plugins
    else
        step_skip "Atualizar plugins Yazi" "ya/yazi não instalado"
    fi

    # ── Editor ────────────────────────────────────────────────────────────────────
    
    if has nvim; then
        if [[ -d "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy" ]]; then
            run_step "Atualizar plugins Neovim (Lazy)" update_nvim_lazy
        else
            step_skip "Atualizar plugins Neovim (Lazy)" "lazy.nvim não instalado"
        fi
        
        if [[ -d "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/mason" ]]; then
            run_step "Atualizar LSPs Neovim (Mason)" update_nvim_mason
        else
            step_skip "Atualizar LSPs Neovim (Mason)" "mason.nvim não instalado"
        fi

        if treesitter_installed; then
            run_step "Atualizar parsers do nvim-treesitter" update_treesitter_parsers
        else
            step_skip "Atualizar parsers do nvim-treesitter" "nvim-treesitter não instalado"
        fi
    else
        step_skip "Atualizar plugins Neovim (Lazy)" "nvim não instalado"
        step_skip "Atualizar LSPs Neovim (Mason)" "nvim não instalado"
        step_skip "Atualizar parsers do nvim-treesitter" "nvim não instalado"
    fi

    # ── Extensões de IDE (família VSCode) ─────────────────────────────────────────

    if has code || has cursor || has codium || has code-insiders || has vscodium; then
        run_step "Atualizar extensões de IDE (VSCode/Cursor)" update_ide_extensions
    else
        step_skip "Atualizar extensões de IDE (VSCode/Cursor)" "nenhum IDE VSCode encontrado"
    fi

    # ── Hyprland plugins ─────────────────────────────────────────────────────────
    
    if has hyprpm; then
        # hyprpm pode pedir autenticação (polkit/sudo) para instalar headers;
        # sem credencial validada, o prompt travaria até o timeout do step.
        if (( SUDO_READY )); then
            run_step "Atualizar plugins Hyprland (hyprpm)" update_hyprpm
        else
            step_skip "Atualizar plugins Hyprland (hyprpm)" "sudo indisponível"
        fi
    else
        step_skip "Atualizar plugins Hyprland (hyprpm)" "hyprpm não instalado"
    fi
    
    # ── Limpeza ───────────────────────────────────────────────────────────────────
    
    if (( NO_CLEANUP )); then
        step_skip "Limpar cache do pacman" "--no-cleanup"
        step_skip "Limpar snapshots full-upgrade antigos" "--no-cleanup"
    elif has paccache; then
        if (( SUDO_READY )); then
            run_step "Limpar cache do pacman" cleanup_paccache
            run_step "Limpar snapshots full-upgrade antigos" cleanup_old_snapshots
        else
            step_skip "Limpar cache do pacman" "sudo indisponível"
            step_skip "Limpar snapshots full-upgrade antigos" "sudo indisponível"
        fi
    else
        step_skip "Limpar cache do pacman" "paccache não instalado"
        if (( SUDO_READY )); then
            run_step "Limpar snapshots full-upgrade antigos" cleanup_old_snapshots
        else
            step_skip "Limpar snapshots full-upgrade antigos" "sudo indisponível"
        fi
    fi

    if (( NO_CLEANUP )); then
        step_skip "Limpar cache de build do AUR" "--no-cleanup"
    elif has paru || has yay || has pikaur; then
        run_step "Limpar cache de build do AUR" cleanup_aur_cache
    else
        step_skip "Limpar cache de build do AUR" "sem helper AUR (paru/yay/pikaur)"
    fi

    if (( NO_CLEANUP )); then
        step_skip "Limpar temp dirs de plugins do Codex" "--no-cleanup"
    elif [[ -d "${HOME}/.codex/.tmp" ]]; then
        run_step "Limpar temp dirs de plugins do Codex" cleanup_codex_plugin_tmp
    else
        step_skip "Limpar temp dirs de plugins do Codex" "sem ~/.codex/.tmp"
    fi

    if (( NO_CLEANUP )); then
        step_skip "Limpar Pythons do uv superados" "--no-cleanup"
    elif has uv; then
        run_step "Limpar Pythons do uv superados" cleanup_uv_python_superseded
    else
        step_skip "Limpar Pythons do uv superados" "uv não instalado"
    fi

    if (( NO_CLEANUP )); then
        step_skip "Remover pacotes órfãos" "--no-cleanup"
    elif has pacman; then
        if (( SUDO_READY )); then
            run_step "Remover pacotes órfãos" cleanup_orphans
        else
            step_skip "Remover pacotes órfãos" "sudo indisponível"
        fi
    else
        step_skip "Remover pacotes órfãos" "pacman não instalado"
    fi
    
    if (( NO_CLEANUP )); then
        step_skip "Limpar symlinks quebrados (~/.local/bin)" "--no-cleanup"
    else
        run_step "Limpar symlinks quebrados (~/.local/bin)" cleanup_broken_symlinks_local_bin
    fi
    
    if (( NO_CLEANUP )); then
        step_skip "Limpar journal do sistema" "--no-cleanup"
    elif has journalctl; then
        if (( SUDO_READY )); then
            run_step "Limpar journal do sistema" cleanup_journal
        else
            step_skip "Limpar journal do sistema" "sudo indisponível"
        fi
    else
        step_skip "Limpar journal do sistema" "journalctl não disponível"
    fi

    if (( NO_CLEANUP )); then
        step_skip "Limpar coredumps antigos" "--no-cleanup"
    elif has coredumpctl; then
        if (( SUDO_READY )); then
            run_step "Limpar coredumps antigos" cleanup_old_coredumps
        else
            step_skip "Limpar coredumps antigos" "sudo indisponível"
        fi
    else
        step_skip "Limpar coredumps antigos" "coredumpctl não instalado"
    fi

    if (( NO_CLEANUP )); then
        step_skip "Limpar logs/relatórios antigos" "--no-cleanup"
    else
        run_step "Limpar logs/relatórios antigos" cleanup_old_reports
    fi

    # O upload é deliberadamente pós-upgrade: snapshots locais continuam sendo
    # criados antes das mutações, mas uma primeira cópia grande não atrasa updates.
    local cloud_cooldown=""
    if [[ "${TIMESHIFT_CLOUD_BACKUP:-0}" == "1" ]]; then
        if cloud_cooldown="$(timeshift_cloud_cooldown_active)"; then
            step_skip "Backup Timeshift em nuvem" "$cloud_cooldown"
        elif (( SUDO_READY )); then
            run_step "Backup Timeshift em nuvem" backup_timeshift_cloud
        else
            step_skip "Backup Timeshift em nuvem" "sudo indisponível"
        fi
    else
        step_skip "Backup Timeshift em nuvem" "TIMESHIFT_CLOUD_BACKUP=0"
    fi

    local homelab_cooldown=""
    if [[ "${HOMELAB_BACKUP:-0}" == "1" ]]; then
        if homelab_cooldown="$(homelab_backup_cooldown_active)"; then
            step_skip "Backup Timeshift no homelab" "$homelab_cooldown"
        elif (( SUDO_READY )); then
            run_step "Backup Timeshift no homelab" backup_timeshift_homelab
        else
            step_skip "Backup Timeshift no homelab" "sudo indisponível"
        fi
    else
        step_skip "Backup Timeshift no homelab" "HOMELAB_BACKUP=0"
    fi

    # ── Verificação final ─────────────────────────────────────────────────────────

    # Auto-remediação opcional: só sob AUTO_FIX_FINAL_PENDING=1, nunca sob
    # --no-repair (efeito mutating; --mode doctor/--dry-run já a pulam).
    # Roda ANTES da verificação final: o autofix detecta e corrige sozinho, e a
    # verificação confirma o estado limpo — sem `todo` obsoleto no resumo.
    if (( ${AUTO_FIX_FINAL_PENDING:-0} == 0 )); then
        step_skip "Auto-remediar pendências finais" "AUTO_FIX_FINAL_PENDING=0"
    elif (( NO_REPAIR )); then
        step_skip "Auto-remediar pendências finais" "--no-repair"
    elif ! (( SUDO_READY )); then
        step_skip "Auto-remediar pendências finais" "sudo indisponível"
    else
        run_step "Auto-remediar pendências finais" autofix_final_pending
    fi

    if has pacdiff; then
        if (( SUDO_READY )); then
            run_step "Verificar arquivos .pacnew/.pacsave" check_pacnew_files
        else
            step_skip "Verificar arquivos .pacnew/.pacsave" "sudo indisponível"
        fi
    else
        step_skip "Verificar arquivos .pacnew/.pacsave" "pacdiff não instalado (pacman-contrib)"
    fi

    run_step "Verificação final de pendências" final_check_pending
    run_step "Verificação final de gerenciadores" final_check_managers
    run_step "Checar atualização do full-upgrade" self_update_notice
    run_step "Doctor: reboot pendente" doctor_reboot_pending
    run_step "Doctor: units systemd falhadas" doctor_failed_systemd_units
    run_step "Doctor: configuração paru Devel" doctor_paru_devel_mode
    run_step "Doctor: journal erros críticos" doctor_journal_errors
    run_step "Doctor: crashes recorrentes (coredump)" doctor_recurrent_coredumps
    run_step "Doctor: fwupd security" doctor_fwupd_security
    run_step "Doctor: Flatpak repair dry-run" doctor_flatpak_repair_dry_run
    run_step "Doctor: saúde de disco" doctor_disk_health
    run_step "Doctor: saúde de boot" doctor_boot_health
    run_step "Doctor: saúde de rede" doctor_network_health
    if (( NO_REPAIR )); then
        step_skip "Reiniciar serviços com libs antigas" "--no-repair"
    elif (( RESTART_SERVICES )) && ! has checkservices; then
        step_skip "Reiniciar serviços com libs antigas" "checkservices não instalado"
    elif (( RESTART_SERVICES )) && (( ! SUDO_READY )); then
        step_skip "Reiniciar serviços com libs antigas" "sudo indisponível"
    elif (( RESTART_SERVICES )); then
        run_step "Reiniciar serviços com libs antigas" restart_stale_services
    else
        step_skip "Reiniciar serviços com libs antigas" "--restart-services ausente"
    fi
    # Pós-condição: auditar DEPOIS da tentativa de restart evita deixar no
    # resumo/tray um TODO obsoleto para um serviço já reiniciado com sucesso.
    run_step "Doctor: serviços com libs antigas" doctor_stale_services
    run_step "Doctor: saúde do pacman" doctor_pacman_health
    run_step "Doctor: CVEs de pacotes oficiais (arch-audit)" doctor_arch_audit_cves
    run_step "Doctor: arquivos .pacnew/.pacsave" doctor_pacfiles
    run_step "Doctor: hooks ALPM com falha" doctor_pacman_hooks
    run_step "Doctor: SMART e NVMe" doctor_smart_health
    run_step "Doctor: saúde da sessão desktop" doctor_desktop_health
    if integration_disabled artcraft; then
        step_skip "Doctor: suíte Artcraft" "integração desabilitada: artcraft"
    elif artcraft_installed; then
        run_step "Doctor: suíte Artcraft" doctor_artcraft
    else
        step_skip "Doctor: suíte Artcraft" "suíte Artcraft não instalada"
    fi
    run_step "Doctor: pacotes locais fora do AUR" doctor_foreign_pkgs_upstream
    run_step "Doctor: apps manuais (fora de pacote)" doctor_manual_apps

    if has obs || pacman -Q obs-studio >/dev/null 2>&1; then
        run_step "Doctor: módulos OBS" doctor_obs_modules
    else
        step_skip "Doctor: módulos OBS" "OBS Studio não instalado"
    fi
    run_step "Doctor: AI CLIs" doctor_ai_clis
    # Depois de TODOS os updates de IA (CLIs, plugins, uv tools/headroom,
    # tokensave): eles reescrevem configs de MCP dos harnesses, e o hub do
    # claude-env as realinha. Antes do autofix/Doctor, que veem o estado final.
    if (( ${MCP_HUB_RENDER:-1} == 0 )); then
        step_skip "Sincronizar hub MCP (claude-env)" "MCP_HUB_RENDER=0"
    elif [[ ! -r "$(mcp_hub_json)" ]]; then
        step_skip "Sincronizar hub MCP (claude-env)" "hub ausente: $(mcp_hub_json)"
    elif (( NO_REPAIR )); then
        step_skip "Sincronizar hub MCP (claude-env)" "--no-repair"
    else
        run_step "Sincronizar hub MCP (claude-env)" mcp_render_hub
    fi
    # Depois do hub: o agent-memory-sync confere a entrada headroom_memory do
    # hub, grava os harnesses que o hub não renderiza e religa os stores de
    # memória por repositório que os updates de IA logo acima podem ter desfeito.
    if (( ${HEADROOM_MEMORY_SYNC:-1} == 0 )); then
        step_skip "Sincronizar memória Headroom" "HEADROOM_MEMORY_SYNC=0"
    elif (( NO_REPAIR )); then
        step_skip "Sincronizar memória Headroom" "--no-repair"
    elif ! agent_memory_sync_bin >/dev/null; then
        step_skip "Sincronizar memória Headroom" "agent-memory-sync não instalado"
    else
        run_step "Sincronizar memória Headroom" autofix_headroom_memory
    fi
    # Roda ANTES do Doctor de MCP: `headroom init codex` (disparado pelos steps
    # de IA logo acima) reanexa [mcp_servers.headroom_memory] e invalida o TOML,
    # zerando os mcp_servers do Codex no mesmo run. Remediar aqui faz o Doctor
    # seguinte ver o estado já corrigido em vez de reabrir o mesmo warn.
    if [[ ! -w "${HOME}/.codex/config.toml" ]]; then
        step_skip "Auto-remediar config MCP do Codex" "config.toml do Codex ausente"
    elif (( ${AUTO_FIX_CODEX_MCP:-1} == 0 )); then
        step_skip "Auto-remediar config MCP do Codex" "AUTO_FIX_CODEX_MCP=0"
    elif (( NO_REPAIR )); then
        step_skip "Auto-remediar config MCP do Codex" "--no-repair"
    else
        run_step "Auto-remediar config MCP do Codex" autofix_codex_mcp_toml
    fi
    if [[ -r "${HOME}/.claude.json" ]] || [[ -r "${HOME}/.codex/config.toml" ]] \
       || [[ -r "${XDG_CONFIG_HOME:-${HOME}/.config}/opencode/opencode.json" ]] \
       || [[ -r "$(mcp_hub_json)" ]] \
       || has claude || has codex || has opencode; then
        run_step "Doctor: servidores MCP" doctor_mcp_servers
    else
        step_skip "Doctor: servidores MCP" "nenhuma fonte MCP conhecida"
    fi
    if agent_memory_sync_bin >/dev/null; then
        run_step "Doctor: memória Headroom" doctor_headroom_memory
    else
        step_skip "Doctor: memória Headroom" "agent-memory-sync não instalado"
    fi
    run_step "Doctor: ambiente Python" doctor_python_env
    # Auto-remediação opcional: deps pip --user AUSENTES apontadas pelo pip
    # check. Só sob AUTO_FIX_PIP_DEPS=1, e nunca sob --no-repair (efeito
    # mutating; --mode doctor/--dry-run já a pulam).
    if (( ${AUTO_FIX_PIP_DEPS:-0} == 0 )); then
        step_skip "Auto-remediar deps Python ausentes" "AUTO_FIX_PIP_DEPS=0"
    elif (( NO_REPAIR )); then
        step_skip "Auto-remediar deps Python ausentes" "--no-repair"
    else
        run_step "Auto-remediar deps Python ausentes" autofix_pip_user_deps
    fi
    run_step "Doctor: conflitos JavaScript global" doctor_js_conflicts
    if has gem; then
        run_step "Doctor: gems do usuário sombreando o sistema" doctor_gem_shadow
    else
        step_skip "Doctor: gems do usuário sombreando o sistema" "gem não instalado"
    fi
    run_step "Doctor: saúde do btrfs" doctor_btrfs_health

    # Auto-remediação opcional (G1): só sob AUTO_BTRFS_SCRUB=1, e nunca sob
    # --no-repair (efeito mutating; --mode doctor/--dry-run já a pulam).
    if (( ${AUTO_BTRFS_SCRUB:-0} == 0 )); then
        step_skip "Auto-remediar scrub btrfs" "AUTO_BTRFS_SCRUB=0"
    elif (( NO_REPAIR )); then
        step_skip "Auto-remediar scrub btrfs" "--no-repair"
    elif has btrfs; then
        run_step "Auto-remediar scrub btrfs" autofix_btrfs_scrub
    else
        step_skip "Auto-remediar scrub btrfs" "btrfs não instalado"
    fi

    run_step "Doctor: tempo de boot" doctor_boot_time
    run_step "Doctor: TRIM de SSD" doctor_trim_health
}

finalize_sync_tray() {
    # O probe do tray usa o lock como fonte do estado `running`. Libere-o antes
    # da sincronização final; on_exit chama release_run_lock novamente, de forma
    # idempotente, para cobrir saídas antecipadas.
    if declare -F release_run_lock >/dev/null 2>&1; then
        release_run_lock
    fi
}

finalize() {

    print_summary
    # L3: "o que mudou" — captura o estado pós-run e mostra o diff de pacotes.
    capture_installed_pkgs "$PKG_SNAP_AFTER"
    print_pkg_changes "$PKG_SNAP_BEFORE" "$PKG_SNAP_AFTER"
    write_pkg_changes_json "$PKG_SNAP_BEFORE" "$PKG_SNAP_AFTER"
    rm -f "$PKG_SNAP_BEFORE" "$PKG_SNAP_AFTER" 2>/dev/null || true
    write_run_event_json "run_end"
    generate_report_on_finish
    notify_on_finish
    finalize_sync_tray

    if (( HAS_FAIL )); then
        exit 2
    fi
    
    exit 0
}
