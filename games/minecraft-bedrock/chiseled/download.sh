#!/bin/bash
set -euo pipefail

read -r -a roots <<< "$BEDROCK_DATA_ROOTS"
/bin/bash /tmp/acquire.sh "$BEDROCK_METADATA_URL" "$BEDROCK_DOWNLOAD_TYPE" "${roots[@]%/}"
jq -e '.entryCount > 0 and .entryCount <= 500000 and .unpackedBytes > 0 and .unpackedBytes <= 53687091200' /tmp/startup-cache-info.json > /dev/null

mv /tmp/startup-cache.tar.gz /tmp/startup-cache-info.json /
sha256sum /startup-cache.tar.gz | cut -d ' ' -f 1 > /startup-cache.sha256
rm -r /tmp/game-source /tmp/game-download /tmp/official-body.zip
