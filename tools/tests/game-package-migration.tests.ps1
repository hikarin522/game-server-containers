$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../.github/scripts/registry.ps1"
$env:GITHUB_REPOSITORY_OWNER = 'owner'
$env:GAME_IMAGE_PACKAGE_PREFIX = 'dedicated-server'
$env:GAME_IMAGE_PACKAGE = 'source-images'
$version = [pscustomobject]@{ variantId=''; sourceVersion='zip:1.2.3'; gameVersion='1.2.3'; steamBuildId=''; buildId='' }
$image = [pscustomobject]@{ gameId='minecraft-bedrock'; imageId='stable'; arch='x86_64'; isDefault=$true; versions=@($version) }
$image | Add-Member fingerprint (Get-ReleaseFingerprint $image)
$env:CANDIDATE = $image | ConvertTo-Json -Depth 8 -Compress
$digest = 'sha256:' + ('a'*64)
$artifact = @{
    gameId=$image.gameId; imageId=$image.imageId; arch=$image.arch; variantId=''; sourceVersion=$version.sourceVersion
    sha256='b'*64; acquisitionImageId='sha256:'+('c'*64); imageDigest='sha256:'+('d'*64); acquisitionRecipeSha256='7'*64
}
$channel = 'minecraft-bedrock-stable-x86_64'
$tag = "$channel-$($image.fingerprint)"
$source = 'ghcr.io/owner/source-images'
$target = 'ghcr.io/owner/dedicated-server-minecraft-bedrock'
$manifests = @{ "docker://${source}:$tag"=$digest }
$labels = @{
    "$labelPrefix.game-id"=$image.gameId; "$labelPrefix.image-id"=$image.imageId; "$labelPrefix.fingerprint"=$image.fingerprint
    "$labelPrefix.versions"=(ConvertTo-Json -InputObject @($version) -Compress)
    "$labelPrefix.artifacts"=(ConvertTo-Json -InputObject @($artifact) -Compress)
}
function gh {
    $global:LASTEXITCODE = 0
    if ($args[-1] -like '*/versions?per_page=1') { return ('[{"name":"' + $digest + '"}]') }
    @{ name=$env:GAME_IMAGE_PACKAGE; owner=@{login='owner'}; package_type='container'; visibility='private' } | ConvertTo-Json
}
function Invoke-WebRequest { @{StatusCode=401} }
function skopeo {
    $global:LASTEXITCODE = 0
    if ($args[0] -ceq 'copy') {
        if ($args -notcontains '--preserve-digests' -or $args[-2] -notlike "*@$digest") { throw 'digest を使わずにコピーしました' }
        $manifests[$args[-1]] = $digest
    } elseif ($args -contains '--raw') {
        '{"mediaType":"application/vnd.oci.image.manifest.v1+json"}'
    } elseif ($args -contains '--config') {
        @{os='linux';architecture='amd64'; config=@{Labels=$labels}} | ConvertTo-Json -Depth 6 -Compress
    } elseif ($manifests.ContainsKey($args[-1])) {
        $manifests[$args[-1]]
    } else { $global:LASTEXITCODE=1; 'manifest unknown' }
}
$env:GITHUB_OUTPUT = [IO.Path]::GetTempFileName()
$env:GITHUB_STEP_SUMMARY = [IO.Path]::GetTempFileName()
try {
    & "$PSScriptRoot/../../.github/scripts/distribute-image.ps1" -Prepare
    if ((Get-Content $env:GITHUB_OUTPUT) -notcontains 'build=false') { throw '既存イメージの再ビルドを要求しました' }
    $env:GAME_IMAGE_PACKAGE = 'source-images'
    & "$PSScriptRoot/../../.github/scripts/distribute-image.ps1"
    $env:GAME_IMAGE_PACKAGE = 'source-images'
    & "$PSScriptRoot/../../.github/scripts/distribute-image.ps1" -Latest
    foreach ($reference in ($tag,$channel,'latest')) {
        if ($manifests["docker://${target}:$reference"] -cne $digest) { throw '配布タグの digest が一致しません' }
    }
    $newer = 'sha256:' + ('c'*64)
    $manifests["docker://${target}:$channel"] = $newer
    $manifests["docker://${target}:latest"] = $newer
    $env:GAME_IMAGE_PACKAGE = 'source-images'
    & "$PSScriptRoot/../../.github/scripts/distribute-image.ps1" -Latest
    if ($manifests["docker://${target}:latest"] -cne $newer) { throw '古い候補が最新の配布タグを上書きしました' }
    Write-Host 'ビルドを省略する移行と既定タグを確認しました'
} finally {
    Remove-Item -LiteralPath $env:GITHUB_OUTPUT, $env:GITHUB_STEP_SUMMARY
}
