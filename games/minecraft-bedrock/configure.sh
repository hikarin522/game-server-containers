#!/bin/bash
set -euo pipefail

if [ "$MINECRAFT_EULA" != true ]; then
    echo 'Minecraft EULA (https://aka.ms/MinecraftEULA) を確認し、同意する場合は MINECRAFT_EULA=true を設定してください。' >&2
    exit 1
fi
if ! jq -en --arg address "$BEDROCK_ADVERTISED_ADDRESS" '
    $address | select(. != "0.0.0.0" and test("^[0-9]{1,3}(\\.[0-9]{1,3}){3}$"))
    | split(".") | all(.[]; tonumber <= 255)' > /dev/null; then
    echo 'BEDROCK_ADVERTISED_ADDRESS に参加者が接続できるホストの IPv4 を指定してください。' >&2
    exit 1
fi
if ! allowlist=$(jq -en --arg list "$BEDROCK_ALLOWLIST" '
    $list | split(",") | map(gsub("^\\s+|\\s+$"; "") | select(length > 0))
    | unique_by(ascii_downcase) | select(length > 0) | map({name: ., ignoresPlayerLimit: false})'); then
    echo 'BEDROCK_ALLOWLIST に参加する Xbox ゲーマータグをコンマ区切りで指定してください。' >&2
    exit 1
fi

mkdir -p /data/worlds
chown 1000:1000 /data /data/worlds
# 起動済みのサーバーで編集した設定を再生成しない。
write_initial_file() {
    local file=$1
    if [ -e "$file" ]; then return; fi
    printf '%s\n' "$2" > "$file.tmp"
    chown 1000:1000 "$file.tmp"
    mv "$file.tmp" "$file"
}
write_initial_file /data/server.properties "server-name=Bedrock Server
online-mode=true
allow-list=true
server-port=19132
transport=nethernet
server-udp-ports=$BEDROCK_ADVERTISED_ADDRESS:19140-19147:19140-19147
enable-lan-visibility=false"
write_initial_file /data/allowlist.json "$allowlist"
write_initial_file /data/permissions.json '[]'
