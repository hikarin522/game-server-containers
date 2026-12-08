param([switch]$Prepare, [switch]$Latest)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/registry.ps1"
. "$PSScriptRoot/game-package.ps1"
$image = $env:CANDIDATE | ConvertFrom-Json
$shared = $env:GAME_IMAGE_PACKAGE
$target = Get-GamePackageName $image.gameId $env:GAME_IMAGE_PACKAGE_PREFIX $shared
$env:GAME_IMAGE_PACKAGE = $target
$registry = Confirm-PrivatePackage
$channel = "$($image.gameId)-$($image.imageId)-$($image.arch)"
$tag = "$channel-$($image.fingerprint)"
if ($image.fingerprint -cne (Get-ReleaseFingerprint $image)) { throw '観測時のビルド入力が一致しません' }
if ($Prepare -and $shared -and $target -cne $shared -and !(Get-ManifestDigest "${registry}:$tag")) {
    try {
        $env:GAME_IMAGE_PACKAGE = $shared
        $source = Confirm-PrivatePackage
        $digest = Get-ManifestDigest "${source}:$tag"
    } finally { $env:GAME_IMAGE_PACKAGE = $target }
    if ($digest) {
        Confirm-ReleaseImage "${source}@$digest" $image
        $null = Confirm-PrivatePackage
        skopeo copy --preserve-digests "docker://${source}@$digest" "docker://${registry}:$tag" | Out-Null
        if ($LASTEXITCODE -or (Get-ManifestDigest "${registry}:$tag") -cne $digest) { throw '既存の digest を移行できません' }
    }
}
if (!$Latest) {
    & "$PSScriptRoot/publish-image.ps1" -Prepare:$Prepare
    return
}
if ($env:GAME_IMAGE_PACKAGE_PREFIX -and $image.isDefault) {
    $null = Confirm-PrivatePackage
    $digest = Get-ManifestDigest "${registry}:$tag"
    if (!$digest -or (Get-ManifestDigest "${registry}:$channel") -cne $digest) { Write-Host '配布タグが更新されたため過去の候補を見送ります'; return }
    if ((Get-ManifestDigest "${registry}:latest") -cne $digest) {
        skopeo copy --preserve-digests "docker://${registry}@$digest" "docker://${registry}:latest" | Out-Null
        if ($LASTEXITCODE -or (Get-ManifestDigest "${registry}:latest") -cne $digest) { throw '既定タグを更新できません' }
    }
}
