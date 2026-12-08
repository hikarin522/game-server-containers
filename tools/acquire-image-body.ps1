param(
    [Parameter(Mandatory)][System.Collections.IDictionary]$Image,
    [string]$VariantId = '',
    [System.Collections.IDictionary]$ObservedVersion,
    [Parameter(Mandatory)][string]$OutputDirectory
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'validate-archive.ps1')

function Get-InstallerArguments($Recipe, [string]$RequestedVersion, [string]$Variant, $Observation) {
    $command = $Recipe.variantCommands[$Variant]
    $version = $RequestedVersion
    $options = @()
    if ($Observation) {
        $version = $Observation.gameVersion
        $expectedSource = switch -CaseSensitive ($Recipe.updateProbes[$Variant].kind) {
            'minecraft-release' { "vanilla:$version" }
            'paper-build' {
                if ($Observation.buildId -cnotmatch '^[1-9][0-9]*\z') { throw '検知した Paper build が不正' }
                $options = @('--build', [string]$Observation.buildId)
                "paper:${version}:$($Observation.buildId)"
            }
        }
        if ($Observation.variantId -cne $Variant -or $Observation.sourceVersion -cne $expectedSource -or
            ($RequestedVersion -cne 'LATEST' -and $version -cne $RequestedVersion)) {
            throw '検知した installer の variant・版が不正'
        }
    }
    if ($Recipe.installerPath -cnotmatch '^/[A-Za-z0-9._/-]+$' -or
        $command -cnotmatch '^[a-z0-9][a-z0-9-]+$' -or $version -cnotmatch '^[A-Za-z0-9._-]+$' -or
        ($Observation -and $version -ceq 'LATEST')) {
        throw 'installer レシピ・variant・版が不正'
    }
    return @($Recipe.installerPath, $command, $version) + $options
}

$recipe = $Image.startupCache
$output = [IO.Path]::GetFullPath($OutputDirectory)
if (Test-Path -LiteralPath $output) { throw '本体の出力先が既に存在する' }
[void][IO.Directory]::CreateDirectory($output)
$requestedVersion = $Image.requestedVersion
$downloadEnvironment = @()
switch ($recipe.kind) {
    'installer' {
        $downloadScript = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../games/minecraft-java/chiseled/acquire.sh') -Raw
        $downloadArguments = @(Get-InstallerArguments $recipe $requestedVersion $VariantId $ObservedVersion)
    }
    'official-zip' {
        $downloadScript = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../games/minecraft-bedrock/chiseled/acquire.sh') -Raw
        $downloadArguments = @($recipe.downloadMetadataUrl, $recipe.downloadType) +
            @($recipe.allowedDataRoots | ForEach-Object { $_.TrimEnd('/') })
        $downloadEnvironment = @('--env', "GAME_DOWNLOAD_URL_PATTERN=$($recipe.downloadUrlPattern)")
    }
    { -not $_ -or $_ -eq 'steam' } {
        $downloadScript = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'steamcmd/install.sh') -Raw
        $archiveRoot = '/tmp/game-download'
        $install = "$archiveRoot/$($recipe.installSubPath)".TrimEnd('/')
        $downloadArguments = @($recipe.steamCmdPath, $install, $recipe.steamPlatform, $recipe.steamAppId, $recipe.requiredFile, $archiveRoot)
    }
    default { throw '本体の取得方法が不明' }
}

$platform = if ($Image.arch -ceq 'arm64') { 'linux/arm64' } else { 'linux/amd64' }
$containerName = 'game-download-' + [guid]::NewGuid().ToString('N')
$archive = Join-Path $output 'startup-cache.tar.gz'
$infoPath = Join-Path $output 'startup-cache-info.json'
try {
    # サーバーの entrypoint を呼ばず、取得用に指定されたユーザーだけを明示する。
    $userArguments = if ($recipe.user) { @('--user', $recipe.user) } else { @() }
    $downloadScript = $downloadScript.Replace("`r`n", "`n")
    & docker run --name $containerName --platform $platform @userArguments @downloadEnvironment --entrypoint /bin/bash $Image.source -c $downloadScript -- @downloadArguments
    if ($LASTEXITCODE -ne 0) { throw '本体の取得に失敗。manifest は公開しません' }
    & docker cp "${containerName}:/tmp/startup-cache.tar.gz" $archive
    if ($LASTEXITCODE -ne 0) { throw '本体アーカイブの取り出しに失敗' }
    & docker cp "${containerName}:/tmp/startup-cache-info.json" $infoPath
    if ($LASTEXITCODE -ne 0) { throw '取得結果の取り出しに失敗' }
} finally {
    # この呼び出しで名前を生成した専用コンテナと、その匿名 volume だけを片付ける。
    & docker rm --force --volumes $containerName | Out-Null
}
$info = Get-Content -LiteralPath $infoPath -Raw | ConvertFrom-Json
$sha = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
$manifest = [ordered]@{
    gameId = $Image.gameId; imageId = $Image.imageId; arch = $Image.arch; variantId = $VariantId
    requestedVersion = $requestedVersion; gameVersion = [string]$info.gameVersion
    steamAppId = [string]$recipe.steamAppId; steamBuildId = [string]$info.steamBuildId
    imageDigest = ($Image.source -split '@', 2)[1]; sha256 = $sha; requiredFile = $info.requiredFile ?? $recipe.requiredFile
    downloadUser = [string]$recipe.user; entryCount = $info.entryCount; unpackedBytes = $info.unpackedBytes
    sourceUrl = [string]$info.sourceUrl; sourceSha256 = [string]$info.sourceSha256
}
$manifest.sourceVersion = Get-VerifiedBodyVersion $recipe $manifest $archive
if ($ObservedVersion -and $manifest.sourceVersion -cne $ObservedVersion.sourceVersion) {
    throw '検知版と取得した本体版が一致しない'
}
$suffix = if ($VariantId) { "-$VariantId" } else { '' }
$path = Join-Path $output "startup-cache-$($Image.imageId)$suffix.json"
[IO.File]::WriteAllText($path, (($manifest | ConvertTo-Json).Replace("`r`n", "`n") + "`n"))
