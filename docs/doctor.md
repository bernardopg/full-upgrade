# Doctor e auditoria

O Doctor transforma manutenção em diagnóstico acionável. Seus steps são
**estritamente read-only** (invariante validada por teste) e rodam no fim do
fluxo completo ou sozinhos com `full-upgrade --mode doctor`. Achado que exige
ação vira `todo` com a remediação; achado não bloqueante vira `warn`.

## Checks

| Check | Detecta |
| --- | --- |
| Reboot pendente | Kernel, systemd ou microcode atualizados sem reboot. |
| systemd | Units falhadas no sistema e no usuário, e units em loop de restart (`Restart=on-failure` rearmando: em `auto-restart` agora, ou com `NRestarts>0` na última ativação, mesmo que já tenham passado) com pelo menos `SYSTEMD_RESTART_LOOP_MIN` (padrão 3) falhas no boot atual — essas nunca chegam a `failed`. Scopes transitórios (`*.scope`) já encerrados e jobs avulsos de `systemd-run --user` (descrição `[systemd-run] …`) que saíram com erro são informativos; os scopes são limpos pelo reparo. |
| Journal | Erros críticos do boot atual, agrupados e com ruído conhecido filtrado. A severidade só conta erros surgidos durante o run; erros de URB (`-71`, `-19`, `-108`) de uma porta USB que desconectou no mesmo intervalo são o rastro da desconexão e contam como benignos. |
| Crashes recorrentes | Coredumps dos últimos 14 dias por programa; `todo` quando quebrou 3+ vezes **e** voltou a quebrar nas últimas 48 h. Binários de build do cargo (`target/debug`, `target/release` e, com `build-dir`, os `deps/` e `build/*/out/` do perfil) e executáveis em diretório temporário (`/tmp`, `/var/tmp`, `$TMPDIR`; exceto AppImages em `.mount_*` e `appimage_extracted_*`) viram nota informativa, sem `todo`. |
| Firmware | Nível HSI de `fwupdmgr security`: contagem de atributos ✔ e lista dos ✘. Falhas de runtime (HSI com `!`) que são escolha da máquina saem do aviso via `FWUPD_RUNTIME_ACCEPT`; uma falha nova volta a avisar. |
| Flatpak | Inconsistências via `flatpak repair --user --dry-run` (repete a verificação completa só quando os refs mudam ou a cada 7 dias). |
| Disco | Espaço e inodes nos mounts essenciais. |
| Boot | systemd-boot, kernel/initrd e espaço no ESP. |
| Rede | DNS e HTTPS contra os mirrors do Arch. |
| Serviços antigos | Serviços usando bibliotecas já atualizadas (`needrestart`/`checkservices`). Units que o full-upgrade nunca reinicia (sessão gráfica, login, rede, containers) só carregam as libs novas no próximo reboot/logout: viram nota, não `todo`. |
| pacman | Arquivos ausentes (`pacman -Qkq`), com falsos positivos conhecidos filtrados. |
| `.pacnew`/`.pacsave` | Merges pendentes em `/etc`. |
| CVEs oficiais | Vulnerabilidades via `arch-audit`. CVE já corrigível nos repositórios vira `warn` com `pacman -Syu`. CVE sem versão corrigida no tracker vira `warn` só na primeira aparição (`ARCH_AUDIT_UNFIXED_POLICY=new`, padrão) ou em todo run (`warn`). |
| Hooks ALPM | Hooks com falha no journal do boot atual. |
| SMART/NVMe | Saúde dos discos via `smartctl` e `nvme`. |
| btrfs | Erros de device e idade do último scrub. |
| Tempo de boot | Total de `systemd-analyze time` e as 5 piores units. |
| Sessão desktop | Portais, PipeWire, WirePlumber e informações gráficas. |
| Apps manuais | Programas fora de gerenciador sem step de atualização. |
| Pacotes locais | Pacote de PKGBUILD local que o AUR não conhece e está atrás do release do GitHub. |
| CLIs de IA | Versões das CLIs detectadas, cada `--version` limitado por `AI_CLI_VERSION_TIMEOUT_S`. |
| Servidores MCP | Configs de Claude, Codex, OpenCode, hub central e Hermes: executáveis, configurações e variáveis obrigatórias (no Codex, `bearer_token_env_var`; `env_vars` é repasse opcional), sem imprimir segredos. |
| Python e JavaScript | Dependências quebradas, venvs ausentes, interpretadores inválidos e conflitos npm/pnpm. |

