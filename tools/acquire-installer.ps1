$command = $recipe.variantCommands.$VariantId
if ($recipe.kind -cne 'installer' -or $recipe.installerPath -cnotmatch '^/[A-Za-z0-9._/-]+$' -or
    $command -cnotmatch '^[a-z0-9][a-z0-9-]+$' -or $requestedVersion -cnotmatch '^[A-Za-z0-9._-]+$') {
    throw 'installer レシピ・variant・版が不正'
}

$scriptText = (Get-Content -LiteralPath (Join-Path $PSScriptRoot '../games/minecraft-java/chiseled/acquire.sh') -Raw).Replace("`r`n", "`n")
$archive = Join-Path $output 'startup-cache.tar.gz'
$infoPath = Join-Path $output 'startup-cache-info.json'
try {
    $userArguments = if ($recipe.user) { @('--user', $recipe.user) } else { @() }
    & docker run --name $containerName --platform $platform @userArguments --entrypoint /bin/bash $ImageReference -c $scriptText -- $recipe.installerPath $command $requestedVersion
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
