#!/bin/bash
set -euo pipefail

pack="$(dirname "$0")/../steamcmd/pack-game-body.sh"
fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT
root=$fixture/body
archive=$fixture/body.tar.gz
mkdir -p "$root/sub" "$fixture/extracted"
unusual=$'a\n b\\c'
printf 'abc' > "$root/$unusual"
printf '12345' > "$root/sub/-game"
touch -- "$root/sub/empty"

test "$(bash "$pack" "$root" "$archive")" = '4 8'
tar -xzf "$archive" -C "$fixture/extracted"
cmp "$root/$unusual" "$fixture/extracted/$unusual"
cmp "$root/sub/-game" "$fixture/extracted/sub/-game"
test -f "$fixture/extracted/sub/empty"

reject() {
    if bash "$pack" "$1" "$fixture/rejected.tar.gz"; then
        printf '%s\n' 'リンクまたは特殊ファイルを梱包しました' >&2
        exit 1
    fi
    test ! -e "$fixture/rejected.tar.gz"
}
ln -s -- "$root" "$fixture/body-link"
reject "$fixture/body-link"
ln -s -- "$fixture/missing" "$root/symlink"
reject "$root"
rm -- "$root/symlink"
ln -- "$root/sub/-game" "$root/hard-link"
reject "$root"
rm -- "$root/hard-link"
mkfifo "$root/fifo"
reject "$root"
printf '%s\n' '本体アーカイブの形式、件数・容量、リンクと特殊ファイルの拒否を確認しました。'
