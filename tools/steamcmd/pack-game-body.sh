#!/bin/bash
set -euo pipefail

root=$1
archive=$2
test -d "$root"
test ! -L "$root"

# ファイル名を出力せず、実行時に展開できる通常ファイルとディレクトリだけを通す。
invalid=$(find "$root" -mindepth 1 \( \( ! -type d ! -type f \) -o \( -type f -links +1 \) \) -printf 1 -quit)
if [ -n "$invalid" ]; then
    printf '%s\n' '本体にリンクまたは特殊ファイルが含まれています' >&2
    exit 1
fi
count=$(find "$root" -mindepth 1 -printf '1\n' | wc -l)
bytes=$(find "$root" -type f -printf '%s\n' | awk '{ sum += $1 } END { printf "%.0f", sum }')
tar -czf "$archive" -C "$root" .
printf '%s %s\n' "$count" "$bytes"
