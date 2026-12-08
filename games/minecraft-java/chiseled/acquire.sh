#!/bin/bash
set -euo pipefail

installer=$1
command=$2
requested=$3
shift 3

mkdir -p /tmp/game-download
"$installer" "$command" --output-directory=/tmp/game-download --results-file=/tmp/installer-results.env --version="$requested" "$@"
test -s /tmp/installer-results.env
# wrapper が生成した SERVER と VERSION を読み取る。
source /tmp/installer-results.env
required="${SERVER##*/}"
[[ "$required" =~ ^[A-Za-z0-9._+-]+\.jar$ ]]
[[ "$VERSION" =~ ^[A-Za-z0-9._-]+$ ]]
test -s "/tmp/game-download/$required"
test ! -e /tmp/game-download/eula.txt
test ! -e /tmp/game-download/server.properties
test -z "$(find /tmp/game-download -mindepth 1 ! -type d ! -type f -print -quit)"
count=$(find /tmp/game-download -mindepth 1 -printf '1\n' | wc -l)
bytes=$(find /tmp/game-download -type f -printf '%s\n' | awk '{ sum += $1 } END { printf "%.0f", sum }')
tar -czf /tmp/startup-cache.tar.gz -C /tmp/game-download .
printf '{"gameVersion":"%s","requiredFile":"%s","entryCount":%s,"unpackedBytes":%s}\n' "$VERSION" "$required" "$count" "$bytes" > /tmp/startup-cache-info.json
