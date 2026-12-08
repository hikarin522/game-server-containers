#!/bin/bash
set -euo pipefail

requested=$MINECRAFT_BUILD_VERSION
resolved=$(/bin/bash /tmp/resolve-version.sh)
version=$(jq -er .version <<< "$resolved")
paper_build=$(jq -er .buildId <<< "$resolved")
printf 'Minecraft %s と Paper の %s ビルド %s を取得します。\n' "$version" "$JAVA_PAPER_CHANNEL" "$paper_build"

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
