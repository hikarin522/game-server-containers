#!/bin/bash
set -euo pipefail

recipe=/tmp/recipe.json
metadata_url=$(jq -er '.startupCache.downloadMetadataUrl' "$recipe")
download_type=$(jq -er '.startupCache.downloadType' "$recipe")
allowed_roots=$(jq -er '.startupCache.allowedDataRoots[] | rtrimstr("/")' "$recipe")
mapfile -t roots <<< "$allowed_roots"
export GAME_DOWNLOAD_URL_PATTERN
GAME_DOWNLOAD_URL_PATTERN=$(jq -er '.startupCache.downloadUrlPattern' "$recipe")
/bin/bash /tmp/acquire.sh "$metadata_url" "$download_type" "${roots[@]}"
jq -e '.entryCount > 0 and .entryCount <= 500000 and .unpackedBytes > 0 and .unpackedBytes <= 53687091200' /tmp/startup-cache-info.json > /dev/null

mv /tmp/startup-cache.tar.gz /tmp/startup-cache-info.json /
sha256sum /startup-cache.tar.gz | cut -d ' ' -f 1 > /startup-cache.sha256
rm -r /tmp/game-source /tmp/game-download /tmp/official-body.zip
