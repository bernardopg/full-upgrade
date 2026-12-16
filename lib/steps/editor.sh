#!/usr/bin/env bash
# lib/steps/editor.sh — plugins e LSPs do Neovim (Lazy/Mason).
# Dividido de editor_shell.sh (Série T3).
# shellcheck shell=bash

# shellcheck disable=SC2034  # STEP_REASON é global cross-module (lida em core.sh)

update_nvim_lazy() {
  if ! nvim --version >/dev/null 2>&1; then
    log "  nvim não encontrado."
    return 1
  fi

  local lazy_dir="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy"
  if [[ ! -d "$lazy_dir" ]]; then
    log "  Lazy.nvim não instalado (${lazy_dir} ausente)."
    return 0
  fi

  log "  Atualizando plugins Lazy.nvim..."
  local count rc
  count="$(find "$lazy_dir" -maxdepth 1 -mindepth 1 -type d | wc -l)"
  nvim --headless "+Lazy! sync" +qa 2>&1 | _strip_ansi >> "$LOG_FILE"
  rc=${PIPESTATUS[0]}
  log "  Lazy.nvim: ${count} plugins presentes, sincronização concluída."
  return "$rc"
}



update_nvim_mason() {
  if ! nvim --version >/dev/null 2>&1; then
    log "  nvim não encontrado."
    return 1
  fi

  local mason_dir="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/mason"
  if [[ ! -d "$mason_dir" ]]; then
    log "  Mason.nvim não instalado (${mason_dir} ausente)."
    return 0
  fi

  log "  Atualizando LSPs/tools do Mason.nvim..."
  local lua out rc
  lua="$(mktemp --suffix=.lua)" || return 1
  # Instala cada pacote desatualizado pela API (Package:install com callback)
  # em vez de :MasonInstall: o comando headless só devolve rc=1 e a causa fica
  # no mason.log. Aqui cada falha sai em stdout como MASON_FAIL<TAB>nome<TAB>erro.
  # Saída 3 = só falhas de download: URL do registro upstream quebrada (o jdtls
  # apontou para um snapshot que a Eclipse já apagou, 404 em todo run) ou rede.
  # A ferramenta instalada segue funcionando na versão anterior e nada local
  # resolve isso, então vira warn; falha de registro ou de install segue fail.
  cat >"$lua" <<'LUA'
local ok, err = pcall(function()
  local r = require('mason-registry')
  assert(r.refresh(), 'registry refresh failed')
  local pending, hard, soft = 0, 0, 0
  for _, p in ipairs(r.get_installed_packages()) do
    if p:get_installed_version() ~= p:get_latest_version() and not p:is_installing() then
      pending = pending + 1
      p:install({}, function(success, e)
        if not success then
          local msg = tostring(e):gsub('%s+', ' ')
          io.stdout:write('MASON_FAIL\t' .. p.name .. '\t' .. msg .. '\n')
          if msg:find('Failed to download file', 1, true) then soft = soft + 1 else hard = hard + 1 end
        else
          io.stdout:write('MASON_OK\t' .. p.name .. '\n')
        end
        pending = pending - 1
      end)
    end
  end
  vim.wait(280000, function() return pending == 0 end, 200)
  if pending > 0 then error('timeout aguardando instalações do Mason') end
  if hard > 0 then vim.cmd('cquit 1') end
  if soft > 0 then vim.cmd('cquit 3') end
end)
if not ok then
  io.stderr:write(tostring(err) .. '\n')
  vim.cmd('cquit 1')
end
LUA
  out="$(nvim --headless "+luafile ${lua}" +qa 2>&1)"
  rc=$?
  rm -f "$lua"
  printf '%s\n' "$out" | _strip_ansi >> "$LOG_FILE"

  local -a failed=()
  mapfile -t failed < <(awk -F'\t' '$1 == "MASON_FAIL" { print $2 }' <<<"$out")
  if (( rc == 0 )); then
    known_findings_filter mason-download "" >/dev/null
    log "  Mason.nvim: registros e ferramentas instaladas atualizados."
    return 0
  fi
  if (( rc == 3 )); then
    log "  Mason: download indisponível para ${failed[*]} (URL do registro upstream ou rede); versão instalada mantida."
    # A mesma URL quebrada no registro falha em todo run até o upstream
    # corrigir: avisa uma vez por pacote+URL.
    local keys
    keys="$(awk -F'\t' '$1 == "MASON_FAIL" { url = ""; if (match($3, /"[^"]+"/)) url = substr($3, RSTART + 1, RLENGTH - 2); print $2 "|" url }' <<<"$out")"
    known_findings_all_reported mason-download "$keys" && return 0
    STEP_REASON="Mason: download falhou para ${failed[*]}; versão anterior mantida"
    return "$RC_WARN"
  fi
  if (( ${#failed[@]} > 0 )); then
    STEP_REASON="Mason: falha ao instalar ${failed[*]}; veja o log"
  else
    STEP_REASON="Mason: falha ao atualizar registros ou ferramentas; veja o log"
  fi
  return 1
}


# ── Parsers do nvim-treesitter ──────────────────────────────────────────────────
# O Lazy atualiza o plugin nvim-treesitter, mas os parsers compilados (.so)
# ficam na versão antiga: com a ABI nova do plugin, o highlight quebra até
# alguém rodar :TSUpdate. O step roda o update síncrono headless: :TSUpdateSync
# no branch master, require('nvim-treesitter').update():wait() no branch main.
# O require vem primeiro porque o lazy.nvim só cria os comandos ao carregar.
treesitter_installed() {
  [[ -d "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy/nvim-treesitter" ]]
}

update_treesitter_parsers() {
  local lua out rc
  lua="$(mktemp --suffix=.lua)" || return "$RC_WARN"
  cat >"$lua" <<'LUA'
-- Com lazy.nvim o plugin só carrega no require: antes dele, :TSUpdateSync não existe.
local has, ts = pcall(require, 'nvim-treesitter')
if vim.fn.exists(':TSUpdateSync') == 2 then
  if not pcall(vim.cmd, 'TSUpdateSync') then vim.cmd('cquit 1') end
elseif has and type(ts.update) == 'function' then
  local task = ts.update()
  if task and task.wait then task:wait(600000) end
else
  vim.cmd('cquit 3')
end
vim.cmd('qall!')
LUA
  out="$(run_network_cmd timeout 900 nvim --headless -c "luafile ${lua}")"
  rc=$?
  rm -f "$lua"
  printf '%s\n' "$out" | _strip_ansi | grep -iE 'install|updat|up-to-date|error|compil' | tail -n 15 | log_stream
  ((rc == 0)) && return 0
  if ((rc == RC_WARN)); then
    STEP_REASON="nvim-treesitter: rede indisponível"
    return "$RC_WARN"
  fi
  if ((rc == 3)); then
    STEP_REASON="nvim-treesitter sem :TSUpdateSync nem update() (versão desconhecida)"
    return "$RC_TODO"
  fi
  STEP_REASON="atualização dos parsers do nvim-treesitter falhou (rc=${rc})"
  return 1
}
