# Salvaguardas

Decisões de projeto que existem porque uma falha real aconteceu. Cada item diz
o que o full-upgrade faz e por quê.

## Princípios

- **Condição permanente nunca vira `fail`.** Upstream removido, credencial
  revogada ou layout não suportado se repetiriam em todo run, sem nada que a
  ferramenta pudesse fazer. Isso é pendência do usuário: `todo` com remediação.
- **Rede instável não derruba o run.** Erros de DNS e conectividade viram
  `warn`, e steps com tag `network` esperam a rede voltar em vez de travar até o
  timeout.
- **Atalho de "nada mudou" precisa provar que nada mudou.** Os pré-filtros (Go,
  plugins do Claude, agent skills, repair do Flatpak) só pulam o trabalho quando
  conseguem demonstrar que não há mudança; qualquer dúvida roda o update real.
- **Serviços que carregam a sessão nunca são reiniciados sozinhos.** Display
  managers e a pilha de rede (`NetworkManager`, `wpa_supplicant`,
  `systemd-resolved`) ficam fora do `--restart-services`; reiniciá-los no meio do
  run derrubava a sessão e o SSH.

## Pacotes e sistema

- **Órfãos recursivos:** `pacman -Qdtq` é repetido após cada remoção, para pegar
  dependências que só viram órfãs depois (até `ORPHAN_CLEANUP_MAX_ROUNDS`).
- **Pacotes `-debug` do AUR:** o pacote de símbolos que o makepkg gera e o
  yay/paru instala como dependência não sai como órfão enquanto o pacote base
  estiver instalado (`ORPHAN_KEEP_DEBUG`); sem isso, cada rebuild o reinstalava
  e o run seguinte o removia.
- **AUR com falha de compilação:** um pacote que falhou no `build()` não é
  recompilado de novo no mesmo run; erro de compilação é determinístico.
- **Mirrorlist:** se `reflector`/`rate-mirrors` falha, o backup só é restaurado
  se tiver uma linha `Server =` ativa.
- **Retenção de snapshots:** só são removidos snapshots com a descrição
  `full-upgrade pré-upgrade`, mantendo os `SNAPSHOT_KEEP` mais recentes. Falha de
  leitura do Timeshift vira `warn`, nunca "lista vazia".
- **Coredumps:** a limpeza remove só dumps mais antigos que `COREDUMP_KEEP_DAYS`.
  O Doctor lê os metadados do journal, então um crash ativo continua `todo`.
- **Temp dirs do Codex:** clones `git-*` e stagings abandonados em
  `~/.codex/.tmp` (acumulavam dezenas de GiB) são removidos, preservando os mais
  novos que `CODEX_TMP_KEEP_DAYS` para não quebrar um refresh em andamento.
- **Rebuild do dux-qt-runtime:** só roda quando um dos pacotes do Qt
  (`qt6-base`, `qt6-declarative`, `qt6-wayland`) tem data de instalação mais
  nova que a do runtime, e só para o pacote vindo do AUR. Depois do rebuild,
  confere que a instalação ficou mais nova que o Qt e que `dms qs --version`
  carrega a biblioteca. O shell em execução segue na biblioteca antiga até o
  próximo `dms restart`. A variante `-bin` vira `todo`, porque é pré-compilada
  para um Qt fixo.
- **Pythons do uv superados:** só sai o patch que tem outro mais novo do mesmo
  minor. Ficam o alvo de cada link de minor (`cpython-3.13-…`) e qualquer patch
  citado num `pyvenv.cfg` das ferramentas uv, do pipx ou de
  `UV_PYTHON_SCAN_DIRS`. Pré-releases nunca entram na comparação.
- **Verificação final por gerenciador:** depois dos updates, `pacman`/AUR, npm,
  pnpm, cargo, gems e Flatpak são consultados de novo. Sobrou pendência, vira
  `todo` com o comando de remediação.

## Backup em nuvem do Timeshift

`TIMESHIFT_CLOUD_BACKUP=1` replica o snapshot mais recente (`@` + `@home`) num
repositório Restic criptografado via rclone.

