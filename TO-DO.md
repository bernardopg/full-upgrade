# TO-DO — Roadmap full-upgrade

Roadmap vivo de **correções, melhorias e ampliações** derivadas de runs reais.
Este arquivo mantém apenas o backlog acionável atual; itens concluídos antigos
foram removidos daqui e ficam rastreáveis pelo `CHANGELOG.md`, tags e PRs.

Base deste ciclo:

- Ciclo aberto sobre a v3.42.0, a partir de um run real de manutenção
  (`full-upgrade -y -d`) usado como amostra de comportamento em produção.
- Resultado do run de referência: praticamente todo verde, com 1 aviso e
  nenhum `todo`/`fail`.
- Único aviso: `Atualizar pi (pi-coding-agent)` — `pi update --extensions`
  falhou com npm `EALLOWREMOTE` (fetch de URL remota desabilitado por
  política local; o pacote upstream `pi-mcp-adapter` aponta uma dependência
  para `pkg.pr.new`). Causa upstream, não acionável no full-upgrade.
- Série O (run 2026-07-01): mesclada na `main` via PR #107.
- Revisão estrutural de steps/categorias (2026-09-14): originou as Séries S e T.
- Estado na v3.50.0 (2026-10-26): 145 steps no catálogo, 1622 testes Bats.
- Série W (2026-11-19): run real da v4.1.0 e cinco steps novos para
  componentes que nenhum gerenciador atualiza, depois os 20 candidatos
  (W8–W27), todos implementados; 2408 testes Bats.
- Série X (2026-11-19): 50 processos recomendados a partir do estado real da
  máquina (segurança, disco/btrfs/boot, caches, clones e apps), pendentes.
  `--mode doctor` real fechou com 31 ok, 0 warn, 1 todo (pacote oficial
  publicado após o sync) e 0 fail. O applet ganhou identidade visual própria
  (ícones Material Symbols monocromáticos, gerados por `scripts/gen-icons.py`).
- Série Y (2026-12-14): auditoria do backup no homelab a partir do run real
  da v4.8.0 (71 min relendo 365 GiB a cada envio), da config e do servidor.

Convenções obrigatórias em todos os itens:

- Steps retornam via RC contract (`0`, `RC_WARN`, `RC_TODO`, fail); nunca `exit` dentro de step.
- Mudanças validam com `bash -n`, `shellcheck -S warning -x`, `bats tests/`, smoke flags, `--dry-run` e build quando estrutural.
- Comentários e strings de usuário ficam em PT-BR.
- Nome de step é byte-idêntico entre catálogo, `main.sh`, relatório e argumentos `--skip`/`--explain-step`.
- Categoria de step é chave de agrupamento (`summary_group_specs` em `ui.sh`) e de filtro (`--only`/`--skip-category`); mudança de categoria exige atualizar grupos, rótulos e testes de catálogo.
- Preferir a menor mudança correta; sem backward compatibility nova sem necessidade concreta.
- Achado não acionável localmente não deve virar `warn`/`todo` recorrente.

Legenda de prioridade: 🔴 alta · 🟡 média · 🟢 baixa · 🟠 grande impacto/esforço.
Status: ☐ pendente · ◐ em andamento · ☑ concluído.
Esforço: P/M/G.

Próximas 3 prioridades definidas em 2026-09-14: **(1)** Série S completa
(S1+S2+S3: categorias coerentes + guard-rails + higiene de tags, numa onda
só — os testes novos falham sem a reclassificação) — ☑ CONCLUÍDA (suíte
completa verde), **(2)** T1 (split do doctor.sh) — ☑ CONCLUÍDA (6 módulos, 65 funções)
e **(3)** T2+T3 (preflight.sh e extrações) — ☑ CONCLUÍDA (suíte completa
verdes). Restam T4/T5 (documentação de regra e guard-rail opcional).

---

## Série Y — Auditoria do backup no homelab (2026-12-14)

Revisão crítica do step `Backup Timeshift no homelab` a partir do run real
20261214-004508 (v4.8.0), da config pessoal e do servidor `arch-legacy`. O
step levou 71m42s de um run de ~90 min: `Concluído: 2920095 novo(s), 0
alterado(s) · 4.0GiB enviados · 365.2GiB processados`. Itens de servidor (Y3–Y5)
ficam fora do repositório; o registro aqui documenta a decisão e o estado.

### Funcionamento e lógica

#### Y1 — 🔴 M ☑ Todo envio relê o snapshot inteiro (sem snapshot pai)

O backup usa `.../timeshift-btrfs/snapshots/<NOME>/@` como origem, e `<NOME>`
muda a cada run. O restic só pula arquivos inalterados no **mesmo caminho** do
snapshot anterior, então lê e faz hash de ~365 GiB em todo envio. Prova local
com dois snapshots montados no mesmo caminho fixo: 0 → 4394 arquivos
`unmodified`. Montar `@` e `@home` do snapshot em caminhos fixos
(`subvol=`), o que corrige também o backup em nuvem (mesmo núcleo). Teste que
garanta caminho estável entre runs.

**Feito:** `@` e `@home` montados em `/run/full-upgrade-timeshift-<destino>/@` e
`/@home` (`subvol=`), top-level só para descobrir o snapshot. O incremental
expôs um segundo gargalo: com o caminho fixo nada era relido, mas o envio ainda
levava 45 min por causa dos 20 padrões `**/X/**` do arquivo de exclusões (o
casamento de `**` custa caro por caminho). `timeshift_restic_fast_excludes`
passa ao restic a forma relativa `X`, que exclui o mesmo conteúdo. Medido no
servidor real (2026-12-14): 1º envio no layout novo 51m50s (leitura completa,
esperada); 2º 45m35s com os padrões antigos; 3º **89 s** no step inteiro
(`2920095 inalterado(s)`, 42 KiB enviados). Antes: 71m42s.

#### Y2 — 🔴 P ☑ Cooldown de 1 dia vira envio a cada 2 dias

O carimbo é gravado no fim do envio (02:14), mas o run do dia seguinte chega
ao step por volta de 01:03: 22h49m < 24h, e o step pula. Gravar o instante de
início do envio e tolerar uma folga na janela.

**Feito:** Carimbo grava o início do envio; janela com folga de 4h (`TIMESHIFT_COOLDOWN_SLACK_S`). Vale para nuvem e homelab.

#### Y3 — 🔴 M ☑ Servidor: repositório sem snapshots read-only

`/srv/nas/backups` (subvolume 258) não entra na rotação de
`/srv/nas/.snapshots` (só `dados` e `nextcloud`). Um `forget` errado ou um
cliente comprometido apaga a única cópia. Incluir `backups` na rotação.

**Feito:** Servidor: `subvolume backups` no `btrbk.conf` (14d 8w 6m); primeiro snapshot `backups.20261214T1733`. Registrado no repositório `homelab` (`stack/nas/btrbk.conf`). `docs/safeguards.md` recomenda o mesmo para qualquer servidor.

#### Y4 — 🟡 M ☑ Chave do backup sem restrição

O restic usa `homelab_ed25519`, que é shell completo no servidor. Chave
dedicada com `restrict,command="internal-sftp"` e alias SSH próprio; o teste de
alcance do step deixa de depender de executar comando remoto.

**Feito:** Chave `~/.ssh/homelab_backup_ed25519` com `restrict,from=LAN/tailnet,command="internal-sftp"`, alias `homelab-backup` e config apontando para ele. Shell e port forward recusados. O alcance passou de `ssh HOST true` para `sftp -b /dev/null HOST`.

#### Y5 — 🔴 G ◐ Backup do PC sem cópia fora de casa

`TIMESHIFT_CLOUD_BACKUP=0` e o `homelab-restic-offsite` do servidor só cobre
`dados`/`nextcloud`. Replicar o repositório (já criptografado) do servidor para
o OneDrive a partir de um snapshot read-only, sem pesar no PC.

**Em andamento:** servidor com `homelab-timeshift-offsite` (diário 15:30):
`rclone sync` de um snapshot read-only para `onedrive:homelab/archlinux-timeshift`,
attic de 30 dias e `--max-delete 2000`; repositório `homelab` (`stack/nas/`).
Primeira cópia (152 GiB, 5 MiB/s de dia) iniciada em 2026-12-14 17:35; às
21:05 estava em 59 GiB (39%). Fecha quando a primeira cópia terminar. O
repositório antigo da nuvem (`onedrive:full-upgrade/timeshift`, 314 GiB, sem
envio desde 2026-11-21) foi apagado em 2026-12-14 a pedido do dono.

#### Y6 — 🟡 M ☑ Nenhum `restic check`

A integridade do repositório nunca é verificada. Checagem periódica
(`HOMELAB_BACKUP_CHECK_DAYS`) com `--read-data-subset`, pelo cliente, para a
senha não precisar morar no servidor.

**Feito:** `_homelab_backup_maybe_check`: `restic check --read-data-subset` a cada `HOMELAB_BACKUP_CHECK_DAYS` (30) com `HOMELAB_BACKUP_CHECK_SUBSET` (5%). Erro vira `todo`; lock (exit 11), `warn`.

#### Y7 — 🟡 P ☑ `restic cat config` engole a causa do erro

`>/dev/null 2>&1` transforma lock, permissão, host key e repositório
inexistente no mesmo `todo`. Classificar a saída e logar a causa.

**Feito:** `_homelab_backup_open_repo` classifica por exit code (10 inexistente, 12 senha) e saída (SSH recusado); outras falhas viram `warn`. A causa vai para a tela e o log.

#### Y8 — 🟡 P ☑ Exit 3 do restic tratado como falha

Exit 3 = snapshot criado com arquivos ilegíveis. Hoje vira "falha no upload",
não grava carimbo e reenvia tudo no run seguinte. Vira `warn` com carimbo, sem
retenção.

**Feito:** Exit 3: carimbo gravado, `warn` com motivo próprio, retenção pulada.

#### Y9 — 🟡 P ☑ Servidor fora do ar por dias passa despercebido

Cada run mostra o mesmo `warn` "adiado" sem a idade do último envio. Mostrar a
idade e escalar para `todo` depois de `HOMELAB_BACKUP_STALE_DAYS`.

**Feito:** `_homelab_backup_finish`: o motivo do `warn` traz a idade do último envio (a partir de 1 dia) e vira `todo` depois de `HOMELAB_BACKUP_STALE_DAYS` (7).

#### Y10 — 🟢 P ☑ Tag `network` num step só de LAN

O portão de conectividade testa a internet; com a internet fora e a LAN de pé,
o step vira `warn` à toa. O step já sonda o servidor com timeout próprio.

**Feito:** Tag `network` trocada por `lan` (entrou na allowlist de singletons).

#### Y11 — 🟢 P ☑ Retenção conta envios, não tempo

`--keep-last 7` com cooldown guarda 7 envios. Somar `--keep-daily`,
`--keep-weekly` e `--keep-monthly` configuráveis.

**Feito:** `HOMELAB_BACKUP_KEEP_DAILY` (7), `_WEEKLY` (4), `_MONTHLY` (6), somados ao `--keep-last`; `0` desliga cada regra.

#### Y12 — 🟢 P ☑ `--prune` a cada envio

Prune reescreve packs e pede lock exclusivo. `forget` em todo envio, `--prune`
a cada `HOMELAB_BACKUP_PRUNE_DAYS`.

**Feito:** `forget` em todo envio; `--prune` a cada `HOMELAB_BACKUP_PRUNE_DAYS` (7), com carimbo próprio. A nuvem segue com prune em todo envio.

### Saída na tela

#### Y13 — 🟡 P ☑ Porcentagem oscila durante o scan

73 → 95 → 88 → 99 → 81 … 79%: o total cresce enquanto o scan roda, e o ETA só
aparece aos 1h08m (fim do scan). Sem `seconds_remaining`, mostrar bytes lidos
de um total ainda parcial, sem porcentagem.

**Feito:** Sem `seconds_remaining` (scan rodando): `lendo… X de ≥Y · scan em andamento`. O consumidor marca o fim do scan no primeiro ETA.

#### Y14 — 🟢 P ☑ Tabela crua do `forget`

~200 colunas, com o caminho de cada snapshot em duas linhas. Saída completa só
no log; na tela, uma linha com versões mantidas e removidas.

**Feito:** `_ts_restic_forget`: saída completa só no log; na tela, `Retenção: N versão(ões) mantida(s), M removida(s); prune feito.`

#### Y15 — 🟢 P ☑ Mensagens com chave e destino errados

`Progresso a cada 60s (TIMESHIFT_CLOUD_PROGRESS_INTERVAL)` no step do homelab,
e "ao repositório criptografado..." sem destino. Nomear o destino no início e a
chave certa.

