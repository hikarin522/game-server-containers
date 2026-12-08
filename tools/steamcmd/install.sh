#!/bin/bash
set -euo pipefail

steamcmd=$1
install=$2
platform=$3
app_id=$4
required=$5
archive_root=${6:-}

[[ "$platform" = linux || "$platform" = windows ]]
[[ "$app_id" =~ ^[0-9]+$ ]]
[[ -n "$required" ]]
mkdir -p "$install"
"$steamcmd" +@sSteamCmdForcePlatformType "$platform" +force_install_dir "$install" +login anonymous \
    +app_info_update 1 +app_info_print "$app_id" +app_update "$app_id" validate +quit

acf="$install/steamapps/appmanifest_${app_id}.acf"
test -s "$install/$required"
test "$(awk -F '"' '$2 == "appid" { print $4 }' "$acf")" = "$app_id"
build=$(awk -F '"' '$2 == "buildid" { print $4 }' "$acf")
[[ "$build" =~ ^[1-9][0-9]*$ ]]
if [ -z "$archive_root" ]; then
    exit 0
fi

# 取得範囲の外にあるファイルをリンク経由で取り込まない。
test -z "$(find "$archive_root" -mindepth 1 ! -type d ! -type f -print -quit)"
count=$(find "$archive_root" -mindepth 1 -printf '1\n' | wc -l)
bytes=$(find "$archive_root" -type f -printf '%s\n' | awk '{ sum += $1 } END { printf "%.0f", sum }')
tar -czf /tmp/startup-cache.tar.gz -C "$archive_root" .
printf '{"steamBuildId":"%s","entryCount":%s,"unpackedBytes":%s}\n' "$build" "$count" "$bytes" > /tmp/startup-cache-info.json
