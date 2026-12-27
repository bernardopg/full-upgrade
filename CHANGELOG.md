# Changelog

Formato baseado em [Keep a Changelog](https://keepachangelog.com/).

## [Unreleased]

## [4.16.0] - 2026-12-27
### Adicionado

- O menu do AppIndicator no DankBar mostra o percentual e a etapa em andamento
  e permite abrir o log da execução atual. O progresso muda sem fechar o menu.

### Corrigido

- Durante uma execução, o applet oculta os resultados anteriores e evita
  verificações manuais concorrentes. Uma consulta sem acesso à rede durante
  o uso do lock preserva a lista em cache e a hora da última verificação.

## [4.15.1] - 2026-12-22
### Corrigido

- O Doctor identifica crashes recorrentes mesmo quando `TMPDIR` não está
  definida. A etapa volta a listar os aplicativos afetados e indicar a
  pendência em vez de encerrar com erro.

## [4.15.0] - 2026-12-21
### Adicionado

- O filtro `--only upstream` reúne as etapas de ipsw, Hostinger CLI,
  rcodesign, Lightpanda, xtool, x86sim e UxPlay git. O x86sim só atualiza
  após duas confirmações de que todos os dispositivos estão desligados.
- A documentação do hub MCP explica a reconciliação opcional com o T3 Code.

### Corrigido

- A revisão no terminal reserva quatro linhas por alteração para evitar
  que o rodapé cubra os últimos valores.
- O tray confere as versões locais do Artcraft e preserva pendências
  de uma execução completa após uma atualização parcial sem alertas.
- O pip resolve pytest e coverage junto com pytest-cov. O diagnóstico
  de skills identifica bloqueios da auditoria de segurança.

## [4.14.1] - 2026-12-19
### Corrigido

- O standalone (o que o pacote do AUR instala) não tinha a correção da barra
  de progresso da 4.14.0: o fluxo principal do `build.sh` seguia chamando
  `count_effective_steps`, e o total continuava encolhendo de 186 para 155.
  Um teste agora exige que toda função chamada no fluxo principal do
  `full-upgrade.sh` também seja chamada pelo standalone.
- `Doctor: crashes recorrentes (coredump)` reconhece o binário de teste do
  cargo também quando o `build-dir` fica fora de `target/` (por exemplo
  `/mnt/devcache/cargo-build/<hash>/debug/build/<crate>/<hash>/out/`).

## [4.14.0] - 2026-12-19
### Corrigido

- `Remover pacotes órfãos` não remove mais o pacote `-debug` que o makepkg
  gera (`OPTIONS=(debug)`, padrão do Arch) e que o yay/paru instala como
  dependência, enquanto o pacote base estiver instalado. Antes, cada rebuild
  AUR o reinstalava e o run seguinte o removia, levando junto os símbolos que
  o `coredumpctl debug` precisa. Pacote comum terminado em `-debug` (ex.:
  `ruby-debug`) segue a regra normal. `ORPHAN_KEEP_DEBUG=0` restaura o
  comportamento anterior.
- `Doctor: crashes recorrentes (coredump)` trata executável em diretório
  temporário (`/tmp`, `/var/tmp`, `$TMPDIR`) como build local ou de teste,
  como já fazia com `target/` do cargo: vira nota, sem `todo`. AppImages
  (`.mount_*`, `appimage_extracted_*`) continuam contando.
- A barra de progresso desconta desde o início os steps cuja dependência de
  comando do catálogo já falta. Antes, o total encolhia a cada skip (186 para
  156 no run de 2026-12-18) e a porcentagem dava saltos.

## [4.13.0] - 2026-12-17
### Adicionado

- `Recompilar dux-qt-runtime após update do Qt` (packages): o
  `dux-qt-runtime` do Dux Desktop 2.2 usa APIs privadas do Qt e precisa ser
  recompilado a cada update de `qt6-base`, `qt6-declarative` ou `qt6-wayland`,
  mas no AUR a versão do pacote não muda com o Qt, então o update normal nunca
  o recompilava. Sem isso, o Dux Modular Shell, o Dux Files, o Dux Calendar e
  o greeter da tela de login podiam não abrir depois de um update do Qt. O
  step compara as datas de instalação no banco local do pacman, roda o
  `--rebuild` do helper AUR só quando algum pacote do Qt é mais novo e confere
  que `dms qs --version` carrega a biblioteca nova. Runtime de repositório
  oficial fica com o repositório; a variante `-bin` vira `todo`.

## [4.12.0] - 2026-12-17
### Adicionado

- `Atualizar goose`: a CLI goose (binário solto em `~/.local/bin`) é
  atualizada com `goose update` e `CONFIGURE=false`, só quando a release
  estável do GitHub (`aaif-goose/goose`) é mais nova que a local; o script do
  projeto baixa ~200 MB a cada chamada e confere a proveniência via Sigstore.
- `Limpar Pythons do uv superados` (cleanup): desinstala os patches de Python
  que `uv python upgrade` deixa para trás. Mantém o alvo de cada link de minor
  e todo patch citado num `pyvenv.cfg` das ferramentas uv, do pipx ou das
  árvores de `UV_PYTHON_SCAN_DIRS` (padrão `~/development`). Na máquina de
  referência liberou 1,5 GB (20 intérpretes para 6).

### Corrigido

- `Checar atualização do full-upgrade` não aponta mais "atualização
  disponível" quando o próprio run já atualizou o pacote AUR para a última
  versão: compara também a versão do pacote instalado (`pacman -Q`) e fecha
  `ok` com uma nota de que a versão nova vale a partir do próximo run.

## [4.11.1] - 2026-12-17
### Corrigido

- `Checar plugins do KiCad (PCM)` só aponta a versão que o próprio PCM
  ofereceria em Atualizações: status no máximo tão instável quanto o da versão
  instalada (`stable < testing < development`), compatível com a versão do
  KiCad e com Linux. Uma nightly (`development`) de um plugin instalado em
  `stable`/`testing` deixou de virar `todo` sem nada para atualizar na GUI.

## [4.11.0] - 2026-12-16
### Adicionado

- Achados sem ação local avisam só no primeiro run em que aparecem
  (`KNOWN_FINDINGS_POLICY=new`, padrão). CVE em binário upstream, URL quebrada
  no registro do Mason, plugin do KiCad com versão nova, assinatura nova no
  journal, crash recorrente de app de terceiro e nível HSI do fwupd entram
  numa lista por escopo em `~/.cache/system-upgrade/known-findings/`; nos runs
  seguintes o step fecha `ok` com uma nota, e um achado novo volta a avisar.
  `ARCH_AUDIT_UNFIXED_POLICY` passou a ter `new` como padrão.

### Alterado

- Units que o full-upgrade nunca reinicia (sessão gráfica, rede, containers)
  com libs antigas viram nota em `Doctor: serviços com libs antigas` e em
  `Reiniciar serviços com libs antigas`, em vez de `todo`: elas carregam as
  libs novas no próximo reboot/logout, sem ação a tomar no meio do run.
- `Atualizar T3 Code (app e serviço)` com reinício adiado de propósito (run
  dentro do T3, agentes ativos, `T3CODE_SERVICE_RESTART=never`) fecha `ok` com
  uma nota: a versão baixada entra no próximo start do serviço.

### Corrigido

- `Doctor: units systemd falhadas` deixava em `todo` um job avulso de
  `systemd-run --user` que saiu com erro (um `cargo check` que não compilou
  ficou 33 h listado). Esses `.service` transitórios agora são informativos,
  como os scopes e as units de autostart.
- `Doctor: journal erros críticos` dava `warn` para os `stat urb: status -71`
  de um HD USB re-enumerado pelo hook `35-systemd-udev-reload` durante o
  upgrade. Erros de URB de uma porta que desconectou no mesmo run são o rastro
  da desconexão; sem a desconexão, continuam avisando.
- O `btd_adv_monitor_power_down() Unexpected NULL` que o bluez loga quando o
  step de restart reinicia o `bluetooth.service` entrou no filtro de ruído.

## [4.10.1] - 2026-12-15
### Corrigido

- `Atualizar ferramentas Go` falhava em todo run com um binário compilado num
  clone git (como o `ipsw`): o `go install mod@latest` resolvia para uma tag
  antiga e esbarrava nos `replace` do `go.mod`. Binários com `build vcs=git`,
  que o `go install` pelo proxy nunca grava, ficam com o clone.

## [4.10.0] - 2026-12-15
### Corrigido

- **Backup Timeshift relia o disco inteiro a cada envio.** O caminho enviado
  levava o nome do snapshot, que muda a cada run, e o restic só pula arquivos
  inalterados no mesmo caminho do envio anterior. Um run real gastou 71 min
  lendo 365 GiB para subir 4 GiB ao homelab. Agora `@` e `@home` são montados
  em caminho fixo (homelab e nuvem); o primeiro envio depois da mudança ainda é
  uma leitura completa, e o resumo avisa quando isso acontece.
- **Exclusões `**/X/**` deixavam o incremental lento.** O casamento de `**`
  custa caro por caminho: com o caminho fixo, o envio já não relia nada, mas
  ainda levava 45 min percorrendo 3M arquivos. Os padrões `**/X/**` e `**/X`
  (sem curinga no meio) passam ao restic na forma relativa `X`, que exclui o
  mesmo conteúdo em qualquer profundidade: o mesmo incremental caiu para 87 s.
  O arquivo do usuário não é alterado.
- **Cooldown de 1 dia virava um envio a cada 2 dias.** O carimbo guardava o fim
  do envio; agora guarda o início, com 4h de folga.
- `Backup Timeshift no homelab`: o erro ao abrir o repositório é classificado
  (não inicializado, senha errada, SSH recusado ou falha transitória) e logado,
  em vez de um `todo` genérico sem a causa. O exit 3 do restic (snapshot com
  arquivos ilegíveis) vira `warn` sem reenviar tudo no run seguinte.
- O alcance do servidor é testado pelo próprio SFTP, então funciona com uma
  chave restrita a `internal-sftp`.
- O step do homelab não depende mais do portão de internet: só precisa da LAN.

### Adicionado

- `Backup Timeshift no homelab`: retenção por calendário
  (`HOMELAB_BACKUP_KEEP_DAILY`, `_WEEKLY`, `_MONTHLY`), prune espaçado
  (`HOMELAB_BACKUP_PRUNE_DAYS`), `restic check` periódico pelo cliente
  (`HOMELAB_BACKUP_CHECK_DAYS`, `HOMELAB_BACKUP_CHECK_SUBSET`), escalonamento
  para `todo` quando o último envio passa de `HOMELAB_BACKUP_STALE_DAYS`, e
  intervalo de progresso próprio (`HOMELAB_BACKUP_PROGRESS_INTERVAL`).
- Progresso do envio sem a porcentagem oscilante do scan (`lendo… X de ≥Y`
  até o restic conhecer o total), resumo com arquivos inalterados e retenção
  numa linha (a tabela do `forget` vai só para o log).
- `docs/safeguards.md`: recomendações de servidor (chave só-SFTP, snapshots
  read-only do repositório, cópia fora de casa).

### Manutenção

- CI: `github/codeql-action` v4.39.7 e `softprops/action-gh-release` v3.0.6.
  As demais actions já estavam na última versão.
- CI: shellcheck 0.12.0 (a versão do Arch). O kcov passa do commit fixado do
  master para o SHA da tag v44, que já traz as correções do motor de bash; o
  `scripts/kcov-bash-quote-state.patch` aplica sem mudança.
- CI: Semgrep 1.189.0, com o lock hash-pinned regenerado no latest compatível
  (cryptography 51.0.1, httpx 0.29.0, uvicorn 0.57.0, entre outros). O
  override de `opentelemetry-*` sai: o Semgrep 1.189.0 já exige
  `opentelemetry~=1.45.2`, que contém a correção do CVE-2026-114603. Os
  overrides de `mcp` 1.30.0 e `wcmatch` (agora 13.0) continuam: o Semgrep
  ainda fixa `mcp==1.29.0` e `wcmatch~=8.3`. O `pip-audit --strict` não acha
  CVE no lock.

## [4.9.0] - 2026-12-14
### Adicionado

- **`Atualizar T3 Code (app e serviço)`.** Mantém o app desktop e o serviço em
  segundo plano do T3 Code no mesmo canal (`T3CODE_CHANNEL`, por padrão o das
  versões instaladas). O `t3code-bin` instalado numa nightly, que nenhum helper
  do AUR atualiza, é reconstruído com a receita do AUR apontada para o AppImage
  da nightly mais nova, conferido pelo sha256 da release. O serviço é trocado
  por `t3 update`; com agentes ativos, ou com o full-upgrade rodando dentro do
  T3, a versão nova só é baixada e o step pede `t3 service restart`
  (`T3CODE_SERVICE_RESTART`). Chaves `T3CODE_*` no config, no `--config-tui` e
  na documentação; ID de integração `t3code`.
- Teste que exige cada chave de `config_known_keys` no `--config`, no
  `--config-example`, no `config.example`, em `docs/configuration.md` e no
  `--config-tui`.

## [4.8.0] - 2026-12-12
### Adicionado

- **`Backup Timeshift no homelab`.** Replica o snapshot Timeshift mais recente
  (`@` + `@home`) num repositório Restic de um servidor da rede local, via
  SFTP. O restic roda como root para ler os snapshots e o `ssh` volta ao
  usuário (`runuser`), com a chave, o `~/.ssh/config` e o `known_hosts` dele.
  Servidor fora do ar vira `warn`; repositório não inicializado vira `todo`
  com o `restic init`. Chaves `HOMELAB_BACKUP*`; desligado por padrão.
- **`FWUPD_RUNTIME_ACCEPT`.** Lista, por ID do fwupd, as falhas de runtime do
  HSI (sufixo `!`) que são escolha da máquina, como Secure Boot desligado. O
  aviso some só se todas as falhas atuais estiverem na lista.
- **`ARCH_AUDIT_UNFIXED_POLICY=new`.** CVE sem versão corrigida no tracker
  avisa só na primeira vez que o par pacote+CVEs aparece. CVE corrigível nos
  repos continua avisando sempre.

### Corrigido

- **`Atualizar LSPs Neovim (Mason)` não falha mais por URL quebrada no
  registro.** O registro do Mason apontou o jdtls 1.64.0 para um snapshot que
  a Eclipse já apagou (404), e o step fechava em `fail` em todo run. Agora
  cada pacote desatualizado é instalado pela API do Mason e a falha sai no log
  com o nome do pacote. Falha só de download vira `warn`, com a versão
  instalada mantida; falha de registro ou de instalação segue `fail`.

### Alterado

- **`--config-tui` edita todas as chaves do config.** O catálogo de
  Parâmetros passou de 50 para 105 chaves, cada uma com a seção entre
  colchetes (`[Backup homelab]`, `[Doctor]`…); o filtro `/` casa a seção. No
  prompt de edição, `-` limpa a chave e volta ao padrão. Em terminais largos a
  tela usa até 140 colunas.
- `config.example` e a referência em `docs/configuration.md` cobrem todas as
  chaves reconhecidas; `--config` deixou de sugerir correção para
  `RTK_BIN`, `AI_CLI_VERSION_TIMEOUT_S`, `BURPSUITE_JAVA_BIN`,
  `CLAUDE_NATIVE_VERSIONS_DIR` e `NETWORK_GATE_PROBE_TIMEOUT_S`.
- README reescrito: problema, solução, resumo real de um run e tabela de
  diferenciais.
- O núcleo do backup em nuvem (montagem do top-level Btrfs, escolha do
  snapshot, envio e retenção) virou `timeshift_restic_send_latest`, usado pela
  nuvem e pelo homelab.

## [4.7.3] - 2026-12-07
### Corrigido

- `Atualizar TokenSave`: a 7.18 não reconhece o instalador de um binário de
  release em `~/.local/bin` e sai com 0 sem atualizar; o step ficava verde com
  o TokenSave preso na 7.18.0. Agora cai em `tokensave upgrade --standalone`
  (verifica o binário contra a release antes de trocar) e fecha em `warn` se a
  versão instalada continuar abaixo da release publicada.

## [4.7.2] - 2026-12-07
### Corrigido

- **`Atualizar imagens Docker` ignora container one-off do `docker compose
  run`.** Uma tarefa em andamento (`streamworks-job-vod`, rodada a partir do
  serviço `scheduler`) virava todo com a remediação de recriar o serviço, que
  não toca o one-off. Ele termina sozinho e o próximo `run` já usa a imagem
  nova.
- **`Auto-remediar CVEs de toolchain Rust` reconstrói cada crate uma vez só.**
  O `cargo-update` instala dois binários vulneráveis (`cargo-install-update` e
  `cargo-install-update-config`), e o step rodava `cargo install --force
  cargo-update` duas vezes no mesmo run.

## [4.7.1] - 2026-12-07
### Corrigido

- **`Auto-remediar CVEs de toolchain Rust` não refaz rebuild a cada commit da
  advisory DB.** O memo do rebuild sem fix era descartado inteiro sempre que a
  advisory DB mudava, o que acontece quase todo dia: o step recompilava
  `cargo-audit`, `cargo-update` e `cargo-outdated` (~12 min) em todo run para
  reencontrar as mesmas CVEs. O memo agora guarda os IDs das advisories que
  persistiram e só força o rebuild quando aparece uma advisory nova para
  aquele binário (ou quando o TTL ou a versão do crate mudam).
- **Crash saciado em `COREDUMP_IGNORE_EXE` com nome longo não reabre warn no
  `Doctor: journal erros críticos`.** O journal mostra o nome do processo
  cortado em 15 caracteres (`WebKitNetworkPr`), então o padrão gerado a partir
  de `WebKitNetworkProcess` nunca casava.
- **Resumo: versão longa de pacote não quebra mais o alinhamento (#211).** Uma
  linha de "Pacotes alterados" que não cabe na largura passa a versão nova
  para a linha de baixo, sob a coluna de versões, em vez de cair na quebra
  genérica que colapsava o espaçamento.

## [4.7.0] - 2026-12-04
### Corrigido

- **`Atualizar OWASP ZAP` usa sudo quando o diretório pai exige.** A troca do
  core move `/opt/zaproxy` inteiro para o backup, mas a decisão de usar sudo
  olhava só o `zap.sh`. Com `/opt/zaproxy` do usuário e `/opt` do root, o `mv`
  falhava com "não foi possível mover /opt/zaproxy para backup" a cada versão
  nova do ZAP.
- **Os steps rodam a partir de `$HOME`, não da pasta de onde o full-upgrade
  foi chamado.** Chamado dentro de um projeto Node, o `pnpm self-update`
  recusava a versão por causa do `packageManager` do `package.json`
  ("Unsupported package manager specification") e o `npx skills update`
  falhava com `EOVERRIDE` pelos overrides do projeto.
- **Um diretório do PATH com erro de I/O não derruba mais a sonda de rede.**
  Com um disco externo forçado para read-only pelo btrfs e o Android SDK nele,
  `timeout getent` saía com 126 e o run fechou 90 steps de rede como "sem
  conectividade" com a rede funcionando. A sonda usa o caminho absoluto do
  `getent`, não condena a rede quando nem consegue executar, e `load_config`
  tira esses diretórios do PATH (o `hermes mcp list` do doctor caía igual).
- **`Atualizar ferramentas uv` repara venv quebrado em vez de falhar mudo.**
  Uma ferramenta com ambiente inválido (`pymobiledevice3` rodado com sudo
  deixou `__pycache__` de root no venv; o uv apagou `bin/` e parou) fechava o
  step como `fail` sem motivo, run após run. Agora o step reinstala com
  `uv tool install --force`; se não der, fecha `todo` com o nome e, quando há
  arquivo de outro dono, a remediação com `chown`. Outros erros do uv seguem
  `fail`, agora com a linha do erro no motivo.
- **Retry do AUR apaga a fonte em cache que falhou no checksum.** Uma fonte
  baixada com nome sem versão (`ioruba.png::…/v${pkgver}/…`) ficava no clone
  da versão anterior, o makepkg não baixava de novo e os três retries falhavam
  iguais. Arquivos versionados no git do AUR continuam intocados.

### Adicionado

- **`Pré-flight: sistemas de arquivos`.** Aponta logo no início do run os
  pontos do fstab que o kernel forçou para read-only após erro de I/O e os
  diretórios do PATH ilegíveis, com a remediação.
- **"Próximos passos" agrupa motivos repetidos.** Três ou mais itens com o
  mesmo status e o mesmo motivo viram uma linha, para um `todo` real não
  sumir entre dezenas de avisos iguais.

## [4.6.1] - 2026-11-26
### Corrigido

- **`Doctor: servidores MCP` não cobra mais `env_vars` do Codex como
  obrigatória.** No Codex, `env_vars` só repassa variáveis do ambiente do
  processo pai quando existem; o `node_repl` que o `chatgpt-desktop` injeta
  em `~/.codex/config.toml` lista variáveis que só o app define ao lançar o
  codex, e o doctor virava warn em toda máquina com o app. Só
  `bearer_token_env_var`, sem a qual o servidor remoto não autentica, segue
  obrigatória.

## [4.6.0] - 2026-11-26
### Corrigido

- **`Atualizar firmware (fwupd)` não falha mais quando o LVFS recusa o
  relatório automático.** Com `AutomaticReports=true`, o `fwupdmgr refresh`
  sai com rc=1 em `server rejected report: too many reports for this machine
  and firmware today`, mesmo depois de baixar os metadados; o step virava fail
  em todo run do mesmo dia. Metadados baixados + só o relatório recusado agora
  é ok.
- **`Doctor: units systemd falhadas` detecta units em loop de restart.** Uma
  unit com `Restart=on-failure` alterna entre `auto-restart` e `activating`,
  nunca fica `failed` e não aparece em `systemctl --failed`: um
  `bw-autounlock.service` do usuário falhou 442 vezes num dia com o step
  verde. Unit em `auto-restart`, ou com `NRestarts>0` na última ativação
  (mesmo que já tenha passado), com pelo menos `SYSTEMD_RESTART_LOOP_MIN`
  (padrão 3) falhas no boot atual vira todo.
- **`Auto-remediar CVEs de toolchain Rust` volta a renovar as dependências
  quando a fonte do crate não está em `~/.cargo/registry/src`.** O fallback
  `cargo install --force` reaproveita o `Cargo.lock` empacotado no `.crate`
  (cargo 1.100): o `tauri-driver` 2.1.0 era "recompilado" com o `tokio` 1.45.1
  vulnerável (RUSTSEC-2026-0386) e entrava no memo de "sem correção". A fonte
  agora é baixada antes com `cargo fetch` e passa pelo `cargo update` +
  `cargo auditable build`; o binário sai com `tokio` 1.54.1.
- **`Atualizar plugins DankMaterialShell` regrava o lockfile e avisa sobre o
  restart do shell.** Plugin atualizado só entra em vigor quando o shell
  reinicia: o `homeAssistantMonitor` atualizado às 10:46 seguiu rodando o
  código antigo, e o hot-reload por IPC não serve de remédio (o engine guarda
  o `qmldir` da subida, um tipo novo do upstream vira `X is not a type` e o
  plugin fica desabilitado). O step agora roda `dms plugins lock` e indica
  `systemctl --user restart dms.service`, sem reiniciar a barra sozinho.

## [4.5.2] - 2026-11-25
### Corrigido

- **`Atualizar plugins do Claude Code` ignora os plugins `@builtin`.** Desde o
  Claude Code 2.1.332, `plugin list --json` lista `cc-plugin-*@builtin` com
  escopo user; eles vêm dentro do binário, `plugin update` responde
  `Plugin "…" not found` e o step virava warn em todo run.
- **`Auto-remediar scrub btrfs` não espera mais o scrub inteiro.** O processo
  em background do `btrfs scrub start` herdava o pipe do `log_stream`, que só
  via EOF no fim do scrub: um scrub de 688 GiB (5m52s, sem erros) estourava o
  limite de 300s e fechava em warn falso. A saída agora vai para um arquivo.
- **`Garantir Wireshark` não falha com o pacote instalado e a base de sync
  ilegível** (assinatura PGP inválida de um repo de terceiros no meio da
  publicação): vira warn sem tentar reinstalar. O `pacman -Si` agora roda em
  `LC_ALL=C`: em pt_BR o campo é `Versão`, a versão disponível nunca era lida e
  todo run reexecutava `pacman -S --needed wireshark-qt`.
- **`Doctor: ambiente Python` diz o motivo do warn** e, quando um pacote do
  pacman exige uma dependência que o PKGBUILD não declarou (caso real:
  `python-dateutil` 4.0.0-1 sem `python-tzdata`), sugere
  `sudo pacman -S python-<dep>` em vez de `pacman -Syu`. Sob
  `AUTO_FIX_PIP_DEPS=1`, `Auto-remediar deps Python ausentes` instala essa
  dependência do repositório (nunca com pip).
- **`Verificação final de pendências` separa pacote publicado depois do
  upgrade do run.** Se o upgrade oficial concluiu neste run e a base
  sincronizada no início não tinha a versão nova, o pacote é listado como
  informativo (entra no próximo run) em vez de virar todo. Caso real: o repo
  `rex` subiu de 2639 para 2641 entre o upgrade e a verificação final.
- **`Verificação final de pendências` sem yay/paru** não reconta mais os
  pacotes oficiais como pendência AUR.

## [4.5.1] - 2026-11-23
### Corrigido

- **`Atualizar gems de usuário` roda `gem cleanup` no diretório de gems do
  usuário** (com `GEM_PATH` restrito a ele, então as gems do Arch ficam de
  fora). O `gem update` deixava versões antigas e dependências repetidas (ex.:
  `psych` 5.4.0 e 5.5.0, `cgi` 0.5.1 e 0.5.2), e todo comando do RubyGems
  avisava `WARN: Unresolved or ambiguous specs during Gem::Specification.reset`.

## [4.5.0] - 2026-11-23
### Adicionado

- **Step `Sincronizar memória Headroom`** (categoria `autofix`, `HEADROOM_MEMORY_SYNC=1`
  por padrão) e **`Doctor: memória Headroom`**: rodam o `agent-memory-sync` do
  claude-env depois do hub MCP (e `--check`, read-only, no doctor). Caso real:
  o hub renderizava `headroom_memory` sem o wrapper `headroom-memory-mcp`, e o
  hub e o sync se desfaziam de hora em hora; cada harness gravava num store
  próprio em vez do `<repo>/.headroom` compartilhado. Os updates de IA do run
  também podem religar hooks `headroom init hook ensure`, que sobem um 2º proxy
  sem memória na porta 8791.

## [4.4.0] - 2026-11-22
### Adicionado

- **Step `Reparar portais XDG falhados`** (categoria `repair`): reativa com
  `reset-failed` + `start` os portais XDG do usuário (`xdg-document-portal`,
  `xdg-desktop-portal*`, `xdg-permission-store`) que ficaram em `failed`. Caso
  real: um `dbus-run-session` sob xvfb (smoke test de app) compartilha o
  `XDG_RUNTIME_DIR` e desmonta `/run/user/<uid>/doc` ao sair. O portal da
  sessão real saía com status 21, e o acesso a arquivos dos Flatpaks ficava
  quebrado até o próximo login.

### Corrigido

- **`--config-tui`: o último item da lista não fica mais escondido sob o
  rodapé**: a janela de rolagem contava a linha de títulos das colunas como uma
  linha de item, e o laço de desenho não. Ao chegar ao fim da lista (`End`,
  `↓` ou `PgDn`), o último parâmetro ou step ficava "visível" para a rolagem,
  mas fora da tela, coberto pelas dicas de navegação. As duas contas agora usam
  o mesmo número de linhas.

## [4.3.0] - 2026-11-22
### Adicionado

- **Cooldown do backup Timeshift em nuvem** (`TIMESHIFT_CLOUD_COOLDOWN_DAYS`,
  padrão `7`): mesmo incremental, cada envio ao OneDrive leva horas, e o step
  prendia o fim de todo full-upgrade. Depois de um envio bem-sucedido, os runs
  seguintes registram `skip` com o motivo `cooldown: último envio há Nd` até a
  janela expirar. `0` volta a enviar em todo run. O carimbo fica em
  `~/.local/state/full-upgrade/timeshift-cloud-last-ok` (apague-o para forçar).
  Carimbo ausente, ilegível ou no futuro conta como "enviar".

### Corrigido

- **`Doctor: crashes recorrentes (coredump)` ignora binários de build do
  cargo**: um teste que panica ou segfaulta em `target/debug`/`target/release`
  é desenvolvimento normal, e o nome com hash do build virava um "programa" novo
  a cada rebuild. Esses crashes agora aparecem numa linha informativa, sem
  `todo`.

## [4.2.1] - 2026-11-19
### Corrigido

- **`Doctor: saúde do desktop` não deixa mais um coredump do `vulkaninfo` a
  cada run** (#209): com um `DISPLAY` que recusa conexão (sessão de agente,
  `sudo`, SSH com X forwarding quebrado), o `vulkaninfo --summary` 1.4.x
  segfaulta na limpeza da surface Xlib (KhronosGroup/Vulkan-Tools#1278), e o
  `Doctor: crashes recorrentes (coredump)` passava a acusar o próprio
  `vulkaninfo`. O FU agora roda o comando sem `DISPLAY`/`WAYLAND_DISPLAY` e com
  `timeout`. A linha `GPU Vulkan:` mostra o nome completo do dispositivo; antes
  mostrava só a primeira palavra (`Intel(R)`).
- **`Checar ESP-IDF (EIM)` fecha o `todo` depois do update** (#210): o EIM
  instala o patch novo ao lado do antigo, e o step media a versão antiga e
  ficava em `todo` para sempre. Agora conta só a maior versão instalada de cada
  série `vX.Y`. As anteriores aparecem numa linha informativa com o
  `eim remove`.
- **Remediação do ESP-IDF executável como escrita** (#210): o EIM é resolvido
  pelo `PATH` ou pelo `eimPath` do `eim_idf.json` (a GUI deixa o binário em
  `~/.espressif/eim_gui/eim`, fora do `PATH`). O comando sugerido usa esse
  caminho e inclui o `eim remove` da versão antiga.

## [4.2.0] - 2026-11-19
### Adicionado

- **Cinco steps para componentes que nenhum gerenciador atualiza:**
  - `Atualizar CLIProxyAPI` (`tools`): release do GitHub com `checksums.txt`
    obrigatório, troca atômica do symlink de versão, restart do serviço de
    usuário com rollback se ele não subir e poda de versões antigas
    (`CLIPROXYAPI_KEEP_VERSIONS`, `CLIPROXYAPI_RESTART_SERVICE`,
    `CLIPROXYAPI_SERVICE`, `CLIPROXYAPI_BIN`).
  - `Atualizar extensões do gh (GitHub CLI)` (`tools`): `gh extension upgrade
    --all`; repositório sumido vira `todo`.
  - `Atualizar assinaturas do ClamAV (freshclam)` (`security`): roda só quando
    nem `clamav-freshclam.service` nem `clamav-freshclam-once.timer` estão
    ativos; cool-down do CDN vira `warn`.
  - `Atualizar ferramentas mise` (`lang-other`): `mise upgrade` dentro do
    intervalo do config, a partir do `$HOME`, só quando `mise outdated` aponta
    versão nova.
  - `Atualizar plugins Zsh avulsos (git)` (`shell`): clones git carregados
    direto pelo `.zshrc` fora do Oh My Zsh (`ZSH_STANDALONE_PLUGIN_DIRS`), com a
    mesma política dos plugins customizados.
- `Doctor: apps manuais` reconhece o `cli-proxy-api` como coberto.
- **Mais vinte steps para componentes sem dono** (Série W, W8–W27):
  - `packages`: `Atualizar bases de arquivos (pacman -F e pkgfile)`.
  - `security`: templates do nuclei, Exploit-DB em clone git (`searchsploit
    -u`) e rkhunter (`--update` e `--propupd` depois do upgrade).
  - `lang-other`: juliaup/elan/coursier/SDKMAN!, Composer global e
    `Checar ESP-IDF (EIM)` (só leitura; patch novo na série vira `todo`).
  - `ai`: `Atualizar modelos do Ollama` (opt-in `OLLAMA_MODELS_UPDATE`).
  - `tools`: Proton-GE (`PROTON_GE_KEEP`, `PROTON_GE_DIR`), Spicetify, krew,
    plugins do Helm, AppImages com zsync (`APPIMAGE_DIRS`), Nerd Fonts
    (`NERD_FONTS_DIR`), `Checar plugins do KiCad (PCM)` (só leitura) e arkenfox.
  - `shell`: zinit/antidote/sheldon, tmux (tpm) e fish (fisher).
  - `editor`: parsers do nvim-treesitter.
- Helpers `_native_update` e `github_latest_release_tag` (regex de tag
  configurável) em `manual_apps.sh`.

### Corrigido

- **Fonte do PKGBUILD em 404 era baixada três vezes:** o paru repetia o build
  (com limpeza de cache entre as tentativas) para um arquivo que não existe.
  Agora o retry para no primeiro 404 e o motivo do `todo` diz que a fonte sumiu.
- **Uma falha AUR virava três "ações necessárias":** o pacote que falhou
  build/download no run (caso real: `stably-orca-bin` com a fonte em 404) saía
  como `todo` no step do sistema, de novo na verificação final ("rode paru
  -Syu", que falharia igual) e no autofix. Os dois últimos agora leem o sidecar
  `.aur-build-failed` e não repetem o item.

### Testes

- `tests/manual_steps_series_w.bats` (55) e `tests/series_w_candidates.bats`
  (47) cobrem os 25 steps novos com stubs de `curl`, `systemctl`, `gh`,
  `freshclam`, `mise`, tarballs e repositórios git descartáveis; todas as
  linhas novas medidas por xtrace. Suíte: 2408 testes.
- Regressões da dedupe do `todo` AUR (`tests/final_check_managers.bats`,
  `tests/autofix_final_pending.bats`) e do corte do retry em 404
  (`tests/pacman_update_cov.bats`).

### Documentação

- `docs/steps.md` e `docs/configuration.md` cobrem os steps e as chaves novas;
  `--help steps` lista as ferramentas novas por categoria; README ganhou o
  destaque do que nenhum gerenciador atualiza.
- `TO-DO.md`: Série W (run real de 2026-11-19 e 25 steps) e Série X, com 50
  processos recomendados a partir do estado real da máquina de referência
  (segurança, disco/btrfs/boot, caches, clones e apps).

## [4.1.0] - 2026-11-18
### Adicionado

- `FU_CONFIG_FILE`/`FU_CONFIG_DIR` no ambiente escolhem outro arquivo de config.

### Corrigido

- **Servers MCP fixados nunca eram comparados com a última release:** o plano
  de cada server era lido com `IFS=$'\t'`, e tab é espaço em branco para o
  IFS: campos vazios no meio colapsam. Um server npx fixado (sem nome de
  distribuição) tinha o pin lido como distribuição, e o `@playwright/mcp`
  fixado passava calado.
- **Resumo listava todo pacote como removido:** `pkg_diff` usava `FNR == NR`
  no awk, que também vale no segundo arquivo quando o primeiro está vazio. O
  mesmo idioma afetava `gem_user_updatable` (sem gems do sistema, nenhuma gem
  do usuário era atualizada), o Doctor de gems e o merge de `.pacnew` sobre um
  arquivo vazio. Todos passam a marcar o segundo arquivo com uma atribuição
  na lista de argumentos (`segundo=1`).
- **Ctrl-C no `--config-tui` às vezes só voltava ao menu:** digitado entre duas
  leituras, ele chega como byte em raw mode. Agora restaura o terminal e sai
  com 130, como o SIGINT.
- **Kernel desatualizado não era detectado pelo needrestart:** o modo batch
  imprime `NEEDRESTART-KSTA: 3`, e o parser procurava `=`.
- O backend yad (X11) do tray usava "1 avisos e pendências".
- **IgnorePkg sem `pacman-conf`:** a lista de pacotes segurados devia cair no
  parse do `pacman.conf` e não caía.
- **Commits do projeto saíam como "Test <test@test.com>" e sem assinatura:** um
  teste de set/2026 gravou identidade e `commit.gpgsign=false` no `.git/config`
  do repositório (o `GIT_DIR` do hook pre-push vazava para os testes). A
  configuração foi limpa e `tests/repo_hygiene.bats` impede a volta.

### Testes

- Cobertura de 57% para 100%: testes novos para os Doctors de sistema, disco,
  SMART, boot, Python, JavaScript e pacman; update do pacman/AUR, npm, pnpm,
  corepack, Snap, Neovim, Oh My Zsh, Yazi, Arduino, Android CLI, firmware,
  bootctl, pip e gems; auto-update do full-upgrade; binários verificados (gk,
  RTK, Snyk, ZAP); snapshots, mirrors e `.pacnew`; Antigravity e Burp; telas do
  TUI e `--config`. `tests/stub_helper.bash` isola o PATH, então nenhum teste
  chega a um gerenciador de pacotes real.
- awk e Python embutidos saem da medição do kcov (marcadores
  `# kcov-excl-start`/`# kcov-excl-stop`): o kcov não os instrumenta e os
  contava como linhas nunca executadas.
- Prompts `[s/N]` e o `--config-tui` rodam num pseudo-terminal
  (`pty_call`, `tests/pty_run.py`, `tests/tui_pty.py`).
- O kcov é compilado com `scripts/kcov-bash-quote-state.patch`: um `'` sem par
  numa linha do xtrace fazia o kcov ignorar todo o trace seguinte, de todos os
  processos, e a cobertura mudava com a ordem dos testes.
- Testes herméticos: config, token do GitHub, `/usr/bin/full-upgrade` e
  `/usr/local/bin` apontam para caminhos descartáveis (`FU_CONFIG_FILE`,
  `GITHUB_TOKEN_FILE`, `FULL_UPGRADE_SYSTEM_BIN`, `REPAIR_LOCAL_BIN_DIR`). Antes
  o resultado dependia da máquina: o config real era carregado e alguns testes
  só rodavam onde o pacote estava instalado.
- Testes isolados do HOME real: os diretórios XDG da sessão são removidos, o
  `pty_call` recoloca o PATH isolado (um teste rodava o `cargo install-update`
  da máquina) e `PACMAN_CONF_FILE` aponta para um arquivo descartável.
- Os drivers de PTY esperam a tela ficar quieta e o processo ser colhido, em
  vez de pausas fixas: sob `bats --jobs` o driver matava um TUI que já tinha
  saído certo.

## [4.0.0] - 2026-11-17
### Destaques

- Documentação reorganizada: README enxuto e referência técnica em `docs/`.
- Systray redesenhado a partir do menu real do DMS: estado legível, versões
  completas, cabeçalho estável e plurais corretos.
- Relatórios, histórico e TUI depuráveis: escopo e argumentos de cada run,
  colunas alinhadas, motivo dos steps pulados.
- CI verde, cobertura real de volta (57%) e proveniência Sigstore anexada às
  releases.
- Plugins do Claude Code de 4–7 min para ~30 s; Doctor do Flatpak de 60 s
  (timeout) para 1 s.

### Documentação

- O README virou uma página de apresentação enxuta (o que é, destaques,
  instalação, uso essencial e índice). A referência técnica foi para `docs/`,
  um tema por arquivo: instalação, uso, steps e cobertura, doctor,
  configuração (todas as chaves, agrupadas), systray, logs e relatórios,
  salvaguardas, arquitetura, desenvolvimento e solução de problemas. O pacote
  AUR instala `docs/` em `/usr/share/doc/full-upgrade/docs/`.

### Corrigido

- **"Limpar symlinks quebrados (~/.local/bin)" nunca removeu nada:** o `find`
  usava `! -e`, um predicado que não existe. O find abortava com "predicado
  inválido", o erro ia para `/dev/null` e o step relatava "Sem symlinks
  quebrados" em todo run (o `~/.local/bin/cr` ficou quebrado por seis meses).
  Agora usa `-xtype l`.
- **Ferramenta uv presa por restrição do receipt passava como ok:** o `uv tool
  upgrade` respeita as restrições gravadas no `uv-receipt.toml` (um `--with
  "mcp<2"`, por exemplo) e sai 0 sem atualizar. O headroom ficou na 0.42.0 com
  a 0.44.0 publicada. O step compara cada ferramenta com restrição com a última
  versão do PyPI e vira todo com o comando de reinstalação;
  `FULL_UPGRADE_UV_TOOL_HOLD_IGNORE` silencia um pin intencional.
- **mimo dado como "não instalado" com o binário presente:** o instalador põe o
  `mimo` em `~/.mimocode/bin`, fora do PATH. `MIMO_BIN` é autodetectado.
- **`Doctor: apps manuais` deixava programas de fora e acusava o que já tinha
  step:** passa a seguir symlinks (gdu baixado à mão, herdr-app), varrer
  `~/.local/opt` (Tor Browser, handy, recordly) e reconhecer os scripts do
  `pip --user` pelo `RECORD` (o ruff aparecia como candidato).
- **`--history` desalinhado:** o `printf` do Bash conta bytes, então `VERSÃO`
  e `DURAÇÃO` deslocavam as colunas do cabeçalho. A tabela agora alinha por
  caractere.
- **Tray: rate limit do GitHub na consulta Artcraft congelava o menu:** a
  verificação inteira falhava ("Verificação incompleta") e as contagens de
  repo/AUR/Flatpak/Doctor paravam. A fonte Artcraft agora vira indisponível e
  mantém a contagem anterior. A lista Artcraft também sumia do menu ao fim de
  cada run (o estado `cached` não lia `artcraft_updates` como lista).
- **Doctor tratava scope de `systemd-run` como unit quebrada:** um
  `t3code-claude-*.scope` encerrado por timeout virava todo. Todo `*.scope` é
  transitório; o Doctor o trata como informativo e o reparo de scopes limpa
  qualquer um, não só `app-*.scope`.
- **`Doctor: Flatpak repair dry-run` estourava o limite de 60s** com runtimes
  do Flathub instalados no usuário (o repair confere cada objeto, 40–70s).
  Agora roda com prioridade de I/O ociosa, limite de 180s, e só repete a
  verificação completa quando os refs mudaram ou a última verificação limpa
  tem mais de `FLATPAK_REPAIR_MAX_AGE_DAYS` (7) dias.
- **Tray (menu do DMS):** o cabeçalho mostrava um estado velho e cortado
  ("full-upgrade: …2 atualizações" com o sistema já atualizado), a linha de
  estado e os nomes de pacote saíam esmaecidos (itens desabilitados), a versão
  nova de pacotes `-git` sumia na reticência e "Resumo da execução" era um
  submenu de uma linha. Agora: título fixo, estado e pacotes legíveis,
  versões longas em duas linhas, "Verificado" e "Último run" no topo,
  reinicialização pendente com ícone próprio e linhas de até 28 caracteres.
  Notificações com plural correto ("1 item precisa de revisão").
- **Coverage do Codecov caiu de 52% para 27%:** o kcov v43 perde os traces
  com o bash 5.3 do runner `ubuntu-26.04`. O CI compila o kcov num commit do
  master com as correções do motor de bash (57,9% medido localmente).
- **CI vermelho na `main`:** um teste de `Doctor: apps manuais` lia o `/opt`
  real do host, que no runner tem dezenas de diretórios e escondia o
  candidato esperado (`MANUAL_APPS_OPT_DIR` isola o teste). O Semgrep barrava
  um `local IFS` em `update_claude_plugins`.
- **TUI de configuração:** valor truncado colava na descrição, o rótulo do
  menu colava na dica em terminais estreitos, o rodapé cortava um atalho no
  meio e o caminho do config quebrava a linha. Caminhos aparecem com `~`.

### Adicionado

- Steps para programas com instalador próprio, que nenhum gerenciador
  atualizava: "Atualizar vite-plus (vp)" (`vp upgrade`), "Atualizar Herdr
  (core e app)" (manifest de releases.herdr.dev; o app é trocado com sha256
  conferido), "Atualizar qodo", "Atualizar ori (OpenRouter)" e "Atualizar spawn
  (OpenRouter)". Cada um só aplica quando há versão nova.
- "Doctor: pacotes locais fora do AUR": pacote estrangeiro que o AUR não
  conhece veio de PKGBUILD local e nunca atualiza. O doctor consulta o AUR de
  uma vez e compara cada um com o último release do GitHub do campo URL; todo
  quando há versão nova.

### Melhorado

- Histórico e relatórios distinguem runs parciais: o `run_start` grava o
  escopo (`completo`, `doctor`, `filtrado`, `resume`, `dry-run`…) e os
  argumentos. O `--history` ganha a coluna ESCOPO e não compara a duração de
  runs de escopos diferentes; o `--report` mostra escopo, comando, reboot
  recomendado, os 3 steps mais lentos e o caminho do JSONL.
- O resumo do terminal mostra o motivo de cada step pulado.
- Releases anexam o bundle Sigstore da proveniência
  (`full-upgrade-standalone.sh.sigstore.json`), verificável com
  `gh attestation verify --bundle` (sobe o Signed-Releases do Scorecard).
- Run ~3 min mais rápido sem novidades:
  - Ferramentas Go: só reinstala quando `go list -m mod@latest` ou a toolchain
    mudaram (antes, `go install` nas 9 ferramentas em todo run).
  - Imagens Docker: pulls em paralelo (`DOCKER_PULL_JOBS`, padrão 4).
  - Plugins do Claude Code: pré-filtro pelo clone do marketplace; a CLI só é
    chamada nos plugins cuja versão ou sha mudou (`CLAUDE_PLUGIN_PREFILTER=0`
    desliga).
  - Agent skills: o skills CLI só roda quando alguma fonte git ganhou commit
    (`git ls-remote`) ou o lock mudou.
- "Atualizar Kimi CLI" não reinstala o pacote npm de um prefixo que "Atualizar
  npm global secundário" já cobre.
- "Atualizar cloudflared" diz no log de quem é a cópia atualizada (a do 9router
  fica fora do PATH).

## [3.55.0] - 2026-11-17
### Corrigido

- **Plugins do Claude Code levavam 4–7 min e já estouraram o limite de 600s:**
  toda chamada do CLI (`claude plugin update`, `plugin list`, `marketplace
  update` e `claude update`) disparava os hooks de sessão do usuário. Medido
  num run real: ~11s por plugin, dos quais ~9s eram de um hook de SessionEnd
  (sync de dotfiles e export de memória), que ainda fazia um `git push` por
  chamada. O full-upgrade agora chama o CLI com `disableAllHooks`; cada
  verificação cai para ~2,4s. Cada plugin tem limite de 90s, e os que não
  couberem no limite do step ficam para o próximo run (warn com os nomes), em
  vez de o step inteiro estourar. Plugin sem resposta JSON aparece como falha
  nomeada.

- **npm/npx/corepack em uso nunca eram atualizados com nvm + `prefix` no
  `~/.npmrc`:** "Atualizar npm (self)" e "Atualizar corepack" instalam no
  prefixo do `~/.npmrc` (`~/.npm-global`), mas o `bin` do nvm vem antes no
  PATH, então o npm/npx/corepack realmente executados (os que vêm com o Node)
  ficavam velhos para sempre, com o step em ok. "Atualizar npm global
  secundário" agora também cobre o prefixo do Node ativo (alias `default` do
  nvm), e avisa pacote instalado nos dois prefixos (só a cópia do primeiro no
  PATH roda). A verificação final de gerenciadores confere os dois prefixos.
- **Rodar a suíte Bats rebaixava o pnpm da máquina:** um teste de
  `update_pnpm_self` não stubava o `corepack` e executava o
  `corepack install -g pnpm@11.12.0` real, reescrevendo o `lastKnownGood.json`.
  Cada preflight/pre-push voltava o pnpm default para 11.12.0, e o run seguinte
  o atualizava de novo.

### Adicionado

- Step "Atualizar Node.js (nvm)": atualiza o nvm (tag de release) e o Node.js
  do alias `default` para a última versão da mesma major, reinstalando no Node
  novo os pacotes globais que estavam no prefixo do antigo. Troca de major
  (nova LTS) é só anunciada, porque exige recompilar módulos nativos.
- `FULL_UPGRADE_DISABLED_INTEGRATIONS` aceita `cua-driver`: o step "Atualizar
  cua-driver" vira skip mesmo que o binário volte a aparecer no PATH.

## [3.54.2] - 2026-11-17
### Manutenção

- CI: todos os jobs rodam no runner `ubuntu-26.04` (antes `ubuntu-latest`,
  ainda 24.04, e `ubuntu-24.04` fixo no Lint & Test).
- CI: `github/codeql-action` v4.39.3 e `softprops/action-gh-release` v3.0.4
  (consolida o PR #206 do Dependabot).
- CI: Semgrep 1.185.0, com o lock hash-pinned regenerado no latest compatível
  (pydantic 2.14.3, pip 26.3, python-multipart 0.0.34, sse-starlette 3.7.0,
  entre outros). Os overrides de `mcp` 1.30.0 e `opentelemetry-*` 1.45.2
  continuam necessários: o Semgrep 1.185.0 ainda fixa `mcp==1.29.0` e
  `opentelemetry~=1.37.0`. O `pip-audit --strict` não acha CVE no lock.

## [3.54.1] - 2026-11-16
### Corrigido

- **Um soluço de DNS derrubava todos os steps de rede seguintes:** com o
  veredito "sem rede" em cache por 10s, os steps que fechavam em menos de 1s
  viravam warn sem testar a rede de novo. Num run real, o `systemd-resolved`
  ficou saturado por segundos e 11 steps de linguagens foram pulados com a
  rede já de volta. O cache agora dispensa só a espera: cada step ainda sonda
  uma vez (no máximo `NETWORK_GATE_PROBE_TIMEOUT_S`) e roda se a rede voltou.
- **Motivo "aguardou 20s" em step que não esperou:** o contador da espera não
  era zerado e o step barrado pelo cache herdava o valor do anterior. Agora o
  motivo diz que a espera já foi feita num step anterior.
- **Fallback do skills CLI nunca rodava:** com `AGENT_SKILLS_TIMEOUT_S=300` e o
  limite de 360s do catálogo, a repetição com a última versão boa era morta no
  meio. Cada tentativa agora fica limitada ao que sobra do limite do step
  (novo `step_time_left`), não repete com menos de 30s, e o limite do catálogo
  passou para 660s.
- **Versão do skills CLI marcada como lenta por máquina sobrecarregada:** a
  versão nova só é registrada como lenta se a anterior couber no orçamento. Se
  as duas estouram, a lentidão é da máquina ou da rede e nada é marcado.

## [3.54.0] - 2026-11-11
### Alterado

- **Artcraft guarda só a versão em uso:** cada update deixava a release
  anterior, com pacote e clone, em `releases/`; com sete apps e releases
  frequentes, a suíte passou de 30 GB. Depois dos updates, o step apaga as
  releases e pacotes que não são o alvo de `current`, os tarballs da instalação
  original e os backups dessas versões, e informa o espaço liberado. Só apaga o
  que tem o nome e o layout de um pacote do próprio app
  (`<app>-X.Y.Z-linux-<arch>/bin/<app>`); outros arquivos da pasta ficam. O
  clone original na raiz do app e clones de release com alterações locais,
  inclusive arquivos ignorados pelo `.gitignore`, ficam, com aviso. A poda
  também roda quando o update de um app falha, sempre mantendo a versão em uso.
  `previous_package` sai dos inventários, porque a versão anterior não existe
  mais. `check` e `doctor` continuam só de leitura.

### Corrigido

- **Artcraft recusava todo update com `ARTCRAFT_DIR` atrás de symlink:** o
  binário extraído era resolvido e comparado com a pasta temporária sem
  resolver, e o pacote caía como "fora do pacote". O step passa a usar o
  caminho canônico da pasta.

## [3.53.0] - 2026-11-11
### Adicionado

- **Hub MCP do claude-env sincronizado a cada run:** updates de CLIs de IA,
  `headroom init` e `tokensave install` reescrevem as configs MCP dos
  harnesses e as desalinhavam do hub único (`~/claude-env/mcp/servers.json`).
  O novo step `Sincronizar hub MCP (claude-env)` roda `scripts/mcp_render.py`
  depois de todos os updates de IA e antes do autofix e do Doctor de MCP. A
  renderização é idempotente, faz backup e grava só referências `${VAR}`,
  nunca segredos. Knobs: `MCP_HUB_RENDER` (padrão `1`) e `CLAUDE_ENV_DIR`
  (padrão `~/claude-env`).
- **Doctor aponta drift do hub:** `mcp_render.py --check` entra no Doctor de
  IA, e `GITHUB_PERSONAL_ACCESS_TOKEN` passa a vir do `gh auth token`.

### Removido

- **Hub legado `~/.config/mcp-central`:** referências e o fallback de token
  do z.ai saíram do planner de updates MCP e do Doctor.

## [3.52.0] - 2026-11-05
### Corrigido

- **Docker falhava em builds locais:** imagens `local/*` (e `localhost/*`)
  recebem digest do image store containerd e eram tratadas como remotas; o
  pull recusado pelo registry derrubava o step como `fail` em todo run. Esses
  namespaces agora contam como build local, e `pull access denied ...
  repository does not exist` é ignorado com registro no log. `httpd` entrou na
  lista de imagens oficiais (antes nunca era atualizada).
- **ZAP reportava OK sem falar com o Marketplace:** `Check for updates call
  failed` sai com rc 0 e passava despercebido. Agora vira `warn`. Causa real:
  o IPv4 do provedor não alcançava `cfu.zaproxy.org`, e o Java tenta IPv4
  primeiro; com rota IPv6 o step passa `-Djava.net.preferIPv6Addresses=true`.
- **Instaladores baixados iam inteiros para o log:** o script do Ollama era
  gravado no log a cada run e o stderr do `curl` se misturava ao conteúdo
  executado por `sh`. Novo `fetch_network_text` separa corpo, stderr e log
  (Ollama, kilo, Antigravity); timeouts do curl viram `warn`.
- **Journal abria `warn` com ruído conhecido:** `dbus-broker` repetindo
  `Ignoring duplicate name` (dois pacotes declarando o mesmo nome D-Bus) e o
  `steam-remote` antes do cliente Steam subir agora são ruído filtrado. O
  `warn` passa a listar as assinaturas que surgiram durante o run.
- **Módulos `lib/steps/doctor/*.sh` fora do lint:** preflight, CI e release
  não passavam `bash -n`/ShellCheck nesses arquivos; um SC1011 em
  `service_is_bus_activated` ficou escondido. Escopo corrigido.
- **Testes de instaladores podiam baixar de verdade:** `curl` é bloqueado nos
  testes de Ollama/opencode/kilo; um mock esquecido não executa mais um
  instalador real.


## [3.51.0] - 2026-11-02
### Adicionado

- **API do GitHub autenticada:** a API anônima limita a 60 requisições/hora
  por IP, e num run completo o limite esgotava: ZAP, Artcraft, jcode, Bun,
  Hermes e TokenSave caíam em HTTP 403. O full-upgrade agora consulta a API
  com token de `GITHUB_TOKEN`/`GH_TOKEN`, do arquivo dedicado
  `~/.config/full-upgrade/github-token` (`GITHUB_TOKEN_FILE`, exige modo
  `600`) ou do `gh auth token`. O token vai ao `curl` por stdin, nunca em
  argv. Aos updaters de terceiros (Bun, Hermes, skills CLI) só vai o token
  dedicado; o do `gh`, de escopos amplos, exige
  `GITHUB_UPDATER_TOKEN_FROM_GH=1`. `--config` mostra só se o token está
  presente.
- **Recriação de containers Compose com imagem antiga:** com
  `AUTO_RECREATE_STALE_CONTAINERS=1`, os serviços que seguem rodando com a
  imagem anterior após o pull são recriados com `docker compose ... up -d
  --no-deps --force-recreate`, a partir dos rótulos do container (volumes e
  configuração preservados), e a imagem é reverificada.
- **`AI_PLUGIN_BLOCKLIST`:** plugins ou marketplaces listados são
  desinstalados do Codex e do Claude Code antes de os steps renovarem os
  marketplaces. Desligar a skill por caminho no `config.toml` do Codex não
  bastava: o caminho inclui a versão, e o upgrade seguinte instalava a nova
  num caminho que a regra não cobria. O plugin voltava a carregar.

### Corrigido

- **Agent skills estourava o timeout:** o `skills` 1.7.5 varre os diretórios
  dos agentes de forma quadrática (5s na 1.7.4 contra 71s na 1.7.5). O step
  agora tem orçamento próprio (`AGENT_SKILLS_TIMEOUT_S`, 60s); a versão que o
  excede é marcada como lenta e o step repete com a última versão boa. Uma
  versão nova do upstream volta a ser testada sozinha.
- **Bun, Hermes e TokenSave rodavam o updater sem necessidade:** a última
  release é consultada antes pela API autenticada; 403 vira `warn` com
  motivo legível.
- **Release publicada sem o binário virava `warn`:** um asset que ainda
  responde 404 (ex.: release do trufflehog sem anexos) mantém a versão atual.
- **Merge de `.pacnew` ativava opção comentada pelo usuário:** o paru 2.2
  traz `Devel` ativo; o merge seguro agora preserva o comentário da config
  atual, e o Doctor deixa de acusar o `paru.conf.pacnew` a cada run.
- **Pacote npm global publicado durante o run virava TODO:** a
  autorremediação final agora o atualiza.
- **Metadados do Docker com campo vazio caíam na coluna errada:** o separador
  passou de tab para `\x1f`.
- **ZAP:** todo caminho de `warn` agora registra o motivo.
- **Plugins DMS pulados no Dux Shell 2.0:** o shell moveu
  `~/.config/DankMaterialShell` para `~/.config/dms` e deixa o caminho antigo
  só como symlink de compatibilidade. Sem o link, `DMS_PLUGINS_DIR` apontava
  para um diretório inexistente. O default agora é `~/.config/dms/plugins`,
  com o legado só quando o novo não existe; o healthcheck reconhece o
  processo `dms`.

## [3.50.2] - 2026-10-27
### Corrigido

- **Applet mostrava como pendentes os pacotes que o run acabou de
  instalar:** ao soltar o lock, o run publica o estado do tray sem consultar
  a rede (`tray_check_now cached`), mas reaproveitava as listas de
  atualizações de antes do run. Num run real, `libraw` e `ioruba-desktop-bin`
  seguiram no menu como "1 oficial, 1 AUR" depois de instalados, até o
  próximo probe (até 30 min). A publicação agora descarta, sem rede, os itens
  repo/AUR cuja versão instalada (`pacman -Q` + `vercmp`) já alcançou a
  versão alvo.


## [3.50.1] - 2026-10-26
### Corrigido

- **Applet mostrava os ícones antigos após migrar do `install.sh` para o
  AUR:** a resolução procurava `~/.local/share/icons/hicolor` antes de
  `/usr/share/icons/hicolor`. Quem já tinha instalado via `install.sh` ficava
  com SVGs órfãos ali, e eles venciam os do pacote. O painel mostrava o
  ícone colorido da versão anterior, que não pode ser tingido, ao lado dos
  ícones novos do menu. O diretório do pacote agora vem antes das cópias do
  usuário; uma instalação via `install.sh` continua resolvendo antes, pelo
  próprio `icons/`.

## [3.50.0] - 2026-10-26
### Corrigido

- **Applet (systray):**
  - `--tray --enable` gravava `ExecStart=full-upgrade --tray` com o nome sem
    caminho. O systemd resolve esse nome por um PATH fixo, sem `~/.local/bin`,
    e a unit de quem instalou via `install.sh` não subia. A unit agora usa o
    caminho absoluto, e `Reparar unit stale do full-upgrade tray` corrige
    units antigas com o nome puro.
  - "Verificado há…" e "Última execução: há…" ficavam congelados até o
    próximo probe (até 30 min mostrando "agora"). Agora atualizam a cada
    minuto, no lugar, sem recriar o menu.
  - O menu anterior era destruído logo após o `set_menu`, enquanto o
    serializer dbusmenu ainda o usava (`Gtk-CRITICAL ...
    gtk_widget_get_scale_factor` no journal). Agora fica referenciado.
  - Na inicialização, ícone, badge e tooltip saíam genéricos até o primeiro
    probe terminar. Agora usam o estado em cache.
  - "Último log" abre o log do run resumido no menu, não `latest.log`, que
    pode ser um dry-run mais novo.
  - Notificações do modo AppIndicator passam a levar o ícone do estado.
  - Um run iniciado no instante exato em que o tray testava o lock desistia
    como "outra instância em execução". `acquire_run_lock` agora espera até 2s.
- **Applet (aparência):** cabeçalho com plural correto em todos os estados
  ("1 item para revisar"), com o ícone do estado ao lado. Tooltip e
  notificações usam plurais reais ("1 pendência · 1 atualização") em vez de
  "pendência(s)". Pacotes
  aparecem como nome e "versão → versão" em linhas próprias. Cada pendência
  mostra o nome do step e o motivo recuado abaixo. O resumo lista só as fontes
  com atualização ("Atualizações: 1 AUR").

- **Timeout do upgrade do sistema deixava o pacman travado:** o step matava o
  pacman no meio do download e o `db.lck` ficava para trás, derrubando
  `Remover pacotes órfãos` com `unable to lock database`. `run_step` agora
  libera o lock stale (só sem gerenciador de pacotes rodando, via `sudo -n`)
  após o timeout de qualquer step com tag `pacman`, e a remoção de órfãos vira
  `warn` com a base bloqueada. O limite de `Atualizar pacotes do sistema e AUR`
  subiu de 600s para 1800s, porque downloads grandes (blender/usd) passavam de
  10 minutos.
- **Saída do paru ao vivo:** o upgrade via paru capturava tudo antes de
  imprimir, deixando o terminal mudo durante o step inteiro.
- `Atualizar mimo (MiMo Code)`: limite de 180s para 600s; o binário (~135 MB)
  vem de um CDN lento e o upgrade estourava o timeout.
- `Reiniciar serviços com libs antigas`: a falha ao reiniciar uma unit agora
  aparece no resumo com o nome da unit e a remediação. Services ativados só
  por D-Bus (estáticos, `Type=dbus` com `BusName`, como o `geoclue`) são
  parados em vez de reiniciados: o restart explícito esperava 90s e falhava,
  e a próxima chamada D-Bus já os reativa com as bibliotecas novas.
- `Atualizar imagens Docker`: containers de Compose com imagem antiga recebem
  o comando exato de recriação por projeto
  (`docker compose --project-directory <dir> up -d --no-deps --force-recreate <serviços>`).
  O `up -d` simples não recriava um container após o repull da mesma tag.
- **Plugins DMS em desenvolvimento não são mais realinhados:** com
  divergência, a recuperação fazia stash + `reset --hard` para o upstream
  mesmo num clone com trabalho em andamento. Num caso real, isso moveu uma
  branch de feature para `origin/main` e tirou 11 arquivos editados da árvore
  no meio da sessão. `git_recover_plugin_repo` agora recusa e não altera nada
  quando há arquivos rastreados modificados ou commits que não estão em nenhum
  remote (novo status `local`). O step vira `todo` com o comando para
  atualizar à mão. Arquivos só não rastreados continuam preservados via stash.
- `Atualizar plugins DankMaterialShell`: não diz mais "todos já atualizados"
  quando algum plugin ficou pendente.
- Wireshark, Orca IDE e Antigravity: as linhas de detalhe usavam 1 espaço de
  indentação, e a saída do helper AUR do Antigravity saía na coluna 0.
  `tests/shell_hygiene.bats` agora barra a indentação de 1 espaço.

### Alterado

- **Identidade visual do applet:** os ícones do painel, do menu e do
  aplicativo foram trocados por glifos monocromáticos do Material Symbols
  Rounded. É a mesma fonte e o mesmo eixo (FILL 0, wght 400, opsz 24) do
  `DankIcon` do DankMaterialShell e dos plugins DMS. Os estados formam uma
  família em torno do pacote: `deployed_code` no `idle`, com seta em
  `updates`, relógio em `running` e alerta em `attention`; `error` usa o
  glifo `error`. Os itens do menu deixam de depender do tema de ícones, que
  cada host resolvia de um jeito (alguns ficavam sem ícone). Agora vão como
  pixbuf (`icon-data` no dbusmenu), com o mesmo estilo em qualquer barra SNI.
  A cor acompanha o texto do tema GTK (no DMS, a cor gerada pelo matugen) e
  pode ser fixada com `TRAY_ICON_COLOR=#rrggbb`. Os SVGs são gerados por
  `scripts/gen-icons.py` a partir da fonte variável.
- `Atualizar agent skills (skills CLI)`: o step não cita mais skills
  específicas no log, no catálogo nem no README. Ele trabalha com o que a
  máquina tiver instalado, detecta o lock global do skills CLI
  (`$XDG_STATE_HOME/skills/.skill-lock.json`) além de `~/.agents/skills` e
  informa quantas skills estão rastreadas.

### Manutenção

- Documentação alinhada ao estado atual: o README descreve o menu real do
  applet (submenus por fonte, Resumo da execução, Logs e relatórios) e corrige
  os atalhos do AppIndicator (o clique abre o menu; só o backend yad roda o
  `full-upgrade` no clique esquerdo). O CLAUDE.md documenta o pipeline de
  ícones, e o TO-DO registra o estado da v3.50.0 e o achado P11 (rate limit
  do GitHub na consulta Artcraft abortando a verificação do tray).
- CI: `github/codeql-action` v4.39.1 e Semgrep 1.182.1. O override de `mcp`
  volta a `1.30.0` (último 1.x): o bump do Dependabot para 2.3.0 quebra o import
  `mcp.server.fastmcp` do Semgrep. O Dependabot passa a ignorar majors de `mcp`.
- CI: o lock do Semgrep foi atualizado para o latest compatível. `filelock`
  4.2.4 corrige três CVEs. Ganha também um override documentado da família
  `opentelemetry-*` para 1.45.1/0.66b1, que corrige a CVE-2026-114603 do pin
  upstream `~=1.37.0`. O job agora valida o import da telemetria do Semgrep
  com essa família. O `pip-audit --strict`, que barrava o job no `main`,
  passa limpo.
- `.gitignore`: volta a versionar `.claude/agents`, `.claude/commands` e
  `.claude/skills` (a regra `.claude/` inteira contradizia o comentário),
  ignora backups de `settings.local.json` e `__pycache__/`, e para de
  versionar o lock vazio `.claude/.headroom_wrap_settings.lock`.

## [3.49.1] - 2026-10-18
### Corrigido

- Backup remoto Timeshift: descobre e valida snapshots com o mesmo privilégio
  do leitor Restic. Snapshots root:root 0700, inclusive criados sob umask 077,
  não são confundidos com snapshots inexistentes. Nenhuma permissão é aberta.
  Listagem parcial com erro é recusada e @/@home continuam obrigatórios.

## [3.49.0] - 2026-10-18
### Adicionado

- Btrfs: reconhecimento opcional e explícito do histórico via fingerprint de
  UUID e contadores completos por device. Não zera estatísticas; mudanças de
  qualquer contador ou UUID voltam a alertar. Scrub e falhas de consulta seguem
  auditados, com nota operacional mesmo quando o baseline é reconhecido.

### Corrigido

- CI: Semgrep 1.181.0 com SDK MCP 1.30.0 corrige CVE-2026-59951.
  Override temporário e documentado do pin upstream, lock com hashes, teste
  de compatibilidade do servidor MCP e auditoria estrita sem exceções de CVE.
- Backup remoto Timeshift: orçamento finito de 48 horas no catálogo, evitando
  interromper réplicas longas após apenas quatro horas.
- Kimchi: em HTTP 403 do updater, consulta a versão diretamente pela API via
  gh, sem copiar credenciais ao Kimchi. Só confirma sucesso quando a versão
  instalada está atual; release nova ou consulta inconclusiva continua WARN.
  Falhas de verificação/instalação passam a informar motivo no resumo.
- Rust: `rustup check` com rc=100 e atualização reconhecida executa o update,
  preservando erros de consulta e de instalação.
- Docker: falha transitória de pull mantém WARN, com motivo acionável; falhas
  definitivas não são mascaradas por outros resultados.
- Docker: consulta containers por inspect, compara IDs completos e sinaliza a
  necessidade de recriação (restart não troca imagem), sem ignorar erros de consulta.
- Docker: inclui Caddy/Arch Linux no inventário remoto e distingue digests de
  builds locais do image store containerd, incluindo imagens geradas por Compose.
  Inventário ilegível não vira OK e containers locais continuam auditados mesmo
  quando não há nenhuma imagem remota para puxar.

## [3.48.15] - 2026-10-13
### Corrigido

- Btrfs: reconhece o resumo saudável `no errors found` e a data de um scrub
  retomado (`Scrub resumed`), observados na validação real desta máquina.
- Regressão de mirrors cobre o ciclo completo backup, falha e rollback,
  verificando conteúdo e idade real dos arquivos restaurados.

## [3.48.14] - 2026-10-13
### Corrigido

- Artcraft: respostas MCP até 1 MiB, cobrindo o catálogo grande do PDFCraft;
  stdout/stderr persistidos também em modo quiet, com rollback preservado.
- Btrfs: doctor avalia erros e conclusão do scrub, além da idade; consulta
  indisponível ou scrub incompleto não vira sucesso nem novo scrub automático.
- Mirrors: backup e restauração preservam a data original; reflector tem limite
  interno para permitir rollback antes do timeout da etapa.
- Hermes: falhas de build TypeScript e carregamento de provider não viram OK
  só porque a CLI retornou zero; timeout MCP não prova configuração inválida.
- Keyring: lock do pacman é identificado sem removê-lo nem tentar fallback de rede.

## [3.48.13] - 2026-10-09
### Adicionado

- Integração da suíte Artcraft: atualização de releases estáveis com SHA-256,
  teste MCP e rollback por app; clones originais preservados, integração desktop
  e MIME, doctor local, filtros/modos, configuração/TUI, inventário e bandeja.

## [3.48.12] - 2026-10-08
### Segurança

- **Lock do Semgrep para 1.180.0 (pyjwt 2.15.1) e auditoria sem exceção de
  PyJWT.** Os 13 alertas abertos do Dependabot vinham do `pyjwt==2.10.3` que o
  lock fixava; o bump usa hashes oficiais do PyPI e mantém o diff mínimo (só o
  pin do semgrep e do pyjwt). O passo "Audit locked Python dependencies" filtrava
  `pyjwt` de fora do JSON do `pip-audit`, mascarando CVEs do pacote que o
  Dependabot denunciava — o filtro saiu, o passo voltou a ser estrito (`--strict`
  com falha em qualquer CVE ou erro do auditor) e os alertas fecharam ao o
  Dependabot reavaliar o lock.
- **`mcp_pin_outdated` não baixa mais o JSON do registry em pipe direto para o
  intérprete.** `curl ... | python3 -c ...` é o padrão que o heurístico
  `downloadThenRun` do OpenSSF Scorecard marca em `Pinned-Dependencies`; o
  download agora vai para uma variável local antes do parse, com o mesmo
  resultado e um comentário explicando a restrição do scorecard.

## [3.48.11] - 2026-10-08
### Corrigido

- **Codex:** `Limpar temp dirs de plugins do Codex` agora cobre também os stagings `marketplace-upgrade-*` em `~/.codex/.tmp/marketplaces/.staging` e `marketplace-plugin-source-*` em `~/.codex/plugins/.marketplace-plugin-source-staging` — é neles que está o volume real do vazamento (cada staging é um clone completo do marketplace; observado: 587 stagings / ~23 GiB, enquanto os `git-*` somavam só ~33 MB em shells quase vazios).

## [3.48.10] - 2026-10-08
### Adicionado

- **Codex:** novo step `Limpar temp dirs de plugins do Codex` (cleanup, sem sudo) remove os clones bare `git-*` que o CLI do Codex vaza em `~/.codex/.tmp` a cada refresh de marketplace de plugins — acumulam sem limite (observado: ~9,5 mil dirs / 23 GiB). Só entram dirs mais antigos que `CODEX_TMP_KEEP_DAYS` (default `1`, 0/inválido = 1), preservando um refresh em andamento; falha de remoção vira `warn`, nunca `fail`.

## [3.48.9] - 2026-10-05
### Corrigido

- **Build/Hermes:** o `build.sh` removia toda linha `#!/usr/bin/env bash` dos módulos inlinados, inclusive o shebang do wrapper Git que o step do Hermes gera por heredoc. No pacote instalado o Python do Hermes recusava executá-lo (`Exec format error`): o stderr completo do fetch nunca era capturado e a migração de plugins do Hermes falhava. Agora só o shebang da linha 1 de cada módulo sai.
- **Hermes:** o diagnóstico genérico `Failed to fetch updates from origin` (e o teto `git fetch timed out after`) é repetido com o limite de requisição parada crescente e, se persistir, vira aviso de rede em vez de `fail`.

## [3.48.8] - 2026-10-01

### Corrigido

- **Rust:** achados persistentes continuam WARN, inclusive `unsound`; cobertura parcial e falhas operacionais não viram resultado limpo. Teto explícito de 512 MiB inclui binários grandes como TokenSave. Memo de rebuild é invalidado quando a advisory DB muda; rebuild usa fonte copiada e lock recém-resolvido compartilhado com cargo-auditable, preservando o registro de origem do cargo, evitando metadados do lock antigo do registry. Contagens identificam binários, não CVEs.
- **Tray:** início/fim de execuções externas publicam o estado sem rede; o applet observa substituições atômicas do JSON e atualiza ícone/menu imediatamente. Saídas antecipadas também liberam o estado running; cache conserva a data real da consulta.
- **Hermes:** wrapper temporário do Git preserva stderr completo ocultado pela CLI upstream, permitindo repetir falhas reais de rede sem classificar todo fetch falhado como transitório.
- **Output/inventário:** log_raw preserva escapes JSON; elimina gravações duplicadas em Deno/fwupd/gcloud/pnpm/jcode. Skips dinâmicos ajustam progresso; descoberta Go compartilhada e payload Muse evitam falsos candidatos sem updater.
- **Doctor:** versão 9router lida de metadados, sem inicializar SQLite/tray. Headroom sinaliza upstream local indisponível; Bluetooth recomenda diagnóstico por dispositivo/perfil, sem restart automático.
- **Tray:** menu com ícones e ações agrupadas; motivos completos, detalhes Flatpak e listas sem limite artificial. Evita reconstruir menus idênticos, bloqueia ações conflitantes e encerra o polling se a execução não iniciar.
- **Tray:** timeout/erro de consulta preserva o último estado e informa verificação incompleta, sem anunciar sucesso. Respeita os códigos de saída normais de checkupdates e yay; o CLI propaga erros do probe.
- **pi/Codex:** OAuth expirado vira TODO com orientação de login; manifesto incompatível no marketplace vira WARN de atualização parcial, preservando o snapshot.
- **Mason:** atualiza ferramentas instaladas com versão diferente do registro, usando MasonInstall headless; erros deixam de aparecer como conclusão bem-sucedida.
- **Doctor:** HSI com `!` sinaliza segurança de runtime; reconhece MTD em português. Tracker sem versão corrigida exige validação upstream; falhas de consulta não viram ausência de CVEs.
- **Serviços:** Docker/containerd/Podman ficam para uma janela de manutenção, evitando interromper workloads durante a atualização.

## [3.48.7] - 2026-09-30
### Corrigido
- **Hermes:** a lentidão do GitHub vem em rajadas e também atinge o POST que gera o pack (`RPC failed; curl 28`); três tentativas seguidas com o limite fixo de 20s falharam em 1 minuto. Cada nova tentativa agora espera 10s e aumenta o limite de requisição parada (20s, 40s, 60s).

## [3.48.6] - 2026-09-30
### Corrigido
- **Hermes:** o `hermes update` troca o erro do git por diagnósticos próprios (`Network error — cannot reach the remote repository`, `GitHub appears to be having an outage`, `GitHub rejected the anonymous fetch`). Sem eles no regex de rede, uma requisição parada no GitHub virava `fail` sem nova tentativa; agora é repetida e, se persistir, vira aviso de rede.

## [3.48.5] - 2026-09-29
### Corrigido
- **pipx:** o aviso `File exists at ~/.local/bin/X ... Not modifying` (cópia antiga de `pip install --user` sombreando o link do pipx) era ignorado quando vinha junto de `No packages upgraded`, e o step fechava `ok` com o PATH rodando a versão velha. Agora vira TODO com o executável no motivo e a remediação (`python -m pip uninstall` + `pipx reinstall`); a remediação antiga sugeria `pip uninstall --user`, opção que não existe.

## [3.48.4] - 2026-09-29
### Corrigido
- **Doctor: SMART e NVMe:** um `FAILED` agora mostra o motivo listado pelo `smartctl -H` (ex.: `temperature is above or below threshold`) na tela e no motivo do step, que antes vinha vazio. Num NVMe o bit mais comum é só temperatura, e sem o motivo o aviso soava como disco morrendo.

## [3.48.3] - 2026-09-29
### Corrigido
- **Hermes:** `Atualizar Hermes` estourava o limite de 300s em runs alternados. O GitHub leva de 14 a 50s para responder requisições smart-HTTP do repo `NousResearch/hermes-agent` (outros repos respondem em 0,3s na mesma rede), o git espera calado e o fetch interno do Hermes tem teto próprio de 300s. O step agora passa `GIT_HTTP_LOW_SPEED_LIMIT`/`GIT_HTTP_LOW_SPEED_TIME` ao git do Hermes, para a requisição parada abortar em 20s (`HERMES_GIT_STALL_S`), repete o `hermes update` até 3 vezes só em falha de rede (`HERMES_UPDATE_ATTEMPTS`), e o limite do catálogo sobe para 420s.
- **Rede:** `Operation too slow` (limite de baixa velocidade do curl/git) passa a ser classificado como falha de rede transitória.
- **Journal/Doctor:** `nl80211: kernel reports: multicast RX registrations are not supported` (wpa_supplicant com driver wifi sem esse suporte) é tratado como ruído.

## [3.48.2] - 2026-09-29
### Corrigido
- **mimo (MiMo Code):** `failed to resolve latest version from FDS` (servidor de release da Xiaomi inacessível) passa a ser classificado como falha de rede, com motivo `rede indisponível para mimo upgrade`, em vez de `mimo upgrade falhou`.
- **Testes:** os testes de `mcp_pin_outdated` para npm stubavam o `npm` como função, mas o helper chama `timeout 20 npm`, que executa o binário real; o teste consultava o registry e quebrava a cada release do `@playwright/mcp`. O stub agora é um executável no `PATH`.

## [3.48.1] - 2026-09-26
### Corrigido
- **Plugins do Codex:** com falha só de upstream (nome divergente no `plugin.json`), o `codex plugin marketplace upgrade` às vezes sai com 1; isso não vira mais aviso.
- **arch-audit:** um timeout momentâneo do tracker de segurança ganha uma segunda tentativa após 5s antes de virar aviso, e a saída do erro vai para o log.
- **Journal/Doctor:** `kvm: ... Unhandled WRMSR/RDMSR` (MSR não emulado escrito pelo kernel de uma VM convidada) é tratado como ruído.


## [3.48.0] - 2026-09-25
### Adicionado
- **Novos steps self-download:** `Atualizar kilo (Kilo Code CLI)` e `Atualizar mimo (MiMo Code)` (forks do opencode, via `<bin> upgrade`), `Atualizar pool (Poolside)` e `Atualizar purple (cliente SSH)` (via `<bin> update`, que só baixa release nova e confere checksum).
- **Mais steps para programas fora de pacote:** `Atualizar Android CLI` (CLI, skills e pacotes do SDK), `Atualizar gitleaks` e `Atualizar trufflehog` (release do GitHub com sha256 obrigatório, helper `_github_release_bin_update`), `Atualizar muse (Muse Code)` (modo instalador do launcher, sem abrir a TUI) e `Atualizar cloudflared` (cópias fora de pacote, como a do 9router; rc 11 do upstream = atualizado).
- **Go:** `Atualizar ferramentas Go` também atualiza binários de `go install` em `~/.local/bin` (ex.: `*-pp-cli`), reinstalando no mesmo diretório; ignora builds locais e módulos sem caminho baixável (ex.: o `gk`).
- **`FWUPD_HSI_MIN`** (padrão 2): nível HSI abaixo do qual `Doctor: fwupd security` avisa. HSI costuma ser limitado pelo hardware/UEFI; `1` ou `0` silencia uma máquina já avaliada.
- **`Atualizar plugins do Claude Code`:** atualiza todos os marketplaces (`claude plugin marketplace update`) e cada plugin de escopo user (`claude plugin update --json`). Marketplaces de terceiros não têm autoUpdate e estavam 16 dias parados. Plugin cujo comando de instalação mudou vira TODO; o step nunca passa `-y`.
- **`Atualizar plugins do Codex`:** renova os snapshots git dos marketplaces (`codex plugin marketplace upgrade`), que sai 0 mesmo com falha, então o texto decide. Nome divergente entre `plugin.json` e o marketplace é inconsistência do upstream e só é registrado.
- **Agent skills:** um clone git em `~/.agents/skills` (ex.: anthropics/skills) recebe fast-forward seguro (árvore limpa, sem reset; divergência vira TODO). Skills apagadas no upstream, que o `skills update` mantém em modo não-interativo, passam a ser listadas com o comando de remoção.
- **MCP:** versão fixada atrás da última release publicada (npm/PyPI) vira TODO com a lista de servers. As configs do pi (`~/.pi/agent/mcp.json`) e do Cursor entram na varredura.

### Corrigido
- **Journal/Doctor: timeout com journal grande.** O teste de vazio `[[ -z "${var//[[:space:]]/}" ]]` é quadrático no bash; com uma unit em loop de restart (~83 mil linhas, 14 MB no `-p 3` do boot), `Doctor: journal erros críticos` estourava o limite de 30s antes de filtrar qualquer linha e escondia a causa. Todas as 105 ocorrências em `lib/`, `steps.d/` e `scripts/` agora usam o glob linear `[[ $var == *[![:space:]]* ]]`; o mesmo journal real é analisado em ~6s. `tests/shell_hygiene.bats` impede o idioma de voltar.
- **opencode e forks:** `Upgrade failed` com rc 0 agora vira aviso; antes o step fechava `ok` sem atualizar (visto no kilo 7.3.16, cujo instalador devolvia HTML). A saída exibida é cortada em 300 colunas para não despejar a página na tela.
- **cua-driver:** release anunciada pelo `check-update` mas retirada pelo upstream (`was withdrawn`) não gera mais aviso recorrente; demais falhas do apply viram aviso com motivo, e a saída do instalador vai indentada em vez de sair na coluna 0.
- **Saída de updaters:** `droid`, `jcode`, `kimchi`, `qodercli`/`qoderwake`/`grok` imprimiam a saída crua na coluna 0; agora passam por `log_out`. Removidas 8 gravações duplicadas no log após `run_network_cmd`, que já grava a saída.
- **`_strip_ansi`:** remove qualquer sequência CSI (inclui `\e[?25l` e `\e[J` de spinners), que antes sobravam no log.
- **kilo:** o `kilo upgrade` 7.3.x baixa o instalador de `kilo.ai/install`, que virou página HTML. Quando o upgrade nativo falha, o step usa o script oficial `kilo.ai/cli/install`, e só se o download for de fato um script bash.
- **cua-driver:** o instalador para os daemons antes de trocar o binário e mata o próprio `update --apply` (rc 143). Versão instalada diferente da anterior agora conta como atualizado.
- **Auditoria cargo:** binários acima de 100 MiB (limite do `cargo-audit`, ex.: `tokensave`) saem da lista com aviso explícito; antes o `bad parameter ... exceeds max size limit` sumia no meio da saída.

## [3.47.0] - 2026-09-20
### Adicionado
- **DMS: plugins fixados via `FULL_UPGRADE_DMS_PLUGINS_IGNORE`.** Plugins do DankMaterialShell listados nessa variável (nomes de diretório, espaço ou vírgula, globs permitidos) são pulados antes do `git fetch`, então nunca sofrem `pull` nem o `reset --hard` da recuperação de divergência. Preserva patches locais aplicados enquanto se espera o release upstream que os incorpora. Vale também para monorepos do registry (use o nome sob `.repos/`). O resumo do step lista os plugins fixados para que o pin não seja esquecido.

## [3.46.0] - 2026-09-20
### Adicionado
- **Auto-remediação do MCP do Codex.** `AUTO_FIX_CODEX_MCP=1` (padrão) remove com backup e rollback tabelas TOML duplicadas semanticamente idênticas em `~/.codex/config.toml`, incluindo a recorrência de `headroom init codex` reanexar `[mcp_servers.headroom_memory]`; blocos divergentes continuam como `todo` para decisão humana.
- **Reconhecimento temporal de coredumps.** `--doctor-ack-coredumps` registra crashes recorrentes já corrigidos em `~/.config/full-upgrade/coredump-ack.txt`; somente dumps posteriores ao ack voltam a ser reportados.

### Corrigido
- **Journal/Doctor:** executáveis em `COREDUMP_IGNORE_EXE` também filtram suas linhas do `systemd-coredump` no journal, e a corrida transitória `Failed to initialize pidref` não gera aviso.
- **Journal/Doctor:** ciclos de ordenação do systemd agora recebem orientação acionável para corrigir a relação `After=`/`WantedBy=`.

## [3.45.0] - 2026-09-17
### Corrigido

- **IDE: `Server returned 503` do marketplace vira aviso transitório com
  motivo próprio.** O `code --update-extensions` (Code-OSS contra o open-vsx)
  imprime só `Server returned 503` com rc=1 (run real 2026-09-17); a forma não
  casava `NETWORK_TRANSIENT_RE` e o step caía em motivo genérico de rede.
  `lib/globals.sh` ganha o token `server returned 50[0234]` e
  `lib/steps/ide.sh` distingue `marketplace indisponível (HTTP 503, tentar de
  novo mais tarde)` de `falha de rede`. Regressão em `tests/core.bats` + 3
  casos em `tests/ide_ext.bats`.

### Adicionado

- **IDE: retry automático do 503 do marketplace.** O endpoint batch do
  open-vsx (`POST /vscode/gallery/extensionquery`, atrás de WAF) devolve
  200/503 intermitente mesmo em curls consecutivos (medido em 2026-09-17) —
  falha do servidor, não da rede local. `lib/steps/ide.sh` retenta até
  `IDE_EXT_MAX_ATTEMPTS` (padrão 3, novo em `lib/globals.sh`) com pausa de
  `IDE_EXT_RETRY_DELAY_S` (padrão 5s): se alguma tentativa tem sucesso, o step
  fecha OK com nota de tentativas; só esgotando vira `warn`. Cada tentativa
  custa ~5-10s, dentro do teto de 600s do step no catálogo. 5 casos novos em
  `tests/ide_ext.bats`.
- **Pendência final: pacote segurado por `IgnorePkg` vira nota, não pendência.**
  Com `IgnorePkg = python-aiostream` no `pacman.conf` (hold contra o pin
  `aiostream<0.8.0` do vdirsyncer, que o upstream ainda não destravou), o run
  listava a pendência como acionável para sempre e o autofix reexecutava
  `pacman -Syu` em vão — `checkupdates` descarta a linha anotada `[ignorado]`,
  mas o relatório continuava exigindo a atualização que o hold proíbe.
  `pacman_ignored_packages()` lê a lista efetiva via `pacman-conf IgnorePkg`
  (com fallback de parsing do pacman.conf quando o binário falha de verdade —
  rc≠0 —, nunca quando só não há holds), `pending_is_ignored_pkg()` casa nome
  exato, e `final_check_pending`/`autofix_final_pending` tratam o hold como
  pendência intencional: nota com instrução de liberação, run fecha OK. No AUR
  (`paru -Qua`/`yay -Qua`, que NÃO filtram ignorados) o hold também é saciado.
  10 casos novos em `tests/final_check_managers.bats`.

## [3.44.0] - 2026-09-14
### Alterado

- **Co-localização única de steps (Série T4).** Todo `doctor_*` do catálogo
  passa a viver em `lib/steps/doctor/<área>.sh`: `doctor_gem_shadow` (era
  `lang_other.sh`) e `doctor_mcp_servers` (era `mcp.sh`) foram para
  `doctor/dev.sh`, e `doctor_manual_apps` (era `manual_apps.sh`) para
  `doctor/packages.sh`. `manual_apps.sh` deixa de ser um eixo de origem e
  guarda apenas helpers compartilhados: as CLIs de IA migraram para `ai.sh`,
  Snyk/OWASP ZAP para o novo `security.sh` e GitKraken CLI/cua-driver para o
  novo `tools.sh`. `preupgrade_snapshot` foi para `backup.sh`, `refresh_mirrors`
  para `pacman.sh` e `update_tldr_cache` para `shell.sh` (arquivo
  `reference.sh` removido). Comportamento inalterado: os corpos das 272
  funções são byte a byte os mesmos.

### Adicionado

- **Guard-rail de co-localização (Série T5)** em `tests/catalog_integrity.bats`:
  a função de um step precisa viver no arquivo do domínio da sua categoria
  (mapa explícito `_catalog_expected_files`), todo `doctor_*` precisa viver em
  `lib/steps/doctor/`, e o mapa precisa cobrir todas as categorias do catálogo.
  Plugins `steps.d/*.sh` são exceção documentada por serem autocontidos.

## [3.43.0] - 2026-09-14
### Alterado

- **Reorganização física dos steps (Série T).** `lib/steps/doctor.sh` (2.589
  linhas) divide-se em `lib/steps/doctor/` com 6 módulos por domínio
  (`_common`, `system`, `storage`, `boot`, `packages`, `dev`; 65 funções).
  `coverage.sh` renomeia para `preflight.sh` (o nome antigo sugeria cobertura
  de testes); `containers.sh` renomeia para `packages.sh`; verificações
  finais saem de `cleanup.sh` para `final_checks.sh`; `cleanup_paccache`/
  `cleanup_orphans` saem de `pacman.sh` para `cleanup.sh`;
  `editor_shell.sh` divide-se em `shell.sh` (zsh/dms/yazi/hyprpm) e
  `editor.sh` (nvim). Comportamento inalterado — 1407 testes verdes.

- **Catálogo: taxonomia de categorias coerente (Série S).** 129 steps
  redistribuídos em 19 categorias com semântica única, todas com ≥ 2 steps.
  Destaques: `Backup Timeshift em nuvem`/`Backup de configs críticas`/
  `Snapshot pré-upgrade` → `backup` (backup não era limpeza nem pacman);
  `Garantir Wireshark`/`Garantir Burp Suite` + Snyk/ZAP → `security`;
  Orca/Antigravity/extensões de IDE → `ide`; os 8 CLIs de IA que viviam em
  `manual` migram para `ai`; gk/cua-driver/OBS → `tools`; `lang` divide-se em
  `lang-js`/`lang-py`/`lang-rust`/`lang-other`; `flatpak`/`snap`/`docker`
  fundem-se em `packages`; singletons `hyprland`/`reference` absorvidos por
  `shell`. Identidades antigas de filtro (`lang`, `pacman`, `flatpak`,
  `snap`, `docker`, `ai`) permanecem como tags, então `--only lang` e
  `--skip-category flatpak` continuam funcionando. Nomes de step não mudam.
- **Categoria `doctor` é read-only de fato.** Os 3 steps mutantes que viviam
  em `doctor` (`Auto-remediar deps Python ausentes`, `Auto-remediar scrub
  btrfs`, `Reiniciar serviços com libs antigas`) + `Auto-remediar CVEs de
  toolchain Rust` (era `lang`) + `Auto-remediar pendências finais` (era
  `final`) formam a nova categoria `autofix`. A invariante agora é testada,
  não depende do filtro em runtime `add_skip_mutating_steps`.
- **Tags `mutating`/`read` removidas** (eram redundantes com o campo `efeito`
  e aplicadas de forma inconsistente: 23 de 93 mutantes tinham a tag).
- Resumo/relatório: grupos atualizados (`Sistema / Pacotes`, `Backup /
  Snapshots`, `IDEs e Apps`, `Segurança`, `Auto-remediação`, `Linguagens`);
  grupos sem steps (`Contêineres`, `Referência`, `Hyprland`, `Rede`,
  `Apps manuais`) eliminados.

### Documentação

- **README:** nova seção "Taxonomia de categorias" com as 19 categorias, o que
  cada `--only <categoria>` executa e a nota de compatibilidade das tags
  antigas; exemplos de filtro atualizados (a categoria `manual` não existe
  mais) e exemplo do catálogo sem a tag `read` redundante.
- **`--help steps`:** passa a listar o conjunto fechado de categorias e a
  compatibilidade de filtros por tag.
- **CLAUDE.md / CONTRIBUTING.md:** lista de domínios de `lib/steps/`
  atualizada (inclui `doctor/<área>.sh`), ordem de carga cobrindo
  `lib/steps/*/*.sh` e comandos de lint incluindo `lib/steps/doctor/*.sh`.

### Adicionado

- **Guard-rails de taxonomia em `tests/catalog_integrity.bats`**: conjunto
  fechado de categorias, `doctor` proibido de conter step mutante, tags
  `mutating`/`read` proibidas, mínimo de 2 steps por categoria e allowlist
  explícita para tags usadas em exatamente 1 step.

## [3.42.0] - 2026-09-10
### Corrigido

- **`--config-tui`: sobras da tela anterior no menu/ajuda.** `tui_draw_menu` e
  `tui_draw_help` desenhavam apenas as próprias linhas; o conteúdo mais longo
  da tela anterior (lista de steps) permanecia visível abaixo. Ambas as telas
  agora emitem `\033[J` (clear até o fim da tela) antes do rodapé.

- **`--config-tui`: lag/overshoot no auto-repeat das setas.** Três causas
  somadas: 2 forks de `tput` por tecla em `tui_update_size` (agora o tamanho
  só é relido quando `SIGWINCH` marca `TUI_SIZE_DIRTY`, e o `read`
  interrompido por sinal retorna `none` em vez de virar "Esc"); subshell por
  navegação/desenho em `tui_visible_rows` (substituído por
  `tui_visible_rows_var` sem fork); e ausência de coalescência — o loop
  principal agora drena o buffer do terminal (`read -t 0`, teto de 512
  eventos) e redesenha uma única vez por rajada de auto-repeat.

### Alterado

- **`--config-tui`: identidade visual nova.** Cabeçalho com logo ASCII
  ("FULL UPGRADE"), trilha de navegação (breadcrumb), badge de estado
  ("✔ salvo" / "• N não salva(s)") e régua horizontal; rodapé com régua e
  teclas; largura útil limitada a 100 colunas (sem texto esticado em telas
  largas). Menu com ícones e descrição por item; listas com cabeçalho de
  coluna (estado/categoria; tipo/chave/valor/descrição), marcador `●`/`○`
  para run/skip, `•` para alteração pendente, tags de categoria alinhadas à
  direita e barra de rolagem; popup de detalhe com moldura; tela de ajuda
  organizada em seções; revisão de salvamento com diff recuado. Seleção em
  vídeo reverso ocupando a largura toda (antes serrilhada). Todo o desenho
  usa helpers sem subshell (`tui_padv`/`tui_padlv`/`tui_truncv`/`tui_colv`)
  para manter o frame barato; glifos respeitam `NO_UNICODE`/`NO_COLOR` com
  fallback ASCII.

## [3.41.0] - 2026-09-10
### Adicionado

- **`COREDUMP_IGNORE_EXE` — allowlist de executáveis no Doctor de crash
  recorrente (coredump).** Casos em que o crash é esperado e documentado
  (ex.: um probe ativo próprio que sonda deliberadamente streams hostis e já
  derruba o `ffmpeg` com SIGSEGV/SIGABRT — o processo até roda sob
  `prlimit --core=0`, mas o systemd-coredump registra a entrada no journal
  independente de RLIMIT_CORE) não viram mais TODO eterno. A chave aceita
  nomes/globs separados por espaço (mesmo padrão de `STALE_SERVICES_IGNORE`),
  compara pelo basename da coluna EXE do `coredumpctl list` e lista o que
  saciou como nota informativa, mantendo a auditoria transparente. Testada
  com novo caso em `tests/doctor.bats`.

### Documentado

- README, `config.example`, `--help` (usage_flag) e `--config` exibem a
  chave nova.

## [3.40.1] - 2026-09-09
### Corrigido

- **TUI sem manipulação global de `IFS`.** A montagem dos CSVs de skip
  (`tui_build_steps` e `tui_current_skip_csv`) deixou de usar o par
  `local IFS=`/`unset IFS` e agora concatena os nomes em laço explícito.
  Elimina os 2 achados bloqueantes do Semgrep SAST registrados nas corridas
  posteriores à `v3.40.0` e qualquer risco de o separador vazar para o
  chamador. Sem mudança de comportamento.

## [3.40.0] - 2026-09-08
### Corrigido

- **Healthcheck mais legível e robusto.** Plugins do DankMaterialShell agora
  aparecem resumidos por estado, com destaque apenas para árvores modificadas;
  o JSON preserva o inventário completo, incluindo a nota do último commit. A
  caixa de resumo usa a régua Unicode correta e a saída pretty permanece UTF-8
  válida, inclusive com Unicode habilitado.

- **Edição e salvamento do TUI preservam a sessão inteira.** Alterações feitas
  em **Steps** e **Parâmetros** agora coexistem ao navegar entre telas e são
  gravadas juntas. Todo acionamento de salvar passa obrigatoriamente pela
  revisão com confirmação; a revisão é paginada para terminais baixos. O upsert
  também consolida atribuições duplicadas para que o valor confirmado seja o
  valor efetivo após carregar o config. As listas truncam colunas de forma
  responsiva em terminais estreitos, sem estourar a largura.

- **Navegação por setas e ENTER do TUI (`--config-tui`) não funcionavam.**
  Quatro defeitos somados: (1) o decodificador de teclado normalizava os bytes
  pós-ESC (`[A` virava `_A`) mas os padrões do `case` procuravam a forma
  original — toda seta caía no ramo default e virava `esc`; (2) PgUp/PgDn são
  sequências de 4 bytes (`ESC [ 5 ~`) e o 3º byte (`~`) ficava órfão no buffer,
  dessincronizando as teclas seguintes; (3) o menu navegava sobre a visão
  filtrada (vazia nele), então `↓` nunca saía do primeiro item; (4) **o ENTER
  não era lido**: `read -n 1` trata CR **e** LF como delimitadores quando a
  entrada é um terminal e devolve a variável VAZIA — a tecla virava `char:`
  (nada) silenciosamente; setas funcionavam porque seus bytes não são CR/LF.
  Correções: decodificação reescrita como função pura (`tui_decode_csi`, aceita
  formas CSI e SS3) + leitura do 3º byte quando a sequência termina em dígito;
  navegação usa o total de itens do modo atual (`tui_item_count`); leitura de
  teclas trocada para `-N` (exato, sem delimitador) em `tui_read_key` e
  `tui_confirm_discard`. Também trocados pós-incrementos aritméticos
  (`(( x++ ))` falha sob `errexit` quando `x=0`) por pré-incrementos.
  Validação em pty real (driver Python): menu → Enter abre Steps; ↓↓ → Enter
  abre Parâmetros; Enter dentro das listas alterna step/bool; LF (Ctrl-J)
  também é Enter. 13 testes novos de teclado em `tests/tui.bats` + guarda que
  falha se o `read` voltar a usar `-n`.

### Adicionado

- **TUI interativo de configuração (`--config-tui`).** Gerenciar o full-upgrade
  deixou de ser editar o config à mão: TUI em bash puro (ANSI + raw mode, zero
  dependências) com duas telas de edição — **Steps** (todo o catálogo exceto
  core/final, com estado `run`/`skip` derivado do arquivo de config e efeito
  read/mutating visível) e **Parâmetros** (33 chaves com tipo: bool alterna com
  Space, enum cicla com ←→, int/string editam com prompt inline validado).
  Filtro vivo com `/`, popup de detalhe com `d`, scroll, contador de mudanças
  pendentes na barra de título. O salvamento pede revisão com diff
  (`antigo → novo`) e grava com segurança: backup `config.bak.<timestamp>`
  (poda além dos 5), upsert linha a linha que preserva comentários do usuário,
  escape correto de aspas/`$`, validação `bash -n` antes do `mv` atômico e
  terminais restaurados em qualquer saída (trap). Sem TTY, recusa com
  alternativas (`--config`/`--config-example`) em vez de quebrar. Módulo novo
  `lib/tui.sh`; teclas em `--help tui`; testes em `tests/tui.bats`.

- **Healthcheck do setup (`--healthcheck`).** Inventário 100% read-only da
  máquina em 9 seções, com resumo em caixa e veredito no fim: distro/kernel
  (pacote instalado e reboot pendente — comparação normalizada que reconhece
  sabores como `6.18.49-3-lts` ≡ pacote `6.18.49-3`), uptime, DE/WM por
  processo, tipo de sessão, TTY e terminal (env + cadeia de pais em `/proc`),
  plugins do DankMaterialShell quando o DMS está presente (estado git de cada
  um), specs (CPU/RAM/swap/GPU/disco com fstype), gerenciadores de pacotes
  presentes com caminho e versão (pacman, AUR helpers, flatpak, snap,
  npm/pnpm/bun/deno, pip/uv/pipx/poetry, cargo/rustup, gem, go, dotnet,
  ghcup, arduino-cli), ferramentas do full-upgrade, inventário do Timeshift
  (nº de snapshots e mais recente; tenta `sudo -n` e degrada com mensagem
  clara), backup em nuvem (config do full-upgrade primeiro, depois remotes
  rclone e ferramentas instaladas) e fetch via fastfetch/neofetch (com fetch
  sintetizado quando nenhum existe). `--healthcheck --json` emite tudo em um
  objeto JSON válido. Coletores são funções puras; seção falível nunca derruba
  o relatório. Módulo novo `lib/healthcheck.sh`; testes em
  `tests/healthcheck.bats`.

- **Sistema de ajuda de padrão indústria (`--help [TÓPICO]`).** O `--help`
  virou referência organizada em seções (Sinopse, Ajuda, Modos, Filtros de
  steps, Configuração, Diagnóstico, Saída, Systray, Versão, Status, Ambiente)
  com colunas alinhadas, quebra de descrição em hanging indent e cores
  TTY-aware (respeita `NO_COLOR`). `--help TÓPICO` abre ajuda específica para
  `modes`, `steps`, `config`, `healthcheck`, `tui`, `tray` e `env`; tópico
  desconhecido lista os válidos e sai com 2. Testes em `tests/help.bats`.

## [3.39.0] - 2026-09-06
### Adicionado

- **Step `Limpar coredumps antigos` (cleanup).** Dumps transitórios acumulavam
  GB em `/var/lib/systemd/coredump` sem limite e o `todo` do Doctor de
  recorrência nunca esvaziava o disco. O step novo remove só os dumps mais
  antigos que `COREDUMP_KEEP_DAYS` (default `7`), com `sudo`, e retorna `ok`
  em todos os casos não acionáveis (sem `coredumpctl`, sem diretório, nada
  velho); falha operacional real vira `warn`, nunca `todo`/`fail`. O journal
  preserva os metadados, então crashes ativos (3+ vezes com ocorrência nas
  últimas 48 h) continuam `todo` por desenho. Testes em
  `tests/cleanup_coredump.bats`.

- **Progresso do upload do backup em nuvem.** O envio do snapshot Timeshift leva ~95 min sem
  emitir linha alguma e o run parecia travado. O step agora consome `restic backup --json` e
  emite heartbeats a cada `TIMESHIFT_CLOUD_PROGRESS_INTERVAL` (default `60`): %, GiB
  enviados/total, arquivos, velocidade da janela e ETA, com fases nomeadas onde a porcentagem
  do restic enganaria (escaneando; enviando packs após 100% de leitura) e linha `summary`
  final com o volume efetivamente subido. Texto cru do restic/rclone (lock, token, rede)
  chega ao log em vez de morrer no terminal. Testes em `tests/timeshift_cloud.bats`.

### Corrigido

- **Locks stale do Restic e retenção que nunca retinha.** `restic unlock` (remove só lock de
  processo morto) roda antes do backup e da retenção — o `forget --prune` exige lock
  exclusivo, então um lock stale de um run interrompido deixava o upload passar e falhava só
  a retenção (warn de 2026-09-03, lock de 31h de PID inexistente). A retenção também nunca
  tinha apagado uma versão: o `forget` agrupa por host+paths por padrão e os paths carregam o
  nome do snapshot Timeshift, que muda a cada run — cada backup virava um grupo de um
  elemento e `--keep-last` nunca descartava; corrigido com `--group-by ''`. E o cache
  `~/.cache/restic` populado como root pelo sudo tem a posse devolvida ao usuário, que via
  "permission denied" ao rodar `restic snapshots` com o repositório parecendo quebrado.

## [3.38.2] - 2026-09-03
### Corrigido

- **`FULL_UPGRADE_SKIP` do ambiente parava de funcionar quando a chave existia
  no config.** O config é `source`ado depois do ambiente, então
  `FULL_UPGRADE_SKIP="..."` no arquivo apagava a lista passada na linha de
  comando — a interface documentada em `--help` virava no-op silencioso (um
  `FULL_UPGRADE_SKIP="Backup Timeshift em nuvem" full-upgrade` rodou o backup
  assim mesmo). `load_config` agora preserva o valor do ambiente e o une ao do
  config via `merge_skip_lists` (união, sem duplicatas).
- **Rebuild Rust sem fix deixa de repetir todo run.** A fase 2 de
  `autofix_rust_cves` refazia `cargo install --force` de um crate cujo CVE não
  tem correção publicada — 14m19s por run num caso real (`cargo-outdated`), para
  reencontrar exatamente as mesmas CVEs. O resultado passa a ser memorizado por
  `crate@versão` em `~/.cache/system-upgrade/rust-cve-rebuild-nofix.tsv` e o
  rebuild é pulado dentro de `RUST_CVE_REBUILD_TTL_D` dias (padrão 7); uma
  versão nova do crate ou o fim do prazo reabrem a tentativa.
- **Audit de CVEs cargo trata rebuild sem cura como "conhecido" (K4).**
  `audit_cargo_bins` warnava em todo run por CVEs que o próprio autofix já
  tentou curar via `cargo install --force` sem sucesso (memo
  `rust-cve-rebuild-nofix.tsv`) — caso real: `cargo-outdated` com `gix-date`
  pinado, somado ao `rustup` com `h2` vendorizado. Estende a filosofia do K3:
  se todo bin vulnerável é toolchain-no-latest ou cargo com memo fresco, vira
  nota informativa em vez de warn recorrente no systray. CVE nova (sem memo)
  continua warnando e o autofix tenta o rebuild.

### Removido

- **Integração AdGuard VPN CLI.** O step `Atualizar AdGuard VPN CLI`
  (`steps.d/20-adguardvpn.sh`), a chave de config `ADGUARD_BIN`, a linha de
  catálogo, o wiring em `run_all_steps` e a exceção de journal
  `journal_adguard_start_self_healed` foram removidos. A ferramenta deixou de
  ser usada na máquina de referência (substituída por Mullvad VPN) e a
  integração só sobrevivia como código morto: sem a CLI instalada, o step já
  fechava sempre como `skip`, mas o catálogo, a config e o Doctor continuavam
  carregando a exceção. Quem ainda usa a CLI pode manter um plugin próprio em
  `~/.config/full-upgrade/steps.d/` com `ENABLE_CUSTOM_TOOLS=1`.

## [3.38.1] - 2026-09-02
### Corrigido

- **Rate limit HTTP não derruba mais o run.** `NETWORK_TRANSIENT_RE` passa a
  cobrir 429 e os 5xx de gateway. Um `hermes update` recusado pelo rate limit do
  GitHub (`RPC failed; HTTP 429`) fechava como `fail` duro, tingindo o run
  inteiro de vermelho por uma condição transitória que o full-upgrade não tem
  como corrigir. Agora vira `warn`, como qualquer outra falha de rede. Os 4xx
  permanentes (401/403/404) seguem em `GIT_REMOTE_GONE_RE` e continuam sendo
  pendência do usuário.
- **Reboot pendente respeita a variante do kernel.** `Doctor: reboot pendente`
  comparava o kernel em execução com o pacote `linux` fixo. Numa máquina que
  boota `linux-lts` e tem `linux` instalado em paralelo, isso cravava
  "reboot pendente" em todo run e envenenava `REBOOT_RECOMMENDATION` com um
  motivo falso. O step agora identifica o pacote de origem pelo
  `pkgbase` que o Arch grava em `/usr/lib/modules/<release>/`, cobrindo
  `linux-lts`, `-zen` e `-hardened`; kernel em execução sem módulos instalados
  passa a ser reboot pendente legítimo.
- **Backup em nuvem se recupera de `rclone.conf` root-owned.** O rclone roda sob
  `sudo` e reescreve o arquivo ao renovar o token do remote. O `chown` de volta
  só existia no fim do step, então um run interrompido no meio travava o backup
  para sempre: a guarda de credenciais barrava com "credenciais Restic/rclone
  ausentes" antes de o conserto ser alcançado, e só este step conserta. O reparo
  de posse passou para a entrada do step.

## [3.38.0] - 2026-08-31
### Adicionado

- **Cache de páginas Tealdeer.** O novo step `Atualizar cache do tldr` executa
  `tldr --update` apenas quando a CLI existe; falhas de rede ou do cliente não
  derrubam o run e preservam o cache offline anterior.
- **Backup Timeshift em nuvem.** Um step opt-in replica o snapshot Btrfs mais
  recente (`@` + `@home`) para um repositório Restic criptografado via rclone,
  com retenção remota configurável e falha não bloqueante.

### Corrigido

- **Publicação AUR usa a revisão imutável da release.** O job agora faz checkout
  explícito da tag publicada e confirma que `HEAD` está exatamente nela antes de
  montar o `PKGBUILD`; um dispatch que cria o bump durante o workflow não pode
  misturar arquivos de outro commit com o tarball da tag.

### Alterado

- **Semgrep passou a ser bloqueante** após varredura limpa com as regras atuais;
  o gate local canônico, os limites de `no-mistakes` e o fluxo de push direto
  foram alinhados entre README, CONTRIBUTING e CLAUDE.

## [3.37.2] - 2026-08-28
### Corrigido

- **Updaters Node/Electron recuperam o timeout de IPv6 sem sacrificar redes
  IPv6-only.** `pi update` (binário, extensões e catálogos de modelos) e as
  extensões de IDE agora fazem a primeira tentativa normalmente. Só quando a
  saída contém `ETIMEDOUT` repetem uma única vez com
  `NODE_OPTIONS=--no-network-family-autoselection`, evitando que o Node 24
  escolha uma rota IPv6 inexistente; outros erros, redes IPv6-only e o
  comportamento normal continuam inalterados.
- **Falha de rede do self-updater do TokenSave não gera falso aviso quando o
  binário já está atual.** Se `tokensave upgrade` não alcança o GitHub, o step
  consulta somente leitura a API oficial de releases com `curl`; versão local
  igual à latest fecha como `ok`. Esse fallback nunca baixa nem instala nada,
  e divergência ou nova falha de rede continuam como `warn`.
- **O inventário `Doctor: AI CLIs` não pode mais prender o run inteiro por uma
  CLI travada.** Cada `--version` de binário externo tem timeout configurável
  (`AI_CLI_VERSION_TIMEOUT_S`, default `5`); o timeout é reportado e as demais
  CLIs continuam sendo inventariadas.
- **Erros de sintaxe de configuração MCP trazem posição/causa sem mostrar
  valores secretos.** JSON e TOML inválidos agora preservam o detalhe
  estrutural do parser (linha, coluna ou chave) no diagnóstico sanitizado.
- **Falha ao criar temporários no merge automático de `.pacnew` limpa os
  arquivos já criados e preserva a pendência.** A lógica agora testa cada
  `mktemp` explicitamente, em vez de depender de uma cadeia `&&`/`||` ambígua.

### Documentação

- A cobertura de IA/IDE documenta o retry específico de `ETIMEDOUT`, o
  fallback read-only do TokenSave e o limite configurável por CLI do Doctor.

## [3.37.1] - 2026-08-23
### Corrigido

- **Upstream git removido não é mais falha permanente do step.** Um clone de
  plugin/monorepo cujo repositório foi apagado, tornado privado ou renomeado no
  GitHub responde `remote: Repository not found` em todo `fetch`. O step
  `Atualizar plugins DankMaterialShell` classificava isso como falha dura, então
  falhava em 100% dos runs, para sempre, sem nenhuma ação possível pelo próprio
  full-upgrade (caso real: `.repos/9fc715c3c021190e` →
  `github.com/TaylanTatli/dms-plugins`, 404). Agora existe uma terceira classe de
  erro de fetch (`GIT_REMOTE_GONE_RE` + `git_remote_gone`), entre "rede
  transitória" e "falha operacional": upstream permanentemente inacessível vira
  `RC_TODO` com instrução acionável (corrigir o `remote set-url` ou remover o
  clone órfão), preservando o fail duro para erros que realmente indicam defeito.
- **`git_fetch_full` passa a podar (`--prune`) refs remotas mortas.** Sem prune,
  um branch apagado no remoto sobrevivia como remote-tracking ref local: o step
  media "behind" contra o fantasma, o `pull` falhava com `no such ref was
  fetched`, a recuperação fazia `reset --hard` — e o run seguinte repetia tudo,
  indefinidamente (caso real: plugin `homeAssistantMonitor` num branch de PR já
  mergeado e apagado upstream, "atualizando" em todo run).
- **`git_tracking_ref` valida que a ref de upstream existe.** Com o prune acima,
  `branch.<name>.merge` pode continuar apontando para um branch que já não
  existe; sem a verificação, o "behind" seria medido contra uma ref inexistente
  e o plugin ficaria congelado, sem updates e sem aviso. O fallback para
  `origin/HEAD` devolve o repo ao branch vivo.
- **`pip` do lock do Semgrep subiu para 26.2 (PYSEC-2026-3721).** O passo
  "Audit locked Python dependencies" roda `pip_audit --strict` sobre o lock
  hash-pinned, então uma CVE recém-divulgada em qualquer pacote do lock —
  inclusive no próprio `pip`, que entra via `pip-api` sob `--allow-unsafe` —
  reprova o workflow em commits que nem tocam em Python. Bump cirúrgico só do
  pin do `pip`, com os hashes oficiais do PyPI.

### Documentação

- A seção de plugins clonados (README e `CLAUDE.md`) passou de três para cinco
  armadilhas do git, cobrindo poda de refs mortas, validação da ref de upstream
  e a terceira classe de erro de fetch (upstream removido de vez).

## [3.37.0] - 2026-08-20
### Corrigido

- O Doctor MCP agora cobre Claude, Codex, OpenCode, o hub central e Hermes, preserva o escopo de projeto do Claude, identifica runtimes remotos do Codex e avisa sobre executáveis ou variáveis obrigatórias ausentes sem expor valores secretos.
- MCPs com o mesmo nome em clientes diferentes não se mascaram mais durante o refresh `uvx`; a deduplicação ocorre apenas pelo pacote final do cache.
- Após `uv tool upgrade --all`, a unit do Headroom é comparada com as flags suportadas pela CLI recém-instalada. Incompatibilidades viram `todo` antes do próximo restart, sem derrubar sessões Codex/Claude ativas.
- Falhas de rede durante `deno upgrade`, `tokensave upgrade` e a atualização do Antigravity agora recebem retry e viram aviso transitório, em vez de falha ou pendência manual enganosa.
- `rustup check` não interpreta mais uma consulta que falhou como “toolchain já atualizado”; erros de rede/upstream ficam explícitos como warning.
- Builds AUR usam um `GRADLE_USER_HOME` isolado e persistente, evitando reutilizar bytecode de um daemon Gradle iniciado por outro JDK (por exemplo, host em Java 26 e PKGBUILD exigindo Java 17).

## [3.36.0] - 2026-08-18
### Adicionado

- **`Atualizar Kimi CLI` cobre npm global em prefixo estrangeiro.** O kimi
  instalado via npm em `~/.npm-global` (prefixo próprio, comum com
  `NPM_CONFIG_PREFIX`) é invisível para o `npm ls -g` do run — o step caía em
  RC_TODO eterno ("método de update não detectado"), e o updater oficial
  `kimi update` também não suporta esse layout ("unsupported package manager
  or layout"). Agora o step resolve o caminho real do bin: instalações em
  `<prefixo>/lib/node_modules/@moonshot-ai/kimi-code` são atualizadas com
  `npm install -g --prefix <prefixo> @moonshot-ai/kimi-code@latest` (com
  no-op quando já está na versão do registry — `npm install -g pkg@latest`
  reinstala mesmo na mesma versão — e RC_TODO + remediação `--allow-scripts`
  quando o allowScripts bloqueia o postinstall do node-pty, igual ao step npm
  global). Instalações standalone
  usam o updater oficial; se ele não reconhecer o layout, RC_TODO com
  remediação em vez de ok silencioso.
- **Step `Auto-remediar deps Python ausentes` (AUTO_FIX_PIP_DEPS, default 0).**
  O doctor `ambiente Python` reporta pacotes pip `--user` com dependência
  ausente (ex.: `fvs 0.3.4 requires orjson, which is not installed`) sem ação
  além da sugestão. Sob `AUTO_FIX_PIP_DEPS=1`, o novo step instala cada
  requisito ausente com `pip install --user --break-system-packages` — aditivo
  por construção (se a dep existisse em qualquer site, inclusive o do pacman,
  o pip check não a teria listado como ausente) — e re-executa o pip check ao
  final. Conflitos de versão (`requires X, but you have Y`) e pacotes de
  origem system continuam manuais, por decisão de design. Nunca roda sob
  `--mode doctor`/`--dry-run`/`--no-repair`.
- **Step `Atualizar npm global secundário`.** O 'Atualizar npm global' só
  enxerga o prefixo do npm ativo (ex.: node do nvm); pacotes instalados em
  `~/.npm-global` — o prefixo clássico de `NPM_CONFIG_PREFIX`, comum para
  CLIs de IA (kimi, cline, gemini, codex, qwen, 9router…) — não tinham via
  de update e derivavam para sempre. O novo step varre esse prefixo com
  `npm outdated -g --prefix` e atualiza cada pacote com
  `npm install -g --prefix`; scripts bloqueados pelo allowScripts viram
  RC_TODO com remediação (`npm config set allow-scripts …`).

### Corrigido

- **Parser de scripts bloqueados do npm nunca casava.**
  `npm_allow_scripts_packages` esperava `npm warn allow-scripts <pkg>@<ver>`,
  mas o npm ≥12 emite `npm warn install-scripts <pkg>@<ver> (script: …)` — o
  step 'Atualizar npm global' (e o novo passo secundário) reportariam zero
  bloqueados mesmo com scripts de native addons sendo pulados. O parser agora
  aceita os dois formatos.

### Alterado

- **`Auto-remediar CVEs de toolchain Rust` não re-audita quando a remediação
  foi no-op.** O step media as CVEs, rodava `rustup self update`/`rustup update`
  (e/ou `cargo install-update -a`) e re-auditava incondicionalmente. Numa
  máquina já em dia — o caso comum de quem roda o full-upgrade com frequência —
  o rustup responde `unchanged` e nenhum binário é reescrito, mas o sweep de
  `cargo audit bin` rodava de novo mesmo assim: advisory DB via git + índice do
  crates.io pela rede, para reler bytes idênticos e chegar ao mesmo veredito.
  Agora a saída das ferramentas de remediação é inspecionada e, quando todas
  relatam "nada mudou", a re-auditoria é dispensada (o "depois" é deduzido do
  "antes"). Saída não reconhecida — vazia, erro de rede,
  `self-update is disabled for this build` — conta como "mudou" e mantém a
  re-auditoria: pular indevidamente esconderia CVE. Na prática o step caiu de
  8s para 5s e o run perdeu uma ida à rede.

### Segurança

- **Lock do Semgrep atualizado para 1.173.0 (mcp 1.23.3 → 1.29.0).** As três
  advisories high do MCP Python SDK (task handlers experimentais expondo tasks
  de outros clientes, transporte WebSocket sem validação de Host/Origin e
  transportes HTTP servindo sessões sem verificar o principal autenticado)
  vinham do `mcp==1.23.3` que o semgrep 1.172.0 fixava. O semgrep 1.173.0 fixa
  `mcp==1.29.0` e `click==8.4.2`, o que também cobre a PYSEC-2026-2132 do
  `click.edit()`. Com isso o `pip-audit` do workflow perdeu as quatro exceções
  `--ignore-vuln`: qualquer CVE conhecida no lock volta a bloquear o CI.
- **`Atualizar Kimi CLI` não mexe mais no `IFS` para montar a remediação.** A
  lista de pacotes com script bloqueado era juntada com `$(IFS=,; echo
  "${blocked[*]}")` (semgrep `bash.lang.security.ifs-tampering`); agora usa
  `printf | paste -sd,`, sem reatribuir `IFS`.

## [3.35.1] - 2026-08-16
### Corrigido

- **Linhas coloridas perto da largura do terminal perdiam o alinhamento.** O
  fast-path de `_log_to_terminal` media o comprimento CRU da string, então os
  escapes ANSI empurravam qualquer linha colorida um pouco longa para o
  `ui_wrap` — que re-tokeniza e junta com um espaço só, colapsando espaços de
  alinhamento deliberados. Efeito visível num run real: no rodapé "Próximos
  passos", itens curtos saíam como `→  Step` e os longos como `→ Step`, na
  mesma lista. A medição agora é pela largura VISÍVEL (`ui_strip_ansi`).
- **Continuação de item quebrado voltava para a coluna do marcador.** O rodapé
  de próximos passos usa agora `ui_wrap_hang` (recuo pendente): a continuação
  alinha sob o nome do step, e não sob o `→`, mantendo o bloco legível quando
  o motivo é longo.
- **Checagem de corepack no Doctor de JavaScript nunca disparava.** O bloco
  chamava `corepack list`, subcomando inexistente (corepack ≥0.30 responde
  "Unknown Syntax Error"), então a condição era sempre falsa. Agora a detecção
  usa a resolução real do shim (`readlink -f` no `pnpm` do PATH).

### Adicionado

- **Doctor detecta instalação-sombra de gerenciador no store global do pnpm.**
  Com o corepack fornecendo o shim ativo, um `pnpm` (ou npm/yarn) instalado
  como pacote dentro do próprio store global — resíduo típico de instalação via
  `npm --prefix <global project>` — recoloca um shim antigo no PATH, faz
  `pnpm --version` depender do diretório e aparece para sempre em
  `pnpm outdated -g`. Era exatamente o caso real que mantinha
  "Verificação final de gerenciadores" em `todo` a cada run, sem que nada
  explicasse a causa; agora vira `todo` com a remediação exata
  (`pnpm remove -g pnpm`).

### Alterado

- **Tray respeita `FULL_UPGRADE_AUR_IGNORE`.** O applet contava e listava todo
  pacote de `<helper> -Qua`, inclusive os que o update ignora por decisão do
  usuário (ex.: build quebrado upstream). Resultado: badge aceso e estado
  `updates`/`attention` permanentes mesmo com runs limpos, e o submenu
  "Pendências" listando algo que o próprio update se recusa a instalar.
- **Bloco "Pacotes alterados" alinha a coluna de versões.** Nomes de tamanhos
  diferentes (`lld` e `extra-cmake-modules` na mesma lista) deixavam as versões
  em colunas tortas; agora são preenchidos pela maior largura, como já acontece
  na lista de steps.

## [3.35.0] - 2026-08-16
### Adicionado

- **`STALE_SERVICES_IGNORE` — units saciadas da auditoria de libs antigas.**
  Units listadas nesta config (globs permitidos, ex.: `NetworkManager.service`)
  saem da contagem/reporte do `Doctor: serviços com libs antigas` e da lista de
  reinício de `Reiniciar serviços com libs antigas`. Caso real: quem roda o
  upgrade por SSH/Wi-Fi não pode reiniciar o NetworkManager no meio do run — a
  proteção de sessão já evitava o reinício, mas a unidade virava TODO eterno em
  todo relatório. Com a config, a decisão consciente de “libs velhas até o
  reboot” fica registrada e o sinal volta a ser limpo.

### Corrigido

- **Monorepos DMS (`.repos/`) sem paridade de recuperação com plugins.** O loop
  de plugins tinha auto-recuperação de divergência (stash incondicional →
  `reset --hard` → pop), mas o loop de monorepos só logava “divergência local?”
  e virava `fail` duro do step. Caso real: `.repos/dankmail` com HEAD num
  branch `local` sem upstream configurado — `git pull origin` recusa por não
  saber o que mergear, e todo run falhava embora o conteúdo já estivesse
  mergeado upstream. A recuperação agora é a mesma dos plugins, centralizada
  em `git_recover_plugin_repo` (`lib/core.sh`).
- **“Behind” medido contra o upstream do branch em checkout.** `git rev-list
  HEAD..origin/HEAD` anunciava “9 commits atrás” para um repo deliberadamente
  mantido num branch próprio já sincronizado com o SEU upstream (forks de
  monorepos DMS). O novo `git_tracking_ref` mede e puxa contra
  `branch.<name>.merge` quando configurado.
- **`stash pop` em conflito poluía o contrato do helper.** Em conflito, o git
  imprime “The stash entry is kept…” no **stdout** — capturado pelo chamador,
  corrompia o parse “`<status> <ref>`” de `git_recover_plugin_repo` e o case
  caía no vazio (repo realinhado, mas classificado como nada). Stdout do pop
  agora vai para o log.

### Alterado

- **pnpm gerenciado pelo corepack agora é atualizado pelo próprio step.** Ao
  detectar `ERR_PNPM_CANT_SELF_UPDATE_IN_COREPACK`, o step roda
  `corepack install -g pnpm@latest` (fallback `prepare --activate`) em vez de
  só virar pendência manual — `corepack use` não serve (reescreve o
  `package.json` do cwd).
- **Motivo do timeout do `pi update --models` corrigido.** Não é transitório:
  é o limite interno de 15 s hardcoded no `package-manager-cli.js` do pi para
  refrescar todos os catálogos. O wording do warn agora diz isso (binário e
  extensões seguem atualizados).

## [3.34.1] - 2026-08-14
### Corrigido

- **Plugins git (DMS, Zsh, OBS) travavam num laço de falha permanente.** Um run
  real reportou `✘ Atualizar plugins DankMaterialShell` em todos os runs
  consecutivos, sempre com `stash falhou; pulando para não arriscar mudanças
  locais` — mensagem que escondia a causa. A cadeia tinha três defeitos
  encadeados, todos corrigidos:
  1. **`fetch --depth=1` impedia qualquer fast-forward.** Num repo com história,
     cada fetch raso cria um novo graft point, e a ponta remota fica sem
     ancestralidade conectada ao `HEAD` local. Resultado: `merge-base
     --is-ancestor HEAD origin/HEAD` era falso mesmo com árvore limpa e zero
     commits locais, então `pull --ff-only` **nunca** conseguia fast-forward e
     todo update caía no caminho de exceção (auto-stash + `reset --hard`).
     O novo `git_fetch_full` desrasa o repo uma vez (`--unshallow`) e o
     fast-forward volta a ser real.
  2. **`git pull --ff-only` não é determinístico.** Com `pull.rebase=true` +
     `rebase.autostash=true` (combo comum em dotfiles) ele vira rebase, e se a
     reaplicação do autostash conflita o git deixa marcadores de conflito no
     working tree **e ainda sai com 0** — o step reportava "atualizado" com o
     plugin quebrado (um `.qml`/`.zsh` com marcadores não parseia). O novo
     `git_pull_ff_only` força `pull.rebase=false` e desliga autostash, e todo
     caminho de sucesso verifica que o repo não ficou unmerged.
  3. **Repo unmerged virava `fail` para sempre.** Com paths em conflito o git
     recusa `fetch`/`pull`/`stash`, então o step falhava em todo run seguinte
     sem nunca reportar a causa real. Agora é detectado antes (`git_has_unmerged`)
     e classificado como `todo` com remediação, e o caminho de `stash pop`
     conflitado restaura a árvore para o upstream (plugin volta a carregar) em
     vez de deixar marcadores — as mudanças locais seguem intactas no stash.

  Os três helpers vivem em `lib/core.sh` porque plugins Zsh
  (`lib/steps/editor_shell.sh`), DMS (`steps.d/40-dms.sh`) e OBS
  (`steps.d/85-obs.sh`) repetiam o mesmo par fetch/pull e carregavam os mesmos
  bugs.

- **`Auto-remediar pendências finais` recompilava pacote AUR com falha
  determinística.** Quando um PKGBUILD quebra upstream (caso real: `pcsx2` vs a
  API do ffmpeg 8), o step de pacman já classificava como `todo` e seguia — mas
  a remediação final disparava `paru -Sua` às cegas e recompilava o mesmo pacote
  do zero, **1m43s medidos** para falhar exatamente igual. O loop de retry
  interno do pacman já sabia que "erro de PKGBUILD, conflito ou compilação não
  cura com retry"; agora essa informação atravessa os steps por um sidecar
  `.aur-build-failed` por `RUN_ID` (mesmo idioma de `.aur-out-of-date`, já que
  steps rodam em subshell e globais não propagam). Se toda a pendência AUR já
  falhou build no run, o retry é pulado; se sobra algo, os quebrados entram como
  `--ignore`.

- **`pi update --models` com timeout reportava razão genérica.** O pi emite
  `Model catalog refresh timed out`, texto que não casa com `NETWORK_TRANSIENT_RE`
  (que exige `connection`/`operation`/`request timed out`), então caía no ramo
  "falha do updater". Timeout de catálogo remoto é transitório por definição e
  agora é reconhecido como tal — sem alargar a regex global, que passaria a
  classificar timeout de qualquer step como falha de rede.

- **Notas de release omitiam commits enviados direto à `main`.** O
  `generate_release_notes` do GitHub privilegia PRs e, na v3.34.0, listou os PRs
  #173–#178 mas omitiu os quatro commits posteriores feitos pelo novo fluxo de
  push direto — justamente as correções de build, CI, extensões do pi e hooks.
  O workflow agora extrai a seção versionada do `CHANGELOG.md` (fonte
  autoritativa que cobre PR e push direto), falha se ela não existir/estiver
  vazia e a usa como corpo da GitHub Release. A v3.34.0 também foi corrigida
  retroativamente com as notas completas.

## [3.34.0] - 2026-08-13
### Adicionado

- **Novo step `Atualizar pi (pi-coding-agent)`.** O pi (`@earendil-works/pi-coding-agent`,
  CLI de IA multi-provedor instalada via npm global) tem self-update nativo, então
  agora é atualizado pelo próprio `pi update` (que reexecuta o npm internamente e
  nunca pede confiança de projeto) — mesma filosofia dos steps do opencode/claude,
  em vez de depender do `Atualizar npm global`. O passo também refresca os
  catálogos de modelos (a "lista de IA": modelos com ferramentas de cada provedor)
  via `pi update --models`, baixando a lista mais recente. É idempotente (reporta
  `already up to date` quando nada muda) e loga a versão antes/depois; falhas de
  rede ou do updater viram `warn` (não derrubam o run). O `Doctor: AI CLIs`
  passou a listar a versão do pi também.

- **O step do pi passou a atualizar também as extensões instaladas.** O
  `pi update` cobre só o binário e o próprio pi avisa na saída
  (`Extensions are skipped. Run pi update --extensions to update extensions`),
  então as extensões ficavam permanentemente defasadas. O step ganhou a fase
  `pi update --extensions`, entre o self-update e o refresh dos catálogos de
  modelos. As fases 2 e 3 são independentes: um provedor fora do ar no refresh
  de modelos não aborta a atualização das extensões (nem vice-versa), e o step
  só reporta `warn` no fim — o binário já atualizado na fase 1 não é mascarado.
  Com três fases de rede, o timeout do catálogo subiu de 180s para 600s (o
  refresh de catálogos dos 5 provedores sozinho já estourava 180s em runs reais)
  e o step recebeu a tag `slow`, de modo que `--skip slow` passa a cobri-lo.

- **`scripts/preflight.sh`, validador de commits e `scripts/install-hooks.sh`.**
  Com a `main` aceitando push direto, o portão que antes vinha do PR passou a ser
  local: o preflight roda Conventional Commits, sintaxe, shellcheck, build do
  standalone e **a suíte bats inteira** em ~45s. O instalador cria dois hooks:
  `commit-msg` dá feedback imediato sobre a mensagem e `pre-push` revalida todos
  os commits ainda não enviados (inclusive cherry-picks ou commits que pularam o
  primeiro hook) antes do portão completo. Hooks customizados preexistentes nunca
  são sobrescritos. `--fast` omite a suíte para iteração rápida.

- **Suíte de testes em paralelo.** `bats --jobs $(nproc)` leva os 1137 testes de
  ~1m50 para ~35s. Foi o que tornou viável colocar a suíte inteira no portão de
  pre-push (em vez de deixá-la só no CI, quando a `main` já estaria quebrada).
  Aplicado também no `ci.yml` e no `release.yml`.

### Alterado

- **`main` aceita push direto — PR deixou de ser obrigatório.** O ruleset
  `main-protection` exigia pull request e status checks para qualquer mudança,
  o que impunha um ciclo de PR + espera de CI a cada commit. As duas regras
  foram removidas; permanecem as proteções contra as operações irrecuperáveis
  (`deletion` e `non_fast_forward`, ou seja, nada de apagar a branch nem
  force-push). O CI continua rodando a cada push na `main` — ele deixou de ser
  um portão de merge e passou a ser o verificador pós-push (suíte completa,
  cobertura e build do standalone).

- **O bump de release passou a ir direto para a `main`.** O `release.yml` abria
  um PR de ciclo curto, esperava os checks e mesclava — máquina que só existia
  para satisfazer o required check e cuja dança de PAT/anti-loop já havia travado
  o release 3.22.0. Agora o job commita e empurra na `main`. O portão não se
  perdeu: o job `release` revalida (bash -n + shellcheck + bats) o commit antes
  de buildar, atestar e criar a tag, então um bump quebrado não vira release. O
  `FU_RELEASE_TOKEN` continua necessário (push com `GITHUB_TOKEN` não dispara o
  CI), mas agora só precisa do escopo `Contents: Read and write`.

- **Commit Lint passou a cobrir push direto na `main`.** O workflow só escutava
  `pull_request`; quando PR deixou de ser obrigatório, a afirmação de que os
  commits eram validados deixou de ser verdadeira. Agora roda em `push: main` e
  nos PRs opcionais, com concorrência por evento/ref. O validador local lê tipos
  e limite diretamente de `.commitlintrc.json`, enquanto o GitHub continua
  usando o commitlint oficial como verificação independente.

- **ShellCheck e Bats fixados na versão do ambiente de desenvolvimento.** O CI
  usava o ShellCheck do apt do ubuntu-24.04 (0.9.0), três minor atrás do 0.11.0
  do Arch — as versões discordam em checagens e severidades, então código
  aprovado localmente era reprovado no CI (e vice-versa). Agora o novo
  `scripts/install-shellcheck.sh` instala a 0.11.0 e o `scripts/install-bats.sh`
  subiu de 1.13.0 para 1.14.0, ambos usados tanto no `ci.yml` quanto no
  `release.yml`. O lint também passou a cobrir `scripts/*.sh`, que nenhuma etapa
  obrigatória olhava.

### Removido

- **Etapa `shfmt` do CI.** Rodava com `continue-on-error: true` sobre um diff de
  ~18k linhas: nunca reprovou nada e ninguém agia sobre a saída, só custava um
  `apt-get install` e ruído em todo run. Formatar o projeto inteiro para
  silenciá-la reescreveria arquivos cujo valor está justamente no alinhamento e
  nos comentários explicativos, destruindo o `git blame`. O `.editorconfig`
  segue documentando o estilo esperado.

### Corrigido

- **`build.sh` destruía o standalone anterior ao falhar.** A validação de
  `FULL_UPGRADE_BUILD_VERSION` morava dentro do bloco redirecionado para o
  arquivo de saída, então o redirect truncava o artefato **antes** de a checagem
  rodar: um override inválido deixava para trás um `dist/full-upgrade-standalone.sh`
  vazio, que ainda parecia um build válido. Na prática bastava rodar a suíte de
  testes para corromper o artefato da árvore de trabalho. Agora a validação
  acontece antes de qualquer escrita e o build é atômico (gera num temporário,
  valida a sintaxe e só então promove com `mv`), de modo que build interrompido
  ou inválido preserva o artefato anterior. O caminho de saída passou a ser
  parametrizável por `FULL_UPGRADE_BUILD_OUT`, usado pelos testes para não tocar
  no `dist/` do repo — o que também eliminou a corrida que fazia
  `tests/build.bats` falhar de forma intermitente sob execução paralela.

- **Skip colava no step anterior no output do terminal.** Um step pulado era
  impresso sem nenhum separador logo abaixo da linha de resultado do step de
  cima, embolando os dois blocos. Agora o skip abre uma linha em branco quando
  vem depois de um step executado — o mesmo respiro que o `step_start` já dava.
  Sequências de skips continuam compactas (senão o `--dry-run`, onde todo step
  vira skip, dobraria de altura) e o skip logo abaixo de um cabeçalho de seção
  não abre buraco duplo.

- **Queda de rede era classificada como falha do updater nas CLIs de IA em JS.**
  O `NETWORK_TRANSIENT_RE` só reconhecia mensagens em prosa (`could not resolve`,
  `connection refused`…), mas as CLIs escritas em Node (pi, codex, gemini, qwen,
  cline, kimi) e o instalador nativo do Claude Code propagam o erro cru do
  undici — `fetch failed`, `ENETUNREACH`, `ENOTFOUND`, `connect ECONNREFUSED`,
  `socket hang up`. Sem esses tokens, o `run_network_cmd` devolvia o rc bruto e o
  ramo "falha de rede" desses steps era código morto: um outage transitório
  virava `pi update falhou` (motivo enganoso) em vez de `rede indisponível`. O
  regex passou a cobrir os códigos de erro do Node/undici.

- **`Atualizar Claude Code CLI` derrubava o run inteiro numa queda de rede.** O
  step devolvia o código de saída bruto do `claude update`, que sai com 1 quando
  não consegue falar com `downloads.claude.ai`. Uma oscilação de rede marcava o
  step como **falho**, divergindo dos steps irmãos (opencode/pi/ollama), que
  reportam `warn` porque o CLI antigo continua utilizável. Agora o step passa
  pelo `run_network_cmd` e classifica: falha de rede => `warn` com motivo
  `rede indisponível para claude update`; qualquer outra falha do updater =>
  `warn` com motivo `claude update falhou`.

- **`Atualizar Claude Code CLI` estourava o timeout e deixava o CLI travado na
  versão antiga.** O instalador nativo baixa um binário de ~300 MB por release
  para `~/.local/share/claude/versions/<versão>` e só então move o symlink
  `~/.local/bin/claude`. Com o timeout de 120s do catálogo, o step era morto no
  meio do download e sobrava um arquivo truncado (0 byte, sem bit de execução) —
  que o updater passava a tratar como "versão já baixada", nunca retentando. O
  resultado era um `warn` de timeout a cada run enquanto o `claude` seguia
  parado na versão anterior indefinidamente. O timeout subiu para 600s (mesmo
  patamar dos demais steps de download pesado) e o step agora varre binários
  truncados antes e depois do update, além de validar que o symlink aponta para
  um binário utilizável (senão reporta `warn` acionável em vez de silenciar).
  O step também passou a ser marcado com a tag `slow`, então `--skip slow`
  finalmente o cobre. O diretório varrido é configurável por
  `CLAUDE_NATIVE_VERSIONS_DIR` (agora documentado na tabela de variáveis do
  README) para instalações fora do caminho padrão.

- **Publicação no AUR falhava e deixava o pacote defasado.** As janelas curtas
  de manutenção do AUR (`The AUR is down due to maintenance`) derrubavam o push
  SSH do job `Publish to AUR` no `release.yml`, que não tinha retry. A release
  saía no GitHub mas nunca chegava ao AUR — as versões 3.32.0, 3.32.1, 3.33.0 e
  3.33.1 ficaram só no GitHub, com o AUR parado em 3.31.1-1. O job agora aguarda
  o serviço responder (`git ls-remote`, até 20 tentativas de 30s) antes de
  publicar, e o `timeout-minutes` subiu de 15 para 25 para acomodar a espera.

## [3.33.1] - 2026-08-09
### Corrigido

- **`Atualizar pnpm (self)` falhava o run quando o pnpm é gerenciado pelo
  corepack.** Instalado via corepack (shim `corepack/dist/pnpm.js`), o `pnpm
  self-update` é recusado com `ERR_PNPM_CANT_SELF_UPDATE_IN_COREPACK` e o step
  caía em `fail` duro (exit 2). Agora esse caso é detectado e vira `todo` com
  remediação (`corepack use pnpm@latest`): o self-update e o fallback via
  npm-global não se aplicam a pnpm corepack, é uma configuração legítima.

- **`Verificação final de gerenciadores` reportava `pnpm global` desatualizado
  por engano.** O `pnpm -g outdated` emite `ERR_PNPM_NO_IMPORTER_MANIFEST_FOUND`
  no stdout (exit 0) quando o global não tem `package.json` (sem pacotes
  globais); a checagem final contava essa linha como pendência. Agora ela é
  filtrada — `update_pnpm_globals` já tratava o caso como "sem pacotes", a
  checagem final passou a casar.

## [3.33.0] - 2026-08-09
### Adicionado

- **Relatório Markdown passa a incluir as notícias novas do Arch.** As notícias
  (incluindo as com flag de intervenção manual) só apareciam no terminal/log do
  run; o relatório `REPORT_ON_FINISH` e o `--report` agora trazem uma seção
  "## Notícias do Arch" com data, tipo (intervenção/informativa) e título
  clicável. O step `Checar notícias do Arch Linux` grava os itens em
  `full-upgrade-<run_id>.news` (roda em subshell por timeout do catálogo, então
  o dado vai a arquivo, como os snapshots de pacotes) e um novo evento `news`
  no JSONL alimenta o parser do relatório.

- **`Verificação final de gerenciadores`.** A verificação final cobria só
  pacman/AUR: um update de npm/pnpm/cargo/gem/flatpak que falhasse no meio do
  run terminava silencioso. O novo step (categoria `final`, read-only) reconsulta
  esses gerenciadores depois dos steps de update e devolve `todo` com a lista do
  que sobrou. Ficam de fora pipx, uv tool e go, que não expõem consulta de
  "outdated" sem executar o upgrade.

### Alterado

- **`Doctor: fwupd security` deixou de repetir a tabela HSI no terminal.** A
  tabela inteira (~55 linhas, quase toda de atributos ✔ sem ação possível) já ia
  para o arquivo de log via `log_raw`; agora o terminal recebe só a contagem de
  ✔ e a lista dos atributos ✘ sem suporte no hardware. O bloco de histórico do
  fwupd (linhas com data, que também usam ✘) não é mais confundido com atributo.

### Corrigido

- **`Atualizar plugins customizados do Zsh` falhava quando o upstream reescrevia
  o histórico.** Um force-push no repositório do plugin (comum em projetos de um
  mantenedor só) deixava o clone divergente e o `git pull --ff-only` abortava com
  `Not possible to fast-forward`, derrubando o step inteiro para `fail`. Agora,
  com a árvore limpa, o clone é realinhado em `origin/HEAD` — o HEAD anterior
  fica guardado em `refs/full-upgrade/pre-realign/<timestamp>`. Plugin com
  modificação local não é tocado e vira `todo`, não `fail`.

## [3.32.1] - 2026-08-02
### Corrigido

- **`Doctor: TRIM de SSD` acusava "SSD sem TRIM" em máquina com TRIM ativo.**
  O teste era `findmnt -no OPTIONS | tr ',' '\n' | grep -qE '^discard(=|$)'`.
  Com `set -o pipefail` (ativo no entrypoint) o `grep -q` casa, sai, e o `tr`
  toma SIGPIPE: o pipeline devolve 141 e o `if` lê isso como "não casou". Numa
  raiz btrfs montada com `discard=async` o step reportava `todo` pedindo para
  habilitar algo que já estava ligado. A detecção agora usa a função pura
  `mounts_with_discard` (uma chamada ao `findmnt`, comparação token a token, e
  `nodiscard` continua não contando) e o resultado alimenta tanto a decisão
  quanto a lista de mountpoints do log.
- **A mesma armadilha em mais 56 lugares.** `produtor | grep -q PADRÃO` devolve
  141 sob `pipefail` sempre que o produtor ainda está escrevendo quando o grep
  sai — o que acontece com qualquer saída multi-linha grande o suficiente para
  não caber no buffer do pipe (64 KiB). Todos foram convertidos para herestring
  (`grep -q PADRÃO <<<"$var"`), que não é pipeline. Os casos com consequência
  real: a detecção de erro transitório de rede em `run_network_cmd`/`_retry` e
  nos steps de npm/pnpm/cargo/paru (uma falha de rede viraria `fail` em vez de
  `warn`, derrubando o exit code do run) e o rebaixamento de falha de build AUR
  para `todo` em `update_system_aur`, que recebe a saída inteira do paru.
- **`array_contains` substitui `printf '%s\n' "${arr[@]}" | grep -qx`** nos dois
  testes de pertinência (pnpm com pacote linkado, minors do uv Python), pelo
  mesmo motivo — e sem fork.
- **`remediation` nunca chegava ao log.** Ela usava `printf` cru em vez de
  `log`, então a linha `Remediação: …` — justamente a parte acionável que se
  relê depois — existia só no terminal, some do `full-upgrade-<run>.log` e do
  relatório, e ainda era impressa sob `--quiet`, contra o contrato do próprio
  projeto. Nenhum dos 11 call sites (news, containers, pip/pipx, rustup, npm,
  pnpm, TRIM) aparecia em log nenhum. Agora passa por `log`.

### Adicionado

- **`tests/shell_hygiene.bats`** trava a regressão: prova que a armadilha existe
  neste bash, que a herestring a evita, e falha o CI se qualquer
  `cmd | grep -q` reaparecer em `lib/`, `steps.d/` ou nos entrypoints. Mais
  cobertura de `mounts_with_discard` e do `Doctor: TRIM de SSD` nos quatro
  cenários (discard montado, `fstrim.timer` ativo, nenhum dos dois, máquina só
  com disco rotacional), com sysfs falso via `FU_SYSBLOCK_DIR` para não depender
  do disco de quem roda.

## [3.32.0] - 2026-08-02
### Adicionado

- **`Doctor: crashes recorrentes (coredump)`.** Um programa que quebra várias
  vezes por semana é bug, mas isso não aparecia em lugar nenhum: o Doctor de
  journal lista `dumped core` como uma assinatura entre outras, só do boot
  atual e sem agregar por programa, então 11 SIGSEGVs do mesmo binário passavam
  como nota informativa. O step novo agrupa `coredumpctl list` dos últimos 14
  dias por programa e devolve `todo` para quem quebrou 3+ vezes **e** voltou a
  quebrar nas últimas 48 h — sem a segunda condição, um crash já corrigido
  manteria o step em `todo` por duas semanas. O agrupamento usa o nome do
  executável, não o caminho: AppImage extrai para
  `/tmp/appimage_extracted_<hash>/` a cada execução, e por caminho a recorrência
  viraria N ocorrências únicas. Não depende do core file existir no disco (os
  metadados ficam no journal mesmo após vacuum ou `Storage=none`).

## [3.31.1] - 2026-07-28
### Corrigido

- **`Atualizar Hermes` não expira mais durante um update normal.** O limite de
  120s era menor que o tempo real do updater quando ele drena/reinicia o gateway
  (113s medidos), e um `git fetch` transitório podia consumir todo o step ainda
  no `--check`. O probe agora tem limite próprio de 30s e cai para a tentativa
  completa; o step dispõe de 300s e registra falhas de rede/execução com motivo
  e caminho do log.
- **`fwupd` 2.1.7 não gera warning falso de regressão HSI.** A versão passou a
  incluir `Locked MTD` no cálculo e rebaixou HSI:3 para HSI:1 quando o hardware
  retorna apenas `not-supported`/`missing-data`, sem mudança na postura real da
  máquina. Esse caso exclusivamente informacional agora é reconhecido; qualquer
  outro bloqueador HSI-2 continua como `warn`.

## [3.31.0] - 2026-07-27
### Adicionado

- **Merge automático de `.pacnew` seguros (`AUTO_MERGE_PACNEW`, default `0`).**
  O caso recorrente — o pacote só mexeu em comentários/opções novas e o usuário
  só tinha descomentado linhas — não precisa de decisão humana e voltava como
  `todo` a cada upgrade. O merge parte do `.pacnew` e reinsere as linhas ATIVAS
  do arquivo atual byte a byte; só é aplicado quando o resultado tem exatamente
  a mesma configuração em vigor (nenhuma diretiva do usuário some, nenhum
  default novo do pacote entra sozinho). Grava
  `<arquivo>.full-upgrade.bak.<timestamp>` antes de sobrescrever e roda o hook
  de pós-merge quando existe (`/etc/locale.gen` → `locale-gen`); falha no hook
  fecha o step como `warn`, e falha ao remover o `.pacnew` mantém a pendência.
  `sudoers`,
  `passwd`, `shadow`, `group`, `gshadow`, `fstab` e `crypttab` nunca entram no
  merge automático. Nunca roda sob `--mode doctor`/`--dry-run`/`--no-repair`.
- **Bloco "Próximos passos" no resumo.** Os motivos de `fail`/`todo`/`warn` já
  saíam dentro de cada categoria, mas num run de ~120 steps eles rolam para fora
  da tela e sobrava só a contagem ("2 item(ns) precisam de decisão"). O resumo
  agora fecha com a lista consolidada dos itens acionáveis, na ordem
  fail → todo → warn.

### Corrigido

- **Saída de comandos externos passou a respeitar a indentação e o `--quiet`.**
  32 pontos escreviam com `tee >(_strip_ansi >> "$LOG_FILE")`, jogando a saída
  na coluna 0 — a mesma coluna das linhas de status do full-upgrade — e vazando
  para o terminal mesmo sob `--quiet`. Todos passaram a usar o novo
  `log_stream`, com a mesma indentação e o mesmo filtro de ruído de build que o
  `run_logged` já aplicava. As pipelines que só recortam a saída para exibição
  (a saída crua já tinha ido ao log via `log_raw`) passaram pelo novo `log_out`,
  que indenta e é silencioso sob `--quiet` — antes elas imprimiam na coluna 0 e
  ignoravam o `--quiet`.
- **`Atualizar pacotes Snap` não falha mais por reboot pendente.** Depois de um
  upgrade de kernel no mesmo run, o snapd não consegue montar o squashfs
  ("cannot setup loop device") e o step virava `fail` com motivo vazio. Agora
  tenta carregar o módulo `loop` e repetir; se persistir, fecha como `warn` com
  o motivo real. Sem nenhum snap instalado, o refresh é dispensado.
- **`Garantir Antigravity` não gera mais `todo` inacionável.** O check roda
  depois da instalação via AUR, então "atrás do upstream" significa que o
  PKGBUILD é que está atrasado — não há ação do usuário. Virou informativo.
- **Systray voltava a contagem menor que a do run.** `tray_last_doctor_pending_items`
  filtrava por categoria `doctor`/`final`, escondendo `todo`/`warn` de `ai`,
  `lang`, `cleanup` etc. — e como esse contador sobrescreve o `todo` do summary,
  o badge e o estado ficavam menores que o resumo (2 `todo` viravam
  "1 pendência"). Agora considera qualquer categoria.
- **Espaço livre abaixo de 1 GiB não sai mais como `0GiB`.** O pré-flight
  imprimia `/boot: 0GiB (756MiB) livre` e o limiar como `< 0GiB`. Novo helper
  `fmt_mib` formata em MiB abaixo de 1 GiB e em GiB com uma casa acima disso.
- **`_strip_ansi` passou a remover também sequências OSC** (`\e]…BEL`/`ST`),
  que viravam lixo de uma linha só no meio do log.
- **Ortografia:** o step `Remover pacotes orfãos` virou `Remover pacotes
  órfãos`. Quem usa `--skip`/`FULL_UPGRADE_SKIP` com o nome antigo precisa
  atualizar a string.

## [3.30.0] - 2026-07-25
### Adicionado

- **Relatório `.md` passou a ter a seção "Pacotes alterados".** O evento
  `pkg_changes` já existia no JSONL e o `report.sh` simplesmente não o lia: o
  relatório — o artefato que se arquiva e compartilha — não dizia o que mudou na
  máquina. Agora traz as contagens e a tabela pacote a pacote (de → para).
- **O JSONL passou a guardar a LISTA de pacotes, não só as contagens.** O evento
  `pkg_changes` gravava apenas `upgraded/installed/removed`, jogando fora o diff
  que já havia calculado; como os snapshots `.pkgs-before` são rotacionados, o
  registro de "o que mudou no run X" se perdia por completo. JSONL de versões
  anteriores continua sendo lido (mostra as contagens, sem a tabela).

- **Portão de conectividade nos steps com tag `network`.** Um step de rede
  rodando sem rede não falha rápido: ele *pendura* até estourar o timeout do
  catálogo — foi assim que o `Doctor: CVEs de pacotes oficiais (arch-audit)`,
  com ~2s de trabalho real, queimou os 120s inteiros. Agora o `run_step` sonda a
  conectividade antes desses steps. A sonda nunca bloqueia: checa a tabela de
  rotas (IPv4 **e** IPv6, para não reprovar rede só-IPv6) e resolve um nome sob
  `timeout`. Se a rede estiver fora, espera até `NETWORK_GATE_WAIT_S` (20s) pela
  volta — restart de serviço de rede reconecta em poucos segundos — e só então
  fecha o step como aviso, com o motivo `sem conectividade (aguardou Ns)`. O
  veredito é memorizado no processo pai (30s para "up", 10s para "down"), então
  uma queda de rede não vira dezenas de esperas em série. Ajustável por
  `NETWORK_GATE`, `NETWORK_GATE_HOST` e `NETWORK_GATE_WAIT_S`; visível em
  `--config` e no `config.example`.
- **Invariante de catálogo:** todo step que chama `run_network_cmd`/`_retry`
  precisa carregar a tag `network`, verificado por teste. Sem a tag o step fica
  fora do portão e volta a pendurar — o teste impede a regressão silenciosa.
- **`Atualizar archlinux-keyring` ganhou a tag `network`** (faz `pacman -Sy`).

### Corrigido

- **`--report` e `--history` tratavam um `--dry-run` como run real.** O dry-run
  grava um JSONL com a mesma forma de um run de verdade (todo step vira skip), e
  só o tray filtrava isso — por conta própria. Resultado: depois de qualquer
  `--dry-run`, `full-upgrade --report` emitia o relatório da simulação (121
  skips, 5s) como se fosse o do upgrade, e o `--history` punha a simulação na
  tabela e na tendência. O predicado virou um só (`jsonl_is_dry_run`, `json.sh`)
  usado pelos três: `--report` sem `--from` pula dry-runs ao escolher o alvo,
  `--history` os exclui, e um relatório pedido explicitamente com `--from` de um
  dry-run agora abre avisando que é simulação.
- **Rotação de artefatos deixava de limpar quase tudo que não fosse do padrão.**
  A rotação casava `full-upgrade-*.<ext>` contra uma lista fixa de extensões e
  vazava por duas frestas ao mesmo tempo: extensão fora da lista (**114**
  `.aur-out-of-date` e 8 `.pacfiles-todo` acumulados) e artefato com outro
  prefixo (**213** `hermes-update-*.log` escritos por um plugin de `steps.d/`).
  Passou a agrupar por RUN_ID: mantém os artefatos dos `MAX_LOGS` runs mais
  recentes e apaga os dos runs antigos, seja qual for o nome ou a extensão —
  inclusive de plugins e de tipos que ainda nem existem. Arquivos sem RUN_ID no
  nome (`arch-news-last`, `tray-state.json`, logs avulsos) não são tocados, e o
  run em andamento é protegido explicitamente. Numa máquina real: 412 → 86
  arquivos, 251 → 20 runs.
- **Tamanho relatado pela limpeza de logs ignorava o que ela realmente mexe.**
  Media `du -sm` do diretório inteiro, somando `backups/` e `burpsuite/`, então
  imprimia "1996MB → 1996MB" depois de remover arquivos de verdade. Agora soma
  só os arquivos do primeiro nível, que são os que a rotação gerencia.
- **Tendência de duração do `--history` comparava com run filtrado.** Um
  `--only doctor` de 5s no meio do histórico produzia "5s → 7m 10s (↑ +7m 05s)",
  como se o upgrade tivesse ficado 85× mais lento. Agora compara com o run
  anterior mais recente de escopo parecido (≥50% dos steps executados), avisa
  quantos runs filtrados foram pulados e, quando não há nenhum comparável, diz
  isso em vez de inventar um número.
- **Units críticas sem restart agora viram recomendação de reboot.** O motivo
  do step passou a nomear as units (`2 unit(s) crítica(s) com bibliotecas
  antigas: NetworkManager.service …`) e alimenta o rodapé `Reboot recomendado:`
  do resumo e o tray, em vez de ficar num TODO solto que não dizia qual era a
  saída. A recomendação já registrada por `Doctor: reboot pendente` (kernel novo)
  tem precedência.
- **Serviços de rede não são mais reiniciados no meio do run.**
  `NetworkManager`, `wpa_supplicant`, `systemd-networkd`, `systemd-resolved`,
  `iwd`, `connman`, `netctl` e `dhcpcd` entraram na mesma proteção que já cobria
  display managers e units de sessão. Num run real, reiniciá-los deixou os steps
  seguintes sem conectividade e o `Doctor: CVEs de pacotes oficiais
  (arch-audit)` — que roda em ~2s — travou até estourar o timeout de 120s. Além
  disso, derrubar a rede desconecta quem roda o upgrade por SSH. Como os display
  managers, essas units ficam para o logout/reboot.
- **Step com timeout fecha pelo mesmo caminho visual dos demais avisos.** Antes
  imprimia `[warn] nome (timeout Ns excedido)`, com símbolo e formato diferentes
  do resto do TUI, e gravava o motivo como `timed_out`. Agora usa o `⚠` padrão e
  o motivo diz qual limite estourou (`tempo esgotado: limite de Ns do catálogo`).
- **Timeout do `Doctor: AI CLIs` subiu de 30s para 90s.** O step leva ~8s ocioso,
  mas sob a carga de um run completo passava de 30s e virava `warn` sem motivo real.
- **`Reparar permissões de captura do Wireshark`** — o nome do step estava sem acento.

### Alterado

- **Mensagens longas quebram na largura do terminal.** `log`/`log_always` agora
  quebram em espaços, repetindo a indentação nas continuações e medindo largura
  de exibição (escapes ANSI não contam). Tokens maiores que a largura (URLs,
  caminhos) saem inteiros, para continuarem copiáveis. O arquivo de log segue
  recebendo a linha inteira, sem quebra, para o `grep` continuar funcionando.
- **Saída de comandos externos sai indentada em 2 espaços.** A coluna 0 passa a
  ser exclusiva do full-upgrade: antes um `→ Syncing…` de um updater qualquer se
  confundia com uma linha de status de step em `todo`.
- **Contador de steps alinhado no progresso** (`[  7/120]`): o nome do step não
  muda mais de coluna ao virar a dezena/centena.
- **Resumo:** durações do "Top 3 mais lentos" alinhadas à direita, bloco de
  pulados com cabeçalho `Pulados (N)`, título `Pacotes alterados` indentado como
  o resto do corpo, e régua indentada descontando a indentação.
- **Tray:** o tooltip diz `N pendência(s)` em vez de `N doctor todo` — a
  contagem sempre incluiu `warn` e `fail`, então um run com 0 todo e 2 warn
  aparecia como "2 doctor todo". O separador do tooltip AppIndicator (`·`) passa
  a ser o mesmo do caminho yad.
- **`Doctor: tempo de boot`** imprime via `log`, respeitando `--quiet`, a
  indentação e a largura do terminal.
- **O portão de release passou a usar a mesma toolchain do CI.** O
  `release.yml` instalava `bats` pelo apt, ou seja, validava a release numa
  versão diferente daquela que aprovou o PR (`scripts/install-bats.sh`, hoje
  1.13.0); o mesmo valia para o `shellcheck`, que agora reaproveita o da imagem
  do runner. Além disso o standalone publicado só era conferido com
  `--version`: agora também passa por `bash -n`, `--list-steps` e um
  `--dry-run --mode full` sem config, como no CI.
- **`release.yml` ganhou `concurrency` sem cancelamento.** Publicar tag, GitHub
  Release e AUR é uma sequência que não pode ser interrompida no meio; duas
  releases simultâneas agora enfileiram em vez de disputar.
- **Smoke do CI cobre as early-exits do `lib/cli.sh`.** Elas são ignoradas no
  Codecov por terem efeitos colaterais, então executá-las é a única checagem que
  existe: `--version`, `--explain-step`, `--config`, `--config-example` e
  `--tray --status` entraram no smoke.
- **`labeler` e `commitlint` cancelam runs obsoletos do mesmo PR** — um verde de
  commitlint anterior a um force-push não fica mais valendo como required check.
- Actions repinadas nos releases correntes: `checkout` v7.0.1, `labeler` v7.0.0,
  `scorecard-action` v2.4.4 e `github-actions-deploy-aur` v4.2.0.

## [3.29.2] - 2026-07-22
### Segurança

- **Lock do Semgrep passa por auditoria de CVEs bloqueante.** Semgrep e sua
  lockfile hash-pinned foram atualizados, e o CI agora executa `pip-audit`.
  Exceções documentadas cobrem somente APIs de servidor MCP/`click.edit()` que
  o job `semgrep scan` não alcança; qualquer vulnerabilidade adicional bloqueia
  o workflow até ser corrigida ou formalmente triada.

## [3.29.1] - 2026-07-22
### Corrigido

- **Artefato standalone de release carrega a versão correta.** O workflow passa
  a versão resolvida explicitamente ao build antes de criar a tag, valida o
  `--version` do binário e publica um `.sha256` portátil, verificável no mesmo
  diretório dos downloads com `sha256sum -c`.

## [3.29.0] - 2026-07-22
### Adicionado

- **Atualização automática do TokenSave.** O novo step usa o self-updater
  oficial `tokensave upgrade`, confirma a versão final e preserva a instalação
  atual quando rede ou upgrade falham.
- **TUI mais compacta e responsiva.** A barra de progresso adapta-se à largura
  do terminal, nomes longos são truncados com reticências e os motivos de
  `warn`/`todo`/`fail` aparecem junto ao status e no resumo.

### Corrigido

- **Tray e resumo não mantêm pendências já resolvidas.** O restart de serviços
  com bibliotecas antigas agora precede sua auditoria pós-condição, e o tray
  inclui pendências da verificação final, como `.pacnew/.pacsave`.
- **Scopes transitórios e configuração de coredump são autorreparados.** Scopes
  `app-*.scope` encerrados saem de `systemctl --user --failed` sem apagar a
  evidência do journal; diretivas inválidas `MaxAge`/`Keep` são removidas de
  `coredump.conf` com backup reversível.
- **Auto-remediação final roda antes da verificação.** O resultado registrado
  passa a representar a pós-condição, evitando `todo` obsoleto após correção.
- **Runs filtrados deixam de inundar o terminal com skips.** Acima de oito
  steps omitidos, a TUI mostra uma linha consolidada; nomes e motivos completos
  continuam preservados no log e nos eventos JSONL. A contagem do banner também
  deduplica filtros sobrepostos, mantendo-se igual ao total real do resumo.

## [3.28.0] - 2026-07-14
### Corrigido

- **Integrações opcionais têm IDs estáveis para opt-out.**
  `FULL_UPGRADE_DISABLED_INTEGRATIONS=openclaw,coderabbit` não depende mais do
  texto traduzido do step; `FULL_UPGRADE_SKIP` continua compatível.
- **OpenClaw não mascara gateway falhado.** O step verifica
  `openclaw-gateway.service` mesmo quando a CLI já está atualizada e registra
  uma remediação acionável no relatório.
- **Auditorias e snapshots reduzem ruído sem esconder evidência.** CVEs Rust
  upstream-only ficam informativas no terminal com saída bruta no log, e o
  aviso de rotação do Timeshift não é exibido como falha após snapshot válido.

## [3.27.0] - 2026-07-13
### Corrigido

- **Journal do boot não contamina mais runs futuros nem o tray.** O Doctor
  continua inventariando o boot inteiro no log, mas calcula severidade com os
  eventos desde o início do run; falhas antigas de AdGuard, dmail e Battery
  Warning já recuperadas viram informativas. Erros novos durante o upgrade
  (inclusive coredumps e I/O) continuam gerando warning.
- **pnpm self-update ganha verificação prévia e fallback global.** Quando a
  versão já está atual o lockfile interno nem é aberto; se o self-updater falhar
  ao converter snapshots com peer dependencies, o projeto global ativo é
  atualizado de forma isolada via npm e a versão final é verificada.
- **Rotação Timeshift volta a funcionar.** A listagem agora usa sudo, falha de
  permissão deixa de ser confundida com lista vazia e o parser cobre as colunas
  reais `Num > Name Tags Description`. O timeout permite recuperar acúmulos
  grandes preservando somente `SNAPSHOT_KEEP` snapshots do full-upgrade.
- **OWASP ZAP passa a atualizar core e add-ons.** Instalações manuais recebem o
  tar Linux da release oficial, com sha256 publicado no GitHub, troca atômica e
  rollback; depois o Marketplace roda numa porta efêmera real para não colidir
  com Burp/ZAP aberto.
- **Tray não fica preso em `running` após o término.** A sincronização final
  libera o lock antes de recalcular o estado; a filtragem da depreciação Ayatana
  também aceita o prefixo GLib que algumas builds adicionam no journal.

## [3.26.0] - 2026-07-11

### Corrigido

- **Tray portátil, consistente e seguro contra instâncias duplicadas.** A unit
  deixa de depender de `dms.service` ou de scripts pessoais, usa a mesma política
  tanto no pacote quanto no `--tray --enable`, e o CLI escolhe systemd ou XDG sem
  iniciar dois daemons no login. O status agora reconhece units do pacote e
  diferencia habilitada/desabilitada; restart de unit ativa é delegado ao
  systemd. Estado e singleton ganharam escrita atômica, permissões 0600, `flock`
  e validação de PID para não sinalizar um processo reciclado. O AppIndicator
  publica o SVG absoluto para hosts StatusNotifier/Quickshell e filtra somente a
  depreciação incondicional emitida pela API Python legada do Ayatana; status e
  check passam a incluir Flatpak e todas as pendências do Doctor.

- **Backup de configs atômico, privado e com rotação garantida.** O tar é criado
  como arquivo parcial, validado antes do rename e removido em falha; diretório e
  arquivos usam 0700/0600, inclusive backups antigos. A retenção é saneada antes
  e depois de cada criação, mantém no mínimo um backup quando habilitada e avisa
  se algum arquivo antigo não puder ser removido, evitando acúmulo silencioso.

- **CLI rejeita argumentos vazios e combinações ambíguas.** Valores inline de
  `--skip`, `--only`, `--report`, `--from` e `--explain-step` agora falham com
  código 2 quando vazios; `--history` exige inteiro positivo e não pode competir
  com `--report`/`--audit`; `--from` exige `--report`. Foram adicionados
  `--tray=SUB` e `--tray-restart`, e start/restart do tray sempre encerram o modo
  CLI sem cair acidentalmente no fluxo completo de upgrade.

- **ShellCheck integral sem findings.** Foram corrigidos quoting em retorno de
  pipeline e normalização do journal, splitting explícito da lista de IDEs e o
  fallback de instalação do self-update; exceções intencionais de função
  dinâmica e strings do gerador standalone agora estão documentadas localmente.

- **Versão sem hash em clones rasos.** `full-upgrade --version` e o build
  standalone só aceitam `git describe` quando a saída começa com semver; sem
  tags disponíveis, usam o arquivo `VERSION` em vez de exibir o SHA do commit.

- **Reinício de serviços não derruba mais a sessão gráfica.** O step
  `Reiniciar serviços com libs antigas` agora protege display managers (inclusive
  aliases dinâmicos de `display-manager.service`), logind, DBus, gettys e units
  de usuário. Essas units ficam pendentes para logout/reboot, enquanto serviços
  seguros continuam sendo reiniciados. Isso evita que `--restart-services -y`
  reinicie `greetd`/GDM/SDDM durante a sessão e deixe o próximo login preso com
  o compositor anterior ainda ativo. A sondagem do `checkservices` agora também
  força o modo sem efeitos colaterais (`-P -L -F -R`): não abre `pacdiff`, não
  recarrega o systemd e não oferece reinícios escondidos durante o doctor.

- **Output real do full-upgrade normalizado.** Remove `vv` do aviso de versão,
  barras duplicadas nos paths do systemd-boot e progresso impossível (>100%) do
  Timeshift no terminal. Grok passa a extrair a semver correta e não executa
  update quando `latest` é igual; OpenClaw usa o registry npm quando seu dry-run
  retorna `targetVersion:null`, evitando reinstalação e restart de 60s sem mudança.
  Updates parciais de plugins do OpenClaw agora viram warning em vez de sucesso.
  Falha histórica do AdGuard já recuperado vira informativa, e o updater Kimchi
  restringe automaticamente seu config com chaves de API para modo 0600.

## [3.25.0] - 2026-07-09
### Adicionado

- **Step `Limpar logs/relatórios antigos` (cleanup).** `rotate_logs` já fazia
  rotação a cada start, mas cobria só `.log`/`.jsonl`; relatórios `.md`
  (`REPORT_ON_FINISH=1`) e snapshots/pid de `sudo-keepalive` do L3 vazavam
  sem limite. Novo step (`cleanup_old_reports`) dá visibilidade no
  resumo/relatório e serve de rede de segurança caso algo escape à rotação
  automática.
- **`--doctor-ack-journal`.** Lista as assinaturas "unknown" do journal do
  boot atual (nem ruído já conhecido, nem erro acionável) e, com
  confirmação, grava cada uma em `~/.config/full-upgrade/journal-noise.txt`
  para não gerar mais warn recorrente de algo já identificado como
  inofensivo.

### Modificado

- **Relatório Markdown agrupado por categoria.** `report_markdown_from_jsonl`
  reaproveita `summary_group_specs` (mesma fonte do resumo no terminal) para
  agrupar os steps por categoria/rótulo, com os mesmos símbolos de status —
  antes era uma tabela plana com texto cru de status.
- **Menu do tray reorganizado.** Pendências de pacotes repo/AUR/doctor
  consolidadas em um submenu único "Pendências (N)"; log, relatório e pasta
  de logs consolidados em "Logs & Relatórios" (AppIndicator/GTK). O fallback
  yad/X11 ganhou separadores entre grupos e a entrada "Abrir pasta de logs".

## [3.24.1] - 2026-07-08
### Corrigido

- **Systray AUR não depende mais de `~/.local/bin/full-upgrade`.** A unit
  systemd do tray agora é tratada como template: o pacote AUR materializa
  `ExecStart=/usr/bin/full-upgrade --tray`, enquanto `install.sh` materializa
  `~/.local/bin/full-upgrade --tray` para instalações locais. Isso evita o
  loop `203/EXEC` em Hyprland/DankMaterialShell quando o reparo de sombra local
  remove a cópia antiga de `~/.local/bin/full-upgrade`.
- **Reparo automático de unit user stale do tray.** Novo step de repair
  reescreve `~/.config/systemd/user/full-upgrade-tray.service` quando ela ainda
  aponta para `~/.local/bin/full-upgrade` em uma instalação gerenciada pelo
  pacman/AUR, e recarrega `systemd --user` quando possível.
- **Empacotamento AUR base sincronizado.** `packaging/aur/PKGBUILD` volta a
  refletir a release atual e ganhou cobertura para impedir que o arquivo de
  serviço seja publicado com caminho de instalação hardcoded errado.
- **Doctor: units de app-autostart reclassificadas como informativas.** Units
  `app-<nome>@autostart.service` (geradas pelo `systemd-xdg-autostart-generator`
  a partir de `.desktop` em `~/.config/autostart`, com `Restart=no`) ficavam
  "failed" sempre que o app de sessão gráfica era fechado/KILLado — artefato do
  generator, não um serviço quebrado. Agora, se só há app-autostart em estado
  failed, o passo vira nota informativa (✔) em vez de todo recorrente; a unit
  ainda é listada (transparência), mas com a explicação. Uma unit de serviço
  real falhada continua acionando o todo normalmente.
- **Doctor: erros de enumeração USB filtrados como ruído.** Falhas de
  enumeração de dispositivo/hub USB com problema de hardware (`device
  descriptor read error -32/-71`, `unable to enumerate`, `attempt power
  cycle`) são entre-device e não-acionáveis pelo full-upgrade (o kernel já faz
  power-cycle e desiste). Passam a ser filtrados como ruído conhecido, como já
  ocorria com bluetooth/ACPI/keyring. Mensagens de enumeração bem-sucedida
  continuam preservadas.

## [3.24.0] - 2026-07-07
### Adicionado

- **Reparar sombra local do full-upgrade sobre a instalação AUR.** Quando o
  binário em `~/.local/bin/full-upgrade` (de `--update`/`install.sh`) sombreia
  o `/usr/bin/full-upgrade` gerenciado pelo pacman, o usuário continuava vendo
  a versão antiga após `pacman -Syu`, precisando de `full-upgrade -u`. Novo
  step `repair_full_upgrade_shadow` remove a cópia obsoleta (preservando
  symlinks de desenvolvimento); `--update` em instalação pacman-managed agora
  redireciona para o gerenciador de pacotes em vez de criar nova sombra; a
  checagem passiva avisa o canal correto (AUR vs `--update`).
- **Daemon do systray via unit systemd user.** Compositores Wayland
  (Hyprland/sway) não processam XDG autostart; `--tray enable` agora também
  instala a unit `full-upgrade-tray.service` (`graphical-session.target`),
  cobrindo sessões sem autostart XDG. `--tray status` mostra o estado da unit.
- **Sincronização do systray ao fim do run.** `finalize()` chama
  `tray_check_now` para o applet refletir o resultado imediatamente, sem
  depender do próximo poll do daemon.

### Corrigido

- **Release destravado: bump de VERSION via PAT.** O PR do bump era aberto com
  o `GITHUB_TOKEN` embutido, e o GitHub suprime workflows `on: pull_request`
  em PRs criados por esse token (anti-loop) — os required checks nunca
  reportavam e o merge ficava `BLOCKED` (travou o release 3.22.0). Agora o PR
  é aberto com `FU_RELEASE_TOKEN` (PAT fine-grained), o CI dispara
  normalmente e o auto-merge funciona. O job também fecha o `[Unreleased]` do
  `CHANGELOG` sob a nova versão.

### Manutenção

- **`.gitignore` granularizado.** A entrada `.claude/` (que ignorava o
  diretório inteiro) foi substituída por `.claude/settings.local.json` e
  `.claude/worktrees/` apenas — assim `.claude/agents`, `.claude/commands` e
  `.claude/skills` (config compartilhada do projeto) voltam a ser
  rastreáveis. Adicionadas também coberturas para artefatos de SO/editor
  (`.DS_Store`, `*.swp`, `*.bak`, `*.tmp`, `Thumbs.db`) e
  `COMMIT_NOTES.md` (rascunho temporário de PR).

## [3.23.0] - 2026-07-07

### Adicionado

- **Auto-remediar CVEs de toolchain Rust: fase 2 de rebuild.** Binários
  cargo-installed que seguem vulneráveis após o `cargo install-update` (já na
  última versão do registry, mas com a CVE pinada no build — instalação com
  `--locked`, prebuilt via binstall ou `Cargo.lock` empacotado do release —
  caso real: cargo-audit 0.22.2 com crossbeam-epoch 0.9.18/RUSTSEC-2026-0204)
  são rebuildados com `cargo install --force` (resolução fresca de
  dependências) e re-auditados. Se nem a resolução fresca tiver versão
  corrigida compatível, vira nota informativa (regra K3) em vez de warn
  recorrente; falha de rebuild continua warn. Novo helper puro
  `cargo_crate_for_bin` (mapeia binário → crate via `cargo install --list`,
  cobrindo binários com nome diferente do crate e instalações git/path) com
  testes bats; timeout do step 600s → 1800s.

## [3.22.0] - 2026-07-06

### Adicionado

- **Steps de atualização para CLIs self-download** (instalador próprio em
  `~/.<tool>`, fora de pacman/AUR): `grok` (xAI), `jcode`, `qodercli` (Qoder),
  `qoderwake`, `kimchi` e `cua-driver` (trycua). Cada um roda por presença do
  binário e usa o update nativo com verificação prévia (`update --check`
  textual, comparação da última release GitHub para `jcode`,
  `kimchi update self --dry-run`, ou `cua-driver check-update --json` → só
  aplica quando `update_available:true`; também atualiza as skills do
  cua-driver). Falha de rede vira `RC_WARN`. Helper compartilhado
  `_selfupdate_check_apply` em `lib/steps/manual_apps.sh`.

### Corrigido

- **Doctor: journal erros críticos** deixa de reportar
  `virt/tdx: TDX not supported by the host platform` como erro crítico —
  é informativo em CPUs sem Intel TDX (adicionado ao filtro de ruído).
- **Doctor: arquivos .pacnew/.pacsave** não duplica mais o `todo` quando a
  verificação final já reportou os mesmos pacfiles no run, inclusive no fluxo
  real com timeout/subshell de `run_step`.
- **Doctor: apps manuais** agora reconhece `grok`, `jcode`, `qodercli`,
  `qoderwake`, `kimchi` e `cua-driver` como cobertos por steps dedicados.
- **AUR: falha isolada de build/download** não dispara mais `bad substitution`
  ao montar o `STEP_REASON` quando o nome do pacote não pôde ser extraído.
- **jcode:** se a versão local não puder ser parseada, o step retorna `RC_WARN`
  sem chamar `jcode update`, evitando mutação sem confirmar atraso.

## [3.21.0] - 2026-07-02

### Adicionado

- **"Checar notícias do Arch Linux"** (novo step read/network antes de
  "Atualizar mirrors"): baixa o feed oficial de news, mostra o que for mais
  novo que a última checagem e classifica títulos com cara de intervenção
  manual (`manual intervention`, `action required`, `breaking change`, …)
  como `todo` com link — a prática clássica pré-`pacman -Syu` que nenhum step
  cobria. Parser RSS puro (awk, sem dependência de xmllint), estado em
  `~/.cache/system-upgrade/arch-news-last-seen`, rede fora vira warn.

## [3.20.0] - 2026-07-02

### Adicionado

- **Auto-remediação de pendências finais** (`AUTO_FIX_FINAL_PENDING=1`, default
  0): novo step mutating "Auto-remediar pendências finais" aplica
  `pacman -Syu` (e retry `paru -Sua`/`yay -Sua`) quando há pendências
  acionáveis no fim do run. Roda antes da "Verificação final de pendências"
  para o resumo confirmar o estado limpo, sem `todo` obsoleto. Nunca roda sob
  `--mode doctor`/`--dry-run`/`--no-repair`.
- **Steps de OBS Studio** (`steps.d/85-obs.sh`): "Atualizar OBS (plugins e
  extensões)" atualiza plugins user-scope (`~/.config/obs-studio/plugins`)
  via git e inventaria os manuais; "Doctor: módulos OBS" lê o log da última
  sessão e aponta módulos falhando o load (todo) e crashes recentes (warn).
  Suporta instalação nativa e Flatpak (config dir resolvido por tipo;
  `OBS_CONFIG_DIR` tem precedência).
- **Monorepos do registry DMS**: plugins instalados via `dms plugins install`
  (symlinks para `plugins/.repos/<hash>/`) agora são atualizados via
  fetch+pull ff-only dos monorepos — antes eram ignorados como "sem git".

### Corrigido

- **Falha transitória do RPC do AUR não derruba mais o run.** Regex central
  `NETWORK_TRANSIENT_RE` (lib/globals.sh) passa a cobrir os erros do reqwest
  do paru ("error sending request ... channel closed"); `update_system_aur`
  ganha 3 tentativas com backoff e fallback `pacman -Syu` — um soluço do
  aur.archlinux.org não bloqueia mais os repos oficiais (vira warn com
  motivo). Caminhos yay/pikaur ganham o mesmo retry+fallback via helper
  compartilhado.
- **Contrato RC em steps git sob rede fora:** "Atualizar Oh My Zsh",
  "Atualizar plugins customizados do Zsh" e "Atualizar plugins
  DankMaterialShell" classificam GitHub inacessível como warn, não fail.
- **Doctor journal**: coredumps ("dumped core") classificam como acionáveis
  com hint apontando `coredumpctl list`/`coredumpctl info <PID>`.

### Alterado

- **Workflows do GitHub otimizados para latência de PR.** CI: coverage kcov e
  upload de artifact só em push/dispatch (em PR a suíte bats roda uma única
  vez, sem a repetição integral sob kcov); shellcheck usa o binário da imagem
  do runner; `bash -n` antes de qualquer instalação (falha barata primeiro);
  runner `ubuntu-24.04`. CodeQL (só analisa `language: actions`) agora é
  path-filtered para `.github/workflows/**` + agenda semanal, e deixou de ser
  required check. Semgrep path-filtered para `**.sh`/`**.bash` + setup próprio.
  Stale passa a cron semanal (com stale=60d, diário era inócuo).
  `greeting.yml` removido (ruído: um runner por issue/PR para saudação).
- **Ruleset `main-protection` simplificado.** Required checks: só
  `Lint & Test` + `Validar Conventional Commits`; sem exigência de branch
  up-to-date (`strict`) e sem exigência de resolução de threads — threads de
  bots de review não bloqueiam mais merge.

### Corrigido

- **CI: kcov no ubuntu-24.04.** O runner `ubuntu-24.04` (introduzido na
  otimização de workflows) não tem `kcov` no apt (apenas no universe do
  22.04), fazendo `apt-get install kcov` falhar com `Unable to locate
  package kcov` no push pós-merge (em PR a coverage não roda, por isso o
  erro só apareceu no merge). Novo `scripts/install-kcov.sh` compila o
  kcov `v43` do fonte (deps de build via apt) e instala em `.ci/kcov`;
  o workflow o chama e adiciona o binário ao `GITHUB_PATH`. Espelha
  `scripts/install-bats.sh` (versão pinada, `.ci/` gitignored).
- **PATH mínimo em launchers não-interativos (tray/systemd).** Runs disparados
  pelo applet systray (unit `systemd --user`) herdavam um PATH sem os
  diretórios de tools do `$HOME` (`~/.npm-global/bin`, `~/google-cloud-sdk/bin`,
  `~/.opencode/bin`, `~/.local/bin`, …), fazendo os gates `has <cmd>` gerarem
  skip falso ("corepack não instalado", "cmd-ausente: gcloud") com tudo
  instalado. Novo `augment_user_path` em `lib/globals.sh` prependa os
  diretórios padrão existentes ao PATH na inicialização.
- **Dep check do catálogo agora honra overrides `*_BIN`.** O `run_step` pulava
  o step com `cmd-ausente: <dep>` mesmo quando o config definia um override
  executável (ex.: `GCLOUD_BIN` fora do PATH), contradizendo o gate de
  `run_all_steps` que já o aceitava. Novo helper `dep_satisfied` em
  `lib/core.sh` aceita comando no PATH **ou** `<DEP>_BIN` executável
  (hífens viram `_`).

### Adicionado

- **Notas operacionais no relatório Markdown.** Steps concluídos como `ok` que
  ainda registram um `reason` informativo agora aparecem em uma seção própria,
  preservando ações adiadas/não-fatais sem elevar o status para `warn`/`todo`.
- **`SECURE_BOOT_STRICT`.** Nova chave de config para tratar Secure Boot
  desabilitado como severidade média no `--audit` apenas em ambientes com
  política rígida; o default passa a ser informativo.
- **Branch protection real na `main` (ruleset).** PR obrigatório antes de
  merge, status checks obrigatórios (`Lint & Test`, `Analyze (actions)`,
  `Validar Conventional Commits`), bloqueio de force-push e de deleção da
  branch, sem bypass para ninguém (incluindo o owner). Resolve a causa raiz do
  achado `Code-Review` do OpenSSF Scorecard (commits iam direto pra `main` sem
  passar por PR); `CI-Tests` e `SAST` também sobem com o tempo conforme PRs
  futuros passam 100% pelos checks.
- **`requirements-semgrep.txt`/`.in` (`.github/`).** Lockfile gerado via
  `pip-compile --generate-hashes` para o `pip install` do Semgrep no CI —
  `semgrep.yml` passa a instalar com `--require-hashes`, resolvendo o achado
  `Pinned-Dependencies` do Scorecard. Dependabot ganhou um ecossistema `pip`
  apontando pra `.github/` para manter versão e hashes atualizados.
- **Seção "Riscos aceitos" no `SECURITY.md`.** Documenta por que os achados
  `Fuzzing` e `Pinned-Dependencies` (em `lib/steps/lang_js.sh`, nos `npm
  install -g` de self-update) do Scorecard foram dispensados (`dismissed`) em
  vez de corrigidos — corrigi-los contradiria o propósito das features.
- **Workflows de CI/qualidade/segurança.** Novos workflows gratuitos em
  `.github/workflows/`: `semgrep.yml` (SAST para Bash — preenche a lacuna do
  CodeQL, que não suporta Bash; resultados em Code Scanning, consultivo),
  `scorecard.yml` (OpenSSF Scorecard com publish de score público), `stale.yml`
  (fecha issues/PRs inativos), `labeler.yml` + `.github/labeler.yml` (rotula
  PRs por caminho), `greeting.yml` (boas-vindas a contribuidores novos) e
  `commitlint.yml` + `.commitlintrc.json` (garante Conventional Commits nos
  PRs). Todos pinados por SHA, least-privilege e com `timeout-minutes`.
- **shfmt consultivo no CI.** Verificação de formatação Bash com `shfmt -i 4
  -d` (não bloqueante) + `.editorconfig` canonizando o estilo (4 espaços).
- **Badge do OpenSSF Scorecard** no README (substitui o badge do Travis).
- **Integração Codecov na CI.** Instala `kcov`, gera cobertura Cobertura XML
  dos testes Bats via `scripts/coverage-bats.sh` (wrapper `scripts/run-bats.sh`)
  e publica pelo `codecov/codecov-action` v7 com `CODECOV_TOKEN`.
- **Instalação reproduzível de Bats na CI.** `scripts/install-bats.sh` instala
  Bats 1.13.0 em `.ci/bats`.
- **Compatibilidade TOML no Python 3.10.** O parser MCP usa `tomli` como
  fallback quando `tomllib` não existe, cobrindo Ubuntu 22.04/Jammy.

### Alterado

- **`--audit` diferencia toolchain Rust de binários `cargo install`.** CVEs em
  `rustup`/toolchain já atualizados deixam de aparecer como alta severidade e
  viram informação sem correção local; bins instalados via Cargo continuam
  acionáveis.
- **Doctor de journal com menos ruído recorrente.** Assinaturas conhecidas e
  benignas de sessão gráfica, Bluetooth/PipeWire e USB serial agora ficam como
  informativas quando são os únicos achados remanescentes.
- **Inventário de apps manuais mais preciso.** Backups/remanescentes e binários
  auxiliares conhecidos deixam de inflar a lista de candidatos sem step.
- **AUR out-of-date é informativo.** Pacotes marcados pelo mantenedor como
  desatualizados são registrados ao fim do run sem virar pendência acionável.
- **Saída Ruby mais concisa.** Quando todas as gems desatualizadas do usuário são
  gerenciadas pelo Arch, o terminal mostra só resumo e mantém a lista completa no
  log.
- **Tray usa o último run real completo como fonte de status.** O status da
  bandeja agora ignora dry-runs e JSONL incompletos de runs ainda em andamento,
  preservando a leitura correta do último `summary` real. O menu ganhou nomes
  mais consistentes, submenus com pacotes repo/AUR pendentes e pendências do
  Doctor, além de feedback/notificação para “Verificar agora” e polling curto
  após ações iniciadas pelo tray.
- **CI (`ci.yml`) modernizado.** Removida a permissão `id-token: write`
  desnecessária; adicionados `timeout-minutes` por job; novo passo shfmt.
- **CodeQL e Release** ganharam `timeout-minutes` em todos os jobs.
- **`release.yml`: bump de VERSION via PR auto-merge.** Como o `main` tem proteção
  de branch (required status checks), o caminho `workflow_dispatch` não consegue
  commitar direto em `main`. Refatorado: o bump agora entra num PR de ciclo curto
  que passa nos checks obrigatórios (`Lint & Test` + `Analyze`) e faz auto-merge;
  depois o workflow tagueia o commit mesclado, builda, publica a release e o AUR.
  O caminho de tag-push (manual) segue sem tocar no `main`.
- **`codecov.yml`: `ignore` de orquestração/entrypoint.** Arquivos com
  side-effects não-testáveis por design (`install.sh`, `build.sh`,
  `full-upgrade.sh`, `lib/main.sh`, `lib/cli.sh`, `lib/sudo.sh`) saem do
  escopo — a cobertura passa a refletir a lógica testável (~22,7%). Flag
  `bats` com `carryforward`; comentário de PR com `files`/critical files.
- **`dependabot.yml`:** `commit-message.include: scope` e label `ci`.
- **Labels do repositório:** criadas `ci`, `lib`, `tests`, `steps`, `scripts`,
  `packaging`, `dependencies`, `github-actions` (referenciadas pelo Labeler e
  pelo Dependabot).

### Removido

- **Travis CI.** `.travis.yml` removido (tier grátis para OSS indisponível e
  100% redundante com o GitHub Actions); badge do README trocado pelo Scorecard.

## [3.17.5] - 2026-06-27

### Corrigido

- **Motivos (`reason`) mais completos em `todo`/Doctor.** Lock concorrente,
  units systemd falhadas, reinício de serviços pendente/cancelado,
  inconsistências do pacman, hooks ALPM, plugins Yazi com mudanças locais e
  pacotes npm linkados/scripts bloqueados agora preenchem `STEP_REASON`,
  melhorando o resumo JSONL e o `--resume`.
- **Logs de comandos externos sem escapes ANSI.** Saídas cruas de Docker prune,
  apps manuais (droid, CodeRabbit, Kiro CLI, ZAP) e integrações empacotadas
  (AdGuard VPN, Copilot CLI, OpenClaw) passam por `log_raw`/`_strip_ansi`
  antes de entrar no arquivo de log.
- **Workflow de release grava `VERSION` com newline.** O caminho
  `workflow_dispatch` agora escreve o valor resolvido com quebra de linha no
  arquivo `VERSION`, mantendo o artefato publicado consistente com a tag.

## [3.17.4] - 2026-06-25

### Adicionado

- **Step `Atualizar plugins Yazi`.** Roda `ya pkg upgrade` para atualizar todos
  os plugins gerenciados pelo `ya pkg` (`package.toml`). Pula sem erro se
  `package.toml` estiver ausente. Retorna `RC_TODO` quando algum plugin tem
  modificações locais (ao invés de falhar silenciosamente), orientando o
  usuário a rodar `ya pkg upgrade --discard` manualmente. Requer `ya` e `yazi`
  instalados; categoria `shell`, timeout 120 s.

## [3.17.3] - 2026-06-25

### Corrigido

- **Cabeçalhos de seção monotônicos no output ao vivo.** Os cabeçalhos `▶▶`
  saltavam para trás durante a execução (ex.: `Linguagens → Doctor →
  Linguagens`, `Doctor → Reparos → Doctor`), dando a impressão de output
  sobreposto e desconexo. A causa era um desalinhamento entre a categoria de
  alguns steps no catálogo e a posição onde rodam no `run_all_steps`, somado a
  uma ordem de execução que não seguia a ordem canônica do `summary_group_specs`.
  Corrigido em três frentes: recategorização de 4 steps no catálogo (categoria ↔
  posição real), reordenação dos steps no `run_all_steps` (sem mudar
  dependências de ordem) e reordenação do `summary_group_specs` para casar com
  a nova ordem de execução. Resultado: 14 cabeçalhos em ordem monotônica (antes:
  27 com 13 repetições).
- **Log de auditoria sem escapes ANSI (Lazy/Mason).** `update_nvim_lazy` e
  `update_nvim_mason` redirecionavam o output do nvim headless direto para
  `$LOG_FILE` com `>> ... 2>&1`, burlando o `_strip_ansi`. O log ficava com
  códigos de cor crus (`\033[35m`, `\033[0m`...) em ~300 linhas, ilegível.
  Corrigido canalizando pelo `_strip_ansi` e capturando o rc via `PIPESTATUS[0]`.

## [3.17.2] - 2026-06-25

### Alterado

- **`Atualizar Hermes` pula o update pesado quando já está atual.** O
  `hermes update` completo (git pull + deps Node + sync de skills) levava ~20s
  sempre. Agora um `hermes update --check` (rápido: só fetch + compara) decide se
  há update; se não houver, pula (~20s → ~4s no caso comum). Helper puro
  `hermes_is_current` com testes. Fecha o trio de updaters self-install que agora
  checam antes de reinstalar (Ollama, OpenClaw, Hermes).

## [3.17.1] - 2026-06-25

### Alterado

- **`Atualizar Ollama` pula o instalador quando já está atual.** O instalador
  oficial (`curl|sh`) levava ~20s mesmo sem update. Agora compara a versão local
  com a última release do GitHub (redirect 302, sem API) e só roda o instalador
  se desatualizado (~20s → ~1s no caso comum). Falha de rede na checagem não
  bloqueia: cai no instalador.
- **`Atualizar OpenClaw` pula o update real quando o core já está atual.** O
  `openclaw update` (npm refresh + sync de plugins + restart do gateway) levava
  ~50s sempre. Agora um `openclaw update --dry-run --json` (rápido) compara
  `currentVersion`/`targetVersion` e pula o update pesado se forem iguais
  (~50s → ~4s no caso comum). Helper puro `openclaw_update_available` com testes.

## [3.17.0] - 2026-06-25

### Adicionado

- **`MIRROR_MAX_AGE_DAYS` (default 7) — pula o refresh de mirrors quando o
  mirrorlist é recente.** O rate-test de mirrors (reflector baixa a `.db` de cada
  candidato) custava mais de 1 min por run. Como mirrors mudam devagar, agora o
  step `Atualizar mirrors` é pulado quando o `/etc/pacman.d/mirrorlist` tem menos
  de N dias — a maioria dos runs nem toca nessa etapa. `0` = roteia sempre.
  Helper puro `mirror_is_fresh` com testes bats.

### Alterado

- **`Atualizar mirrors` muito mais rápido quando roda.** Flags do reflector
  ajustadas: `--age 24` (descarta mirrors não-sincronizados há >24h),
  `--connection-timeout 3`/`--download-timeout 3` (corta a penalidade de mirror
  lento, antes 5s) e `--number 10` (top 10). Em `MIRROR_TOOL=auto`, `rate-mirrors`
  (Rust, paralelo) passa a ser preferido sobre o reflector quando instalado.

## [3.16.1] - 2026-06-25

### Corrigido

- **`Doctor: reboot pendente` não falso-positiva mais o systemd.** A comparação
  usava `systemctl --version` token `$2` (ex.: `261`, sem pkgrel) contra
  `pacman -Q systemd` (`261-1`), e o `cut -d. -f1` não removia o `-1` quando o
  pkgver não tinha ponto — então **todo** bump de pkgrel marcava “reboot
  recomendado” para sempre, mesmo recém-reiniciado. Agora extrai a versão Arch
  completa do parêntese da `systemctl --version` (`systemd 261 (261-1-arch)` →
  `261-1`), idêntica à do pacman, com fallback para o major. Novo helper puro
  `systemd_running_version` com testes bats (achado em run/reboot real).

## [3.16.0] - 2026-06-25

### Adicionado

- **Step Atualizar agent skills (skills CLI)** (`update_agent_skills`) — atualiza
  as agent skills globais em `~/.agents/skills` via `npx skills update --global`,
  cobrindo **caveman**/cavecrew, `9router-*`, last30days e demais skills num único
  passo. Roda por presença de `npx` + do diretório de skills; idempotente
  (reporta “up to date”); falha de rede vira `RC_WARN`. (Tools instalados por
  outros gerenciadores continuam nos seus steps próprios: `codex`/`9router` via
  npm global, `headroom` via uv tools, `node`/`bottles`/`metasploit` via
  pacman/AUR, imagens Docker via o step de Docker.)
- **Applet de bandeja (AppIndicator) repaginado.** No backend Wayland/Hyprland/
  DankMaterialShell o systray ficou informativo e acabado:
  - **Badge** no painel (`set_label`) com o nº de itens acionáveis do estado
    (atualizações / `todo`s do Doctor / falhas); chave `TRAY_BADGE` (default 1).
  - **Menu dinâmico** reconstruído a cada verificação, com cabeçalho que resume o
    estado (glifo + linha de estado, `repo · AUR`, `todo`s, motivo de reboot e
    “Verificado há X”) e mais ações: Atualizar tudo, Só pacotes (`--mode update`),
    Doctor, Reparos, Verificar agora, Ver último log, Abrir pasta de logs, Sair.
    Ações de execução desabilitadas enquanto um run está em andamento.
  - Estados `error`/`attention` entram em `IndicatorStatus.ATTENTION` (hosts
    realçam). Scroll sobre o ícone dispara “Verificar agora”.
  - Novos helpers puros `tray_badge_text`/`tray_relative_time` (com testes bats);
    `--tray --status` passa a mostrar tempo relativo da última verificação.
- **`full-upgrade --tray --restart`** — encerra o applet em execução (graceful) e
  sobe uma nova instância, para recarregar comportamento/ícones após atualizar.

### Alterado

- **Ícones de bandeja redesenhados** — estilo “moeda” coeso (gradiente sutil,
  brilho superior, borda fina, glifo branco nítido), legíveis a 22px em painel
  claro ou escuro.

## [3.15.0] - 2026-06-25

### Adicionado

- **Durações alinhadas em coluna no resumo e no output ao vivo.** Os nomes dos
  steps são preenchidos até uma coluna comum (largura = maior nome, limitada a
  `[24,50]`) para que as durações/motivos `(…)` fiquem alinhados — tanto nas
  linhas de status ao vivo (✔/⚠/→/✘/⊘) quanto no resumo final. Novo helper puro
  `ui_pad`, ciente de UTF-8 (conta caracteres, não bytes — nomes acentuados PT-BR
  alinham certo), e largura memoizada `_step_name_width` derivada do catálogo.
  Testes bats inclusos.
- **Nova família de steps "Apps manuais"** para programas instalados fora de
  qualquer gerenciador de pacotes (sem pacman/AUR/flatpak/snap). Arquivo
  `lib/steps/manual_apps.sh`, categoria `manual` e grupo de resumo próprio.
  Primeiro step: **Atualizar Factory droid** (`update_droid`) — usa o self-update
  nativo `droid update`, verifica antes com `--check` e converte falha de rede
  em `RC_WARN`.
- **Step Atualizar Kiro CLI (Amazon)** (`update_kiro_cli`) — self-update nativo
  `kiro-cli update --non-interactive` (não confundir com a Kimi CLI da Moonshot);
  falha de rede vira `RC_WARN`.
- **Step Atualizar CodeRabbit CLI** (`update_coderabbit`) — usa o self-update
  nativo `coderabbit update` (binário em `~/.local/bin`, sem sudo); falha de rede
  vira `RC_WARN`.
- **Step Atualizar Snyk CLI** (`update_snyk`) — atualiza o binário standalone do
  Snyk (`static.snyk.io`) com verificação **obrigatória** de sha256 publicado,
  detecta instalações via npm (delega ao step npm), e usa sudo só quando o
  binário fica em diretório protegido (senão `RC_TODO`).
- **Step Atualizar add-ons do OWASP ZAP** (`update_zap`) — mantém os add-ons do
  ZAP em dia via Marketplace headless (`zap.sh -cmd -addonupdate`) e reporta a
  versão do core (atualizado manualmente). Falha de rede vira `RC_WARN`.
- **Step Atualizar GitKraken CLI (gk)** (`update_gk`) — atualiza o `gk` via
  releases do GitHub (`gitkraken/gk-cli`), com verificação **obrigatória** de
  sha256 (`gk_checksums.txt`), descompactação do zip e instalação no lugar
  (sudo só quando o destino é protegido; senão `RC_TODO`).
- **Step Doctor: apps manuais (fora de pacote)** (`doctor_manual_apps`) —
  inventário read-only que mapeia binários reais (≥ 1 MiB) em `/usr/local/bin` e
  `~/.local/bin` sem dono pacman, mais diretórios de app em `/opt`, e indica
  quais já têm step de atualização dedicado. Não executa binários desconhecidos
  (evita abrir GUIs). Helper puro `_manual_apps_has_step` com testes bats.
- **Cabeçalhos de seção no output ao vivo.** A execução agora é dividida em
  blocos visuais (`── linha ──` + `▶▶ Grupo`) sempre que o grupo do step muda,
  reaproveitando o mesmo agrupamento do resumo final (`summary_group_specs`).
  O print fica organizado e alinhado, com a execução espelhando os blocos do
  resumo. Novo helper puro `_group_label_for_category` (com testes bats).

### Corrigido

- **`Atualizar add-ons do OWASP ZAP` não dá mais warn falso.** Em run real, o
  `zap.sh -cmd -addonupdate` baixava todos os add-ons com sucesso mas o ZAP ainda
  inicializava o proxy ao final e, com a porta 8080 ocupada por outra instância,
  encerrava com `BindException` e rc≠0 → `RC_WARN` enganoso. Fix: porta efêmera
  (`-port 0`) evita o conflito e o step passa a tratar como sucesso quando a saída
  mostra que a atualização de add-ons concluiu, ignorando falha tardia do proxy.

### Alterado

- **Burp Suite e Wireshark agora são steps independentes.** O antigo step único
  `Garantir Burp Suite e Wireshark` (`ensure_security_tools`) foi dividido em
  `Garantir Wireshark` (`ensure_wireshark`, só `wireshark-qt`) e `Garantir Burp
  Suite` (`ensure_burpsuite`, com fallback PortSwigger). Cada ferramenta tem
  agora status, timeout, tags e log próprios; um fica `warn`/`fail` sem mascarar
  o outro. Ambos seguem atrás de `ENABLE_CUSTOM_TOOLS=1`.

## [3.14.1] - 2026-06-25

### Corrigido

- **Resolução de versão (`SCRIPT_VERSION`) restaurada.** As três linhas de
  `full-upgrade.sh` carregavam o mesmo literal — o `sed` de bump do
  `release.yml` (sem isolar a linha de fallback) tinha sobrescrito os ramos que
  resolvem via `git describe` e arquivo `VERSION`, deixando-os mortos. Os ramos
  voltam a usar `$_git_ver`/`$_file_ver`; o `sed` do `release.yml` (full-upgrade.sh
  e build.sh) agora casa só o valor literal iniciado por dígito, preservando as
  linhas com variável.

## [3.14.0] - 2026-06-25

### Adicionado

- **Integração com o Orca IDE (Stably AI).** Novo step `Garantir Orca IDE`
  (`steps.d/80-orca.sh`): roda por presença do binário/pacote `stably-orca`;
  com `ENABLE_CUSTOM_TOOLS=1` instala quando ausente via helper AUR
  (`stably-orca-bin`) com fallback para AppImage do release oficial — este
  verificado por checksum SHA-256 do próprio release antes de ativar. Em todos
  os casos repara o `.desktop` do usuário e instala o ícone no
  `hicolor/512x512` local. Nova chave de config `ORCA_IDE_BIN` (override do
  binário, auto-detectado).

### Alterado

- **Ordem do fluxo: reparo de shadowing antes do upgrade base.**
  `Reparar comandos locais conflitantes` (genérico e preventivo) agora roda
  antes de `Atualizar pacotes do sistema e AUR`, não depois.
- **Reinício de serviços com libs antigas separado do doctor.**
  `Doctor: serviços com libs antigas` voltou a ser estritamente read-only
  (apenas lista as units afetadas); o reinício passou para um novo step
  mutating `Reiniciar serviços com libs antigas`, gateado por
  `--restart-services` + confirmação/`--yes`. Garante que
  `--mode doctor --restart-services` não reinicia nada.

### Removido

- **Step `Verificar Arch News` removido em definitivo.** Limpeza completa do
  que restava após a refatoração do pré-flight: `tests/arch_news.bats`,
  referências em `README.md`/`TO-DO.md` e a chave `ARCH_NEWS_CHECK`.

### Corrigido

- **Dead code em `doctor_stale_services`.** `return "$RC_TODO"` duplicado,
  indentação quebrada do bloco `RESTART_SERVICES` e variável `problems`
  declarada e nunca usada.

## [3.13.2] - 2026-06-23

### Corrigido

- **Metadados de empacotamento AUR sincronizados.** O `.SRCINFO` ficou em
  `3.13.0` após a v3.13.1, sem refletir o `pkgver` nem as novas `optdepends`
  do systray em Wayland (`python-gobject`, `libayatana-appindicator`) e o texto
  atualizado do `yad`. Regenerado a partir do `PKGBUILD` (`makepkg
  --printsrcinfo`); agora bate byte a byte.
- **Desktop entry do systray sem categoria duplicada.** `Categories` deixa de
  incluir `Utility;` junto de `System;`, eliminando o aviso de
  `desktop-file-validate` (a aplicação podia aparecer duas vezes no menu).
- **Documentação interna (`CLAUDE.md`) atualizada.** A lista de domínios de
  steps passou a incluir `audit`, `backup`, `ide`, `mcp`, `news` e
  `self_update`, que já existiam em `lib/steps/` mas não estavam documentados.

## [3.13.1] - 2026-06-23

### Corrigido

- **Systray agora aparece em Hyprland/DankMaterialShell (Wayland).** O backend
  anterior dependia de `yad --notification`, que aborta fora de X11 com
  `WARNING: This mode not supported outside X11`; o daemon ficava vivo, mas sem
  `StatusNotifierItem` para a barra. Em Wayland o tray agora usa AppIndicator via
  Python/GI (`python-gobject` + `libayatana-appindicator`) e mantém `yad` como
  fallback X11.
- **Daemon não considera `yad` com PID vazio como vivo.** Se o backend gráfico não
  inicializar, `--tray` falha de forma explícita em vez de ficar em background sem
  ícone. Cobertura adicionada em `tests/tray.bats` para seleção Wayland e PID do
  backend.
- **Unit systemd user sem chave inválida.** Remove `Description[pt_BR]`, que o
  systemd ignorava com warning.

## [3.13.0] - 2026-06-23

### Adicionado

- **Systray daemon opcional (`--tray`) inspirado no arch-update, mantendo Bash puro.**
  Novo `lib/tray.sh` implementa applet de bandeja com `yad --notification --listen`,
  sem Python/Qt e sem artefato compilado. O estado é persistido em
  `~/.cache/system-upgrade/tray-state.json` e segue a prioridade
  `running > error > attention > updates > idle`: detecta run em andamento pelo
  lock do full-upgrade, falhas/todos pelo último `latest.jsonl`, e updates por
  `checkupdates` + helper AUR. O clique esquerdo abre `full-upgrade` em terminal;
  o menu inclui fluxo completo, Doctor, verificar agora, último log e sair.
  Novas flags: `--tray`, `--tray --enable|--disable|--status|--check`,
  `--tray-launch` e `--tray-view-log`.

- **Ícones e integração desktop do systray.** SVGs em `assets/icons/` cobrem o
  ícone base e os estados `idle`, `updates`, `attention`, `running` e `error`.
  `install.sh` agora instala os ícones no diretório da aplicação e no tema
  hicolor, além de instalar o desktop entry em `~/.local/share/applications` e a
  unit systemd user em `~/.config/systemd/user`. O pacote AUR passa a instalar os
  mesmos ícones, desktop entry e unit systemd em paths de sistema.

- **Configurações do systray.** `TRAY_CHECK_INTERVAL_M` controla o intervalo de
  checagem, `TRAY_TERMINAL` permite fixar o terminal usado pelo applet, e
  `TRAY_NOTIFICATIONS` liga/desliga notificações de transição (`updates`,
  `attention`, `error`, retorno a `idle`). Helpers puros do tray têm cobertura
  em `tests/tray.bats` (+20 testes).

## [3.12.1] - 2026-06-21

### Corrigido

- **`Atualizar gems de usuário` recriava o shadowing da stdlib (N4).** O step
  rodava `gem update` no `GEM_USER_HOME`, puxando versões novas de gems que o
  Arch já gerencia (rdoc, rake, minitest, rbs…) para o dir do usuário — exatamente
  o shadowing que o `doctor_gem_shadow` (N3) sinaliza, recriado a cada run (e com
  o flood `already initialized constant`). Agora o step **exclui as gems
  gerenciadas pelo Arch** do `gem update`, atualizando só as gems próprias do
  usuário; se todas as desatualizadas forem do Arch, pula com aviso (use pacman).
  Helper puro `gem_user_updatable`; +5 testes.

## [3.12.0] - 2026-06-21

### Adicionado

- **`Doctor: gems do usuário sombreando o sistema` (N3).** Novo step doctor
  read-only que detecta gems instaladas pelo usuário (`~/.local/share/gem`) que
  **sombreiam uma gem real gerenciada pelo Arch** com versão divergente — ex.:
  `rdoc 7.2.0` (user) sobre `6.14.0` (Arch), que faz toda invocação ruby carregar
  a do usuário e despejar `already initialized constant RDoc::*`. Gems default do
  Ruby (`default: X`) são ignoradas (upgrades de usuário nelas são normais);
  sinaliza só divergência real. `RC_TODO` acionável com dica
  `gem uninstall --user-install <gem>`. Helper puro `gem_shadow_diff`; +7 testes.

### Corrigido

- **`todo` recorrente do refresh MCP por lock do cache uv (N2).** Quando o
  `uv cache clean` é adiado porque um server uvx está **ativo** (a própria sessão
  que dispara o upgrade mantém o serena vivo, segurando o lock global), isso é
  esperado e sem ação prática — agora vira **informativo (ok)** em vez de `todo`,
  com a dica `uv cache clean <dist>` para rodar com os MCP ociosos. Erro do uv por
  **outra** causa continua `RC_WARN`. Helper puro `mcp_uv_lock_busy`; testes
  atualizados. Mata o único `todo` que reaparecia em todo run.

## [3.11.1] - 2026-06-21

### Corrigido

- **`Doctor: CVEs de pacotes oficiais` cego no arch-audit moderno (N1).** O parser
  exigia o formato antigo do `arch-audit` (prefixo `Package …` + marcador
  `Update to V!`); o `arch-audit` atual emite `<pkg> is affected by <tipo>. <risco>
  risk!` e indica corrigíveis pelo flag `-u`, não no texto. Resultado: o step
  reportava "Sem CVEs" mesmo com dezenas de pacotes afetados (verificado: 0 contados
  vs 21 reais). Agora o total vem de `is affected by` (aceita os dois formatos) e os
  corrigíveis de `arch-audit -u`. Corrigível → `RC_WARN` (acionável, `pacman -Syu`);
  só sem correção upstream → informativo (return 0, como os CVEs de toolchain Rust
  do K3 — sem virar todo/warn recorrente), mas a contagem é exibida. O `--audit`
  consolidado também separa corrigível (high) de sem-correção (info). Helper puro
  `arch_audit_affected_count` (substitui `parse_arch_audit`); testes atualizados.

## [3.11.0] - 2026-06-21

### Adicionado

- **Typo-guard de chaves de config (L4).** Ao carregar o config, chaves
  atribuídas que não são reconhecidas mas estão a 1–2 edições (Levenshtein) de
  uma chave válida viram aviso não-fatal em stderr — ex.: `ENABLE_CUSTOM_TOOL`
  → "talvez `ENABLE_CUSTOM_TOOLS`?". Variáveis legítimas do usuário (sem
  near-miss) e identificadores curtos são ignorados; nunca bloqueia o run.
  `--config` ganhou uma seção **Chaves não reconhecidas** com as mesmas
  sugestões. Helpers puros `levenshtein`/`config_known_keys`/
  `config_assigned_keys`/`config_lint_keys`; +12 testes.

- **Resumo "o que mudou": diff de pacotes pós-run (L3).** O run captura
  `pacman -Q` antes do upgrade e no fim, e mostra no resumo um bloco **Pacotes
  alterados** com contagem (atualizados/instalados/removidos) e a lista: cada
  atualizado como `nome velha → nova`, instalados com `+`, removidos com `−`
  (capada em 30, restante no log). Inclui mudanças de pacman e AUR e também o que
  a limpeza de órfãos removeu. Evento jsonl `pkg_changes` com as contagens.
  No-op sob `--dry-run` ou sem pacman. Helpers puros `pkg_diff`/
  `capture_installed_pkgs`/`print_pkg_changes`; +3 testes.

- **`--resume`: re-roda só os steps que não fecharam ok no último run (L2).** Lê o
  jsonl do run **real** mais recente (ignora dry-runs, agora marcados com
  `"dry_run"` no evento de run), coleta os steps com status `warn`/`todo`/`fail` e
  re-executa apenas esses (+ core/final). Sem pendências → sai sem rodar. Enorme
  para iteração: depois de um run com 1 todo, `full-upgrade --resume` toca só
  aquele. Helpers `resume_pending_steps`/`resume_latest_real_jsonl`/
  `apply_only_names`; banner mostra `[RESUME]`; +4 testes.

- **`--only` aceita nome exato de step e listas (L1).** Antes `--only` só casava
  categoria/tag; agora cada token também casa o **nome exato** de um step, e
  aceita lista por vírgula. Ex.: `--only "Atualizar Ollama"`,
  `--only "lang,Doctor: saúde de rede"`. core/final continuam sempre rodando.
  Helpers puros `catalog_has_step_name` e `apply_only_filter` (substitui
  `apply_only_category` no caminho do `--only` do usuário); +5 testes.

## [3.10.1] — 2026-06-21

### Corrigido

- **`Auto-remediar CVEs de toolchain Rust` também classifica CVE não-acionável
  (K3).** Run real do v3.10.0 mostrou que o K3 cobriu o step de auditoria
  (`Auditar binários cargo` → `ok`), mas o step de auto-remediação ainda dava
  `warn` na mesma CVE irreparável do `rustup` upstream. Agora, após a remediação
  (que já roda `rustup update`), CVEs remanescentes restritas a binários da
  toolchain viram nota informativa (`ok`); só restam `warn` quando há CVE
  remanescente em binário cargo-installed (de fato acionável). +1 teste, e o caso
  toolchain-remanescente passou a esperar `ok`.

## [3.10.0] — 2026-06-21

### Adicionado

- **Dicas acionáveis no `Doctor: journal erros críticos` (K4).** Para assinaturas
  de erro ambientais recorrentes, o doctor agora imprime uma dica curta abaixo do
  agrupamento: menu XDG ausente (`applications.menu` → instalar `archlinux-xdg-menu`
  + `kbuildsycoca`), Bluetooth/áudio transitório (hci0/a2dp-sink) e falha de
  autenticação sudo/PAM. Read-only, sem mudar o RC do step; assinaturas
  desconhecidas seguem sem dica. Helper puro `journal_hint_for`; +4 testes.

### Alterado

- **CVEs de toolchain Rust não-acionáveis viram nota, não `warn` (K3).** Achado
  recorrente: `Auditar binários cargo` dava `warn` em todo run por CVEs no
  binário `rustup` upstream (crates vendorizadas), que persistem até o upstream
  reconstruir — irreparável localmente. Quando as CVEs estão restritas a binários
  da toolchain (rustup/cargo/rustc), sem nenhum binário cargo-installed
  acionável, e `rustup check` confirma que já está na última versão, o step agora
  rebaixa para nota informativa (`ok`) em vez de `warn`. CVEs em binários
  cargo-installed (atualizáveis via `cargo install-update`) ou com update de
  rustup pendente continuam `warn`. Helper puro `rustup_check_has_update`;
  `tests/lang_rust.bats`.
- **`Verificação final de pendências` distingue cluster segurado por rebuild (K2).**
  Achado recorrente: pacotes do cluster Haskell/GHC reaparecem como pendência
  "oficial" em todo run mesmo após `-Syu` limpo, porque o pacman evita o partial
  upgrade até o cluster inteiro publicar — não são acionáveis (rodar `-Syu` de
  novo não os sobe). O step agora separa esses pacotes (helper puro
  `pending_is_held_cluster`): lista-os como segurados por rebuild upstream (não
  acionável) e só vira `todo` quando há pendência **acionável** de fato. Se só
  restam pacotes segurados, o step fecha em `ok`. +2 testes em
  `tests/m_improvements.bats`.

## [3.9.1] — 2026-06-21

### Corrigido

- **Auto-update MCP (K1) não trava no lock do cache uv.** Achado de run real: com
  servers uvx em uso (sessão Claude/Codex ativa, ex.: `serena`), `uv cache clean`
  fica esperando o lock global de `~/.cache/uv` por `UV_LOCK_TIMEOUT` (default
  300s) e estourava o timeout do step (rc 124 → `warn` enganoso). Agora o step
  roda `uv cache clean` com `UV_LOCK_TIMEOUT=15` (falha rápido) e degrada para
  `todo` com a contenção de lock detectada — sugerindo rodar `uv cache clean
  <pkgs>` quando os servers estiverem ociosos. Nunca usa `--force` (corromperia o
  cache de um processo vivo). Timeout do catálogo do step subiu 120→180s. +2
  testes (lock→todo, erro genérico→warn).

## [3.9.0] — 2026-06-21

### Adicionado

- **Auto-update de servidores MCP (K1).** Novo step mutável "Atualizar servidores
  MCP" (`ai`/`mutating`), gateado por `MCP_AUTO_UPDATE=1` e pela presença de uma
  fonte MCP (`~/.claude.json` / `~/.codex/config.toml`). Fecha o gancho deixado
  pelo H6 (até então `MCP_AUTO_UPDATE` era reservado/no-op). Um planner puro
  (`mcp_update_plan`) classifica cada servidor pela ação de atualização real:
  `fresh` (npx/bunx/pnpm dlx sem versão fixa — já resolve a última a cada run),
  `refresh` (runtime uvx com ambiente em cache ou origem git, que defasa em
  silêncio), `pinned` (versão explícita `pkg@1.2.3`/`==`), `external` (binário
  global/node/script — atualiza pela própria toolchain) e `remote` (HTTP/SSE).
  Só os `refresh` são tocados, via `uv cache clean <dist>` (operação local, sem
  rede, nunca muta pacote do sistema), forçando o rebuild da última versão no
  próximo launch do servidor. Sem alvos uvx → `ok`; com alvos uvx mas sem `uv`
  → `todo` ("instalar uv"). Cobre Claude e Codex, com dedup global>projeto.
  Suíte `tests/mcp.bats` ampliada (+11 casos: classificação por runtime e o
  fluxo do step com `uv` presente/ausente).

## [3.8.2] — 2026-06-21

### Corrigido

- **Doctor MCP não lista subtabelas `.env` como servidores.** O parser do Codex
  agora lê `~/.codex/config.toml` via TOML real (`tomllib`) e enumera só as chaves
  diretas de `mcp_servers`, evitando falsos positivos como `notionApi.env`.
- **npm global sinaliza scripts de install bloqueados.** Quando o npm emite
  `npm warn allow-scripts`, o step "Atualizar npm global" retorna `todo` com
  remediação explícita, em vez de tratar a instalação como totalmente OK.

## [3.8.1] — 2026-06-21

### Corrigido

- **Auto-update (`full-upgrade -u`) resiliente a falha da API GitHub.** Se
  `api.github.com/repos/<repo>/releases/latest` retornar 5xx/rate-limit, o
  detector de última release agora cai para o redirect público
  `github.com/<repo>/releases/latest` e extrai a tag final (`/releases/tag/vX`).
  Isso evita o erro "Não foi possível consultar a última release (rede/API)" em
  cenários onde a API falha mas o GitHub/release está acessível.

## [3.8.0] — 2026-06-21

### Adicionado

- **Doctor: servidores MCP (H6).** Novo step read-only "Doctor: servidores MCP"
  que enumera servidores MCP configurados em Claude Code (`~/.claude.json`) e
  Codex (`~/.codex/config.toml`), agregando nomes repetidos entre fontes e
  mostrando escopo/runtime (`stdio:npx`, `stdio:uvx`, `remote`, etc.). Útil para
  identificar MCP servers npm/uvx que ficam defasados fora do update padrão.
  `MCP_AUTO_UPDATE` foi reservado (default `0`) para futura remediação mutável;
  hoje o step só diagnostica. Parsers puros `parse_mcp_claude_json` e
  `parse_mcp_codex_names`; suíte `tests/mcp.bats`.
- **Helpers AUR e elevação de privilégio alternativos (I3).** O full-upgrade
  agora autodetecta (ou aceita via config) o `AUR_HELPER` (paru > yay > pikaur)
  e o `PRIV_CMD` (sudo > doas > sudo-rs > run0). Com só `yay` (ou `pikaur`)
  instalado, o fluxo de update o usa; com `doas`, toda a elevação passa por ele
  via um **shim** `sudo()` que delega para `$PRIV_CMD` — os diagnósticos do
  doctor e as mutações do pacman continuam chamando `sudo <cmd>` e funcionam sob
  doas/sudo-rs sem refactor. Removido o `cmd_dep=paru` do step de update (que
  causava skip silencioso em máquinas só-yay). Helpers puros `detect_aur_helper`/
  `detect_priv_cmd` e suíte `tests/i3_helpers.bats`. Inspirado no
  [arch-update](https://github.com/Antiz96/arch-update).
- **Saída JSON para `--report` e `--history` (J2).** `--report --json` agora emite
  um objeto JSON estruturado (run_id, versão, início/fim, duração, summary e
  array de steps com status/duração/reason) em vez de Markdown; `--history --json`
  emite `{"runs":[...]}` em vez da tabela. Reaproveita os mesmos extratores awk do
  Markdown com re-escape correto de strings (aspas, contrabarra, controle). Sem
  `--json`, Markdown/tabela permanecem inalterados. Helpers puros
  `report_json_from_jsonl` + helper de teste `assert_json`; +6 testes.
- **Atualizar Kimi CLI — ciente da origem npm (H5).** Novo step "Atualizar Kimi
  CLI" (`ai`/`mutating`, gateado por `has kimi`). O Kimi (Moonshot) é publicado
  como `@moonshot-ai/kimi-code` no npm (bin `kimi`), então quando instalado via
  npm global **já é coberto por "Atualizar npm global"** — este step detecta a
  origem e apenas confirma a cobertura (evita duplicar o `npm install`);
  instalações standalone futuras → `RC_TODO`. Helper `kimi_npm_package` e suíte
  `tests/kimi.bats`.
- **Scrub btrfs em múltiplos mountpoints (J3).** O step "Auto-remediar scrub
  btrfs" agora avalia TODOS os filesystems btrfs montados (não só `/`),
  enumerando-os via `findmnt -t btrfs` e aplicando a mesma lógica de G1 a cada
  um. Subvolumes do mesmo dispositivo são dedupados (scrub é por-device) para
  evitar trabalho redundante; confirmação única para todos os pendentes. Helpers
  `unique_btrfs_mountpoints` (puro, testável) e `list_btrfs_mountpoints`; +6
  testes em `tests/btrfs_scrub.bats`.
- **Doctor: arquivos .pacnew/.pacsave (I2).** Novo step read-only "Doctor:
  arquivos .pacnew/.pacsave" que localiza configs pendentes de mesclagem
  (geradas pelo pacman) em `PACFILES_DIRS` (default `/etc /boot`); `todo` se
  houver, sugerindo `sudo pacdiff` (ou instalar `pacman-contrib`). Helper isolado
  `pacfiles_find` e suíte `tests/pacfiles.bats`. Inspirado no
  [arch-update](https://github.com/Antiz96/arch-update).
- **Atualizar Ollama (H2).** Novo step "Atualizar Ollama" (`ai`/`mutating`). O
  ollama vive em `/usr/local/bin` (instalador próprio), fora do pacman/npm. Por
  padrão só reporta a versão; sob `OLLAMA_SELF_UPDATE=1` reexecuta o instalador
  oficial (`curl -fsSL https://ollama.com/install.sh | sh`). Sem rede ou falha do
  instalador → `warn`; sem `ollama` → `skip`. Helper puro `parse_ollama_version`
  e suíte `tests/ollama.bats`.
- **Notificação desktop ao fim do run (I4).** Nova chave `NOTIFY_ON_FINISH`
  (default `0`). Quando `1` e `notify-send` presente, `finalize()` envia o resumo
  (ok/warn/todo/fail/skip) com urgência conforme o pior status (fail→critical,
  todo→normal, senão low). Nunca derruba o run. Helpers puros `_notify_counts`/
  `notify_body` em `lib/notify.sh` e suíte `tests/notify.bats`. Inspirado no
  [arch-update](https://github.com/Antiz96/arch-update).
- **Atualizar opencode (H1).** Novo step "Atualizar opencode" (`ai`/`mutating`)
  que atualiza o opencode via seu instalador próprio (`opencode upgrade`) — ele
  vive em `~/.opencode/bin`, fora do npm, então não era coberto pelo update de
  globais. Loga versão antes/depois. Falha de rede ou do upgrade → `warn`
  (não-fatal); sem `opencode` → `skip`. Coberto por `tests/opencode.bats`.
- **Checagem de Arch News antes das mutações (I1).** Novo step read-only
  "Verificar Arch News" que roda antes do `-Syu`: busca o feed RSS oficial
  (`https://archlinux.org/feeds/news/`) e alerta (`todo`) sobre itens novos desde
  a última verificação, listando título e data — Arch publica intervenções
  manuais necessárias antes de atualizar. Modelo "reconhece ao rodar" (persiste o
  epoch do item mais novo em `~/.cache/system-upgrade/arch-news-last`). Config
  `ARCH_NEWS_CHECK` (default `1`); sem `curl` → `skip`; sem rede → `warn`. Helper
  puro `parse_arch_news_rss` e suíte `tests/arch_news.bats`. Inspirado no
  [arch-update](https://github.com/Antiz96/arch-update).
- **Atualizar extensões de IDE da família VSCode (H3).** Novo step "Atualizar
  extensões de IDE (VSCode/Cursor)" (`editor`/`mutating`) que roda
  `<cli> --update-extensions` para cada IDE presente (`code`, `cursor`, `codium`,
  `code-insiders`, `vscodium`). Os binários já vêm do pacman/AUR, mas as
  extensões ficavam defasadas em silêncio. Lista de CLIs configurável via
  `IDE_EXT_CLIS` (default autodetect). Falha de rede num CLI → `warn`; nenhum IDE
  presente → `skip`. Helper puro `count_ext_updates` e suíte `tests/ide_ext.bats`.

### Alterado

- **Doctor: diagnóstico acionável de `pip check` quebrado (J1).** O step
  "Doctor: ambiente Python" agora resume os conflitos agrupados por pacote raiz
  (em vez do dump bruto), preserva versões com ponto e specs PEP 440 multi-bound
  (`>=1.0,<2.0`), classifica cada conflito por origem (`[pacman/AUR]` vs
  `[pip --user]`) via `importlib.metadata` e sugere remediação direcionada —
  inclusive o alerta **"NÃO use 'pip install' sobre pacote do sistema"** (quebra
  o pacman). Continua `warn`, sem auto-instalação. Fallback ao dump bruto se o
  parser não casar. Helpers `summarize_pip_check` (puro) e `_classify_pip_origins`
  + suíte `tests/pip_check.bats`.
- **Doctor: AI CLIs agora cobre o conjunto moderno (H4).** O step "Doctor: AI
  CLIs" passou de claude/copilot/hermes para um inventário data-driven read-only
  de claude, copilot, codex, gemini, qwen, cline, opencode, 9router, ollama, kimi
  e hermes, reportando a versão de cada um instalado e a contagem total. CLIs
  ausentes são omitidas (menos ruído); nunca falha o run. Helper puro
  `_ai_cli_first_version` e suíte `tests/doctor_ai_clis.bats`.

## [3.7.0] — 2026-06-20

### Adicionado

- **`--audit --report [ARQ]` — auditoria de segurança em Markdown (G4).** Quando
  `--report` acompanha `--audit`, o relatório de segurança (por severidade, com
  remediação) é emitido em Markdown — gravado em `ARQ` ou no stdout — em vez do
  relatório de run. `--audit` sozinho mantém a saída de texto colorida; `--json`
  segue disponível. Novo formatador puro `audit_report_markdown` (sem ANSI),
  coberto por `tests/audit.bats`.
- **Relatório Markdown automático ao fim do run (G3).** Nova chave de config
  `REPORT_ON_FINISH` (default `0`). Quando `1`, `finalize()` grava o relatório do
  run recém-concluído em `~/.cache/system-upgrade/full-upgrade-<run_id>.md`
  (mesmo conteúdo de `--report`), reaproveitando o JSONL do run. Nunca derruba o
  run: falhas apenas logam. Coberto por `tests/report_on_finish.bats`.
- **CVEs de pacotes oficiais no fluxo padrão via arch-audit (G2).** Novo step
  read-only "Doctor: CVEs de pacotes oficiais (arch-audit)" que roda no fluxo
  normal/`--mode doctor` (não só em `--audit`). Classifica os achados: pacotes
  com correção disponível → `warn` citando `sudo pacman -Syu`; apenas sem
  correção ainda → `todo`; nenhum → `ok`. Falha de rede ao consultar o tracker
  → `warn`. Sem `arch-audit` instalado o step é pulado (`cmd-ausente`). Helper
  puro `parse_arch_audit` e suíte `tests/arch_audit.bats`.
- **Auto-remediação opcional de scrub btrfs (G1).** Novo step "Auto-remediar
  scrub btrfs" (categoria `repair`, efeito `mutating`), atrás da chave de config
  `AUTO_BTRFS_SCRUB` (default `0`). Quando ligado e o scrub em `/` está ausente
  ou mais antigo que `BTRFS_SCRUB_MAX_DAYS`, oferece iniciar `btrfs scrub start /`
  (não-bloqueante) sob confirmação interativa ou `--yes`. Nunca roda sob
  `--mode doctor`, `--dry-run` ou `--no-repair`. Sem sudo sem prompt ou recusa/
  não interativo → `todo`; falha ao iniciar → `warn`. Helper puro
  `btrfs_scrub_state` e suíte `tests/btrfs_scrub.bats`.

### Corrigido

- **Parsing de data do scrub btrfs sob locale não-inglês.** `doctor_btrfs_health`
  (e o novo G1) agora invocam `btrfs scrub status` e `date -d` sob `LC_ALL=C`;
  antes, em ambientes pt_BR, a data localizada ("qui jun ...") não era reparseada
  e a idade do scrub caía silenciosamente em "indeterminada".

## [3.6.0] — 2026-06-20

### Adicionado

- **Flag `--report [ARQ]` — relatório Markdown de um run (F2).** Gera, a partir
  do JSONL já gravado em `~/.cache/system-upgrade/`, um relatório legível:
  cabeçalho (versão, início/fim, duração, resultado, log), tabela de steps
  (status/tempo/motivo) e seções de Falhas/Pendências/Avisos. Sem argumento
  imprime no stdout; com argumento grava no arquivo. `--from RUN_ID` escolhe o
  run (default: o último; aceita prefixo do run_id). Read-only, sai sem rodar o
  upgrade. Nova lib `lib/report.sh` com parser de JSONL em awk (sem dependência
  de `jq`) e suíte `tests/report.bats`.
- **Flags `--fail-fast` / `--continue-on-fail` — política ao primeiro fail (F5).**
  Com `--fail-fast`, o run aborta no primeiro step com status `fail`: os steps
  restantes viram `skip` com motivo `abortado por --fail-fast` (útil em CI ou
  execução manual). `--continue-on-fail` torna explícito o comportamento padrão
  (segue após falhas). O `fail` continua sendo o único status que afeta o
  exit code (2). Coberto por `tests/fail_fast.bats`.
- **Auto-remediação opcional de CVEs de toolchain Rust (F7).** Novo step
  "Auto-remediar CVEs de toolchain Rust", atrás da chave de config
  `AUTO_FIX_RUST_CVES` (default `0`). Quando ligado, audita os binários cargo,
  classifica os vulneráveis em toolchain (rustup/rustc/…) vs cargo-installed e,
  sob confirmação interativa ou `--yes`, aplica `rustup self update && rustup
  update` e `cargo install-update -a`, re-auditando e reportando antes→depois.
  Efeito `mutating` no catálogo: nunca roda sob `--mode doctor`, `--dry-run` ou
  `--no-repair`. Sem rede → `warn`; recusa/não interativo sem `--yes` → `todo`;
  CVEs remanescentes → `warn`. Coberto por `tests/lang_rust_autofix.bats`.
- **Flag `--history [N]` — tendência dos últimos N runs (F8).** Lê os JSONL
  rotacionados em `~/.cache/system-upgrade/` (default N=10) e imprime uma tabela
  por run (data, versão, ok/warn/todo/fail/skip, duração), a tendência de
  duração do run mais recente vs. o anterior e os warns/todos recorrentes (steps
  que aparecem em ≥2 runs). Read-only, sem rede, sai sem rodar o upgrade. Nova
  lib `lib/history.sh` com parser de JSONL em awk e suíte `tests/history.bats`.
- **Flag `--audit` — auditoria de segurança consolidada (F6).** Roda só checks
  read-only de segurança e emite um relatório único agrupado por severidade
  (alta/média/baixa/info) com remediação por item: CVEs de binários cargo
  (cargo-audit) e de pacotes oficiais (arch-audit, se houver), postura de
  firmware HSI (fwupd), Secure Boot, units systemd falhadas, erros de
  autenticação no journal e dependências pip quebradas. Não-mutável (como
  doctor), sai sem rodar o upgrade. `--audit --json` adiciona uma seção
  `{"event":"audit",...}` com findings e contagens. Nova lib
  `lib/steps/audit.sh` e suíte `tests/audit.bats`.

## [3.5.0] — 2026-06-19

### Adicionado

- **Novo step "Atualizar Bun".** Atualiza o runtime Bun via `bun upgrade`. Pula
  com aviso quando o binário é gerenciado pelo sistema (ex.: `/usr/bin/bun` do
  pacman, não-gravável) em vez de tentar e falhar com `EACCES` — nessas
  instalações a atualização fica a cargo do `pacman -Syu`. Catalogado (dep `bun`,
  timeout 120s).
- **Novo step "Atualizar Deno".** Análogo ao de Bun: roda `deno upgrade` e pula
  quando a instalação é root/pacman. Catalogado (dep `deno`, timeout 120s).
- **Novo step "Limpar cache de build do AUR".** Remove artefatos de build
  (`src/`, `pkg/`, `*.pkg.tar.*`, fontes baixadas) acumulados por `paru`/`yay`
  em `~/.cache` — que crescem sem limite (dezenas de GB). Preserva o clone git
  (`PKGBUILD`/`.SRCINFO`/`.git`) para o helper reaproveitar em vez de re-clonar.
  Não exige sudo. Catalogado (timeout 120s, despachado quando `paru` ou `yay`
  está presente; honra `--no-cleanup`).
- **Testes unitários** (bats) para os novos helpers: `npm_global_writable`,
  `npm_audit_prefix` e `cleanup_aur_cache` (preserva `PKGBUILD`/`.git`, remove
  artefatos, lida com cache ausente).

### Corrigido

- **Steps npm não falham mais com `EACCES` quando o prefixo global é `/usr`
  (pacman).** `update_npm_self`, `update_npm_globals` e `update_corepack` agora
  pulam com aviso quando o diretório de instalação global do npm não é gravável
  pelo usuário (caso do pacote `npm` do Arch em `/usr/lib/node_modules`). Antes,
  nesses ambientes o step tentava `npm install -g` e falhava com erro de
  permissão — o que ocorria, por exemplo, ao rodar o full-upgrade num shell
  mínimo (cron, `hyprctl exec`, CI) sem `NPM_CONFIG_PREFIX`.
- **Doctor: detecção do `xdg-desktop-portal` corrigida.** O binário vive em
  `/usr/lib/` (fora do `PATH`), então `has`/`command -v` davam falso-negativo de
  "não instalado"; e o nome do processo é truncado em 15 chars
  (`xdg-desktop-por`), o que fazia `pgrep -x` com o nome completo não casar. Agora
  detecta por arquivo/pacote (`/usr/lib/xdg-desktop-portal`, `pacman -Qq`) e
  checa execução por `pgrep -f` + nome truncado.

## [3.4.0] — 2026-06-19

### Adicionado

- **Integrações `steps.d/` agora são empacotadas e embutidas no standalone/AUR.**
  O `build.sh` inlina os arquivos `steps.d/*.sh` no distribuível single-file, então
  o pacote AUR passa a trazê-las de fábrica (antes só a instalação modular via
  `install.sh` as tinha; o binário AUR pulava todas com mensagem enganosa).

### Alterado

- **Integrações rodam por presença da ferramenta, sem flag.** Hermes, AdGuard VPN,
  GitHub Copilot, DankMaterialShell, OpenClaw e RTK agora são despachadas como os
  steps core (rodam se a ferramenta existir, `skip` caso contrário) — não exigem
  mais `ENABLE_CUSTOM_TOOLS=1`.
- **`ENABLE_CUSTOM_TOOLS` tem escopo reduzido.** Passa a controlar apenas (a)
  Burp/Wireshark, que **instala** o pacote `burpsuite` e por isso não deve rodar
  por padrão, e (b) o carregamento de plugins do usuário em
  `~/.config/full-upgrade/steps.d/`. As integrações empacotadas são sempre
  carregadas (código vetado do repositório).
- Headers dos `steps.d/` normalizados e documentação (README, `config.example`)
  atualizada com o novo modelo de ativação e os overrides `RTK_BIN`/`BURPSUITE_JAVA_BIN`.

### Corrigido

- **Mensagem de `skip` enganosa em steps opt-in.** `custom_step_or_skip` agora
  distingue "requer ENABLE_CUSTOM_TOOLS=1" de "função não carregada de steps.d/",
  em vez de sempre culpar `ENABLE_CUSTOM_TOOLS=0`.

## [3.3.0] — 2026-06-19

### Adicionado

- **Novo step "Atualizar RTK".** Atualiza o RTK (Rust Token Killer) a partir da
  release publicada no GitHub: descobre a última tag pelo redirect de
  `/releases/latest`, só atualiza se a versão local estiver desatualizada, baixa
  o tarball do alvo (`uname -m`: `x86_64-unknown-linux-musl` /
  `aarch64-unknown-linux-gnu`) com `checksums.txt`, **verifica o sha256 (recusa
  instalar binário não verificado)** e substitui o binário no diretório atual.
  Step custom (`steps.d/70-rtk.sh`), duplo-gated por `ENABLE_CUSTOM_TOOLS`,
  catalogado (dep `curl`, timeout 180s).

### Documentação

- README, `config.example`, `CONTRIBUTING.md` e `TO-DO.md` alinhados às
  correções C3–C9: órfãos recursivos, checagem parcial de `systemd --user`,
  fallback seguro de mirrorlist, agrupamento do resumo, timeout Docker e ignore
  efetivo de `poetry-core`.

### Corrigido

- **Melhorias M2–M8 concluídas.** Adicionada retenção de snapshots antigos do
  próprio `full-upgrade`, tempos por grupo e top 3 mais lentos no resumo,
  agregação `category_totals`/`slowest_steps` no `--json`, helper comum de
  comparação de versões, remediações padronizadas, motivo/remediação explícitos
  para pendências oficiais finais, supressão allow-listed de warnings ruidosos
  de build no terminal mantendo log bruto, e rodapé destacado de reboot
  recomendado quando kernel/systemd requer reinício.

- **Remoção de órfãos agora é recursiva e limitada.** `cleanup_orphans` repete
  `pacman -Qdtq` após cada remoção até estabilizar, com limite configurável
  (`ORPHAN_CLEANUP_MAX_ROUNDS`, default 5) e aviso se ainda sobrar lixo.
- **Doctor de systemd não mascara mais escopo `--user` indisponível.** Quando
  não há `XDG_RUNTIME_DIR`/bus de sessão, a checagem parcial é logada
  explicitamente em vez de afirmar "sistema/usuário".
- **Fallback de mirrorlist só restaura backup válido.** Em falha do
  `reflector`/`rate-mirrors`, o backup precisa conter linha `Server =` ativa;
  backup vazio/comentado não sobrescreve a mirrorlist atual.
- **Resumo final não joga Flatpak/Docker/Snap no bloco Doctor.** O agrupamento
  agora usa especificações de grupo e cobre todas as categorias do catálogo.
- **Resumo final não duplica o header "Shell / Editor".** Categorias `editor` e
  `shell` são renderizadas no mesmo bloco.
- **Docker inacessível não segura mais o run por ~75s.** A checagem inicial de
  `docker info` agora roda com timeout curto configurável (`DOCKER_INFO_TIMEOUT_S`,
  default 5s) e pula rapidamente quando o daemon não responde.
- **`poetry-core` não entra mais no update genérico do pip --user quando Poetry
  fixa uma versão exata.** O step calcula o ignore efetivo e evita o ping-pong
  `poetry-core` 2.4.0→2.4.1→2.4.0 no mesmo run.
- **`pip --user` não quebra mais constraints de deps transitivas.**
  `update_pip_user` atualiza apenas pacotes top-level (`pip list --not-required`)
  e deixa o resolver subir as deps dentro da faixa permitida pelo pai. Antes,
  subir uma dep isoladamente via `--upgrade` (ex.: `chardet`) furava a constraint
  do pacote pai (ex.: `pygount` exige `chardet<6`) e deixava `pip check` quebrado.
- **Imagens Docker de registry com porta classificadas corretamente.**
  `_docker_is_remote_image` passa a cortar só a tag (`${img%:*}`); antes
  `${img%%:*}` cortava no primeiro `:` e tratava `localhost:5000/app` como local,
  pulando o `docker pull`.
- **Doctor de saúde do pacman não reporta mais bytecode recompilado como
  problema.** `__pycache__/*.py[co]` (regenerado pelo interpretador) é tratado
  como ruído benigno; `.py`, `.orig` e `.pacnew` seguem reportados.
- **Backup de configs sem ruído de sockets.** `--warning=no-file-ignored`
  silencia os avisos de soquetes que o `tar` nunca arquiva (ex.:
  `/etc/pacman.d/gnupg/S.*`), sem alterar o conteúdo arquivado.

## [3.2.2] — 2026-06-13

### Adicionado

- **`--config` / `-c`**: inspeção read-only da configuração — caminhos (config,
  `steps.d/` empacotado e do usuário, logs/cache), valores efetivos em uso
  (config + defaults + auto-detecção), listas de ignore, paths de tools
  detectados e um exemplo completo de configuração.
- **`--config-example`**: imprime apenas o config de exemplo sem cores
  (pipe-friendly), para criar o arquivo via `full-upgrade --config-example >
  ~/.config/full-upgrade/config`. Usa `config.example` ao lado do projeto quando
  disponível e cai para um exemplo embutido no build standalone.

## [3.1.1] — 2026-06-10

### Corrigido

- **Versão embutida errada ao buildar de um tarball dentro de outro repo git.**
  `build.sh`/`install.sh` rodavam `git describe` sem checar o repositório: ao
  construir o pacote AUR (makepkg extrai o tarball dentro do clone git do AUR),
  o `SCRIPT_VERSION` virava o commit do repo do AUR (ex.: `a0c4017`) em vez de
  `3.1.0`. Agora só usam `git describe` quando o toplevel do git é o próprio
  projeto (contém `full-upgrade.sh` + `build.sh`/`install.sh`); caso contrário
  usam o arquivo `VERSION`. Detectado testando a instalação real via AUR.

## [3.1.0] — 2026-06-10

### Distribuição

- **Pacote AUR `full-upgrade`** (`packaging/aur/PKGBUILD` + `.SRCINFO`). Pacote
  source: baixa o tarball da tag, roda `build.sh` e instala o executável único
  em `/usr/bin/full-upgrade`, com `config.example`, docs e licença nos caminhos
  padrão. Instale com `yay -S full-upgrade` / `paru -S full-upgrade`.
- **Publicação automática no AUR** a cada release (job `publish-aur` em
  `release.yml`): fixa `pkgver`, calcula o `sha256sums` real do tarball e
  publica via `KSXGitHub/github-actions-deploy-aur` (pinada por commit SHA).
  Requer os secrets `AUR_USERNAME`/`AUR_EMAIL`/`AUR_SSH_PRIVATE_KEY` — veja
  `packaging/aur/README.md`.

### CI/CD

- Workflows com todas as actions **pinadas por commit SHA** (supply-chain
  hardening), com o número da versão em comentário. `ci.yml` consolida a
  instalação de `shellcheck`+`bats` e passa a **verificar o standalone**
  construído (`bash -n` + `--list-steps` + `--dry-run`). `release.yml` roda a
  suíte `bats` antes de publicar e expõe a versão da tag para o job do AUR.

### Segurança

- **`--update` agora verifica a integridade do download (C2).** No canal
  `release`, baixa o standalone publicado **e** seu `.sha256`, confere o
  SHA-256 e só instala se bater — binário adulterado/corrompido em trânsito é
  recusado **antes** de qualquer execução, com backup do binário anterior em
  `~/.local/bin/full-upgrade.bak`. Sem `.sha256` na release ou sem
  `sha256sum`/`shasum` disponível, a atualização aborta por segurança. O canal
  `main` mantém o tarball-fonte, agora avisando explicitamente que a
  integridade não é verificada por checksum (somente TLS). Helpers puros novos
  em `lib/core.sh`: `parse_sha256_field`, `file_sha256`, `verify_sha256`
  (cobertos por testes, incluindo cenário de adulteração).

### Adicionado

- **Doctor: saúde do btrfs** (`doctor_btrfs_health`, F3). Em raiz btrfs, soma os
  erros de device acumulados (`btrfs device stats`) e checa a idade do último
  scrub; `RC_TODO` se houver erros > 0 ou o scrub estiver vencido
  (`BTRFS_SCRUB_MAX_DAYS`, default 30) — com remediação. Raiz não-btrfs → skip.
- **Doctor: tempo de boot** (`doctor_boot_time`, F4). Reporta o tempo total de
  boot (`systemd-analyze time`) e as 5 piores units (`blame`); `RC_WARN` acima
  de `BOOT_TIME_WARN_S` (default 60). Sem dados de boot (container) → skip.
- Helpers puros em `lib/core.sh`: `sum_btrfs_dev_errors`,
  `systemd_time_to_seconds` (com testes; suíte 79 → 87).
- **Backup de configs críticas antes das mutações** (`lib/steps/backup.sh`,
  step "Backup de configs críticas", categoria `core`). Arquiva uma lista
  configurável de paths de `/etc` (e dotfiles) em `tar.zst` (fallback `gzip`)
  em `~/.cache/system-upgrade/backups/`, com rotação (`BACKUP_KEEP`). Roda
  antes do snapshot/update. `--dry-run` lista o que arquivaria sem escrever.
  Configurável via `BACKUP_CONFIGS`, `BACKUP_KEEP`, `BACKUP_PATHS`.
- **Pré-flight de espaço para o snapshot** (`SNAPSHOT_MIN_FREE_GIB`, default 2):
  se o livre em `/` estiver abaixo do limiar, o snapshot é pulado com `RC_WARN`
  e remediação, evitando estourar o subvolume. `0` desliga a checagem.
- Helpers puros testáveis em `lib/core.sh`: `space_is_sufficient`,
  `avail_kib_for_path`; e em `lib/steps/backup.sh`: `backup_existing_paths`,
  `backup_rotation_victims`.
- `tests/backup.bats` (6 testes) + testes de `space_is_sufficient` e de
  integridade de catálogo (espaço em borda do nome / join key com `main.sh`).
  Suíte passa de 57 → 70 testes.
- `build.sh` ganhou guarda anti-regressão: falha se algum `lib/steps/*.sh` não
  estiver listado em `ORDER` (evita standalone quebrado em silêncio).

### Corrigido

- **Join key dos steps custom estava quebrado.** As linhas de Hermes, AdGuard
  VPN, OpenClaw, Claude Code CLI e Copilot CLI tinham um espaço inicial no nome
  no catálogo, mas `lib/main.sh` os chama sem o espaço — o mismatch fazia a
  busca de metadata (timeout/`cmd_deps`) cair para o default em silêncio.
  Removido o espaço; teste de integridade agora rejeita espaço em borda.

- **Update AUR não falha mais o run inteiro por pacote isolado quebrado.**
  Quando a transação dos repositórios oficiais aplica com sucesso mas um pacote
  AUR opcional falha o build/download (checksum upstream mudou, PKGBUILD
  travado), `update_system_aur` agora rebaixa o resultado de `fail` (exit 2)
  para `todo` (ação manual), listando os pacotes afetados e a remediação. Falha
  real de transação pacman (conflito, espaço, hook) continua sendo `fail`.
- **Retry do paru agora limpa downloads parciais corrompidos.** A causa do
  `... FALHOU` (checksum) eram arquivos `.part`/fontes baixadas interrompidas
  que a limpeza antiga (só `*.tar.*`) não removia. Novo `_purge_aur_partial_sources`
  apaga `*.part` e formatos de fonte (`*.zip/*.deb/*.AppImage/*.tar.*/...`)
  antes da 2ª tentativa, e o retry só ocorre para erros de rede/integridade
  (não para erro de PKGBUILD/compilação, que não cura com retry).
- **`checkservices` reportava contagem inflada** (ex.: 14 itens para 10
  serviços). O parser confundia `Found: N`, delimitadores `---8<---` e o aviso
  `pacnew file found` com serviços. Agora extrai apenas as units de
  `systemctl restart '<unit>'` (helper puro `parse_checkservices_units`).
- **`cargo audit` dava remediação errada para binários da toolchain.** CVEs em
  `rustup`/`cargo`/`rustc` eram reportadas com "atualize via
  `cargo install-update -a`", que não os toca. Agora classifica cada binário
  (`classify_cargo_bin`) e sugere `rustup self update`/pacman para a toolchain
  e `cargo install-update` só para o que foi instalado via cargo.
- **`_strip_ansi` colapsa barras de progresso (`\r`)**, mantendo só o estado
  final de cada linha — o log deixa de acumular quadros gigantes de
  progresso do `curl`/`wget` gerados pelo paru.
- Filtro de ruído do journal expandido com erros benignos não-acionáveis:
  bugs de firmware/ACPI (`ACPI BIOS Error`, `AE_ALREADY_EXISTS`, `WMI6`),
  drivers (`thinkpad_acpi`, `ftdi_sio` latency, `hci0`), `gkr-pam` (keyring de
  sessão) e o race transitório `Original source was unlinked while parsing
  service file` (flatpak reinstalando `.service` durante o boot scan do dbus).
- `update_pipx` detecta e sinaliza symlinks auto-referentes em `~/.local/bin`
  (ferramenta instalada por `pip --user` **e** `pipx`), com remediação, sem
  falhar o step.
- Removida a definição duplicada de `aur_ignore_args` (vivia em `core.sh` **e**
  `steps/pacman.sh`); fica só em `core.sh`.

### Adicionado

- Helpers puros testáveis em `lib/core.sh`: `parse_checkservices_units`,
  `parse_cargo_vuln_bins`, `classify_cargo_bin` — parsing separado do I/O.
- `tests/core.bats`: +9 testes (parsers acima + colapso de `\r` no
  `_strip_ansi`). Suíte passa de 48 → 57 testes.

### Anterior

- `run_network_cmd`/`_retry`/`log_raw` gravam no log via `log_raw` com guarda de
  `LOG_FILE` vazio, evitando o erro `core.sh: arquivo ou diretório inexistente`
  quando esses helpers são usados antes de `setup_logging` (ex.: durante
  `--update`).

## [3.0.4] — 2026-06-08

### Adicionado

- **Auto-atualização do próprio script** (`lib/steps/self_update.sh`):
  - `full-upgrade --update` / `-u`: baixa a última release do GitHub (tarball da
    tag), extrai e roda o `install.sh`. Pede confirmação, exceto com `-y`.
    Requer apenas `curl` e `tar` — sem depender de `git`/`gh`.
  - `full-upgrade --version` / `-V`: imprime a versão instalada.
  - Step **"Checar atualização do full-upgrade"** no fluxo normal: avisa
    (`todo`) quando há versão nova, sem baixar nada.
  - Configurável via `FULL_UPGRADE_REPO` e `FULL_UPGRADE_UPDATE_CHANNEL`
    (`release` | `main`) no config.
- `tests/self_update.bats`: 12 testes da comparação de versão semver (pura),
  incluindo ordenação numérica (`3.0.10 > 3.0.3`) e normalização de sufixos do
  `git describe`.

### Corrigido

- **Versão exibida como `3.0.0` em instalações.** Como `install.sh` não copia o
  `.git`, `git describe` falhava e a versão caía no fallback embutido. Agora a
  instalação grava um arquivo `VERSION` e o entrypoint resolve a versão na ordem
  `git describe → VERSION → fallback`. `build.sh` também passa a embutir a versão
  sem o prefixo `v`, consistente com o modo modular.
- `log`/`log_always` toleram `LOG_FILE` vazio (chamadas antes de `setup_logging`,
  como em `--update`).

## [3.0.3] — 2026-06-08

### Adicionado

- **Suíte de testes `bats`** (`tests/`): primeira rede de testes unitários do
  projeto, cobrindo funções puras sem mutação:
  - `core.bats` — `elapsed`, `_strip_ansi`, `has`, `add_skip_step`/
    `skip_step_count`, `_step_skip_requested` (com trim), `aur_ignore_args`.
  - `catalog.bats` — `catalog_match_token`, `catalog_info_for_step`,
    `catalog_has_token`, `count_effective_steps`, `apply_only_category`.
  - `catalog_integrity.bats` — invariantes do `step_catalog`: 8 campos por linha,
    timeout inteiro, efeito `read`/`mutating`, nomes de step únicos (a chave de
    junção do framework) e todo `func_name` referenciado existindo em
    `lib/steps/*.sh`, `lib/sudo.sh` ou `steps.d/*.sh`.
  - `tests/test_helper.bash` carrega as libs num shell isolado
    (`globals → ui → core → catalog`) com I/O neutralizado.
- **CI**: novo passo `Unit tests (bats)` no workflow de CI, entre o smoke test e
  o build do standalone.
- Documentação de teste em `README.md`, `CLAUDE.md` e `CONTRIBUTING.md`.

## [3.0.2] — 2026-06-08

### Corrigido

- **`doctor_journal_errors`: timeout em journals grandes.** O filtro de ruído
  reprocessava a saída inteira a cada padrão em subshells encadeados; em journals
  com dezenas de milhares de linhas críticas isso estourava o timeout de 30s do
  step. Agora aplica todos os padrões em uma única passada com `grep -Evf`
  (com fallback defensivo se `mktemp` falhar).
- **`doctor_fwupd_security`: aviso indevido em HSI alto.** Passa a avaliar o nível
  HSI agregado (`>= 2` é aceitável) em vez de tratar todo sufixo `!`
  (HSI-Runtime) ou marcador `✘` de sub-item como problema. `HSI:3!` não vira mais
  `warn`.
- **Logs de auditoria com escapes ANSI crus.** A saída de comandos externos
  (ex.: `fwupdmgr`) era gravada no `$LOG_FILE` com sequências de cor; o arquivo
  agora é limpo via novos helpers `_strip_ansi`/`log_raw`, enquanto o terminal
  mantém as cores.

### Adicionado

- **Campo `reason` no JSONL para `ok`/`warn`/`todo`/`fail`.** Steps definem
  `STEP_REASON` (ex.: contagem de CVEs, `.pacnew` pendentes, serviços com libs
  antigas) e o evento JSONL passa a registrar o motivo. `run_step` recupera o
  valor mesmo quando a função roda no subshell de timeout.
- **`doctor_desktop_health`: sugestão de backend de portal.** Quando o
  `xdg-desktop-portal` está ausente, sugere o pacote correto conforme o
  compositor/sessão (`-hyprland`, `-gnome`, `-kde`, `-wlr`).
- **`CLAUDE.md`** documentando arquitetura, comandos e o padrão de steps para
  contribuição assistida.

## [3.0.1] — 2026-06-05

### Adicionado

- **Suporte a OpenClaw** (`steps.d/60-openclaw.sh`):
  - Novo step custom `update_openclaw` para atualização do OpenClaw CLI.
  - Integração completa com sistema de configuração: `OPENCLAW_BIN` em `config.example`,
    default vazio, auto-detecção via `command -v openclaw` em `lib/config.sh`.
  - Entry no catálogo (`lib/catalog.sh`): categoria `ai`, tags `openclaw,update,network`,
    timeout 120s, função `update_openclaw`.
  - Registro no fluxo principal (`lib/main.sh`) via `custom_step_or_skip` na seção AI CLIs.
  - Gated por `ENABLE_CUSTOM_TOOLS=1` (consistente com Hermes, AdGuard, Copilot, DMS).
- **Melhorias no step OpenClaw**:
  - Log do path do binário detectado.
  - Detecção e log de versão atual via `--version`.
  - Log estruturado no `$LOG_FILE` com timestamp ISO e separadores visuais.
  - Tratamento inteligente de "já atualizado" (case-insensitive, padrões PT/EN:
    `already up to date`, `latest version`, `já está atualizado`, `nothing to do`, etc.).
  - Sanitização de ANSI escape codes na saída do terminal.
  - Limite de 30 linhas no output do terminal (evita flood).
  - Retorno do código de saída original do comando.

### Corrigido

- `lib/cli.sh`: refatoração de formatação/indentação (estilo consistente, sem mudança lógica).
- `lib/sudo.sh`: refatoração de formatação/indentação (estilo consistente, sem mudança lógica).

### Notas

- Arquivo renomeado: `steps.d/60-openclawn.sh` → `steps.d/60-openclaw.sh` (correção ortográfica).
- Nova variável de configuração documentada: `OPENCLAW_BIN` (ex: `/usr/local/bin/openclaw`).

## [3.0.0] — 2026-06-01

### Adicionado

- **Arquitetura modular**: script monolítico (4243 linhas) fatiado em `lib/*.sh`
  por responsabilidade (globals, core, ui, json, sudo, config, catalog, cli, main
  - `lib/steps/` por domínio). Entrypoint fino faz source na ordem de dependência.
- **Sistema de configuração** (`~/.config/full-upgrade/config`): zero-config funciona;
  overrides de path, listas de ignore, idioma, ferramentas de snapshot/mirror.
- **Plugin dir** (`steps.d/`): tools custom drop-in, habilitados via `ENABLE_CUSTOM_TOOLS=1`.
- **4 coberturas novas**:
  - Lockfile (`flock`) anti-concorrência entre instâncias.
  - Snapshot pré-upgrade (snapper/timeshift, auto-detect, só em btrfs).
  - Mirror refresh (reflector/rate-mirrors, com backup do mirrorlist).
  - Pré-flight de disco (espaço mínimo) + `archlinux-keyring`.
- **Visual**: símbolos `✔ ✘ ⚠ → ⊘` (fallback ASCII), largura adaptativa,
  barra de progresso `[N/TOTAL] ▓▓░░ NN%`, resumo agrupado por categoria.
- `install.sh`, `build.sh` (standalone opcional), `config.example`.

### Corrigido

- `update_dms_plugins`: auto-recuperação de divergência git (reset/stash) em vez de
  falhar com `pull --ff-only`.

### Notas

- Saída permanece em **PT-BR** (i18n bilíngue planejado para versão futura).
- De-hardcode: caminhos de gcloud/copilot/adguard/DMS agora vêm do config.