**Feito:** Início do envio nomeia o destino; chave `HOMELAB_BACKUP_PROGRESS_INTERVAL` própria (`TS_RESTIC_PROGRESS_KEY`).

#### Y16 — 🟡 P ☑ Resumo não acusa leitura completa

`0 alterado(s)` com milhões de arquivos novos escondeu o Y1. Com
`files_unmodified == 0`, avisar que não houve snapshot anterior comparável.

**Feito:** Resumo com `N inalterado(s)` e aviso "Leitura completa" quando `files_unmodified == 0`.

### Setup e configs

#### Y17 — 🟢 P ☑ Comentários e docs prometem "minutos" na LAN

`config.example`, `cloud_backup.sh` e `docs/safeguards.md`. Revisar depois do
Y1, com tempos medidos. A senha do homelab é a mesma do repositório da nuvem
(`restic-timeshift-password`): documentar a escolha.

**Feito:** `config.example`, `docs/safeguards.md` (seção nova "Servidor") e `docs/configuration.md` revistos. A senha compartilhada com a nuvem é escolha documentada na config pessoal ("um segredo só para guardar fora da máquina"); fica.

---

## Série X — 50 processos recomendados para esta máquina (2026-11-19)

Levantados no estado real da máquina de referência: Lenovo com i7-1255U, 38 GiB
de RAM, NVMe WD SN350 de 1 TB em btrfs (`@`, `@home`, `@log`, `@pkg`, `@/swap`)
e Timeshift, ESP de 1 GiB com systemd-boot (Arch, LTS, Recovery e Windows),
NVMe UMIS só com Windows (NTFS), sbctl instalado com Secure Boot desligado,
ufw ativo, sshd escutando, Tailscale, Docker, Steam, Bottles, libvirt e 1945
pacotes. Cada item traz a evidência que o motivou. Nada aqui foi implementado.

Todo item novo segue as convenções do topo: step no arquivo da categoria,
catálogo, `main.sh`, config quando há escolha, docs e testes com stubs.
Auditorias são `doctor` (read-only); qualquer mutação é `autofix`/`cleanup` com
opt-in ou confirmação.

### Segurança

#### X1 — 🔴 P ☐ Doctor: exposição do sshd

`sshd` ativo na porta 22, liberado no ufw para `192.168.15.0/24` e
`tailscale0`. Hoje está bem (`PasswordAuthentication no`, `PermitRootLogin
no`), mas nada impede a regressão. Auditar `sshd -T` (senha, root, `KbdInteractive`,
`MaxAuthTries`, algoritmos fracos) e cruzar com as regras do ufw: regra
`Anywhere` para 22 ou senha ligada vira `todo`.

#### X2 — 🟡 P ☐ Doctor: chaves GPG expiradas ou perto de expirar

O keyring tem 2 chaves públicas expiradas (fev/2026 e abr/2026). Chave
própria (secret) a menos de 30 dias de expirar vira `todo` com `gpg
--quick-set-expire`; pública expirada de terceiro vira nota com `gpg
--refresh-keys`.

#### X3 — 🟡 P ☐ Doctor: chaves SSH

Cinco pares em `~/.ssh` (ed25519). Conferir tipo e tamanho (DSA/RSA < 3072
viram `todo`), permissões (`~/.ssh` 700, privadas 600) e chave privada sem
passphrase (`ssh-keygen -y -P '' -f`), reportada sem nunca ler o conteúdo.

#### X4 — 🟡 P ☐ Doctor: AppArmor instalado e desligado

`apparmor` está instalado, mas a cmdline não tem `lsm=…apparmor` e o serviço
está inativo: o pacote não protege nada. Reportar a linha `options` da entry do
systemd-boot que falta, ou sugerir remover o pacote.

#### X5 — 🔴 M ☐ Secure Boot com sbctl

`sbctl` instalado, chaves próprias criadas (Owner GUID, Setup Mode desligado),
mas Secure Boot desligado. Doctor: `sbctl verify` após cada upgrade de kernel
ou systemd-boot (arquivo não assinado = boot quebra quando o SB for ligado).
Autofix opt-in: `sbctl sign-all` no fim do run.

#### X6 — 🟡 M ☐ Doctor: ufw × serviços escutando

Cruzar `ss -tulpn` com `ufw status`: porta liberada sem processo (regra órfã;
ex.: 8472 do StreamWorks Hub) e serviço escutando em `0.0.0.0`/`::` sem regra
(bloqueado sem o usuário saber, ou exposto se o ufw cair). 53317 (LocalSend)
entra como esperado.

#### X7 — 🟢 P ☐ Scan ClamAV de ~/Downloads (opt-in)

Com as assinaturas em dia (W5), `clamscan -r --infected --no-summary` em
`~/Downloads` (2,5 GiB) e nos AppImages. Opt-in (`CLAMAV_SCAN_DIRS`); achado
vira `todo` com o caminho, nunca remove nada.

#### X8 — 🟡 P ☐ Doctor: Tailscale

`tailscaled` ativo. Ler `tailscale status --json`: chave do nó expirando
(`KeyExpiry` < 14 dias), cliente atrás do servidor de controle, peers offline
há muito tempo e `--accept-routes` inesperado.

#### X9 — 🟡 P ☐ Doctor: segredos nos repositórios de config

`~/.config/hypr` (zsh, Hyprland) e `~/claude-env` são repositórios git com
remote. `gitleaks detect --no-banner` (já instalado) nos dois antes de um push
acidental vazar token; achado vira `todo` sem imprimir o segredo.

#### X10 — 🔴 P ☐ Doctor: permissões de arquivos sensíveis

`~/.config/claude-env/secrets.env`, `~/.zshenv.local`, `~/.spawnrc`,
`~/.config/full-upgrade/github-token`, `~/.docker/config.json`, `~/.netrc`:
legível por grupo/outros vira `todo` com o `chmod 600`.

#### X11 — 🟢 M ☐ Doctor: sandboxing dos serviços expostos

`systemd-analyze security` para as units que escutam na rede (`sshd`,
`tailscaled`, `docker`, e a user unit `cliproxyapi.service`). Exposição acima de
um limiar configurável vira nota com as diretivas que faltam.

#### X12 — 🟡 P ☐ Doctor: postura do sudo

Nesta máquina `sudo -n true` passa sem senha: NOPASSWD global. Reportar a regra
(`sudo -l`) e sugerir restringir a comandos; não acionável automaticamente.

#### X13 — 🟢 M ☐ Auditoria Lynis mensal (opt-in)

`lynis audit system --quick` uma vez por mês, guardando o hardening index no
histórico do `--history` para mostrar tendência.

### Disco, btrfs e boot

#### X14 — 🔴 M ☐ Balance btrfs de manutenção

836 de 930 GiB alocados (90%) com 692 GiB usados: o btrfs pode dar ENOSPC de
metadata com espaço livre. `btrfs balance start -dusage=50 -musage=50` quando
alocado/total > `BTRFS_BALANCE_ALLOC_PCT` (85%), em autofix opt-in, com a mesma
guarda térmica do scrub.

#### X15 — 🔴 P ☐ Doctor: pressão de memória e swap

zram de 4 GiB 95% cheio e swapfile com 5,3 GiB usados, com 38 GiB de RAM.
Reportar uso, `vm.swappiness`, tamanho do zram e OOM kills recentes
(`journalctl -k | grep -i oom`, `systemd-oomd`); conferir que o swapfile btrfs
tem `+C` (No_COW) e não é comprimido.

#### X16 — 🟡 M ☐ Doctor: espaço dos snapshots Timeshift

6 subvolumes de snapshot de um único dia. Medir o espaço exclusivo
(`btrfs filesystem du -s`), contar por idade e avisar quando passam de um teto
de GiB ou de N snapshots.

#### X17 — 🔴 P ☐ Doctor: entries do systemd-boot

Quatro entries (Arch, LTS, Recovery, Windows). Conferir que cada `linux` e
`initrd` existe na ESP, que o `EFI/Microsoft` da entry do Windows existe, que a
default é bootável (`bootctl list` sem `(not reported/missing)`) e que o
`random-seed` está presente.

#### X18 — 🟡 P ☐ Doctor: ESP

ESP de 1 GiB em vfat: uso por kernel (initramfs `fallback` dobra o espaço), bit
de sujeira (`fsck.vfat -n`) e permissões (`fmask=0077`, que já impede leitura
pelo usuário nesta máquina).

#### X19 — 🟢 P ☐ Limpar módulos de kernel órfãos

Diretórios em `/usr/lib/modules` de kernel que não está instalado nem rodando
(sobram após troca de kernel ou falha no hook). Remover com confirmação.

#### X20 — 🟡 M ☐ Doctor: presets do mkinitcpio

`linux` e `linux-lts` com `intel-ucode` como initrd separado. Conferir presets
sem imagem `fallback` órfã, `HOOKS` coerentes (`systemd` × `udev`), módulos
`btrfs` presentes e o `.pacnew` do `mkinitcpio.conf`.

#### X21 — 🟡 P ☐ Doctor: partição NTFS do Windows

`nvme0n1p2` (476 GiB, NTFS). Hibernação/Fast Startup do Windows deixa o volume
"sujo" e o `ntfs3` recusa montar em rw. `ntfsfix -n` read-only e aviso com a
causa.

#### X22 — 🟢 P ☐ Doctor: taxa de compressão btrfs

`compress=zstd:3` em todos os subvolumes. `compsize` em `/`, `/home` e
`@pkg` mostra o ganho real; diretórios de mídia incompressível (Steam, 170 GiB)
podem ir para `chattr +m` ou subvolume próprio.

#### X23 — 🟢 G ☐ Dedupe btrfs (opt-in)

`duperemove` em `~/development` e `~/.cache` (93 GiB) em modo hashfile
incremental, fora do horário de uso e com a guarda térmica.

#### X24 — 🟡 P ☐ Doctor: saúde da bateria

Capacidade em 90% (41,3 de 45,7 Wh) com 131 ciclos. Guardar a série histórica,
avisar abaixo de 80% e reportar o modo de conservação da Lenovo
(`ideapad_acpi/conservation_mode`).

#### X25 — 🟡 P ☐ Doctor: maiores consumidores de disco

`~/.local/share/Steam` 170 GiB, `~/.cache` 93 GiB, Docker com ~35 GiB
recuperáveis, `@pkg` 12 GiB, Bottles 8,6 GiB. Relatório dos dez maiores com a
variação desde o último run (o `--history` já guarda a série).

#### X26 — 🟢 P ☐ Doctor: fallback LTS testado

`linux-lts` instalado como rede de segurança. Avisar quando o último boot com o
LTS (journal `--list-boots`) tem mais de N dias: fallback nunca testado não é
fallback.

#### X27 — 🟢 P ☐ Doctor: sincronização de hora

`timedatectl show -p NTPSynchronized`; relógio fora de sincronia quebra TLS,
TOTP e o dual-boot com Windows (RTC em hora local × UTC).

### Caches e gerenciadores de pacote

#### X28 — 🔴 M ☐ Limpeza do Docker com limites

Build cache de 12,5 GiB (8,9 recuperáveis), 10,8 GiB de imagens sem uso e
15 GiB de volumes órfãos. `docker builder prune --keep-storage` e `docker image
prune` acima de `DOCKER_PRUNE_MIN_GIB`; volumes só listados (podem ter dado).

#### X29 — 🔴 P ☐ Limpar cache do uv

`~/.cache/uv` com 26 GiB. `uv cache prune` só remove entradas sem uso; rodar
quando passa de um teto.

#### X30 — 🟡 P ☐ Limitar o sccache

`~/.cache/sccache` com 10 GiB. Respeitar `SCCACHE_CACHE_SIZE` e podar os
objetos mais velhos quando o diretório passa do teto.

#### X31 — 🟡 P ☐ Limpar caches de build Go, npm e pnpm

`go clean -cache` acima de N GiB (2,6 GiB hoje), `pnpm store prune` e `npm
cache verify`.

#### X32 — 🟡 P ☐ Limpar runtimes antigos das CLIs de IA

`~/.cache/kimchi` 7,6 GiB, `~/.cache/copilot` 6,3 GiB, `~/.cache/codex-runtimes`
1,7 GiB: versões que os updaters deixam para trás. Manter só a versão em uso de
cada.

#### X33 — 🟡 P ☐ Limpar browsers antigos do Playwright

`~/.cache/ms-playwright` com 3,6 GiB. Remover revisões que nenhuma versão
instalada do Playwright referencia.

#### X34 — 🟡 P ☐ Limpar dados órfãos do Steam

9,3 GiB de shadercache e 9 prefixos em `compatdata`. Remover os de appids que
não estão mais instalados (`appmanifest_*.acf`); nunca os de jogos
instalados.

