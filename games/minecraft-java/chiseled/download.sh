#!/bin/bash
set -euo pipefail

recipe=/tmp/recipe.json
requested=$(jq -er --arg image "$JAVA_IMAGE_ID" '.images[] | select(.imageId == $image) | .requestedVersion' "$recipe")
installer=$(jq -er '.startupCache.installerPath' "$recipe")
mojang_url=$(jq -er '.startupCache.updateProbes.vanilla.metadataUrl' "$recipe")
version=$(curl -fsSL "$mojang_url" | jq -er --arg requested "$requested" '
    (if $requested == "LATEST" then .latest.release else $requested end) as $version
    | [.versions[] | select(.id == $version and .type == "release" and (.url | startswith("https://")))]
    | select(length == 1) | .[0].id')
[[ "$version" =~ ^[A-Za-z0-9._-]+$ ]]

paper_url=$(jq -er '.startupCache.updateProbes.paper.metadataUrl' "$recipe")
channel=$(jq -er '.startupCache.updateProbes.paper.channel' "$recipe")
paper_build=$(curl -fsSL -A 'GameServerContainers/1.0 (https://github.com/hikarin522)' "${paper_url//\{version\}/$version}" |
    jq -er --arg version "$version" --arg channel "$channel" '
        [.[] | select(.channel == $channel)]
        | select(all(.[]; (.id | type == "number" and . > 0 and floor == .)))
        | select((map(.id) | unique | length) == length)
        | max_by(.id) | .id as $id
        | select(.downloads["server:default"].url | startswith("https://") and endswith("-\($version)-\($id).jar"))
        | $id')
[[ "$paper_build" =~ ^[1-9][0-9]*$ ]]

for variant in vanilla paper; do
    installer_command=$(jq -er --arg variant "$variant" '.startupCache.variantCommands[$variant]' "$recipe")
    options=()
    manifest=.vanilla-manifest.json
    if [ "$variant" = paper ]; then
        manifest=.papermc-manifest.json
        options=(--build "$paper_build")
    fi
    /bin/bash /tmp/acquire.sh "$installer" "$installer_command" "$version" "${options[@]}"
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
