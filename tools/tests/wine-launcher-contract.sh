#!/bin/sh
# ビルドした launcher ステージを root で起動し、このスクリプトを /bin/sh に渡す。
set -eu
mkdir -p /opt/wine-launcher /opt/wine-stable/bin /sim
cat > /opt/wine-launcher/launcher.json <<'JSON'
{"executable":"/game/server.exe","workingDirectory":"/sim","machineIdPath":"/tmp/mock-machine-id","mountedSettingsPath":"/sim/prepared.ini","arguments":["default-game-argument"]}
JSON
cat > /usr/bin/Xvfb <<'SH'
#!/bin/sh
echo 21
exec sleep 120
SH
cat > /opt/wine-stable/bin/wine <<'SH'
#!/bin/sh
printf '%s\n' "$@" > /tmp/mock-game-args
printf "%s\\n" "$HOME" > /tmp/observed-home
exit 23
SH
chmod +x /usr/bin/Xvfb /opt/wine-stable/bin/wine
export HOME=/sim/home STEAM_COMPAT_CLIENT_INSTALL_PATH=/sim/steam STEAM_COMPAT_DATA_PATH=/sim/proton
status=0
/out/WineLauncher --help -- -log 'server name' || status=$?
test "$status" = 23
printf '%s\n' /game/server.exe --help -- -log 'server name' > /tmp/expected
diff /tmp/expected /tmp/mock-game-args
status=0
/out/WineLauncher || status=$?
test "$status" = 23
printf '%s\n' /game/server.exe default-game-argument > /tmp/expected
diff /tmp/expected /tmp/mock-game-args
export GAME_SERVER_LAUNCHER__Steam__Home=/sim/override-home
export GAME_SERVER_LAUNCHER__Arguments__0=changed
status=0
/out/WineLauncher || status=$?
test "$status" = 23
test "$(cat /tmp/observed-home)" = /sim/override-home
test "$(tail -n 1 /tmp/mock-game-args)" = changed
status=0
/out/WineLauncher explicit || status=$?
test "$status" = 23
test "$(tail -n 1 /tmp/mock-game-args)" = explicit
status=0
GAME_SERVER_LAUNCHER__MachineIdPath=relative /out/WineLauncher > /tmp/out 2> /tmp/err || status=$?
test "$status" = 1
test ! -s /tmp/out
grep -q 'パスまたは起動引数が不正です' /tmp/err

# 準備済み INI を要求する場合、検証に失敗するとゲームは起動しない。
expect_prepared_failure() {
    expected_error=$1
    shift
    rm -f /tmp/mock-game-args
    status=0
    /out/WineLauncher "$@" > /tmp/out 2> /tmp/err || status=$?
    test "$status" = 1
    test ! -e /tmp/mock-game-args
    grep -Fq "$expected_error" /tmp/err
}
unset GAME_SERVER_LAUNCHER__Arguments__0
export GAME_SERVER_LAUNCHER__PreparedSettings__Path=/sim/other.ini
expect_prepared_failure '準備済み設定のパスがゲームの設定と一致しません'
export GAME_SERVER_LAUNCHER__PreparedSettings__Path=/sim/prepared.ini
expect_prepared_failure '/sim/prepared.ini'
touch /sim/prepared.ini
expect_prepared_failure '準備済み設定が空です'
printf '[ServerSettings]\nMaxPlayers=4\n' > /sim/prepared.ini
expect_prepared_failure 'ゲームの起動引数を上書きできません' explicit
export GAME_SERVER_LAUNCHER__Arguments__0=ignored
status=0
/out/WineLauncher || status=$?
test "$status" = 23
test "$(tail -n 1 /tmp/mock-game-args)" = default-game-argument
unset GAME_SERVER_LAUNCHER__Arguments__0