#### X35 — 🟢 P ☐ Limpar runners e componentes órfãos do Bottles

Bottles com 8,6 GiB: runners, DXVK e VKD3D que nenhuma bottle usa
(`bottle.yml`).

#### X36 — 🟢 P ☐ Limpar revisões antigas do Hugging Face

`~/.cache/huggingface` com 1,3 GiB. Revisões não referenciadas por nenhum
`refs/` (`huggingface-cli delete-cache` em modo não interativo).

#### X37 — 🟢 P ☐ Flatpak: runtimes sem uso

`flatpak uninstall --unused --noninteractive` depois do update (1 app hoje, mas
runtimes antigos ficam).

#### X38 — 🟡 M ☐ Doctor: pacotes grandes esquecidos

1945 pacotes. Listar explícitos grandes (`expac '%m %n'`) cujo binário principal
não é acessado há meses (atime com `relatime`), como candidatos a remoção; ex.:
`nvidia-utils` (X47).

### Clones e fontes

#### X39 — 🔴 M ☐ Clones de terceiros em ~/git-clones e ~/src

`~/git-clones` (cava, nomacs, trizen, dankcalendar, odysseus, blender-mcp…),
`~/src/dux-shell`, `~/src/dux-docs`, `~/Handy`. Fetch com os helpers do
`core.sh` e relatório de commits/tags novos; fast-forward só em
`GIT_CLONES_AUTOPULL` e só sem trabalho local (`git_has_local_work`).

#### X40 — 🟡 P ☐ PKGBUILDs locais em ~/builds

`~/builds/cloudflare-warp-bin` é um PKGBUILD clonado do AUR e montado à mão.
Comparar o `pkgver` do clone, o do AUR e o instalado; versão nova vira `todo`
com `git pull && makepkg -si`.

#### X41 — 🟡 P ☐ Doctor: repositórios de config sem push

`~/.config/hypr`, `~/claude-env`, `~/.claude/skills` e `~/.codex/memories`
versionados. Mudanças não commitadas ou commits sem push há mais de N dias viram
nota (risco de perda num disco só).

#### X42 — 🟢 P ☐ Doctor: backups manuais esquecidos

`~/.local/opt/*.manual-backup-*`, `~/.agents/skills.bak-*`,
`~/.local/share/rtk-removal-backup-*`, `recordly-1.3.3-patched`: listar com
tamanho e idade como candidatos a remoção.

#### X43 — 🟢 M ☐ Doctor: worktrees e stashes esquecidos

33 projetos em `~/development`. `git worktree list` com diretório sumido
(`prune` em dry-run), stashes com mais de N dias e branches já mescladas.

### Extensões, apps e ferramentas

#### X44 — 🟡 M ☐ Doctor: extensões do Chrome/Chromium

Ler `Extensions/*/manifest.json` dos perfis: extensão fora da Web Store
(`update_url` ausente, nunca atualiza) e permissões amplas (`<all_urls>`,
`nativeMessaging`).

#### X45 — 🟢 P ☐ Limpar versões antigas de extensões de IDE

`~/.vscode/extensions`, `~/.cursor/extensions` e afins guardam a versão
anterior de cada extensão após o update. Remover as que o `extensions.json` não
referencia.

#### X46 — 🟢 P ☐ Neovim: limpar plugins e LSPs órfãos

`Lazy clean` headless e pacotes do Mason fora do `ensure_installed`.

#### X47 — 🟡 P ☐ Doctor: driver de GPU coerente

`nvidia-utils` e `linux-firmware-nvidia` instalados numa máquina com Intel
Iris Xe e sem módulo `nvidia` carregado. Detectar a GPU (`lspci`) e apontar
pacotes de driver sem hardware (e o inverso).

#### X48 — 🟡 P ☐ Wine: atualizar prefixos após upgrade

`wine` do pacman atualiza o binário, mas `~/.wine` só migra no próximo
`wineboot -u`. Rodar o `wineboot -u` headless quando a versão do prefixo
(`system.reg`) é mais velha que a do wine.

#### X49 — 🟡 P ☐ Doctor: units de usuário quebradas

`cliproxyapi.service`, `t3code.service` e os timers do full-upgrade são units de
usuário. `ExecStart` apontando para binário que sumiu e unit habilitada que
falha no boot viram `todo` (complementa o Doctor de units falhadas, que olha o
estado e não a causa).

#### X50 — 🟡 P ☐ Doctor: credenciais de CLIs expirando

`gh auth status`, `gcloud auth list`, `docker login` (`~/.docker/config.json`),
chave do Tailscale (X8) e tokens de CLIs de IA: credencial expirada vira `todo`
antes de um update falhar por 401.

---

## Série W — Run real de 2026-11-19 (v4.1.0) e componentes sem dono

Run real completo (`full-upgrade -y -d`, 13m08s): **131 ok, 0 warn, 3 todo,
0 fail, 18 skip**. Os três `todo` tinham uma causa só.

### Correções

#### W1 — 🔴 P ☑ Uma falha AUR virava três "ações necessárias"

Feito: `final_check_pending` e `autofix_final_pending` (`final_checks.sh`) leem o sidecar `.aur-build-failed`; testes em `tests/final_check_managers.bats` e `tests/autofix_final_pending.bats`.

`stably-orca-bin` 1.4.263 no AUR baixa de `github.com/stablyai/orca`, que
passou a responder 404 (repositório fora do ar; a 1.4.262 instalada segue
funcionando). O step do sistema já fechava em `todo` com a remediação, mas a
verificação final repetia "1 pacote AUR pendente; rode paru -Syu" (que falharia
igual) e o autofix repetia "retry AUR pulado". Agora o pacote que falhou no run
aparece como "já reportado" na verificação final, e o autofix fecha `ok` sem
duplicar o item. Resultado esperado no mesmo cenário: 1 `todo`.

#### W2 — 🟡 P ☑ Não repetir o build AUR quando a fonte responde 404

Feito: `aur_source_gone` (`pacman.sh`) corta o retry do paru e acrescenta "fonte do PKGBUILD em 404" ao motivo; testes em `tests/pacman_update_cov.bats`.

O helper AUR fez 3 tentativas (com limpeza de cache entre elas) para o mesmo
`curl: (22) ... 404` da fonte. 404 de fonte não é transitório: detectar
`==> ERRO: Falha ao baixar` + `error: 404` e pular as tentativas restantes,
com o motivo "fonte do PKGBUILD indisponível (404)" no `todo`.

### Novos steps (componentes que nenhum gerenciador atualiza)

#### W3 — 🟡 M ☑ Step `Atualizar CLIProxyAPI`

Feito: `update_cliproxyapi` e helpers (`tools.sh`), `github_latest_release_tag` (`manual_apps.sh`).

`~/.local/bin/cli-proxy-api` → `~/.local/share/cliproxyapi/versions/8.0.77`
(8.0.78 publicada), servido por `cliproxyapi.service` (user). Baixa o tar.gz do
release com `checksums.txt` obrigatório, confere a versão do binário, troca o
symlink de forma atômica, reinicia o serviço e volta o binário anterior se ele
não ficar ativo. Também cobre o layout de binário avulso. Config:
`CLIPROXYAPI_KEEP_VERSIONS`, `CLIPROXYAPI_RESTART_SERVICE`,
`CLIPROXYAPI_SERVICE`, `CLIPROXYAPI_BIN`.

#### W4 — 🟡 P ☑ Step `Atualizar extensões do gh (GitHub CLI)`

Feito: `update_gh_extensions` (`tools.sh`).

O pacote `github-cli` nunca atualiza as extensões. `gh extension upgrade --all`
sem prompt; limite da API vira `warn` e repositório sumido vira `todo`.

#### W5 — 🟡 P ☑ Step `Atualizar assinaturas do ClamAV (freshclam)`

Feito: `update_clamav_signatures` (`security.sh`).

`clamav` 1.5.4 instalado com `/var/lib/clamav` **vazio**: as units
`clamav-freshclam.service` e `clamav-freshclam-once.timer` vêm desabilitadas, e
sem assinaturas o `clamscan` não detecta nada. O step roda `freshclam` só quando
nenhuma das duas está ativa; cool-down do CDN (HTTP 429) vira `warn`.

#### W6 — 🟡 P ☑ Step `Atualizar ferramentas mise`

Feito: `update_mise_tools` (`lang_other.sh`).

O pacote `mise` atualiza o binário, não as ferramentas: `node 24` estava em
24.21.0 com a 24.22.3 publicada. `mise outdated --json` decide; `mise upgrade`
respeita o intervalo do config (major nova fica com o usuário). Roda do `$HOME`
para um `mise.toml` de projeto não mudar o escopo.

#### W7 — 🟡 P ☑ Step `Atualizar plugins Zsh avulsos (git)`

Feito: `update_zsh_standalone_plugins` + `zsh_git_plugins_update`, extraído de `update_omz_custom_plugins` (`shell.sh`).

`~/.local/share/zsh-defer` (clone do romkatv carregado direto pelo `.zshrc`)
nunca era atualizado. Mesma política dos plugins customizados do OMZ. Config:
`ZSH_STANDALONE_PLUGIN_DIRS`.

Testes dos cinco steps: `tests/manual_steps_series_w.bats` (55 testes, 100% das
linhas novas medidas por xtrace).

### Candidatos a step (componentes fora de gerenciador)

Levantados nesta máquina e em setups Arch comuns. Todos implementados em
2026-11-19 (função no arquivo da categoria, catálogo, `main.sh`, config quando
há escolha, docs e testes em `tests/series_w_candidates.bats`, 47 testes).

#### W8 — 🟡 M ☑ Modelos do Ollama

Feito: `update_ollama_models` (`ai.sh`), opt-in `OLLAMA_MODELS_UPDATE`; modelo local é pulado.

`ollama pull` só dos modelos cujo digest remoto mudou (`ollama list` +
manifest do registry). Nenhum gerenciador renova modelos. Opt-in
(`OLLAMA_MODELS_UPDATE`): um modelo pode ter dezenas de GB.

#### W9 — 🟡 M ☑ Proton-GE e Wine-GE em `compatibilitytools.d`

Feito: `update_proton_ge` (`tools.sh`): sha512 do release, instala ao lado, `PROTON_GE_KEEP`/`PROTON_GE_DIR`.

Releases do GloriousEggroll com `.sha512sum`. Instalar a versão nova ao lado
(o Steam fixa a versão por jogo) e manter as N últimas.

#### W10 — 🟢 P ☑ Plugins do tmux (tpm)

Feito: `update_tmux_plugins` (`shell.sh`).

`~/.tmux/plugins/tpm/bin/update_plugins all`; o tpm se atualiza como plugin.

#### W11 — 🟢 P ☑ Plugins do fish (fisher)

Feito: `update_fisher_plugins` (`shell.sh`).

`fish -c 'fisher update'` quando `~/.config/fish/fish_plugins` existe (`fish`
instalado nesta máquina, sem fisher ainda).

#### W12 — 🟡 P ☑ Spicetify depois de update do Spotify

Feito: `update_spicetify` (`tools.sh`): `apply`, `backup apply` quando o Spotify mudou, `upgrade` só do CLI no `$HOME`.

Update do Spotify apaga o patch: `spicetify backup apply` quando o hash do
`Apps/xpui.spa` mudou; `spicetify update` para o próprio CLI manual.

#### W13 — 🟢 P ☑ Plugins do kubectl (krew)

Feito: `update_krew_plugins` (`tools.sh`).

`kubectl krew upgrade` (o `kubectl` desta máquina é do pacman; o krew não).

#### W14 — 🟢 P ☑ Plugins do Helm

Feito: `update_helm_plugins` (`tools.sh`).

`helm plugin update <nome>` para cada `helm plugin list`.

#### W15 — 🟡 P ☑ Base de arquivos do pacman (`pacman -Fy`) e pkgfile

Feito: `update_file_databases` (`packages.sh`).

O `-Syu` não sincroniza os `.files`: `pacman -F` responde com base velha. Só
quando `.files` já existe (opt-in implícito) ou o `pkgfile-update.timer` não
está ativo.

#### W16 — 🟡 M ☑ AppImages com informação de update (zsync)

Feito: `update_appimages` (`tools.sh`), `APPIMAGE_DIRS`; sem update info só lista.

`~/Applications/*.AppImage` com `--appimage-updateinformation`: atualizar via
`appimageupdatetool`, mantendo a anterior até a nova abrir.

#### W17 — 🟢 M ☑ Nerd Fonts instaladas à mão

Feito: `update_nerd_fonts` (`tools.sh`), `NERD_FONTS_DIR/<Família>` com `.nf-version`.