- Falha na nuvem vira aviso e nunca remove a cópia local.
- Cooldown: depois de um envio bem-sucedido, os próximos runs pulam o step
  por `TIMESHIFT_CLOUD_COOLDOWN_DAYS` dias (padrão 7; `0` desliga). O carimbo
  fica em `~/.local/state/full-upgrade/timeshift-cloud-last-ok`; apague-o para
  forçar o envio no próximo run. Carimbo ausente, ilegível ou no futuro conta
  como "enviar": o atalho nunca pula na dúvida.
- O catálogo reserva até 48 horas para a primeira réplica; o lock é mantido
  durante o envio, então não rode outro full-upgrade em paralelo.
- A leitura dos snapshots (root:root 0700) usa privilégio administrativo, sem
  abrir permissões. Snapshot sem `@` ou `@home` acessível é recusado.
- Por unidade systemd do usuário, preserve o PATH com `--setenv="PATH=$PATH"`.

## Backup no homelab

`HOMELAB_BACKUP=1` replica o mesmo snapshot Timeshift (`@` + `@home`) num
repositório Restic de um servidor da rede local, via SFTP. Roda logo depois do
backup em nuvem e usa o mesmo núcleo: montagem read-only, exclusões, retenção e
cooldown (`HOMELAB_BACKUP_COOLDOWN_DAYS`, padrão 1 dia).

- **Caminho fixo.** `@` e `@home` do snapshot são montados sempre em
  `/run/full-upgrade-timeshift-homelab/@` e `/@home`. O restic só pula um
  arquivo inalterado quando ele está no mesmo caminho do envio anterior; com o
  nome do snapshot no caminho, todo envio relia o disco inteiro (365 GiB, 71 min
  para subir 4 GiB). O primeiro envio depois da mudança de caminho ainda é uma
  leitura completa, e o resumo avisa quando isso acontece.
- **Exclusões rápidas.** Padrões `**/X/**` e `**/X` vão ao restic como `X`,
  que exclui o mesmo conteúdo em qualquer profundidade e custa uma fração do
  casamento de `**`: num incremental de 3M arquivos, 45 min caíram para 87 s.
  Negações e padrões com curinga no meio seguem como estão.
- **Cooldown** conta do início do envio, com 4h de folga: um run diário no mesmo
  horário não pula por minutos.
- **Retenção:** as `HOMELAB_BACKUP_KEEP` últimas versões, mais diárias, semanais
  e mensais (`HOMELAB_BACKUP_KEEP_DAILY/WEEKLY/MONTHLY`). O `forget` roda em todo
  envio; o `prune`, a cada `HOMELAB_BACKUP_PRUNE_DAYS`.
- **Verificação:** `restic check --read-data-subset` a cada
  `HOMELAB_BACKUP_CHECK_DAYS`, pelo cliente (a senha não precisa morar no
  servidor). Repositório com erro vira `todo`.
- O restic roda como root para ler os snapshots; o `ssh` do SFTP roda como o
  seu usuário (`runuser`), com a sua chave, `~/.ssh/config` e `known_hosts`.
  A chave precisa funcionar sem agent (`sftp -b /dev/null HOST`).
- Servidor desligado ou fora da rede vira `warn` e o envio fica para o próximo
  run; passado `HOMELAB_BACKUP_STALE_DAYS` sem envio, vira `todo`. O motivo
  traz a idade do último envio. Repositório inexistente, senha errada e SSH
  recusado viram `todo` com a causa; o exit 3 do restic (arquivos ilegíveis)
  vira `warn` sem reenviar tudo.

### Servidor

Recomendações para o lado do servidor, que o full-upgrade não gerencia:

- **Chave só-SFTP.** Use uma chave dedicada ao backup, restrita no
  `authorized_keys` do servidor, e um alias próprio no `~/.ssh/config`:

  ```text
  restrict,from="192.168.15.0/24",command="internal-sftp" ssh-ed25519 AAAA... backup
  ```

  Shell, port forward e agent ficam recusados. O teste de alcance do step usa o
  próprio SFTP, então funciona com essa restrição.
