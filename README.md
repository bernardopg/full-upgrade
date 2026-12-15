<!-- markdownlint-disable MD013 MD033 MD041 -->

<div align="center">

<img src="assets/banner.png" alt="full-upgrade — Orquestrador modular de upgrade, manutenção e auditoria para Arch Linux" width="100%">

<br>

<a href="https://github.com/bernardopg/full-upgrade/releases/latest"><img src="https://img.shields.io/github/v/release/bernardopg/full-upgrade?style=for-the-badge&logo=github&color=1793D1&label=release" alt="release"></a>
<a href="https://aur.archlinux.org/packages/full-upgrade"><img src="https://img.shields.io/aur/version/full-upgrade?style=for-the-badge&logo=archlinux&logoColor=white&label=AUR" alt="AUR"></a>
<a href="https://github.com/bernardopg/full-upgrade/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/bernardopg/full-upgrade/ci.yml?style=for-the-badge&logo=githubactions&logoColor=white&label=CI" alt="CI"></a>
<a href="https://codecov.io/gh/bernardopg/full-upgrade"><img src="https://img.shields.io/codecov/c/github/bernardopg/full-upgrade?style=for-the-badge&logo=codecov&logoColor=white&label=coverage" alt="coverage"></a>
<a href="https://scorecard.dev/viewer/?uri=github.com/bernardopg/full-upgrade"><img src="https://img.shields.io/ossf-scorecard/github.com/bernardopg/full-upgrade?style=for-the-badge&label=Scorecard" alt="OpenSSF Scorecard"></a>
<a href="https://www.bestpractices.dev/projects/13424"><img src="https://img.shields.io/cii/level/13424?style=for-the-badge" alt="OpenSSF Best Practices"></a>
<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue?style=for-the-badge" alt="license"></a>

<h3>Um comando. O Arch Linux inteiro em dia, auditado e com backup.</h3>

<p>
  Sistema, AUR, containers, linguagens, CLIs de IA, firmware e plugins são
  atualizados num fluxo só. No fim, um resumo diz o que mudou e o que precisa
  de você.
</p>

<a href="#instalação"><b>Instalar</b></a> ·
<a href="docs/usage.md"><b>Uso</b></a> ·
<a href="docs/configuration.md"><b>Configuração</b></a> ·
<a href="docs/README.md"><b>Documentação</b></a> ·
<a href="CONTRIBUTING.md"><b>Contribuir</b></a>

</div>

---

## O problema

Uma estação Arch atualiza em dezenas de lugares, cada um com o seu comando:
pacman, AUR, Flatpak, Docker, npm, pip, uv, cargo, Go, plugins do Neovim e do
Zsh, CLIs de IA, firmware. Esquecer um deixa ferramenta velha. Rodar todos à
mão custa tempo, e uma falha no meio passa despercebida.

## A solução

```bash
full-upgrade
```

O full-upgrade roda **mais de 180 steps** na ordem certa. Cada step tem
timeout, dependências declaradas e motivo registrado. Ferramenta ausente vira
`skip`, rede instável vira aviso, e o run fecha com um resumo:

```text
Resumo
  Sistema / Pacotes (5m 07s)
    ✔  Atualizar pacotes do sistema e AUR            (4m 41s)
    ✔  Atualizar imagens Docker                      (14s)
  Linguagens (3m 28s)
    ⚠  Auditar binários cargo (CVEs)                 (15s)
       ↳ 4 binário(s) com achados de segurança (1 toolchain, 3 cargo)
  IDEs e Apps (1m 42s)
    →  Checar plugins do KiCad (PCM)                 (2s)
       ↳ 1 plugin(s) do KiCad com versão nova no PCM
  …
  Total: 146 ok, 2 warn, 1 todo, 0 fail, 32 skip em 19m 46s
```

`✔` ok · `⚠` aviso, sem ação obrigatória · `→` precisa de você, com a remediação · `✘` falha real

## Por que usar

