#!/bin/bash
set -euo pipefail
metadata_url=$1
download_type=$2
shift 2

url=$(curl --http1.1 -fsSL "$metadata_url" | jq -er --arg kind "$download_type" '
    [.result.links[] | select(.downloadType == $kind)]
    | select(length == 1) | .[0].downloadUrl')
[[ "$url" =~ $GAME_DOWNLOAD_URL_PATTERN ]]
version="${BASH_REMATCH[1]}"
mkdir -p /tmp/game-download /tmp/game-source
curl --http1.1 -fsSL --retry 2 -A 'GameServerContainers/1.0' "$url" -o /tmp/official-body.zip
source_sha=$(sha256sum /tmp/official-body.zip | cut -d ' ' -f 1)
cd /tmp/game-source
unzip -q /tmp/official-body.zip
test -s bedrock_server
chmod +x bedrock_server
mv bedrock_server "bedrock_server-$version"
# 配布物に同梱されるゲーム設定とサーバー本体を分ける。
shopt -s nullglob
for pattern in "$@"; do
    for item in $pattern; do
        [[ ! -e "$item" ]] || cp -a -- "$item" /tmp/game-download/
    done
done
test -z "$(find /tmp/game-download -mindepth 1 ! -type d ! -type f -print -quit)"
count=$(find /tmp/game-download -mindepth 1 -printf '1\n' | wc -l)
bytes=$(find /tmp/game-download -type f -printf '%s\n' | awk '{ sum += $1 } END { printf "%.0f", sum }')
tar -czf /tmp/startup-cache.tar.gz -C /tmp/game-download .
printf '{"gameVersion":"%s","requiredFile":"bedrock_server-%s","sourceUrl":"%s","sourceSha256":"%s","entryCount":%s,"unpackedBytes":%s}\n' "$version" "$version" "$url" "$source_sha" "$count" "$bytes" > /tmp/startup-cache-info.json