Os limites e opt-ins de cada check (`BTRFS_SCRUB_MAX_DAYS`,
`BOOT_TIME_WARN_S`, `FWUPD_HSI_MIN`, `FWUPD_RUNTIME_ACCEPT`,
`ARCH_AUDIT_UNFIXED_POLICY`, `COREDUMP_IGNORE_EXE`,
`STALE_SERVICES_IGNORE`…) estão em [Configuração](configuration.md#doctor).

## Auditoria de segurança

```bash
full-upgrade --audit
```

Consolida, sem mutar nada, CVEs de pacotes oficiais e do AUR, CVEs de binários
Rust, segurança de firmware (HSI) e saúde do btrfs. As remediações existem como
steps `autofix` separados e desligados por padrão (`AUTO_FIX_RUST_CVES`,
`AUTO_BTRFS_SCRUB`, `AUTO_MERGE_PACNEW`, `AUTO_FIX_PIP_DEPS`,
`AUTO_RECREATE_STALE_CONTAINERS`).

## Achados externos avisam uma vez

Parte dos achados não tem ação local: CVE numa crate vendorizada no binário
oficial do rustup, URL apagada no registro do Mason, crash de um app de
terceiro, assinatura nova no journal, nível HSI limitado pelo hardware. Com
`KNOWN_FINDINGS_POLICY=new` (padrão), esses achados viram `warn`/`todo` só no
primeiro run em que aparecem. Depois entram na lista do escopo e o step fecha
`ok` com uma nota. Um achado novo (outro advisory, outro pacote, outra URL)
volta a avisar.

| Escopo | Step | Chave |
| --- | --- | --- |
| `cargo-audit` | Auditar binários cargo (CVEs) | binário, crate@versão e advisory |
| `rust-cve-autofix` | Auto-remediar CVEs de toolchain Rust | binário e advisory que persistem depois do rebuild |
| `mason-download` | Atualizar LSPs Neovim (Mason) | pacote e URL que falhou |
| `kicad-pcm` | Checar plugins do KiCad (PCM) | pacote@versão nova |
| `journal` | Doctor: journal erros críticos | assinatura não classificada (números viram `N`) |
| `coredump` | Doctor: crashes recorrentes | programa |
| `fwupd` | Doctor: fwupd security | nível HSI e atributos ✘ |

As listas ficam em `~/.cache/system-upgrade/known-findings/<escopo>.tsv`
(chave e data da primeira vez). Nos escopos `journal` e `coredump` a lista só
cresce, porque a ausência num run não prova que o problema acabou. Nos demais
ela guarda só os achados atuais, então um achado que some e volta avisa de
novo. Erros acionáveis do journal (I/O de disco, segfault, falha de
autenticação) avisam sempre. Para voltar a ser avisado de um escopo, apague o
arquivo dele; `KNOWN_FINDINGS_POLICY=always` desliga o mecanismo.

## Reconhecer achados conhecidos

```bash
full-upgrade --doctor-ack-journal      # grava as assinaturas "unknown" do boot atual como ruído local
full-upgrade --doctor-ack-coredumps    # marca os crashes recorrentes atuais como reconhecidos
```

Crash novo depois do reconhecimento volta a alertar.

## Filtro de ruído do journal

`Doctor: journal erros críticos` já filtra ruído conhecido (firmware/ACPI,
drivers, keyring, corridas de boot). Para silenciar padrões da sua máquina,
crie `~/.config/full-upgrade/journal-noise.txt` com um regex estendido
(`grep -E`) por linha. Linhas em branco e iniciadas por `#` são ignoradas.

```text
# um regex-E por linha
codeisland\.service: (Failed at step CHDIR|Changing to the requested)
ftdi_sio .*Unable to read latency timer
```
