$install = '/tmp/game-download/' + $recipe.installSubPath
$install = $install.TrimEnd('/')
# 全値は cache recipe が検証済み。サーバーの entrypoint は呼ばず SteamCMD のみ実行する。
$downloadScript = @'
set -euo pipefail
mkdir -p '{INSTALL}'
'{STEAMCMD}' +@sSteamCmdForcePlatformType '{PLATFORM}' +force_install_dir '{INSTALL}' +login anonymous +app_info_update 1 +app_info_print '{APPID}' +app_update '{APPID}' validate +quit
test -f '{INSTALL}/{REQUIRED}'
acf='{INSTALL}/steamapps/appmanifest_{APPID}.acf'
test -f "$acf"
build=$(awk -F '"' '/"buildid"/ { print $4; exit }' "$acf")
[[ "$build" =~ ^[0-9]+$ ]]
# リンクを通じて Steam の取得範囲外を巻き込まない。通常ファイルとディレクトリだけを許す。
test -z "$(find /tmp/game-download -mindepth 1 ! -type d ! -type f -print -quit)"
count=$(find /tmp/game-download -mindepth 1 -printf '1\n' | wc -l)
bytes=$(find /tmp/game-download -type f -printf '%s\n' | awk '{ sum += $1 } END { printf "%.0f", sum }')
tar -czf /tmp/startup-cache.tar.gz -C /tmp/game-download .
printf '{"steamBuildId":"%s","entryCount":%s,"unpackedBytes":%s}\n' "$build" "$count" "$bytes" > /tmp/startup-cache-info.json
'@
$downloadScript = $downloadScript.Replace('{INSTALL}', $install).Replace('{STEAMCMD}', $recipe.steamCmdPath).
    Replace('{PLATFORM}', $recipe.steamPlatform).Replace('{APPID}', $recipe.steamAppId).Replace('{REQUIRED}', $recipe.requiredFile).Replace("`r`n", "`n")
$downloadArguments = @()
if ($recipe.kind -eq 'official-zip') {
    $downloadScript = (Get-Content -LiteralPath (Join-Path $PSScriptRoot '../games/minecraft-bedrock/chiseled/acquire.sh') -Raw).Replace("`r`n", "`n")
    $downloadArguments = @('--', $recipe.downloadMetadataUrl, $recipe.downloadType) + @($recipe.allowedDataRoots | ForEach-Object { $_.TrimEnd('/') })
} elseif ($recipe.kind -and $recipe.kind -ne 'steam') {
    throw 'このレシピは専用の installer cache ツールを使ってください'
}
$archive = Join-Path $output 'startup-cache.tar.gz'
$infoPath = Join-Path $output 'startup-cache-info.json'
try {
    # entrypoint のユーザー降格を迂回するため、取得用に宣言されたユーザーだけを明示する。
    $userArguments = if ($recipe.user) { @('--user', $recipe.user) } else { @() }
    & docker run --name $containerName --platform $platform @userArguments --env "GAME_DOWNLOAD_URL_PATTERN=$($recipe.downloadUrlPattern)" --entrypoint /bin/bash $ImageReference -c $downloadScript @downloadArguments
    if ($LASTEXITCODE -ne 0) { throw 'clean SteamCMD 取得が失敗。manifest は公開しません' }
    & docker cp "${containerName}:/tmp/startup-cache.tar.gz" $archive
    if ($LASTEXITCODE -ne 0) { throw '本体アーカイブの取り出しに失敗' }
    & docker cp "${containerName}:/tmp/startup-cache-info.json" $infoPath
    if ($LASTEXITCODE -ne 0) { throw 'Steam buildId の取り出しに失敗' }
} finally {
    # この呼び出しで名前を生成した専用コンテナと、その匿名 volume だけを片付ける。
    & docker rm --force --volumes $containerName | Out-Null
}
$info = Get-Content -LiteralPath $infoPath -Raw | ConvertFrom-Json
$sha = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
