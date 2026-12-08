#!/bin/bash
set -euo pipefail

requested=$MINECRAFT_BUILD_VERSION
version=$(curl -fsSL "$JAVA_MOJANG_METADATA_URL" | jq -er --arg requested "$requested" '
    (if $requested == "LATEST" then .latest.release else $requested end) as $version
    | [.versions[] | select(.id == $version and .type == "release" and (.url | startswith("https://")))]
    | select(length == 1) | .[0].id')
[[ "$version" =~ ^[A-Za-z0-9._-]+$ ]]

paper_url=${JAVA_PAPER_METADATA_URL//\{version\}/$version}
if ! paper_build=$(curl -fsSL -A 'GameServerContainers/1.0 (https://github.com/hikarin522)' "$paper_url" |
    jq -er --arg version "$version" --arg channel "$JAVA_PAPER_CHANNEL" '
        [.[] | select(.channel == $channel)]
        | select(length > 0)
        | select(all(.[]; (.id | type == "number" and . > 0 and floor == .)))
        | select((map(.id) | unique | length) == length)
        | max_by(.id) | .id as $id
        | select(.downloads["server:default"].url | strings | startswith("https://") and endswith("-\($version)-\($id).jar"))
        | $id'); then
    printf 'Minecraft %s に対応する Paper の %s ビルドを確認できません。\n' "$version" "$JAVA_PAPER_CHANNEL" >&2
    exit 1
fi
[[ "$paper_build" =~ ^[1-9][0-9]*$ ]]

for variant in vanilla paper; do
    installer_command=$JAVA_VANILLA_COMMAND
    options=()
    manifest=.vanilla-manifest.json
    if [ "$variant" = paper ]; then
        installer_command=$JAVA_PAPER_COMMAND
        manifest=.papermc-manifest.json
        options=(--build "$paper_build")
    fi
    /bin/bash /tmp/acquire.sh "$JAVA_INSTALLER" "$installer_command" "$version" "${options[@]}"
    jq -e --arg version "$version" '.gameVersion == $version' /tmp/startup-cache-info.json > /dev/null
    jq -e --arg version "$version" '.minecraftVersion == $version' "/tmp/game-download/$manifest" > /dev/null
    if [ "$variant" = paper ]; then
        jq -e --arg build "$paper_build" '(.build | tostring) == $build' /tmp/game-download/.papermc-manifest.json > /dev/null
    fi
    jq -e '.entryCount > 0 and .entryCount <= 500000 and .unpackedBytes > 0 and .unpackedBytes <= 53687091200' /tmp/startup-cache-info.json > /dev/null
    test -z "$(find /tmp/game-download -mindepth 1 -maxdepth 1 ! -type f -print -quit)"
    test -z "$(find /tmp/game-download -mindepth 1 -maxdepth 1 ! -name '*.jar' ! -name '.vanilla-manifest.json' ! -name '.papermc-manifest.json' -print -quit)"

    target="/opt/game-engine/payload/$variant"
    mkdir -p "$target"
    jq --arg requested "$requested" '. + {requestedVersion: $requested}' /tmp/startup-cache-info.json > "$target/manifest.json"
    mv /tmp/startup-cache.tar.gz "$target/body.tar.gz"
    (cd "$target" && sha256sum body.tar.gz > body.sha256)
    rm -r /tmp/game-download
done
