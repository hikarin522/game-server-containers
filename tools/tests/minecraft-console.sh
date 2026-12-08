#!/bin/sh
# Linux の Go と /bin/sh で実行する。ゲーム本体と外部接続は不要。
set -eu
repo=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd)
work=$(mktemp -d)
pid=
cleanup() {
    if [ -n "$pid" ]; then kill -KILL "$pid" 2>/dev/null || true; fi
    rm -rf "$work"
}
trap cleanup EXIT
go build -o "$work/console" "$repo/tools/minecraft/console/main.go"
go test "$repo/tools/minecraft/rcon/main.go" "$repo/tools/minecraft/rcon/main_test.go"

# 子の終了コード・コマンド引数と標準入力を保つ。
set +e
printf 'from-stdin\n' | "$work/console" /bin/sh -c 'read -r line && [ "$line" = from-stdin ] && [ "$1" = "two words" ] && exit 17' sh 'two words'
code=$?
set -e
test "$code" -eq 17

wait_for_file() {
    i=0
    while [ ! -s "$1" ]; do
        i=$((i + 1))
        [ "$i" -lt 100 ] || return 1
        sleep .05
    done
}

# 前回停止で残った FIFO を再利用し、list と SIGTERM の stop をゲームが順番に処理する。
mkfifo -m 600 "$work/fifo"
"$work/console" --detach-stdin --named-pipe "$work/fifo" --stop-duration 2s \
    /bin/sh -c 'echo ready > "$1/ready"; read -r line && [ "$line" = list ] && echo 0 > "$1/players"; read -r line && [ "$line" = stop ] && echo saved > "$1/world"' sh "$work" &
pid=$!
wait_for_file "$work/ready"
printf 'list\n' > "$work/fifo"
wait_for_file "$work/players"
kill -TERM "$pid"
wait "$pid"
pid=
test "$(cat "$work/world")" = saved

# 通常ファイルやシンボリックリンクにコマンドを書かない。
for path in "$work/world" "$work/link"; do
    [ "$path" != "$work/link" ] || ln -s "$work/fifo" "$path"
    if "$work/console" --named-pipe "$path" /bin/true; then exit 1; fi
done

# stop を無視したゲームを正常終了として報告しない。
"$work/console" --stop-duration=100ms /bin/sh -c 'echo ready > "$1"; exec sleep 30' sh "$work/hung" &
pid=$!
wait_for_file "$work/hung"
kill -TERM "$pid"
code=0
wait "$pid" || code=$?
pid=
test "$code" -eq 137
