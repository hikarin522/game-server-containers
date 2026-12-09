#!/bin/bash
set -euo pipefail

requested=$MINECRAFT_BUILD_VERSION
user_agent=${JAVA_METADATA_USER_AGENT:-GameServerContainers/1.0 (https://github.com/hikarin522)}
mojang_manifest=$(curl -fsSL -A "$user_agent" "$JAVA_MOJANG_METADATA_URL")

if [ "$requested" = LATEST ]; then
    paper_versions=$(curl -fsSL -A "$user_agent" "$JAVA_PAPER_PROJECT_URL" |
        jq -cer 'select(.project.id == "paper") | [.versions[][]] | select(length > 0 and all(.[]; type == "string"))')
    # Paper の配列順や版名の大小に頼らず、Mojang の公開日時の新しい順に調べる。
    candidates=$(jq -er --argjson paper "$paper_versions" '
        [.versions[] | .id as $id | select(.type == "release" and ($paper | index($id) != null))
            | {id, url, releaseTime: (.releaseTime | sub("\\+00:00$"; "Z") | fromdateiso8601)}]
        | if length == 0 or length != (map(.id) | unique | length) then
            error("Minecraft の正式版と Paper の公開版の対応を一意に確認できません")
          elif any(.[]; (.url | if type == "string" then startswith("https://") else false end) | not) then
            error("Minecraft の正式版に HTTPS の配布元がありません")
          else sort_by([.releaseTime, .id]) | reverse[] | .id end
    ' <<< "$mojang_manifest")
else
    candidates=$(jq -er --arg requested "$requested" '
        [.versions[] | select(.id == $requested and .type == "release" and (.url | strings | startswith("https://")))]
        | select(length == 1) | .[0].id' <<< "$mojang_manifest")
fi

while IFS= read -r version; do
    [[ "$version" =~ ^[A-Za-z0-9._-]+$ ]]
    paper_url=${JAVA_PAPER_METADATA_URL//\{version\}/$version}
    build=$(curl -fsSL -A "$user_agent" --get --data-urlencode "channel=$JAVA_PAPER_CHANNEL" "$paper_url" |
        jq -ce --arg version "$version" --arg channel "$JAVA_PAPER_CHANNEL" '
            if type != "array" or any(.[]; .channel != $channel or (.id | type != "number" or . <= 0 or floor != .)) then
                error("Paper \($version) の \($channel) 応答が不正です")
            elif length != (map(.id) | unique | length) then
                error("Paper \($version) のビルド番号が重複しています")
            elif length == 0 then
                {}
            else
                max_by(.id) | (.id | tostring) as $build
                | .downloads["server:default"].url as $url
                | if ($url | if type == "string" then startswith("https://") and endswith("-\($version)-\($build).jar") else false end) then
                    {version: $version, buildId: $build, downloadUrl: $url}
                  else error("Paper \($version) のビルドと配布 URL が一致しません") end
            end
        ')
    if [ "$build" != '{}' ]; then
        printf '%s\n' "$build"
        exit 0
    fi
done <<< "$candidates"

printf 'Minecraft の正式版に対応する Paper の %s ビルドを確認できません (要求版 %s)。\n' "$JAVA_PAPER_CHANNEL" "$requested" >&2
exit 1
