# 取得済みの ICARUS 本体から Linux のゲーム用 OCI を作る。
[CmdletBinding()]
param(
    [Parameter(Mandatory)][System.Collections.IDictionary]$Image,
    [Parameter(Mandatory)][string]$ArtifactDirectory,
    [Parameter(Mandatory)][System.Collections.IDictionary]$ExpectedVersion,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [Parameter(Mandatory)][ValidatePattern('^[a-f0-9]{32}\z')][string]$TagSuffix
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../..')).Path
$platform = 'linux/amd64'
if ($Image.gameId -cne 'icarus' -or $Image.imageId -cne 'ge-proton' -or
    $Image.runtimeOs -cne 'linux' -or $Image.arch -cne 'x86_64' -or
    $Image.source -cnotmatch '^[a-z0-9][a-z0-9._:/-]+@sha256:[a-f0-9]{64}\z') {
    throw 'ICARUS の固定 Linux イメージの指定が不正'
}

$buildId = $ExpectedVersion.steamBuildId
$sourceVersion = "steam:public:$buildId"
if ($buildId -cnotmatch '^[0-9]+\z' -or $ExpectedVersion.sourceVersion -cne $sourceVersion -or $ExpectedVersion.variantId) {
    throw 'ICARUS の期待する Steam public build が不正'
}
$artifact = Get-Content -LiteralPath (Join-Path $ArtifactDirectory 'startup-cache-ge-proton.json') -Raw | ConvertFrom-Json -AsHashtable
if ($artifact.gameId -cne $Image.gameId -or $artifact.imageId -cne $Image.imageId -or $artifact.arch -cne $Image.arch -or
    $artifact.variantId -or $artifact.steamAppId -cne '2089300' -or $artifact.steamBuildId -cne $buildId -or
    $artifact.sourceVersion -cne $sourceVersion -or $artifact.imageDigest -cne ($Image.source -split '@', 2)[1] -or
    $artifact.sha256 -cnotmatch '^[a-f0-9]{64}\z') {
    throw 'ICARUS の取得済み Steam 本体の版または取得元が一致しない'
}
if (-not (Test-Path -LiteralPath (Join-Path $ArtifactDirectory 'startup-cache.tar.gz') -PathType Leaf)) {
    throw 'ICARUS の本体アーカイブが見つからない'
}

function Invoke-IcarusDocker([string[]]$Arguments) {
    $result = & docker @Arguments
    if ($LASTEXITCODE -ne 0) { throw "docker $($Arguments[0]) に失敗した" }
    return $result
}

function Get-IcarusImage([string]$Reference) {
    $platformImage = (Invoke-IcarusDocker @('image', 'inspect', '--platform', $platform, $Reference) | ConvertFrom-Json)[0]
    $localId = Invoke-IcarusDocker @('image', 'inspect', '--format', '{{.Id}}', $Reference)
    if ("$($platformImage.Os)/$($platformImage.Architecture)" -cne $platform -or $localId -cnotmatch '^sha256:[a-f0-9]{64}\z') {
        throw 'ICARUS 候補のアーキテクチャまたはローカルイメージ ID が一致しない'
    }

    return @{ image = $platformImage; localId = $localId }
}

$xvfbTag = "local-icarus-xvfb:candidate-$TagSuffix"
$rootTag = "game-server-rootfs:icarus-$TagSuffix"
$gameTag = "local-icarus-game:candidate-$TagSuffix"
foreach ($tag in @($xvfbTag, $rootTag, $gameTag)) {
    & docker image inspect $tag 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { throw "ICARUS 候補のローカルタグが既に存在する: $tag" }
}

$finished = $false
try {
    $xvfbContext = Join-Path $root 'games/xvfb'
    Invoke-IcarusDocker @('build', '--provenance=false', '--platform', $platform,
        '--file', (Join-Path $xvfbContext 'Dockerfile'), '--tag', $xvfbTag, $xvfbContext) | Out-Host
    $rootArguments = @{
        Architecture = 'amd64'
        Tag = $rootTag
        Slices = $Image.startupCache.fixedImageBuild.chiselSlices
        EvidenceDirectory = Join-Path $OutputDirectory 'icarus-root'
    }
    & (Join-Path $root 'tools/build-chiseled-root.ps1') @rootArguments
    $buildArguments = @('build', '--provenance=false', '--platform', $platform,
        '--file', (Join-Path $PSScriptRoot 'Dockerfile'))
    Invoke-IcarusDocker ($buildArguments + @('--build-context', "proton-source=docker-image://$($Image.source)",
        '--build-context', "game-body=$ArtifactDirectory", '--build-context', "chiseled-root=docker-image://$rootTag",
        '--build-context', "xvfb-source=docker-image://$xvfbTag", '--build-arg', "STEAM_BUILD_ID=$buildId",
        '--build-arg', "BODY_SHA256=$($artifact.sha256)", '--target', 'game', '--tag', $gameTag, $root)) | Out-Host

    $game = Get-IcarusImage $gameTag
    if ($game.image.Config.User -cne '1000:1000' -or
        ($game.image.Config.Entrypoint -join ',') -cne '/usr/bin/tini,--,/usr/local/bin/icarus-launch' -or
        $game.image.Config.Labels.'io.github.hikarin522.game-server-containers.direct-entrypoint' -cne '1' -or
        $game.image.Config.Labels.'io.github.hikarin522.game-server-containers.source-version' -cne $sourceVersion) {
        throw 'ICARUS 候補の起動設定または Steam build の証跡が一致しない'
    }

    $finished = $true
    return @{
        fixedImageReference = $gameTag
        fixedImageId = $game.localId
    }
}
finally {
    $cleanup = @($xvfbTag, $rootTag)
    if (-not $finished) { $cleanup += @($gameTag) }
    foreach ($tag in $cleanup) { & docker image rm --no-prune $tag 2>$null | Out-Null }
}