| | |
| --- | --- |
| **Cobre tudo** | 19 categorias: sistema, AUR, Flatpak, Docker, JS, Python, Rust, Go, IA, IDEs, shell, firmware, segurança. Também o que nenhum gerenciador atualiza: Proton-GE, AppImages, Nerd Fonts, binários baixados à mão. |
| **Seguro** | Lock contra execução dupla, snapshot antes do upgrade, backup de `/etc`, timeout por step, `--dry-run` e `--mode doctor` sem mutação garantida. |
| **Backup fora da máquina** | Réplica criptografada (Restic) do snapshot Timeshift na nuvem e num servidor da sua rede local. Envio incremental de verdade (minutos, não horas), retenção por calendário e verificação periódica do repositório. |
| **Diagnóstico** | 30 auditorias read-only: reboot pendente, units falhadas, journal, crashes, SMART, Btrfs, CVEs, firmware, MCP. |
| **Resiliente** | Rede caída não vira falha. Problema permanente vira pendência com o comando de correção, nunca `fail` em todo run. |
| **Rastreável** | Log humano e JSONL por run, relatório Markdown, histórico com tendência e `--json` para automação. |
| **No desktop** | Ícone de bandeja com estado e ações, e um TUI de configuração em Bash puro que edita todas as chaves. |

## Instalação

```bash
paru -S full-upgrade        # AUR (recomendado)
```

Ou em qualquer distro com Bash 4.3+:

```bash
git clone https://github.com/bernardopg/full-upgrade && cd full-upgrade && ./install.sh
```

Standalone e verificação de integridade em [Instalação](docs/installation.md).

## Uso rápido

```bash
full-upgrade                    # fluxo completo
full-upgrade --dry-run          # ver o plano sem mudar nada
full-upgrade --mode doctor      # só auditorias, sem mutação
full-upgrade --only ai          # só uma categoria, tag ou step
full-upgrade --resume           # repetir só o que não fechou ok
full-upgrade --config-tui       # configurar pelo TUI
full-upgrade --tray --enable    # ícone de bandeja no login
```

Comandos, modos, filtros e exit codes em [Uso](docs/usage.md).

## Configuração

Funciona sem configuração. Para ajustar, use o TUI:

```bash
full-upgrade --config-tui
```

Ele liga e desliga steps e edita todas as chaves do config, agrupadas por
seção (`/backup`, `/doctor`, `/ia` filtram). Cada gravação passa por uma
revisão com diff e guarda backup do arquivo anterior. A referência completa
está em [Configuração](docs/configuration.md).

## Documentação

| Para quem usa | Para quem desenvolve |
| --- | --- |
| [Instalação e atualização](docs/installation.md) | [Arquitetura](docs/architecture.md) |
| [Uso](docs/usage.md) | [Salvaguardas](docs/safeguards.md) |
| [Steps e cobertura](docs/steps.md) | [Desenvolvimento](docs/development.md) |
| [Doctor e auditoria](docs/doctor.md) | [Contribuindo](CONTRIBUTING.md) |
| [Configuração](docs/configuration.md) | [Segurança](SECURITY.md) |
| [Systray](docs/tray.md) | [Changelog](CHANGELOG.md) |
| [Logs e relatórios](docs/logs-and-reports.md) | |
| [Solução de problemas](docs/troubleshooting.md) | |

## Apoie o projeto

Se o full-upgrade te poupa tempo, considere apoiar o desenvolvimento:

<a href="https://github.com/sponsors/bernardopg"><img src="https://img.shields.io/badge/GitHub%20Sponsors-EA4AAA?style=for-the-badge&logo=githubsponsors&logoColor=white" alt="GitHub Sponsors"></a>
<a href="https://ko-fi.com/bernardopg"><img src="https://img.shields.io/badge/Ko--fi-FF5E5B?style=for-the-badge&logo=ko-fi&logoColor=white" alt="Ko-fi"></a>
<a href="https://www.buymeacoffee.com/wctwom9emu"><img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-FFDD00?style=for-the-badge&logo=buymeacoffee&logoColor=black" alt="Buy Me a Coffee"></a>

## Licença

[MIT](LICENSE).

<div align="center">
<br>
<sub>Feito com ☕ e Bash por <a href="https://github.com/bernardopg">@bernardopg</a></sub>
</div>
