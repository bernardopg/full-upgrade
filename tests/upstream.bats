#!/usr/bin/env bats

setup() {
  source "$BATS_TEST_DIRNAME/../steps.d/73-upstream.sh"
  export HOME="$BATS_TEST_TMPDIR"
  export PATH="$HOME:$PATH"
  cat >"$HOME/x86sim" <<'SH'
#!/bin/bash
echo "$*" >> "$HOME/log"
case "$*" in
  "device list --json")
    state=off
    if [[ -f "$HOME/start" ]]; then state=running; fi
    echo '{"schema":1,"phones":[{"state":"off","processes":0},{"state":"'"$state"'","processes":0}],"limits":{"usage":{"devices":0,"running":[],"starting":[],"watches":[]},"held":[],"waiting":[]}}' ;;
  "update --check --json")
    if [[ -f "$HOME/race" ]]; then touch "$HOME/start"; fi
    echo '{"current":"1","error":null,"update_available":true}'; exit 3 ;;
  "update --json") echo '{"installed":"2","error":null}' ;;
esac
SH
  chmod +x "$HOME/x86sim"
}

@test "x86sim: outro aparelho ligado bloqueia inclusive a consulta" {
  touch "$HOME/start"
  update_x86sim
  ! grep -q update "$HOME/log"
}

@test "x86sim: revalida após a consulta" {
  touch "$HOME/race"
  update_x86sim
  ! grep -qx 'update --json' "$HOME/log"
}

@test "x86sim: estado inválido não autoriza atualização" {
  sed -i 's/"processes"/"invalid"/g' "$HOME/x86sim"
  run update_x86sim
  [ "$status" -ne 0 ]
  ! grep -q update "$HOME/log"
}

@test "x86sim: desligado duas vezes permite atualizar" {
  update_x86sim
  [ "$(grep -c '^device' "$HOME/log")" = 2 ]
  grep -qx 'update --json' "$HOME/log"
}

@test "ipsw: rejeita digest divergente antes de trocar binário" {
  mkdir -p "$HOME/.local/bin"
  printf '#!/bin/sh\necho 1.0.0\n' >"$HOME/.local/bin/ipsw"
  chmod +x "$HOME/.local/bin/ipsw"
  cat >"$HOME/curl" <<'SH'
#!/bin/bash
if [[ "$*" == *api.github.com* ]]; then
  printf '{"tag_name":"v1.0.1","assets":[{"name":"ipsw_1.0.1_linux_x86_64.tar.gz","digest":"sha256:%064d","browser_download_url":"https://example.invalid"}]}' 0
else
  echo incorreto >"${!#}"
fi
SH
  chmod +x "$HOME/curl"
  run update_ipsw
  [ "$status" -ne 0 ]
  [[ "$output" == *"SHA-256 divergente"* ]]
  [ "$("$HOME/.local/bin/ipsw")" = 1.0.0 ]
}

@test "UxPlay: recompila apenas para commit diferente e verifica o pacote" {
  printf "%s\n" "#!/bin/sh" "echo '{\"sha\":\"abcdef123456789\"}'" >"$HOME/curl"
  printf '#!/bin/sh\necho "uxplay-git r1.$(cat "$HOME/rev")-1"\n' >"$HOME/pacman"
  printf '#!/bin/sh\necho rebuild >>"$HOME/log"; echo abcdef1 >"$HOME/rev"\n' >"$HOME/paru"
  chmod +x "$HOME"/{curl,pacman,paru}
  echo 1234567 >"$HOME/rev"
  update_uxplay
  update_uxplay
  [ "$(cat "$HOME/log")" = rebuild ]
}
