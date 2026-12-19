param(
    [Parameter(Mandatory)][System.Collections.IDictionary]$Image,
    [Parameter(Mandatory)][ValidatePattern('^sha256:[a-f0-9]{64}\z')][string]$AcquisitionImageId,
    [string]$VariantId = '',
    $ObservedVersion,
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
    if ($command -cnotin @('install-vanilla','install-paper') -or $version -cnotmatch '^[A-Za-z0-9._-]+$' -or
        ($Observation -and $version -ceq 'LATEST')) {
        throw 'installer レシピ・variant・版が不正'
    }
    return @($command, $version) + $options
}

$recipe = $Image.startupCache
$output = [IO.Path]::GetFullPath($OutputDirectory)
if (Test-Path -LiteralPath $output) { throw '本体の出力先が既に存在する' }
[void][IO.Directory]::CreateDirectory($output)
$requestedVersion = $Image.requestedVersion
$downloadEnvironment = @()
switch ($recipe.kind) {
    'installer' {
        $downloadScript = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../games/minecraft-java/acquire.sh') -Raw
        $downloadArguments = @(Get-InstallerArguments $recipe $requestedVersion $VariantId $ObservedVersion)
        $downloadEnvironment = @('--env', "JAVA_MOJANG_METADATA_URL=$($recipe.updateProbes.vanilla.metadataUrl)",
            '--env', "JAVA_PAPER_METADATA_URL=$($recipe.updateProbes.paper.metadataUrl)",
            '--env', "JAVA_PAPER_CHANNEL=$($recipe.updateProbes.paper.channel)")
    }
    'official-zip' {
        $downloadScript = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../games/minecraft-bedrock/acquire.sh') -Raw
        $downloadArguments = @($recipe.downloadMetadataUrl, $recipe.downloadType) +
            @($recipe.allowedDataRoots | ForEach-Object { $_.TrimEnd('/') })
        $downloadEnvironment = @('--env', "GAME_DOWNLOAD_URL_PATTERN=$($recipe.downloadUrlPattern)")
    }
    'steam' {
        $archiveRoot = '/tmp/game-download'
        $downloadArguments = @('/usr/local/bin/steamcmd', $archiveRoot, $recipe.steamPlatform, $recipe.steamAppId, $recipe.requiredFile, $archiveRoot)
    }
    default { throw '本体の取得方法が不明' }
}

$platform = if ($Image.arch -ceq 'arm64') { 'linux/arm64' } else { 'linux/amd64' }
$containerName = 'game-download-' + [guid]::NewGuid().ToString('N')
$archive = Join-Path $output 'startup-cache.tar.gz'
$infoPath = Join-Path $output 'startup-cache-info.json'
try {
    $entry = if ($recipe.kind -ceq 'steam') {
        @('--entrypoint', '/usr/local/bin/install-game', $AcquisitionImageId)
    } else {
        @('--entrypoint', '/bin/bash', $AcquisitionImageId, '-c', $downloadScript.Replace("`r`n", "`n"), '--')
    }
    & docker run --name $containerName --platform $platform --pull=never --user 0:0 @downloadEnvironment @entry @downloadArguments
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
$sourceDigest = $AcquisitionImageId
if ($recipe.kind -cne 'steam') {
    $sourceDigest = & docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.base.digest"}}' $AcquisitionImageId
    if ($LASTEXITCODE -or $sourceDigest -cnotmatch '^sha256:[a-f0-9]{64}\z') { throw '取得イメージのベース digest を確認できない' }
}
$manifest = [ordered]@{
    gameId = $Image.gameId; imageId = $Image.imageId; arch = $Image.arch; variantId = $VariantId
    requestedVersion = $requestedVersion; gameVersion = [string]$info.gameVersion
    steamAppId = [string]$recipe.steamAppId; steamBuildId = [string]$info.steamBuildId
    acquisitionImageId = $AcquisitionImageId
    acquisitionRecipeSha256 = $recipe.acquisitionRecipeSha256
    imageDigest = $sourceDigest
    sha256 = $sha; requiredFile = $info.requiredFile ?? $recipe.requiredFile
    downloadUser = '0:0'; entryCount = $info.entryCount; unpackedBytes = $info.unpackedBytes
    sourceUrl = [string]$info.sourceUrl; sourceSha256 = [string]$info.sourceSha256
}
$manifest.sourceVersion = Get-VerifiedBodyVersion $recipe $manifest $archive
if ($ObservedVersion -and $manifest.sourceVersion -cne $ObservedVersion.sourceVersion) {
    throw '検知版と取得した本体版が一致しない'
}
$suffix = if ($VariantId) { "-$VariantId" } else { '' }
$path = Join-Path $output "startup-cache-$($Image.imageId)$suffix.json"
[IO.File]::WriteAllText($path, (($manifest | ConvertTo-Json).Replace("`r`n", "`n") + "`n"))
