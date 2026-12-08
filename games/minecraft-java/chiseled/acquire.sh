#!/bin/bash
set -euo pipefail

command=$1
version=$2
[[ "$version" =~ ^[A-Za-z0-9._-]+$ ]]
user_agent=${JAVA_METADATA_USER_AGENT:-GameServerContainers/1.0 (https://github.com/hikarin522)}
fetch() {
    curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' -A "$user_agent" "$@"
}

mkdir -p /tmp/game-download
required=server.jar
target=/tmp/game-download/$required
case "$command" in
    install-vanilla)
        [[ $# = 2 ]]
        version_url=$(fetch "$JAVA_MOJANG_METADATA_URL" | jq -er --arg version "$version" '
            [.versions[] | select(.id == $version and .type == "release")] | select(length == 1) | .[0].url')
        metadata=$(fetch "$version_url" | jq -ce --arg version "$version" 'select(.id == $version) | .downloads.server')
        url=$(jq -er .url <<< "$metadata")
        hash=$(jq -er .sha1 <<< "$metadata")
        [[ "$hash" =~ ^[0-9a-f]{40}$ ]]
        fetch "$url" -o "$target"
        printf '%s  %s\n' "$hash" "$target" | sha1sum -c -
        jq -n --arg version "$version" '{minecraftVersion: $version}' > /tmp/game-download/.vanilla-manifest.json
        ;;
    install-paper)
        [[ $# = 4 && "$3" = --build && "$4" =~ ^[1-9][0-9]*$ ]]
        build=$4
        builds_url=${JAVA_PAPER_METADATA_URL//\{version\}/$version}
        metadata=$(fetch --get --data-urlencode "channel=$JAVA_PAPER_CHANNEL" "$builds_url" |
            jq -ce --argjson id "$build" --arg channel "$JAVA_PAPER_CHANNEL" '
                [.[] | select(.id == $id and .channel == $channel)] | select(length == 1) | .[0].downloads["server:default"]')
        url=$(jq -er .url <<< "$metadata")
        [[ "$url" == *"-${version}-${build}.jar" ]]
        hash=$(jq -er .checksums.sha256 <<< "$metadata")
        [[ "$hash" =~ ^[0-9a-f]{64}$ ]]
        fetch "$url" -o "$target"
        printf '%s  %s\n' "$hash" "$target" | sha256sum -c -
        jq -n --arg version "$version" --argjson build "$build" '{minecraftVersion: $version, build: $build}' > /tmp/game-download/.papermc-manifest.json
        ;;
    *) exit 1 ;;
esac
test -s "$target"
test ! -e /tmp/game-download/eula.txt
test ! -e /tmp/game-download/server.properties
test -z "$(find /tmp/game-download -mindepth 1 ! -type d ! -type f -print -quit)"
count=$(find /tmp/game-download -mindepth 1 -printf '1\n' | wc -l)
bytes=$(find /tmp/game-download -type f -printf '%s\n' | awk '{ sum += $1 } END { printf "%.0f", sum }')
tar -czf /tmp/startup-cache.tar.gz -C /tmp/game-download .
printf '{"gameVersion":"%s","requiredFile":"%s","entryCount":%s,"unpackedBytes":%s}\n' "$version" "$required" "$count" "$bytes" > /tmp/startup-cache-info.json
