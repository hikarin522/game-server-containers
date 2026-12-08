#!/bin/sh
# ビルドした launcher ステージを root で起動し、このスクリプトを /bin/sh に渡す。
set -eu
mkdir -p /opt/proton-launcher /sim
cat > /opt/proton-launcher/launcher.json <<'JSON'
{"executable":"/game/server.exe","workingDirectory":"/sim","machineIdPath":"/tmp/mock-machine-id","arguments":["default-game-argument"]}
JSON
cat > /usr/bin/Xvfb <<'SH'
#!/bin/sh
echo 21
exec sleep 120
SH
cat > /usr/bin/python3.12 <<'SH'
#!/bin/sh
printf '%s\n' "$@" > /tmp/mock-game-args
printf "%s\\n" "$HOME" > /tmp/observed-home
exit 23
SH
chmod +x /usr/bin/Xvfb /usr/bin/python3.12
export HOME=/sim/home STEAM_COMPAT_CLIENT_INSTALL_PATH=/sim/steam STEAM_COMPAT_DATA_PATH=/sim/proton
status=0
/out/ProtonLauncher --help -- -log 'server name' || status=$?
test "$status" = 23
printf '%s\n' /opt/proton/proton run /game/server.exe --help -- -log 'server name' > /tmp/expected
diff /tmp/expected /tmp/mock-game-args
status=0
/out/ProtonLauncher || status=$?
test "$status" = 23
printf '%s\n' /opt/proton/proton run /game/server.exe default-game-argument > /tmp/expected
diff /tmp/expected /tmp/mock-game-args
export GAME_SERVER_LAUNCHER__Steam__Home=/sim/override-home
export GAME_SERVER_LAUNCHER__Arguments__0=changed
status=0
/out/ProtonLauncher || status=$?
test "$status" = 23
test "$(cat /tmp/observed-home)" = /sim/override-home
test "$(tail -n 1 /tmp/mock-game-args)" = changed
status=0
/out/ProtonLauncher explicit || status=$?
test "$status" = 23
test "$(tail -n 1 /tmp/mock-game-args)" = explicit
status=0
GAME_SERVER_LAUNCHER__MachineIdPath=relative /out/ProtonLauncher > /tmp/out 2> /tmp/err || status=$?
test "$status" = 1
test ! -s /tmp/out
grep -q 'パスまたは起動引数が不正です' /tmp/err
# Wine の終了要求が届くまでゲームを動かし、両方が同じ HOME / WINEPREFIX を使うことを確認する。
cat > /usr/bin/python3.12 <<'SH'
#!/bin/sh
touch /tmp/game-running
while [ ! -e /tmp/session-ended ]; do sleep 0.1; done
SH
mkdir -p /opt/proton/files/lib/wine/x86_64-unix /opt/proton/files/bin
cat > /opt/proton/files/lib/wine/x86_64-unix/wine-preloader <<'SH'
#!/bin/sh
set -eu
test "$HOME" = /sim/override-home
test "$WINEPREFIX" = /sim/proton/pfx
test "$3" = --end-session
test "$4" = --shutdown
touch /tmp/session-ended
SH
cat > /opt/proton/files/bin/wineserver <<'SH'
#!/bin/sh
set -eu
test "$1" = -w
test -f /tmp/session-ended
touch /tmp/wineserver-waited
SH
chmod +x /opt/proton/files/lib/wine/x86_64-unix/wine-preloader /opt/proton/files/bin/wineserver
/out/ProtonLauncher > /tmp/shutdown-log &
launcher=$!
for attempt in $(seq 1 100); do
    if [ -e /tmp/game-running ]; then break; fi
    sleep 0.1
done
test -e /tmp/game-running
kill -TERM "$launcher"
wait "$launcher"
test -e /tmp/wineserver-waited
grep -q 'Wine の通常終了を確認しました' /tmp/shutdown-log
echo "ProtonLauncher の設定、引数、終了コード、SIGTERM を確認しました"