Fontes de `ryanoasis/nerd-fonts` em `~/.local/share/fonts`: comparar a versão
do nome/metadado com o último release e reinstalar + `fc-cache`.

#### W18 — 🟡 M ☑ Plugins do KiCad (PCM)

Feito: `check_kicad_plugins` (`tools.sh`), só leitura: versão nova vira `todo` (atualizar pelo PCM).

`~/.local/share/kicad/10.0/3rdparty` tem `kicad-jlcpcb-tools` nesta máquina; o
PCM só atualiza pela GUI. Comparar com o `repository.json` do PCM e
reinstalar o zip com sha256 do índice.

#### W19 — 🟡 P ☑ ESP-IDF instalado pelo EIM

Feito: `check_esp_idf` (`lang_other.sh`), só leitura.

`~/.espressif/v6.0.1` nesta máquina. Patch novo na mesma série (6.0.x) vira
`todo` com o comando do `eim`; major nova só informa.

#### W20 — 🟢 P ☑ Templates do nuclei

Feito: `update_nuclei_templates` (`security.sh`).

`nuclei -update-templates` quando o binário é manual ou do pacman (os templates
nunca vêm no pacote).

#### W21 — 🟢 P ☑ Exploit-DB (searchsploit) em clone git

Feito: `update_exploitdb` (`security.sh`), `EXPLOITDB_DIR`; sudo para clone de root.

`searchsploit -u` quando `/opt/exploitdb` ou `~/exploitdb` é clone git.

#### W22 — 🟢 P ☑ rkhunter: base e propriedades pós-upgrade

Feito: `update_rkhunter` (`security.sh`).

`rkhunter --update` e `rkhunter --propupd` depois do upgrade do sistema, para o
próximo scan não acusar os binários recém-atualizados.

#### W23 — 🟢 P ☑ arkenfox `user.js` nos perfis do Firefox

Feito: `update_arkenfox` (`tools.sh`).

`updater.sh -s` em cada perfil que tem o `user.js` do arkenfox.

#### W24 — 🟢 P ☑ Gerenciadores de plugin Zsh (zinit, antidote, sheldon)

Feito: `update_zsh_plugin_managers` (`shell.sh`).

`zinit self-update && zinit update --all`, `antidote update`, `sheldon lock
--update`. Complementa W7.

#### W25 — 🟡 P ☑ Gerenciadores de toolchain: juliaup, elan, coursier, SDKMAN!

Feito: `update_toolchain_managers` (`lang_other.sh`); `sdk upgrade` fica com o usuário.

`juliaup update`, `elan self update && elan update`, `cs update`, `sdk
selfupdate && sdk update`. Mesmo molde do rustup/ghcup.

#### W26 — 🟢 P ☑ Pacotes globais do Composer

Feito: `update_composer_global` (`lang_other.sh`).

`composer global update` (há PHP 8.3 via mise nesta máquina).

#### W27 — 🟢 P ☑ Parsers do nvim-treesitter

Feito: `update_treesitter_parsers` (`editor.sh`).

`nvim --headless '+TSUpdateSync' +qa` depois do Lazy: 17 parsers compilados
nesta máquina, que ficam presos ao ABI antigo quando o plugin sobe.

---

## Série V — Relatórios, histórico e TUI legíveis e depuráveis (2026-11-17)

Revisão de todas as saídas: resumo do terminal, `--report` (Markdown e JSON),
`--history`, `--config-tui` e menu do tray. Todos os itens ☑.

#### V1 — 🔴 P ☑ `run_start` grava escopo e argv do run

`scope` (`completo`, `doctor`, `update`, `repair`, `filtrado`, `resume`,
`dry-run`) e `args` entram no `run_start`. Sem isso, um `--only` de 48s e um
run completo de 8 min apareciam iguais no histórico e no relatório.

#### V2 — 🔴 P ☑ `--history` desalinhado e sem escopo

O `printf %-Ns` do Bash conta bytes: `VERSÃO` e `DURAÇÃO` deslocavam o
cabeçalho em 1 e 2 colunas. A tabela usa `ui_pad` (caracteres), ganhou a
coluna ESCOPO, e a tendência de duração não compara runs de escopos
diferentes. `--history --json` inclui `scope`.

#### V3 — 🟡 P ☑ Cabeçalho do relatório completo para depuração

`--report` passa a mostrar escopo, linha de comando, reboot recomendado, os 3
steps mais lentos e o JSONL; `--report --json` inclui `scope`.

#### V4 — 🟡 P ☑ Pulados sem motivo no resumo do terminal

O resumo listava só o nome dos steps pulados. Agora mostra o motivo alinhado
("não instalado", "FULL_UPGRADE_SKIP", "integração desabilitada: …"). Também
corrigido "1 atualizados" → "1 atualizado(s)".

#### V5 — 🟡 P ☑ TUI de configuração: colunas e rodapé

Valor truncado colava na descrição (`develo...Diretório`); rótulo do menu
colava na dica em 60 colunas; rodapé cortava um atalho no meio; caminho do
arquivo quebrava a linha sem recuo. Agora: 1 coluna de respiro, reticência
de um caractere, `~` no lugar do `$HOME`, rodapé cortado entre atalhos e
"estado: roda/pulado" no detalhe do step.

#### V6 — 🟢 P ☑ Taxonomia de `security` no `--help steps`

Faltavam gitleaks e trufflehog.

#### V7 — 🟡 P ☑ Scope de `systemd-run` falhado virava todo no Doctor

`t3code-claude-*.scope` (agente encerrado por timeout) aparecia como unit
real falhada. Todo `*.scope` é transitório: o Doctor o trata como informativo
e "Limpar scopes transitórios de apps" faz `reset-failed` em qualquer scope,
não só `app-*.scope`.

#### V9 — 🔴 P ☑ CI vermelho e Semgrep bloqueando na `main`

`tests/manual_apps.bats` lia o `/opt` do host (no runner: hostedtoolcache,
az…) e a lista truncada escondia o candidato; `MANUAL_APPS_OPT_DIR` isola o
teste. Semgrep (`ifs-tampering`) barrava um `local IFS` em `ai.sh`.

#### V10 — 🔴 P ☑ Coverage 52% → 27% no Codecov

Causa: troca do runner para `ubuntu-26.04` (bash 5.3) — o kcov v43 (2024)
perde os traces (`lib/testable/*` de 100% para 0%). `install-kcov.sh` fixa
um commit do master com as correções do bash-engine. Local: 57,9%.

#### V11 — 🟡 P ☑ Scorecard: Signed-Releases e Pinned-Dependencies

O bundle Sigstore da atestação vai como asset da release (o Scorecard só
reconhece proveniência anexada). O único `npm install` direto passou por
`run_network_cmd`, como os demais. Code-Review/Branch-Protection ficam como
risco aceito (mantenedor único) no SECURITY.md.

#### V12 — 🔴 M ☑ Tray: revisão visual e lógica do menu

Medido no DMS real (captura do menu): cabeçalho com estado velho e cortado,
estado e pacotes esmaecidos, versão nova de pacote `-git` cortada, submenu de
uma linha, linha sem ícone desalinhada, plural errado nas notificações.
Corrigido; `tests/tray_appindicator.py` cobre cada ponto.

#### V8 — 🟡 M ☑ `Doctor: Flatpak repair dry-run` estourava o limite de 60s

Com runtimes do Flathub na instalação do usuário (6,7 GB), o repair confere
cada objeto e custa 40–70s. Agora roda com prioridade de I/O ociosa, limite de
180s e só repete a verificação completa quando os refs mudaram ou a última
limpa tem mais de `FLATPAK_REPAIR_MAX_AGE_DAYS` (7) dias. Medido: 60s
(timeout) → 9s → 1s.

## Série U — Auditoria do run real de 2026-11-17 (v3.55.0)

Origem: run real `20261117-135858-15495` (`full-upgrade -y`): 129 ok, 0 warn,
0 todo, 0 fail, 17 skip, 715s. Verde no resumo, mas a análise passo a passo
achou um step que falha em silêncio, uma ferramenta presa por pin obsoleto,
programas instalados à mão que nenhum step atualiza e quatro steps que
refazem trabalho a cada run. Itens marcados "(máquina)" são correções no
ambiente local, fora do código do projeto.

### Correções de erros

#### U1 — 🔴 P ☑ `Limpar symlinks quebrados (~/.local/bin)` nunca removeu nada

Feito: Corrigido com `-xtype l`; `tests/cleanup_symlinks.bats` (5 testes, find real).

`find "$dir" -maxdepth 1 -type l ! -e` usa um predicado inexistente (`-e`);
o find aborta com `predicado inválido "-e"`, o `2>/dev/null` esconde e a lista
sai vazia: o step registra "Sem symlinks quebrados" em todo run. Prova:
`~/.local/bin/cr -> coderabbit` quebrado desde maio. Correção: `-xtype l`.
Teste bats com symlink quebrado e válido em `$BATS_TEST_TMPDIR`.

#### U2 — 🔴 M ☑ uv tool preso por restrição do receipt passa como ok

Feito: `uv_tools_held_back` + helpers em `lang_py.sh`; `FULL_UPGRADE_UV_TOOL_HOLD_IGNORE`; `tests/uv_tools_hold.bats` (14 testes).

`uv tool upgrade --all` respeita as restrições gravadas no `uv-receipt.toml`
(`--with "mcp<2"`) e sai 0 sem atualizar: o headroom ficou em 0.42.0 com a
0.44.0 publicada (exige `mcp>=2.2`). O step passa a comparar a versão de cada
ferramenta com a última do PyPI e, quando o receipt tem restrição extra e a
ferramenta ficou para trás, devolve `RC_TODO` com o comando de reinstalação.
Ignorável por `FULL_UPGRADE_UV_TOOL_HOLD_IGNORE`.

#### U3 — 🔴 P ☑ (máquina) Reinstalar o headroom sem o pin `mcp<2`

Feito: Reinstalado: headroom 0.44.0 com mcp 2.3.0 e Python 3.11 fixado no receipt (sem `--python 3.11` o uv escolheu 3.15 e resolveu headroom 0.2.15). Proxy saudável, `headroom mcp serve` lista as ferramentas.

O pin veio do crash do servidor MCP com mcp 2 na 0.42. A 0.44 sobe com mcp
2.3.0 (`initialize` respondido em teste isolado com `uvx`). Ação:
`uv tool install "headroom-ai[all]" --force` e conferir `headroom mcp serve`.

#### U4 — 🔴 P ☑ (máquina) Tor Browser manual um major atrás

Feito: Instalado `torbrowser-launcher` (extra), que baixa e verifica o Tor Browser e se atualiza; a cópia manual virou `~/.local/opt/tor-browser.manual-backup-20261117`. A primeira abertura do launcher baixa o 16.x.

`~/.local/opt/tor-browser` em 15.0.11 com a 16.0.1 publicada; só se atualiza
quando o app abre. Migrar para `tor-browser-bin` (AUR, 1311 votos), que o step
de pacotes atualiza; guardar a pasta antiga como backup até conferir o perfil.

#### U12 — 🟡 P ☑ mimo dado como "não instalado" com o binário presente

Feito: `MIMO_BIN` autodetectado (`default_mimo_bin` em `config.sh`); testes em `tests/config.bats` e `tests/opencode.bats`.

`~/.mimocode/bin/mimo` (0.1.17) fora do PATH; `main.sh` só testa `has mimo`.
Autodetectar `MIMO_BIN` em `load_config` (padrão do `COPILOT_BIN`) e usar o
caminho no step.

### Novos steps (programas fora de gerenciador de pacotes)

#### U5 — 🟡 M ☑ Step `Atualizar vite-plus (vp)`

Feito: `update_vite_plus` + `vite_plus_bin` (`lang_js.sh`); testes em `tests/selfupdate_series_u.bats`.

`~/.local/share/vite-plus` em 1.3.0 com a 1.7.0 publicada. `vp upgrade --check`
(read-only) e `vp upgrade` (aplica). Detecta `vp` no PATH ou em
`~/.local/share/vite-plus/bin/vp`.

#### U6 — 🟡 M ☑ Step `Atualizar Herdr (core e app)`

Feito: `update_herdr` e helpers de manifest (`tools.sh`); sha256 obrigatório e troca atômica do app; testes com tarball real em `tests/selfupdate_series_u.bats`.

`herdr-core` 0.1.21 e `herdr-app` 0.1.15 (instalador próprio). Manifests em
`https://releases.herdr.dev/{core,app}/latest.json`. Core: `herdr-core update`
só quando o manifest é mais novo (o update reinicia o servidor; os terminais
continuam). App: baixa o tar.gz do manifest, confere o sha256 e troca
`~/.local/share/herdr-app` atomicamente, como o instalador oficial.

#### U7 — 🟡 P ☑ Step `Atualizar qodo`