cat > /opt/wine-launcher/launcher.json <<'JSON'
{"executable":"/game/server.exe","workingDirectory":"/sim","machineIdPath":"/tmp/mock-machine-id","arguments":["-SteamServerName={serverName}"],"iniArgument":{"path":"/sim/applied/ServerSettings.ini","section":"/Script/Icarus.DedicatedServerSettings","key":"SessionName","placeholder":"{serverName}","defaultValue":"ICARUS Server"}}
JSON
expect_prepared_failure '準備済み設定が不正です'
printf '[/Script/Icarus.DedicatedServerSettings]\nSessionName=invalid:name\n' > /sim/prepared.ini
expect_prepared_failure 'サーバー名が不正です'
test ! -e /sim/applied/ServerSettings.ini
printf '[/Script/Icarus.DedicatedServerSettings]\nSessionName=Hosted Game_1\n' > /sim/prepared.ini
mkdir /sim/applied
printf 'unchanged\n' > /sim/other.ini
ln -s /sim/other.ini /sim/applied/ServerSettings.ini
status=0
/out/WineLauncher || status=$?
test "$status" = 23
test "$(tail -n 1 /tmp/mock-game-args)" = '-SteamServerName=Hosted Game_1'
test "$(cat /sim/other.ini)" = unchanged
test ! -L /sim/applied/ServerSettings.ini
test "$(stat -c %a /sim/applied/ServerSettings.ini)" = 600
cmp /sim/prepared.ini /sim/applied/ServerSettings.ini
test "$(find /sim/applied -type f | wc -l)" = 1
unset GAME_SERVER_LAUNCHER__PreparedSettings__Path
rm /sim/applied/ServerSettings.ini
status=0
/out/WineLauncher || status=$?
test "$status" = 23
test "$(tail -n 1 /tmp/mock-game-args)" = '-SteamServerName=ICARUS Server'

# Wine の終了要求が届くまでゲームを動かし、両方が同じ HOME / WINEPREFIX を使うことを確認する。
cat > /opt/wine-stable/bin/wine <<'SH'
#!/bin/sh
touch /tmp/game-running
while [ ! -e /tmp/session-ended ]; do sleep 0.1; done
exit "${GAME_EXIT_CODE:-0}"
SH
cat > /opt/wine-stable/bin/wineboot <<'SH'
#!/bin/sh
set -eu
test "$HOME" = /sim/override-home
test "$WINEPREFIX" = /sim/proton/pfx
test "$1" = --end-session
test "$2" = --shutdown
touch /tmp/session-ended
exit "${WINEBOOT_EXIT_CODE:-0}"
SH
cat > /opt/wine-stable/bin/wineserver <<'SH'
#!/bin/sh
set -eu
test "$1" = -w
test -f /tmp/session-ended
touch /tmp/wineserver-waited
exit "${WINESERVER_EXIT_CODE:-0}"
SH
chmod +x /opt/wine-stable/bin/wineboot /opt/wine-stable/bin/wineserver
launch_and_signal() {
    rm -f /tmp/game-running /tmp/session-ended /tmp/wineserver-waited
    /out/WineLauncher > /tmp/shutdown-log 2> /tmp/shutdown-error &
    launcher=$!
    for attempt in $(seq 1 100); do
        if [ -e /tmp/game-running ]; then break; fi
        sleep 0.1
    done
    test -e /tmp/game-running
    kill -TERM "$launcher"
    status=0
    wait "$launcher" || status=$?
}
expect_stop_failure() {
    expected_status=$1
    expected_error=$2
    launch_and_signal
    test "$status" = "$expected_status"
    grep -Fq "$expected_error" /tmp/shutdown-error
    if grep -Fxq 'Wine の通常終了を確認しました' /tmp/shutdown-log; then exit 1; fi
}

launch_and_signal
test "$status" = 0
test -e /tmp/wineserver-waited
grep -Fxq 'Wine の通常終了を確認しました' /tmp/shutdown-log

# どの段階の異常終了でも、通常終了を確認したというログを出さない。
export WINEBOOT_EXIT_CODE=24
expect_stop_failure 1 'Wine の停止補助処理に失敗しました (exit=24)'
test ! -e /tmp/wineserver-waited
unset WINEBOOT_EXIT_CODE
export GAME_EXIT_CODE=25
expect_stop_failure 25 'ゲームの終了に失敗しました (Wine exit=25)'
test ! -e /tmp/wineserver-waited
unset GAME_EXIT_CODE
export WINESERVER_EXIT_CODE=26
expect_stop_failure 1 'Wine の停止補助処理に失敗しました (exit=26)'
test -e /tmp/wineserver-waited
echo "WineLauncher の設定、準備済み INI、引数、終了コード、SIGTERM を確認しました"
