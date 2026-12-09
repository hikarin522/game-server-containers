#!/bin/sh
set -eu

# Mojang Bundler が読み取り専用の実行環境で再展開しないよう、jar 内の一覧どおりに配置する。
vanilla=/tmp/chiseled-engine/vanilla
tab=$(printf '\t')
manifest=$(mktemp)
trap 'rm -f "$manifest"' EXIT
for kind in libraries versions; do
    unzip -p "$vanilla/server.jar" "META-INF/$kind.list" > "$manifest"
    test -s "$manifest"
    # versions.list の末尾には改行が無い。
    while IFS="$tab" read -r hash id path || [ -n "$hash" ]; do
        case "$hash" in
            *[!a-f0-9]*) exit 1 ;;
        esac
        test "${#hash}" -eq 64
        test -n "$id"
        case "$path" in
            /*|.*|*..*|*[!A-Za-z0-9_./-]*) exit 1 ;;
            *.jar) ;;
            *) exit 1 ;;
        esac
        target="$vanilla/bundle/$kind/$path"
        mkdir -p "$(dirname "$target")"
        unzip -p "$vanilla/server.jar" "META-INF/$kind/$path" > "$target"
        printf '%s  %s\n' "$hash" "$target" | sha256sum -c -
    done < "$manifest"
done
