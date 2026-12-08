param([switch]$Prepare)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/registry.ps1"
$image = $env:CANDIDATE | ConvertFrom-Json
$channel = "$($image.gameId)-$($image.imageId)-$($image.arch)"
if ($channel -cnotmatch '^[a-z0-9-]+-(?:x86_64|arm64)$' -or $image.fingerprint -cne (Get-ReleaseFingerprint $image)) {
    throw '観測した候補がビルド入力と一致しません'
}
$registry = Confirm-PrivatePackage
$immutable = "${registry}:$channel-$($image.fingerprint)"
$digest = Get-ManifestDigest $immutable
if ($Prepare) {
    "build=$(!$digest)".ToLowerInvariant() >> $env:GITHUB_OUTPUT
    return
}
if (!$digest) {
    $release = Get-Content -Raw "$env:RUNNER_TEMP/build/release-build.json" | ConvertFrom-Json
    if ($release.gameId -cne $image.gameId -or $release.imageId -cne $image.imageId) { throw 'ビルド結果の ID が一致しません' }
    $versions = @($image.versions | Sort-Object variantId | Select-Object variantId,sourceVersion,gameVersion,steamBuildId,buildId)
    $artifacts = @(foreach ($dir in $release.artifactDirectories) {
        $variant = @($versions | Where-Object {
            $suffix = if ($_.variantId) { "-$($_.variantId)" } else { '' }
            Test-Path -LiteralPath (Join-Path $dir "startup-cache-$($image.imageId)$suffix.json")
        })
        if ($variant.Count -ne 1) { throw '本体の照合結果を特定できません' }
        $suffix = if ($variant[0].variantId) { "-$($variant[0].variantId)" } else { '' }
        $manifest = Get-Content -Raw (Join-Path $dir "startup-cache-$($image.imageId)$suffix.json") | ConvertFrom-Json
        Confirm-AcquisitionImage $manifest
        if ($manifest.gameId -cne $image.gameId -or $manifest.imageId -cne $image.imageId -or
            $manifest.arch -cne $image.arch -or $manifest.variantId -cne $variant[0].variantId -or
            $manifest.sourceVersion -cne $variant[0].sourceVersion -or $manifest.sha256 -cnotmatch '^[a-f0-9]{64}$') {
            throw '本体の照合結果が観測版と一致しません'
        }
        $manifest
    })
    if ($artifacts.Count -ne $versions.Count -or (Compare-Object @($versions.variantId) @($artifacts.variantId))) { throw 'variant が一致しません' }

    $labels = @(
        '--label', "$labelPrefix.game-id=$($image.gameId)", '--label', "$labelPrefix.image-id=$($image.imageId)",
        '--label', "$labelPrefix.fingerprint=$($image.fingerprint)", '--label', "org.opencontainers.image.revision=$env:GITHUB_SHA",
        '--label', "$labelPrefix.versions=$(ConvertTo-Json -InputObject $versions -Compress)",
        '--label', "$labelPrefix.artifacts=$(ConvertTo-Json -InputObject @($artifacts | Sort-Object variantId) -Depth 8 -Compress)"
    )
    $actual = docker image inspect -f '{{.Id}}' $release.fixedImageReference
    if ($LASTEXITCODE -or $actual -cne $release.fixedImageId) { throw 'ビルドしたイメージが一致しません' }
    $local = "release-image:$($image.fingerprint)"
    $ctx = Join-Path $env:RUNNER_TEMP label-image
    [void][IO.Directory]::CreateDirectory($ctx)
    'FROM verified-game' | docker build --provenance=false --network none --build-context "verified-game=docker-image://$($release.fixedImageReference)" @labels -t $local -f - $ctx
    if ($LASTEXITCODE) { throw '発行メタデータを追加できません' }
    $null = Confirm-PrivatePackage
    if ($env:DOCKER_HOST -cnotmatch '^unix:///') { throw 'ビルドした Docker のローカルソケットが必要です' }
    skopeo copy --src-daemon-host $env:DOCKER_HOST --format oci "docker-daemon:$local" "docker://$immutable" | Out-Null
    if ($LASTEXITCODE) { throw '非公開イメージを発行できません' }
    $digest = Get-ManifestDigest $immutable
    if (!$digest) { throw '発行した digest が見つかりません' }
}
$null = Confirm-PrivatePackage
$raw = skopeo inspect --raw "docker://${registry}@$digest"
if ($LASTEXITCODE -or ($raw | Out-String | ConvertFrom-Json).mediaType -cne 'application/vnd.oci.image.manifest.v1+json') {
    throw '単一の OCI manifest が必要です'
}
$config = skopeo inspect --config "docker://${registry}@$digest"
if ($LASTEXITCODE -or ($config | Out-String | ConvertFrom-Json).config.Labels."$labelPrefix.fingerprint" -cne $image.fingerprint) {
    throw '発行したイメージの入力を確認できません'
}
skopeo copy --preserve-digests "docker://${registry}@$digest" "docker://${registry}:$channel" | Out-Null
if ($LASTEXITCODE -or (Get-ManifestDigest "${registry}:$channel") -cne $digest) { throw '配布タグの digest が一致しません' }
"digest=$digest" >> $env:GITHUB_OUTPUT
"$channel $digest" >> $env:GITHUB_STEP_SUMMARY