Feito: `update_qodo` via `_selfupdate_check_apply`, binário resolvido por `manual_bin_path`.

`~/.qodo/bin/qodo` 2.3.0 (2.3.3 publicada). `qodo update --check` e
`qodo update`.

#### U8 — 🟡 P ☑ Step `Atualizar ori (OpenRouter)`

Feito: `update_ori` + `ori_update_available` (JSON do `--check`).

`ori` 0.17.0. `ori update --check` devolve JSON com `updateAvailable`;
`ori update` aplica no canal salvo.

#### U9 — 🟡 P ☑ Step `Atualizar spawn (OpenRouter)`

Feito: `update_spawn`; o gate `spawn_is_openrouter` evita outro `spawn` homônimo.

`spawn` 1.1.1. `spawn update` é idempotente ("Already up to date").

#### U10 — 🟡 M ☑ Doctor de pacotes locais sem fonte de atualização

Feito: `doctor_foreign_pkgs_upstream` (`doctor/packages.sh`); `tests/doctor_foreign_pkgs.bats` (8 testes). Achado na máquina: os dois pacotes foram renomeados no AUR (ver U22).

`dankcalendar-bin` 2.0.0 (upstream 2.1.2) e `dsearch-bin` 2.0.0 (2.1.1) foram
instalados de PKGBUILD local e não existem no AUR: o paru só imprime "pacotes
não presentes no AUR" e eles nunca atualizam. Novo doctor: lista os
estrangeiros fora do AUR (uma chamada RPC), compara a versão com o último
release do GitHub do campo `URL` e devolve `RC_TODO` quando há versão nova.

### Melhorias

#### U11 — 🟡 M ☑ `Doctor: apps manuais` enxerga symlinks, `~/.local/opt` e pip --user

Feito: Symlinks resolvidos, `~/.local/opt`, `RECORD` do pip --user e marcadores dos steps novos; 6 testes novos em `tests/manual_apps.bats`.

Hoje pula symlinks (gdu, herdr-app, codegraph antigo), ignora `~/.local/opt`
(handy, recordly, Tor Browser) e marca como candidato binário que é do
`pip --user` (ruff). Resolver o realpath dos symlinks (ignorando destinos de
gerenciadores conhecidos), varrer `~/.local/opt/*`, ler o `RECORD` dos
dist-info do pip --user e reconhecer os steps novos (vp, herdr, qodo, ori,
spawn).

#### U13 — 🟡 M ☑ Go tools: só reinstalar o que mudou

Feito: `go_tool_needs_update` (`lang_other.sh`), que ignora o sufixo de GOEXPERIMENT da toolchain; 5 testes em `tests/lang_other.bats`. Nas 8 ferramentas da máquina: nenhuma reinstalação.

`go install @latest` roda nas 9 ferramentas em todo run (46s). Comparar a
versão do módulo (`go version -m`) com `go list -m mod@latest` e a toolchain
do binário com `go env GOVERSION`; reinstalar só se algum mudou.

#### U14 — 🟡 M ☑ Docker: pulls em paralelo

Feito: `_docker_pull_all` com `DOCKER_PULL_JOBS`; 4 testes em `tests/docker_update.bats` (inclui o limite de concorrência).

20 pulls em série (75s). Pulls concorrentes limitados por
`DOCKER_PULL_JOBS` (padrão 4), resultados processados na ordem original.

#### U15 — 🟡 M ☑ Plugins do Claude: pré-filtro pelo marketplace

Feito: `claude_plugin_maybe_outdated` + `CLAUDE_PLUGIN_PREFILTER`; `tests/claude_plugins_prefilter.bats` (9 testes). Nos 24 plugins da máquina: 20 pulados, 4 conferidos pela CLI (marketplace sem `.git`, então a HEAD não é verificável).

24 × `claude plugin update` (62–135s). Comparar versão/sha do
`marketplace.json` (ou do `plugin.json` de fonte relativa) com o
`installed_plugins.json` e chamar `update` só nos divergentes ou
indeterminados. Desligável por `CLAUDE_PLUGIN_PREFILTER=0`.

#### U16 — 🟡 M ☑ Agent skills: pular quando nenhuma fonte mudou

Feito: Fingerprint de `git ls-remote` + lock (`agent_skills_source_heads`/`agent_skills_fingerprint`); `tests/agent_skills_heads.bats` (9 testes).

`npx skills update --global` clona 7 fontes git em todo run (54–98s). Guardar
o `git ls-remote <url> HEAD` de cada fonte do lock e pular o update quando
todas as HEADs e o próprio lock estão iguais ao último run bem-sucedido.

#### U17 — 🟢 P ☑ Simplificar `update_kimi`

Feito: `update_kimi` delega prefixos de `npm_secondary_prefix_candidates`; teste novo em `tests/kimi.bats`.

A lógica de "prefixo npm estrangeiro" repete `update_npm_globals_secondary`,
que já itera todos os prefixos. Remover o caminho duplicado.

#### U18 — 🟢 P ☑ `Atualizar cloudflared`: dizer de quem é a cópia

Feito: `cloudflared_owner`; 2 testes em `tests/manual_apps.bats`.

O step atualiza a cópia embutida do 9router (`~/.9router/bin`); o log passa
a nomear o dono do binário.

### Ambiente local (máquina)

#### U19 — 🟢 P ☑ `FULL_UPGRADE_SKIP` redundante

Feito: OpenClaw, CodeRabbit, qodercli e qoderwake saíram do `FULL_UPGRADE_SKIP` (backup em `config.bak-20261117`).

OpenClaw e CodeRabbit já estão em `FULL_UPGRADE_DISABLED_INTEGRATIONS`;
qodercli/qoderwake não estão instalados (o step pula sozinho).

#### U20 — 🟢 P ☑ PATH com entradas mortas e duplicadas

Feito: As entradas vinham de `~/.config/hypr/zsh/.zshenv` (qoder) e `.zshrc` (env do uv), já que `ZDOTDIR` aponta para lá; removidas (alterações não commitadas no repo `~/.config/hypr`). `~/.claude/local/bin` vem do `~/.spawnrc`, carregado pelo `~/.profile`; fica pendente de decisão (U25).

`~/.qoder/entry` (`~/.zprofile`) e `~/.claude/local/bin` não existem;
`~/.local/share/../bin` (do `~/.profile`, instalador do uv) duplica
`~/.local/bin`.

#### U21 — 🟢 P ☑ Trocar instalações manuais por pacote e limpar restos

Feito: gdu do pacote `extra/gdu` (download manual apagado); handy do `handy-bin` (wrapper em `~/.local/bin/handy` aponta para `/usr/bin/handy`; cópia antiga em `~/.local/opt/handy.manual-backup-20261117`); codegraph antigo (282M) removido; snapd e python-lockfile desinstalados. O `~/.local/bin/cr` quebrado fica para o step corrigido removê-lo.

gdu manual (`~/development/gdu/5.39.0`) → `extra/gdu`; handy (.deb extraído
em `~/.local/opt/handy`) → `handy-bin`; codegraph antigo
(`~/.codegraph/versions/v1.6.0` + symlink) sombreado pelo npm 1.6.3; snapd sem
nenhum snap; `python-lockfile` sem dependentes; `~/.local/bin/cr` quebrado.

#### U22 — 🟡 M ☑ Atualizar dankcalendar-bin e dsearch-bin

Feito: Renomeados no AUR: instalados `dux-search-bin` 2.1.1 e `dux-calendar-bin` 2.1.2, que substituem `dsearch-bin` e `dankcalendar-bin`; `dsearch.service` ativo.

Reconstruir os PKGBUILDs locais nas versões 2.1.2 e 2.1.1 (ver U10).

#### U23 — 🟢 P ☑ ffmpeg com 1074 coredumps em 14 dias (projeto IPTV)

Feito: `ulimits.core` 0 na âncora `x-streamworks` de `~/iptv/deploy/docker/compose.yml` (não commitado). Vale após `docker compose up -d` no `deploy/docker`.

Vêm de um container Docker que testa `live.tvimpact.ro` (HEVC). O
`COREDUMP_IGNORE_EXE` só esconde do relatório. Desligar core dump no compose
(`ulimits: core: 0`) ou corrigir o teste do stream no projeto.

#### U24 — 🟢 P ☑ `~/.9router/db` com 658M

Feito: Sem ação: o 9router limita `requestDetails` a 1000 registros (`observabilityMaxRecords`), ~660 KB cada; o tamanho é estável.

Verificar se cresce sem rotação.

#### U25 — 🔴 P ☑ (máquina) `~/.spawnrc` carregado no shell de login local

O `~/.profile` faz `source ~/.spawnrc`, o rc que o spawn grava para VMs de
nuvem. Ele exporta uma chave da OpenRouter em texto puro, `IS_SANDBOX=1`,
`LC_ALL=C.UTF-8`, `OPENAI_BASE_URL` da OpenRouter e põe `~/.claude/local/bin`
no PATH de toda sessão que lê o `~/.profile`. Decidir: tirar o `source` do
`~/.profile`, mover a chave para um cofre e rotacioná-la.

Feito (2026-11-17): a chave do `~/.spawnrc` já estava revogada (HTTP 401) e era
a que o ambiente systemd `--user` exportava para os apps gráficos, junto com
`IS_SANDBOX`, `HERMES_YOLO_MODE` e `LC_ALL=C.UTF-8` (que sobrepunha o
`pt_BR.UTF-8`). O `source` saiu do `~/.profile` e do `bash/.bashrc`; o
`~/.spawnrc` e o spawn (usado uma vez, num teste em 7/ago) foram removidos; o
ambiente da sessão foi limpo e recarregado do `secrets.env`. A `ZAI_API_KEY`,
que sumiu no refactor de 9/nov do `~/.config/hypr`, voltou para a fonte única
`~/.config/claude-env/secrets.env`. O histórico do repo privado `archinho` foi
reescrito (`git filter-repo --replace-text`) para tirar duas chaves
(OpenRouter e Z.ai) que estavam versionadas; backup em
`~/.config/claude-env/backups/archinho-pre-rewrite-*.bundle`.

### Verificados sem ação

- Android SDK: já coberto por `Atualizar Android CLI` (`android sdk update`).
- ruff em `~/.local/bin`: é do `pip --user`, coberto por
  `Atualizar pacotes pip --user` (o doctor marcava errado; ver U11).
- Firmware: `fwupd` cobre BIOS, ME, câmera, sensor e chaves UEFI; nada pendente.
- `IgnorePkg = python-aiostream`: ainda necessário (vdirsyncer 0.21.0 pede
  `aiostream<0.8.0`).

---

## Série S — Coerência do catálogo de steps (revisão estrutural 2026-09-14)

Objetivo: alinhar categoria ↔ semântica ↔ arquivo de implementação, tornar o
modo `doctor` read-only de fato (hoje a promessa só é cumprida por um filtro
em runtime, `add_skip_mutating_steps`) e blindar a taxonomia com guard-rails
de teste. Critério geral: **nomes de step não mudam** (chave de junção
byte-idêntica com `main.sh`, config e relatórios); identidades antigas de
categoria sobrevivem como **tags** para compat de `--only`/`--skip-category`.

### S1 — 🔴 M ☑ Reclassificar categorias para a taxonomia alvo

Mudanças de categoria (19 categorias finais, todas com ≥ 2 steps):

- `Backup Timeshift em nuvem`: `cleanup` → `backup` (era o único step de
  backup fora de lugar; `--skip-category cleanup` desligava um backup).
- `Backup de configs críticas` e `Snapshot pré-upgrade`: `pacman` → `backup`.
- `Garantir Wireshark` e `Garantir Burp Suite`: `repair` → `security`
  (instalam pacotes, não reparam); os `Reparar *` de Wireshark/Burp ficam em
  `repair` (reparos genuínos).
- `Garantir Orca IDE`, `Garantir Antigravity`: `ai` → `ide` (IDEs desktop AUR).
- `Verificar arquivos .pacnew/.pacsave`: `final` → `packages` (higiene de
  config do pacman; doctor tem o próprio check).
- Doman AI vs `manual` arbitrário — CLIs standalone self-updating idênticos
  em categorias diferentes (`grok` era `manual`, `kimi` era `ai`). Migrar de
  `manual` para `ai`: Factory droid, CodeRabbit, Kiro CLI, grok, jcode,
  qodercli, qoderwake, kimchi. `manual` deixa de existir como categoria.
- `Atualizar Snyk CLI` e `Atualizar OWASP ZAP`: `manual` → `security`.
- `Atualizar GitKraken CLI (gk)`, `Atualizar cua-driver`,
  `Atualizar OBS (plugins e extensões)`: `manual` → `tools`.