- **Snapshots read-only** do diretório do repositório (btrbk, snapper). O
  cliente apaga packs via SFTP no `prune`, e um cliente comprometido poderia
  apagar tudo; o snapshot no servidor é a cópia que ele não alcança.
- **Cópia fora de casa.** O repositório já é criptografado: o servidor pode
  copiar os arquivos para a nuvem (`rclone sync` de um snapshot read-only)
  sem conhecer a senha.

Inicialize o repositório uma vez e guarde a senha fora da máquina:

```bash
RESTIC_PASSWORD_FILE=~/.config/full-upgrade/restic-homelab-password \
  restic -r sftp:homelab-backup:/srv/nas/backups/meu-host-timeshift init
```

## Plugins clonados (Zsh, DMS, OBS)

Os três steps usam os mesmos helpers de git, que desarmam armadilhas reais:

| Armadilha | O que acontecia | Proteção |
| --- | --- | --- |
| Clone raso | `fetch --depth=1` cria um graft point a cada run e o fast-forward fica impossível mesmo com árvore limpa. | Fetch completo, sempre com `--prune`. |
| `pull --ff-only` com rebase | Sob `pull.rebase=true` + `autostash`, um conflito deixa marcadores no código **saindo com 0**. | Pull forçado sem rebase e conferência de arquivos unmerged. |
| Conflito pendente | O git recusa `fetch`/`pull`/`stash` e o step falhava em todo run. | Detectado antes e convertido em `todo` com remediação. |
| Branch apagado no remoto | A ref morta sobrevivia e o plugin "atualizava" em todo run. | `--prune` e verificação de que o upstream existe. |
| Upstream removido | "Repository not found" em todo run, para sempre. | `todo` com remediação, não `fail`. |
| Clone em desenvolvimento | Um realinhamento chegou a mover um branch de trabalho para `origin/main`. | Clone com trabalho local nunca é realinhado. |

Plugin com histórico reescrito upstream e árvore limpa é realinhado em
`origin/HEAD`, com o HEAD anterior guardado em
`refs/full-upgrade/pre-realign/<timestamp>`.

## Ferramentas específicas

- **Docker:** a checagem do daemon usa timeout curto (`DOCKER_INFO_TIMEOUT_S`).
  Imagens `local/` e `localhost/` são tratadas como builds locais.
- **OWASP ZAP:** “Check for updates call failed” (que sai com 0) vira `warn`, e o
  Java do ZAP prefere IPv6 quando há rota.
- **Node/Electron:** updater com `ETIMEDOUT` tenta uma segunda vez sem a
  auto-seleção de família IPv6/IPv4.
- **TokenSave:** sem acesso ao GitHub pelo updater, a API de releases é
  consultada só para comparar versões; esse caminho nunca instala nada. Um
  binário de release avulso (o updater não reconhece o instalador e sai com 0)
  é atualizado por `tokensave upgrade --standalone`, que confere o binário
  atual contra a release antes de trocar. Se depois disso a versão ainda for
  menor que a release publicada, o step fecha em `warn`, nunca em `ok`.
- **T3 Code:** o serviço em segundo plano só reinicia no update quando não há
  agentes ativos e o full-upgrade não roda dentro do T3
  (`T3CODE_SERVICE_RESTART=auto`); senão a versão nova fica baixada e entra no
  próximo start do serviço (`t3 service restart` aplica na hora). A reconstrução local do `t3code-bin` só instala um
  AppImage cujo sha256 veio da release do GitHub.
- **Poetry:** quando o Poetry fixa `poetry-core`, o update de `pip --user` o
  ignora, evitando o ping-pong de versão entre os dois steps.
- **Plugins do Claude Code:** o CLI é chamado sem os hooks de sessão do usuário
  (cada chamada disparava sync de dotfiles e `git push`), com limite por plugin;
  o que não couber no tempo do step fica para o próximo run.
- **Btrfs:** `BTRFS_DEVICE_STATS_ACK_SHA256` reconhece um histórico revisado de
  erros por device; qualquer mudança volta a alertar, e scrub incompleto nunca é
  dispensado.
