function Get-GsInstallerDownloadScript($Recipe, [string]$Variant, [string]$Version) {
    $command = $Recipe.variantCommands.$Variant
    if ($Recipe.kind -cne 'installer' -or $Recipe.installerPath -cnotmatch '^/[A-Za-z0-9._/-]+$' -or
        $command -cnotmatch '^[a-z0-9][a-z0-9-]+$' -or $Version -cnotmatch '^[A-Za-z0-9._-]+$') {
        throw 'installer レシピ・variant・版が不正'
    }
    # 出力は helper だけの専用 staging。利用者の設定・volume・秘密は渡さない。
    $scriptText = @'
set -euo pipefail
mkdir -p /tmp/game-download
'{INSTALLER}' '{COMMAND}' --output-directory=/tmp/game-download --results-file=/tmp/installer-results.env --version='{VERSION}'
test -s /tmp/installer-results.env
# wrapper の helper が生成した SERVER/VERSION の結果だけを読む。
source /tmp/installer-results.env
required="${SERVER##*/}"
[[ "$required" =~ ^[A-Za-z0-9._+-]+\.jar$ ]]
[[ "$VERSION" =~ ^[A-Za-z0-9._-]+$ ]]
test -f "/tmp/game-download/$required"
# ゲームは起動しない。ゲームの設定/EULA/ワールド/ログが混ざった成果物を作らない。
test ! -e /tmp/game-download/eula.txt
test ! -e /tmp/game-download/server.properties
test -z "$(find /tmp/game-download -mindepth 1 ! -type d ! -type f -print -quit)"
count=$(find /tmp/game-download -mindepth 1 -printf '1\n' | wc -l)
bytes=$(find /tmp/game-download -type f -printf '%s\n' | awk '{ sum += $1 } END { printf "%.0f", sum }')
tar -czf /tmp/startup-cache.tar.gz -C /tmp/game-download .
printf '{"gameVersion":"%s","requiredFile":"%s","entryCount":%s,"unpackedBytes":%s}\n' "$VERSION" "$required" "$count" "$bytes" > /tmp/startup-cache-info.json
'@
    return $scriptText.Replace('{INSTALLER}', $Recipe.installerPath).Replace('{COMMAND}', $command).Replace('{VERSION}', $Version).Replace("`r`n", "`n")
}

$scriptText = Get-GsInstallerDownloadScript $recipe $VariantId $requestedVersion
$archive = Join-Path $output 'startup-cache.tar.gz'
$infoPath = Join-Path $output 'startup-cache-info.json'
try {
    $userArguments = if ($recipe.user) { @('--user', $recipe.user) } else { @() }
    & docker run --name $containerName --platform $platform @userArguments --entrypoint /bin/bash $ImageReference -c $scriptText
    if ($LASTEXITCODE -ne 0) { throw 'clean installer 取得が失敗。manifest は公開しません' }
    & docker cp "${containerName}:/tmp/startup-cache.tar.gz" $archive
    if ($LASTEXITCODE -ne 0) { throw '本体アーカイブの取り出しに失敗' }
    & docker cp "${containerName}:/tmp/startup-cache-info.json" $infoPath
    if ($LASTEXITCODE -ne 0) { throw 'installer 結果の取り出しに失敗' }
} finally {
    & docker rm --force --volumes $containerName | Out-Null
}
$info = Get-Content -LiteralPath $infoPath -Raw | ConvertFrom-Json
$sha = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