- `lang` divide-se em `lang-js` (8: npm×3, corepack, pnpm×2, Bun, Deno),
  `lang-py` (6: pip, pipx, uv×3, Poetry), `lang-rust` (3: rustup, cargo bins,
  cargo audit) e `lang-other` (6: Arduino, Go, .NET, gcloud, gems, ghcup).
  Tag `lang` permanece em todos para `--only lang` continuar funcionando.
- `flatpak`/`snap`/`docker` (1 step cada) fundem-se em `packages` junto com o
  núcleo pacman (system/AUR, mirrors, news, pacnew). Tags `flatpak`/`snap`/
  `docker`/`pacman` preservadas para compat de filtros.
- Eixo `autofix` (novo, 5 steps): `Auto-remediar CVEs de toolchain Rust`
  (era `lang`), `Auto-remediar pendências finais` (era `final`),
  `Auto-remediar deps Python ausentes`, `Auto-remediar scrub btrfs` e
  `Reiniciar serviços com libs antigas` (eram `doctor`).
- `doctor` fica read-only (27 steps); invariante passa a ser testada, não
  depende de filtro em runtime.
- `shell` absorve `hyprland` (hyprpm) e `reference` (tldr), que eram
  singletons; `editor` fica com nvim (Lazy/Mason); extensões VSCode/Cursor
  vão para `ide`.

Arquivos a tocar: `lib/catalog.sh` (heredoc), `lib/ui.sh`
(`summary_group_specs` + `_category_label`), `tests/catalog.bats`,
`tests/ui_summary.bats`, `tests/manual_apps.bats`, README/help se citarem
categoria removida. Validação: `bash -n`, `shellcheck -S warning -x`, bats de
catálogo/ui/report/manual_apps, `--list-steps`, `--dry-run -n`.

### S2 — 🔴 P ☑ Guard-rails de integridade semântica em `tests/catalog_integrity.bats`

Hoje os testes cobrem o join (nome↔função↔main.sh) mas nada valida coerência
de categoria. Adicionar:

1. Categoria ∈ conjunto fechado de 19 categorias (impede categoria nova por
   digitação).
2. `categoria != doctor` quando `efeito == mutating` (doctor é read-only).
3. Tags não contêm `mutating`/`read` (redundantes com o campo efeito).
4. Toda categoria tem ≥ 2 steps (mata singletons).
5. Tag usada em exatamente 1 step precisa estar na allowlist explícita do
   teste (vocabulário controlado; aceita nomes de ferramenta documentados).
6. Steps `core`/`final` mantêm invariantes existentes (já cobertos) — apenas
   conferir que os novos testes reusam o mesmo parser do heredoc.

### S3 — 🟡 P ☑ Higiene de tags: remover `mutating`/`read` redundantes

- 23 de 93 steps mutantes tinham tag `mutating`; 70 não tinham. 34 de 36
  steps read tinham tag `read`. Remover as tags duplicadas (o campo `efeito`
  é canônico e já testado); `add_skip_mutating_steps` usa o campo, não a tag.
- Eixos de tag legítimos que permanecem: `network`, `slow`, `sudo`,
  `security`, `desktop`, `snapshot`, `cve`, `config`, `read-only`-related
  removidos; nomes de ferramenta viram allowlist no teste S2.5.

### S4 — 🟢 P ☑ Documentar a taxonomia no README/help

- Tabela de categorias com semântica (o que `--only X` pega) em `README.md`
  e tópico `--help steps`.

---

## Série T — Reorganização física dos arquivos de steps

Objetivo: acabar com o monolito e com nomes enganosos; uma regra única de
co-localização. Executar DEPOIS da Série S (categorias estáveis primeiro).

### T1 — 🟠 G ☑ Dividir `lib/steps/doctor.sh` (2.589 linhas, 30 steps) em `lib/steps/doctor/`

- Proposta: `doctor/system.sh` (reboot, units, journal, coredump, sessão
  desktop), `doctor/storage.sh` (disk, SMART/NVMe, btrfs, TRIM),
  `doctor/boot.sh` (boot health/tempo, fwupd security), `doctor/packages.sh`
  (pacman health, pacfiles, hooks ALPM, arch-audit, paru Devel, flatpak
  repair), `doctor/dev.sh` (AI CLIs, ambiente Python, conflitos JS, gems,
  MCP, apps manuais).
- Helpers puros já extraídos em `lib/testable/doctor_pure.sh` não se movem;
  atualizar `load_libs` dos testes e a lista de `source` do entrypoint.
- Testes existentes (`doctor*.bats`, ~600 asserts) devem passar sem mudança
  de comportamento; só caminhos de load mudam.

### T2 — 🟡 P ☑ Renomear `lib/steps/coverage.sh` → `lib/steps/preflight.sh`

- O arquivo implementa lock/sudo/disco/keyring/snapshot/mirrors — nada a ver
  com cobertura. Renomear arquivo, atualizar `full-upgrade.sh` (source),
  `build.sh` (se listar arquivos), `load_libs` dos testes e comentários que
  citam o caminho.

### T3 — 🟡 M ☑ Extrair responsabilidades fora de lugar

- Verificações finais (`final_check_pending`, `final_check_managers`,
  `autofix_final_pending`) saem de `lib/steps/cleanup.sh` →
  `lib/steps/final_checks.sh`.
- `lib/steps/pacman.sh` perde `cleanup_paccache`/`cleanup_orphans` (vão para
  `cleanup.sh`) e ganha foco em update/reparo do pacman.
- `lib/steps/editor_shell.sh` (3 categorias) divide-se em `shell.sh` (omz,
  dms, yazi, hyprpm, tldr) e `editor.sh` (nvim).
- `lib/steps/containers.sh` renomeia para `packages.sh` (flatpak/snap/docker
  + futuros empacotadores) — hoje “containers” só descreve docker.
- `lib/steps/self_update.sh` mantém notices/update; os `repair_full_upgrade_*`
  migram para `repair.sh` (ou ficam, documentando a exceção).

### T4 — 🟢 M ☑ Regra única de co-localização de `doctor_*`

- Regra adotada: **todo `doctor_*` vive em `lib/steps/doctor/<área>.sh`**; a
  única exceção são os plugins `steps.d/*.sh` (autocontidos e opt-in via
  `ENABLE_CUSTOM_TOOLS`), onde `doctor_obs_modules` permanece por design.
- Aplicado: `doctor_gem_shadow` e `doctor_mcp_servers` → `doctor/dev.sh`;
  `doctor_manual_apps` (+ helpers) → `doctor/packages.sh`.
- Estendido ao resto do catálogo: `manual_apps.sh` virou módulo de helpers e os
  steps foram para `ai.sh`, `security.sh` (novo) e `tools.sh` (novo);
  `preupgrade_snapshot` → `backup.sh`; `refresh_mirrors` → `pacman.sh`;
  `update_tldr_cache` → `shell.sh` (`reference.sh` removido).

### T5 — 🟢 P ☑ `catalog.sh` declara `func_name` → teste de caminho

- Implementado em `tests/catalog_integrity.bats` com três testes: mapa
  explícito categoria→arquivo (`_catalog_expected_files`), `doctor_*` restrito a
  `lib/steps/doctor/` e cobertura do mapa para toda categoria do catálogo.
- Exceção documentada no próprio teste: `steps.d/*.sh` hospeda qualquer
  categoria (plugin autocontido); `autofix` acompanha o domínio diagnosticado.

---

## Série R — Experiência de configuração: TUI, healthcheck e help de padrão indústria

Objetivo: transformar a superfície de entrada do full-upgrade em três peças de
qualidade de produto — (1) um TUI interativo para gerenciar config (steps e
parâmetros), (2) um comando `--healthcheck` que inventaria o setup da máquina,
(3) um sistema de ajuda (`--help` + tópicos) no padrão de software de ponta.
Zero dependências externas novas: TUI em bash puro (ANSI + raw mode),
healthcheck só com ferramentas que já existem na máquina (degrada com elegância
quando algo falta).

Ordem de implementação: R1 (help é a documentação dos outros dois) → R3
(healthcheck) → R2 (TUI, o maior) → R4 (integração + testes).

### R1 — 🔴 M ☑ Help de padrão indústria (`--help` + tópicos)

- Reescrever `usage()` em `lib/cli.sh` com estrutura de seções: SINOPSE,
  MODOS DE EXECUÇÃO, AÇÕES, FILTROS DE STEPS, SAÍDA E FORMATO, TRAY, STATUS,
  AMBIENTE — colunas alinhadas com quebra de descrição em hanging indent
  (reaproveita `ui_wrap_hang`).
- Cores TTY-aware (respeita `NO_COLOR`): flags em ciano, seções em bold;
  pipe-friendly quando stdout não é TTY.
- `--help [TÓPICO]`: tópicos `modes`, `steps`, `config`, `healthcheck`, `tui`,
  `tray`, `env`. Tópico desconhecido lista os válidos e sai com 2.
- Compatibilidade: asserts existentes de `tests/cli.bats` sobre `usage()`
  continuam passando (mesmo vocabulário, layout melhor).

### R2 — 🔴 G ☑ TUI interativo de config (`--config-tui`)

Novo módulo `lib/tui.sh`, bash puro (alt screen + raw mode via `stty`), sem
`fzf`/`dialog`/`whiptail`.

**Arquitetura (helper reutilizável):**

- `tui_open`/`tui_close` — entra/sai de alt screen (`\033[?1049h`), esconde
  cursor, raw mode; `trap` garante restauração mesmo com Ctrl-C.
- `tui_read_key` — decodifica sequências: ↑↓←→, PgUp/PgDn, Home/End, Space,
  Enter, Esc, Backspace, letras/dígitos; timeout curto no ESC órfão.
- `tui_draw` — frame completo por tecla: barra de título com abas e contador de
  mudanças pendentes, janela de itens com scroll, barra de rodapé com hints;
  limpeza por linha (`\033[K`) sem flicker de clear total.
- Filtro vivo com `/` (digita e filtra no mesmo loop; Backspace corrige; Esc
  sai do filtro).
- Popup de detalhe com `d` (descrição/categoria/efeito do step; tipo/opções do
  parâmetro).

**Tela 1 — Steps:** catálogo via `step_catalog`, agrupado visualmente por
categoria; estado por step = `run`/`skip` derivado do valor de `FULL_UPGRADE_SKIP`
**do arquivo de config** (não do valor mesclado com ambiente — o TUI edita o
arquivo, nunca o ambiente); Space/t alterna; indicador de efeito
(read/mutating) colorido.

**Tela 2 — Parâmetros:** catálogo de chaves editáveis com metadados
(`key|tipo|opções|descrição`) — bools (Space alterna), enums (←→ cicla:
LANG_OVERRIDE, SNAPSHOT_TOOL, MIRROR_TOOL, canais...), ints e strings/path/list
(Enter abre prompt inline em modo cooked, validação numérica com rechamada).
Valor efetivo atual mostrado ao lado; valor alterado marca com `*`.

**Salvar (tecla `s` global):** tela de revisão com diff `chave: antigo → novo`
(pendentes apenas); confirmação; gravação segura em `~/.config/full-upgrade/config`:

- backup automático `config.bak.<timestamp>` antes de reescrever;
- upsert linha a linha (substitui `KEY=` existente no lugar, preservando
  comentários do usuário; chave nova vai para seção gerenciada no fim);
- `FULL_UPGRADE_SKIP` serializado como CSV com nomes byte-idênticos do catálogo;
- valores com aspas/`$` escapados corretamente (double-quote com `\`); nomes
  sempre de chaves do `config_known_keys`;
- valida `bash -n` do arquivo novo em temp antes do `mv` atômico;
- sai 0; sair com mudanças sem salvar pede confirmação.

**Guardas:** sem TTY (`[[ -t 0 && -t 1 ]]`) → erro claro no stderr sugerindo
`--config`/`--config-example` e exit 2; terminal mínimo (20 cols × 10 rows);
`NO_COLOR`/`NO_UNICODE` respeitados via cores/símbolos de `lib/ui.sh`.

### R3 — 🔴 M ☑ Healthcheck do setup (`--healthcheck`)

Novo módulo `lib/healthcheck.sh`, 100% read-only, sem sudo obrigatório (tenta
`$PRIV_CMD -n` só onde precisa, degrada para "requer root"). Cada coletor é
função pura testável; seção falível nunca derruba o relatório.

Seções (nesta ordem):

1. **Sistema** — distro (`/etc/os-release`), kernel em execução (`uname -r`),
   pacote kernel instalado + flag de reboot pendente, uptime, arquitetura.
2. **Desktop e sessão** — DE/WM (env + varredura de processos), tipo de sessão
   (wayland/x11/tty), TTY ativo (`XDG_VTNR` / `/sys/class/tty/tty0/active`),
   terminal em uso (env `TERM_PROGRAM`/`KITTY_*` + subida da cadeia de pais em
   `/proc/*/comm` contra lista conhecida), DankMaterialShell: se quickshell/DMS
   presente, lista plugins de `DMS_PLUGINS_DIR` com estado git.
3. **Specs** — CPU (modelo, núcleos), RAM/swap (`/proc/meminfo`), GPU
   (`lspci` VGA/3D, fallback `nvidia-smi`), disco raiz (tamanho, livre, fstype).
4. **Gerenciadores de pacotes** — pacman, AUR helpers (paru/yay/pikaur),
   flatpak, snap, npm/pnpm/bun/deno, pip/uv/pipx/poetry, cargo/rustup, gem,
   go, dotnet, ghcup, arduino-cli — caminho resolvido (`command -v`) + versão
   (com `timeout` de guarda; versão lenta/ruim não trava).
5. **Ferramentas do full-upgrade** — timeshift, snapper, restic, rclone, borg,
   btrfs, smartctl, nvme, fwupdmgr, bootctl, reflector, rate-mirrors,
   arch-audit, cargo-audit, yad, notify-send, needrestart/checkservices,
   fastfetch/neofetch — presente/ausente + caminho.
6. **Timeshift** — se presente: nº de snapshots (parser da saída de
   `timeshift --list`, tentativa sem sudo e depois `sudo -n`), nome do mais
   recente, destino; indisponível sem root diz exatamente isso.
7. **Backup em nuvem** — primeiro a config do full-upgrade
   (`TIMESHIFT_CLOUD_BACKUP=1` + restic/rclone + repositório = EM USO);
   depois detecção genérica de ferramentas de backup instaladas (restic,
   borg, kopia, deja-dup, pika-backup, vorta, syncthing, rclone remotes).
8. **Fetch** — saída de `fastfetch` se presente, senão `neofetch`; nenhum →
   mini-fetch sintetizado com os dados já coletados.
9. **Resumo final** — caixa com os fatos-chave (distro, kernel+reboot, DE,
   terminal, TTY, CPU/RAM, disco, nº de gerenciadores, nº de tools, snapshots
   timeshift, backup em nuvem) e veredito do setup (críticos presentes?).

**Flags:** `--healthcheck` sai antes do fluxo normal (exit 0);
`--healthcheck --json` emite objeto único estruturado (validado no teste com
`assert_json`); exclusão mútua com `--audit`/`--report`/`--history`/
`--config-tui`.

### R4 — 🟡 M ☑ Integração, testes e docs

- `lib/globals.sh`: flags novas (`DO_HEALTHCHECK`, `DO_CONFIG_TUI`,
  `HELP_TOPIC`) com defaults.
- `lib/cli.sh`: parse das flags novas, validação de exclusão mútua, early
  exits em `apply_mode_and_early_exits` (antes de `--audit`); help dos tópicos
  novos.
- `full-upgrade.sh` e `build.sh` (ORDER): carregar `lib/healthcheck.sh` e
  `lib/tui.sh`.
- Testes: `tests/help.bats` (seções, tópicos, exit 2 em tópico inválido),
  `tests/healthcheck.bats` (coletores puros com fixtures, parser de
  `timeshift --list`, JSON válido, resumo contém campos, funciona sem TTY),
  `tests/tui.bats` (writer/upsert/backup/escape de aspas, serialização de
  skip CSV, catálogo de parâmetros com chaves conhecidas, recusa sem TTY,
  validação numérica).
- `CHANGELOG.md` (Unreleased) + seção do README para os três comandos.

**Concluído (2026-09-07):** os 4 itens implementados e testados — 1356 testes
bats verdes (77 novos: help, healthcheck, tui), `bash -n` + `shellcheck -S
warning -x` limpos em todos os módulos tocados, standalone buildado e
verificado. Aprendizados registrados: (1) `config.sh` redefine
`FU_CONFIG_DIR/FU_CONFIG_FILE` no source — testes devem apontar o config de
teste DEPOIS do source; (2) o save do TUI nasce o work file de uma CÓPIA do
config atual (um work vazio substituiria o arquivo inteiro — pego no teste
antes de qualquer dano em config real; backup automático permitiu auditoria);
(3) `uname -r` com sabor (`-lts`) nunca casa com a versão do pacote sem
normalização de pontos/traços.

---

## Série Q — Ampliações pós-v3.20.0

Objetivo: fechar lacunas clássicas de manutenção Arch que nenhum step cobria.

### Q1 — 🔴 M ☑ Checar notícias do Arch Linux antes do upgrade

Prática nº 1 pré-`pacman -Syu`: news de intervenção manual avisam de passos
que um update às cegas quebraria. Novo step read/network "Checar notícias do
Arch Linux" (`lib/steps/news.sh`) antes de "Atualizar mirrors": parser RSS puro
(awk, sem xmllint), estado em `~/.cache/system-upgrade/arch-news-last-seen`,
título com `manual intervention|action required|breaking change|...` => `todo`
com link; demais novidades = informativas; rede fora = warn. Testes em
`tests/news.bats` (validado contra o feed real).

### Backlog Q — próximos itens

#### Q2 — 🟡 M ☑ Doctor journal: erros do journal de usuário (verificado: já coberto)

Verificado em 2026-07-02: `journalctl -p 3 -b` sem `--su` roda como usuário
(grupo `wheel`) e já mescla o journal da sessão (`user-1000.journal`) — as
assinaturas de apps de sessão (ZapZap, antigravity-ide) aparecem no scan
padrão do doctor. Passada `--user` separada duplicaria linhas. Nada a fazer.

#### Q3 — 🟢 P ☑ Notícias: fonte informativa no relatório .md

Implementado (PR a seguir): o step `Checar notícias do Arch Linux` agora grava
os itens novos em `full-upgrade-<run_id>.news` e um evento `news` no JSONL;
o relatório Markdown (`REPORT_ON_FINISH` / `--report`) ganhou a seção
"## Notícias do Arch" com data, tipo (intervenção/informativa) e título clicável.

#### Q4 — 🟢 P ☑ Acompanhar upstream ZapZap (ex-P10)

rafatosta/zapzap#767; remover patch local do launcher quando corrigido.
Feito: issue fechada em 2026-07-24 e o patch local já não existe.

---

## Série P — Resiliência de rede e auto-remediação (Run 2026-07-02)

Objetivo: nenhum soluço transitório de rede pode derrubar o run ou bloquear os
repos oficiais; pendências detectáveis no fim do run se resolvem sozinhas
quando o usuário optar por isso.

Status do ciclo: P1–P9 implementados na branch `fix/network-transient-resilience` (v3.20.0).

### P1 — 🔴 P ☑ Regex central de rede transitória + erro reqwest do paru

`NETWORK_TRANSIENT_RE` em `lib/globals.sh` como fonte única para
`run_network_cmd`/`_retry`/retry AUR; cobre `error sending request`/`channel
closed` (reqwest do paru contra `https://aur.archlinux.org/rpc`), causa do fail
do run-base. Regressão em `tests/core.bats`.

### P2 — 🔴 M ☑ Retry + fallback pacman no step de sistema/AUR

`update_system_aur`: 3 tentativas com backoff; AUR persistindo fora →
`pacman -Syu` aplica os repos oficiais e o step vira `warn` com motivo.

### P3 — 🔴 M ☑ Auto-remediação de pendências finais

Novo step mutating "Auto-remediar pendências finais" (`AUTO_FIX_FINAL_PENDING`,
default 0): aplica `pacman -Syu` (+ retry `paru -Sua`/`yay -Sua`) para
pendências acionáveis. Roda ANTES da "Verificação final de pendências" para o
resumo não registrar `todo` obsoleto após remediação bem-sucedida.

### P4 — 🟡 P ☑ Contrato RC em Oh My Zsh / plugins Zsh / plugins DMS

GitHub inacessível virava `fail` nesses 3 steps (run 2026-07-01 23:34); agora
falha de rede classifica como `RC_WARN`.

### P5 — 🟡 M ☑ Monorepos do registry DMS

Plugins instalados via `dms plugins install` (symlinks para
`plugins/.repos/<hash>/`) nunca eram atualizados; o step agora faz fetch+pull
ff-only dos monorepos e reporta os plugins como gerenciados via registry.

### P6 — 🟡 M ☑ Steps OBS (update de plugins user-scope + doctor de módulos)

`steps.d/85-obs.sh`: "Atualizar OBS (plugins e extensões)" e "Doctor: módulos
OBS" (log da última sessão → módulo com load falho = `todo`; crash recente =
`warn`). Testes em `tests/obs.bats`.

### Backlog P — próximos itens

#### P7 — 🟡 P ☑ Paridade de retry/fallback para yay/pikaur no update principal

`update_system_aur` só tem retry+fallback no caminho paru; os caminhos
yay/pikaur ainda são `run_logged` direto. Extrair o loop para helper e reusar.
Arquivos: `lib/steps/pacman.sh`, `tests/pacman_pure.bats`.

#### P8 — 🟡 M ☑ Doctor journal: classificar coredumps com hint de coredumpctl

Coredumps recorrentes (ex.: `antigravity-ide` NodeService) aparecem como
assinatura crua. Adicionar hint com `coredumpctl info <pid>` e classificação
`app-crash` (warn com hint apontando o app, não o sistema).
Arquivos: `lib/steps/doctor.sh`, `tests/doctor*.bats`.

#### P9 — 🟢 P ☑ Doctor módulos OBS: suporte a OBS Flatpak

`_obs_install_kind` já detecta Flatpak, mas `OBS_CONFIG_DIR` default só cobre o
nativo; Flatpak usa `~/.var/app/com.obsproject.Studio/config/obs-studio`.
Arquivos: `steps.d/85-obs.sh`, `tests/obs.bats`.

#### P11 — 🟡 P ☑ Tray: falha da consulta Artcraft não pode abortar a verificação inteira

Em `tray_check` (`lib/tray.sh`), se `artcraft_check_updates` falha, a função
retorna 1 antes de gravar o estado. Com a API do GitHub em rate limit
(`HTTP Error 403: rate limit exceeded`, 60 req/h sem token, 5 apps por
checagem), o menu mostra "Verificação incompleta — código 1" e as contagens de
repo/AUR/Flatpak/Doctor ficam congeladas no estado anterior. Visto em
2026-10-26. Correção: tratar a falha do Artcraft como fonte indisponível
(mantém a contagem anterior dela e grava o resto), não como falha do check.
Arquivos: `lib/tray.sh`, `lib/steps/artcraft.sh`, `tests/tray.bats`.
Feito: a falha vira fonte indisponível (`tray_previous_artcraft` mantém a
contagem e a lista anteriores). Junto: `tray_read_state_field` passou a ler
`artcraft_updates` como array; antes a lista Artcraft sumia do menu no modo
`cached` do fim de cada run.

#### P10 — 🟢 P ☑ ZapZap upstream (ver Q4)

Bug reportado em rafatosta/zapzap#767 (ThemeContext + spam de console.error);
mitigação local no launcher. Quando o upstream corrigir, remover o patch de
`~/.local/share/zapzap-patch/launch.py`.

---

## Série O — Achados do Run 2026-07-01

Objetivo: reduzir ruído recorrente, alinhar severidade entre `--audit` e run
normal, e transformar sinais informativos em recomendações claras sem mascarar
falhas reais.

Status do ciclo: O1–O7 implementados nesta branch; manter os detalhes abaixo como
registro de escopo/aceite até o PR ser mesclado.

### O1 — 🔴 P ☑ Alinhar `--audit` com CVEs Rust não acionáveis

**Problema:** o run normal já classifica CVEs restritas ao `rustup` atualizado
como informativas, mas `--audit` ainda mostra o mesmo caso como `[ALTA] CVEs em
binários cargo` com remediação genérica.

**Evidência:**

- `Auditar binários cargo (CVEs)` retorna `ok` quando só `rustup` está afetado e
  `rustup check` indica última versão.
- `Auto-remediar CVEs de toolchain Rust` também retorna `ok` após confirmar que o
  remanescente vive em crates vendorizadas upstream.
- `./full-upgrade.sh --audit` ainda reporta `1 alta` por `rustup`.

**Arquivos:**

- `lib/steps/audit.sh`
- `lib/steps/lang_rust.sh` se for necessário extrair helper reutilizável
- `tests/` (`audit`/`lang_rust` conforme padrão existente)

**O quê:**

- Atualizar `_audit_probe_cargo` para separar binários `toolchain` de binários
  `cargo-installed`, usando a mesma classificação de `audit_cargo_bins`.
- Quando todos os binários vulneráveis forem `rustup`/toolchain e `rustup` já
  estiver atualizado, registrar achado `info`, não `high`.
- Manter `high` para binários `cargo-installed` com CVE e para toolchain quando
  houver update disponível.
- Ajustar a remediação exibida para refletir origem: `cargo install-update -a`
  só para bins instalados via cargo; `rustup self update && rustup update` só
  para toolchain acionável.

**Critério de aceite:**

- Caso `rustup` atualizado com CVE vendorizada aparece como `INFO` ou nota
  informativa em `--audit`.
- CVE em binário cargo-installed continua `ALTA`.
- Falha de rede no cargo-audit continua informativa/não fatal.
- Bats cobre pelo menos: só toolchain irreparável, cargo-installed acionável,
  mistura toolchain + cargo-installed.

---

### O2 — 🔴 M ☑ Melhorar classificação do `Doctor: journal erros críticos`

**Problema:** o único warn do run foi o journal. As assinaturas remanescentes são
majoritariamente ruído de sessão gráfica/app e Bluetooth/PipeWire, mas ainda
entram como `RC_WARN` genérico.

**Evidência do run:**

- `7x` `Uncaught (in promise) DisconnectedError`.
- `5x` `[ZapZap WAWeb Theme Controller] Unable to find WhatsApp Web ThemeContext`.
- `2x` `Uncaught (in promise) CustomError: fh`.
- `1x` `Uncaught (in promise) cancel`.
- `1x` PipeWire/BlueZ `pw.node ... running -> error`.
- `2x` Bluetooth AVDTP (`No reply to Start request`, `Connection refused`).
- `1x` `ftdi_sio ttyUSB0: error from flowcontrol urb`.

**Arquivos:**

- `lib/steps/doctor.sh`
- `tests/doctor*.bats` ou arquivo novo focado em journal helpers

**O quê:**

- Preservar melhor a origem antes de agrupar mensagens: unit, comm/syslog
  identifier ou prefixo bruto suficiente para diferenciar app, kernel, bluetooth,
  pipewire e serviço.
- Expandir `journal_hint_for` para padrões conhecidos:
  - ZapZap/WhatsApp Web ThemeContext.
  - Promise errors genéricos de Electron/Chromium quando sem unit crítica.
  - PipeWire/BlueZ output node em erro transitório.
  - Bluetooth AVDTP connect/start sem resposta.
  - `ftdi_sio ttyUSB0` flowcontrol URB.
- Adicionar classificação pura para assinatura: `noise`, `known-benign`,
  `actionable`, `unknown`.
- Se todas as assinaturas pós-filtro forem conhecidas benignas, retornar `0` com
  nota informativa e lista no log.
- Manter `RC_WARN` quando houver assinatura desconhecida, erro de serviço crítico,
  I/O/storage, kernel panic/oops, falha de autenticação relevante ou systemd unit
  problemática.

**Critério de aceite:**

- O conjunto do run de 2026-07-01 deixa de gerar `warn` se composto apenas pelos
  padrões benignos acima.
- Erro desconhecido ainda gera `warn`.
- Hints aparecem no terminal para padrões conhecidos.
- Últimas linhas brutas continuam gravadas no log para auditoria.
- Helpers de classificação são cobertos por Bats sem depender de journal real.

---

### O3 — 🟡 M ☑ Separar apps manuais reais de backups/remanescentes

**Problema:** `Doctor: apps manuais` detectou 25 itens fora de gerenciador, com
12 “sem step”. Parte da lista são backups, binários auxiliares ou remanescentes
que não deveriam ser tratados como candidatos de update.

**Evidência do run:**

- Backups/remanescentes: `dumpcap.manual.*`, `wireshark.manual.*`,
  `antigravity.manual-backup-*`, `nomacs-original`.
- Apps/candidatos reais sem step: `codexbar`, `kimchi`, `purple`, `idea-*`,
  `resolve`, `vscode-*`, `sharkd`, `tshark`.

**Arquivos:**

- `lib/steps/manual_apps.sh`
- `tests/manual_apps.bats` ou equivalente
- Opcional: `lib/config.sh` para lista de ignore configurável

**O quê:**

- Classificar inventário em categorias:
  - `coberto` por step.
  - `sem step` candidato real.
  - `backup/remanescente`.
  - `auxiliar`/binário de pacote manual conhecido.
  - `ignorado por config`.
- Ignorar ou rebaixar padrões como `*.manual.*`, `*.manual-backup-*`,
  `*-original`, diretórios versionados antigos quando houver symlink/instalação
  atual equivalente.
- Adicionar recomendação segura para limpeza manual de backups antigos, sem
  remover automaticamente.
- Adicionar configuração opcional para allowlist/ignore local de nomes conhecidos.

**Critério de aceite:**

- Backups/remanescentes não inflam a contagem de “sem step”.
- Lista de candidatos reais continua visível.
- Nenhum binário desconhecido é executado durante o doctor.
- Bats cobre classificação por nome/path.

---

### O4 — 🟡 M ☑ Doctor informativo para pacotes AUR marcados out-of-date

**Problema:** durante o update, o AUR reportou pacotes marcados como
desatualizados, mas isso aparece apenas no log bruto e não vira diagnóstico
estruturado.

**Evidência do run:**

- `apple-fonts`
- `github-desktop`
- `nomacs`
- `quickshell-git`
- `whitesur-gtk-theme`

**Arquivos:**

- `lib/steps/pacman.sh`
- `lib/catalog.sh`
- `lib/main.sh`
- `tests/pacman*.bats`

**O quê:**

- Adicionar helper puro para extrair `marcado como desatualizado` da saída de
  `paru`/`yay`.
- Persistir a lista em arquivo temporário do run ou `STEP_REASON` estruturado
  quando disponível.
- Criar doctor read-only “Doctor: pacotes AUR marcados desatualizados” ou anexar
  ao `Verificação final de pendências` sem virar pendência de update.
- Classificar como informativo: pacote marcado pelo mantenedor não significa que
  há versão instalável agora.

**Critério de aceite:**

- Pacotes out-of-date aparecem em seção própria do relatório/summary.
- Não gera `warn`/`todo` se não há atualização aplicável.
- Pendência real de AUR continua sendo detectada como hoje.
- Parser cobre saída em PT-BR e, se simples, em EN.

---

### O5 — 🟡 P ☑ Melhorar pendência adiada de MCP quando cache `uv` está em uso

**Problema:** o step `Atualizar servidores MCP` já classifica lock de `uv` como
`ok`, mas a pendência operacional fica apenas no motivo do step e pode passar
despercebida.

**Evidência do run:**

- `Cache uv em uso (server uvx ativo); refresh adiado...`
- Comando sugerido: `uv cache clean serena`.

**Arquivos:**

- `lib/steps/mcp.sh`
- `lib/report.sh` se necessário expor “ações adiadas”
- `tests/mcp.bats`

**O quê:**

- Registrar refresh adiado como nota operacional no relatório, sem alterar status
  para `warn`/`todo`.
- Padronizar `STEP_REASON` para facilitar parse por relatório futuro.
- Opcional: adicionar helper que emite uma seção “Ações adiadas não-fatais”.

**Critério de aceite:**

- Lock de server ativo continua `ok`.
- Relatório `.md` mostra claramente o comando para rodar quando MCP estiver
  ocioso.
- Erro real de `uv cache clean` continua `RC_WARN`.

---

### O6 — 🟢 P ☑ Reduzir ruído de Ruby quando tudo é gerenciado pelo Arch

**Problema:** `Atualizar gems de usuário` lista várias gems desatualizadas, mas
conclui corretamente que todas são gerenciadas pelo Arch e não devem ser
atualizadas via `gem update`. A saída é longa para um caso não acionável.

**Arquivos:**

- `lib/steps/lang_other.sh`
- `tests/lang_other*.bats`

**O quê:**

- Quando `updatable` estiver vazio e todas as outdated forem Arch-managed, mostrar
  no terminal só contagem/resumo.
- Gravar lista completa no log.
- Manter modo verboso atual se houver gems próprias do usuário para atualizar.

**Critério de aceite:**

- Terminal fica conciso no caso “todas Arch-managed”.
- Log mantém auditoria completa.
- Nunca atualiza gems que sombreariam o sistema.

---

### O7 — 🟢 M ☑ Unificar postura de segurança entre doctor e `--audit`

**Problema:** `Doctor: fwupd security` considera HSI:3 aceitável e trata
marcadores `✘` como normais, enquanto `--audit` destaca Secure Boot desabilitado
como média. Ambos estão corretos isoladamente, mas a leitura conjunta pode soar
contraditória.

**Arquivos:**

- `lib/steps/audit.sh`
- `lib/steps/doctor.sh`
- `lib/config.sh` se houver política configurável

**O quê:**

- Explicitar no `--audit` que Secure Boot é postura/política, não falha
  operacional.
- Considerar config para severidade de Secure Boot: `info` por default,
  `medium` quando o usuário optar por política estrita.
- Reutilizar texto comum para HSI/Secure Boot entre doctor e audit.

**Critério de aceite:**

- `--audit` deixa claro “não acionável por software”.
- Usuário pode optar por política estrita sem afetar default.
- HSI:3 continua informativo/aceitável.

---

## Ordem de Execução Sugerida

Rodada 1 — limpar severidade enganosa e warn recorrente:

1. **O1** — alinhar `--audit` com CVEs Rust não acionáveis.
2. **O2** — melhorar classificação do journal.

Rodada 2 — melhorar diagnóstico de inventário e updates:

3. **O3** — apps manuais reais vs backups/remanescentes.
4. **O4** — AUR out-of-date informativo.
5. **O5** — ações MCP adiadas no relatório.

Rodada 3 — acabamento/UX:

6. **O6** — saída Ruby concisa.
7. **O7** — postura de segurança unificada.

Cada item deve virar PR isolado quando possível. Atualizar `CHANGELOG.md` em
`Unreleased` a cada PR.

---

## Validação Padrão

Antes de considerar um item concluído:

```bash
bash -n full-upgrade.sh lib/*.sh lib/steps/*.sh steps.d/*.sh install.sh build.sh
shellcheck -S warning -x full-upgrade.sh lib/*.sh lib/steps/*.sh steps.d/*.sh install.sh build.sh
bats tests/
./full-upgrade.sh --help
./full-upgrade.sh --list-steps
./full-upgrade.sh --audit
./full-upgrade.sh --mode doctor
XDG_CONFIG_HOME=/tmp/nocfg ./full-upgrade.sh --dry-run --mode full
```

Após mudança estrutural ou novo arquivo em `lib/steps`:

```bash
./build.sh
./dist/full-upgrade-standalone.sh --list-steps
```

---

## Achados do Run Real

### Run 2026-07-01 16:33 · v3.19.0-7-gaee842d · `--mode full`

**Resultado:** `101 ok · 1 warn · 0 todo · 0 fail · 3 skip` em `6m14s`.

**Mutação principal:**

- `tmux` atualizado de `3.7-1` para `3.7_a-1`.

**Warn formal:**

- `Doctor: journal erros críticos` com `19` erros pós-filtro, `8` assinaturas.
- Causa dominante: ruído de sessão gráfica/app (`ZapZap`, promises desconectadas)
  e Bluetooth/PipeWire/USB serial transitório.
- Não houve falha em pacman, AUR, disk, boot, SMART, btrfs, systemd units,
  Python, JS ou Ruby shadowing.

**Informativos relevantes:**

- CVEs em `rustup` persistem por crates vendorizadas upstream; `rustup` já está na
  última versão.
- `arch-audit`: `21` pacotes oficiais com CVE conhecida, todos sem correção
  upstream disponível no momento.
- MCP: `serena` uvx com cache `uv` em uso; refresh adiado sem falha.
- Ruby: gems outdated listadas são gerenciadas pelo Arch; corretamente puladas.
- AUR marcou `apple-fonts`, `github-desktop`, `nomacs`, `quickshell-git` e
  `whitesur-gtk-theme` como out-of-date, sem update aplicável no run.

**Skips legítimos:**

- Snap não instalado.
- Bun não instalado.
- Kimi CLI não instalado.

### Audit 2026-07-01 · `--audit`

**Resultado:** `1 alta · 1 média · 0 baixa · 2 info`.

**Achados:**

- `[ALTA] CVEs em binários cargo`: `rustup`.
- `[MÉDIA] Secure Boot desabilitado`.
- `[INFO] 21 pacote(s) oficial(is) com CVE sem correção upstream`.
- `[INFO] fwupd HSI:3`.

**Conclusão de produto:**

- O audit está funcional, mas `rustup` deve seguir a mesma regra do run normal:
  quando a toolchain já está atualizada e o remanescente é vendorizado upstream,
  o achado é informativo, não alta severidade.
