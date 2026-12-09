function Get-GamePackageName([string]$GameId, [string]$Prefix, [string]$SharedPackage) {
    if ($GameId -cnotmatch '^[a-z0-9]+(?:-[a-z0-9]+)*$' -or
        !(Test-Path -LiteralPath "tools/release/$GameId.json" -PathType Leaf) -or
        !(Test-Path -LiteralPath "games/$GameId/compose.yaml" -PathType Leaf)) {
        throw 'ゲームの配布先を特定できません'
    }
    if (!$Prefix) { return $SharedPackage }
    if ($Prefix -cnotmatch '^[a-z0-9]+(?:[.-][a-z0-9]+)*$') { throw '配布先の接頭辞が不正です' }
    return "$Prefix-$GameId"
}

function Test-PublicationNeeded([string]$Immutable, [string]$Channel, [string]$Latest, [bool]$UseLatest) {
    return !$Immutable -or $Immutable -cne $Channel -or ($UseLatest -and $Immutable -cne $Latest)
}

function Confirm-ReleaseImage([string]$Reference, $Image) {
    $raw = skopeo inspect --raw "docker://$Reference"
    if ($LASTEXITCODE -or ($raw | Out-String | ConvertFrom-Json).mediaType -cne 'application/vnd.oci.image.manifest.v1+json') {
        throw '移行元には単一の OCI manifest が必要です'
    }
    $output = skopeo inspect --config "docker://$Reference"
    if ($LASTEXITCODE) { throw '移行元のメタデータを取得できません' }
    $config = $output | Out-String | ConvertFrom-Json
    $labels = $config.config.Labels
    $arch = if ($Image.arch -ceq 'x86_64') { 'amd64' } else { $Image.arch }
    if ($config.os -cne 'linux' -or $config.architecture -cne $arch -or
        $labels."$labelPrefix.game-id" -cne $Image.gameId -or $labels."$labelPrefix.image-id" -cne $Image.imageId -or
        $labels."$labelPrefix.fingerprint" -cne (Get-ReleaseFingerprint $Image)) {
        throw '移行元のイメージが現在のビルド入力と一致しません'
    }
    $versions = @($labels."$labelPrefix.versions" | ConvertFrom-Json)
    $artifacts = @($labels."$labelPrefix.artifacts" | ConvertFrom-Json)
    if ($versions.Count -ne $Image.versions.Count -or $artifacts.Count -ne $versions.Count) { throw '移行元の版の個数が不正です' }
    foreach ($expected in $Image.versions) {
        $version = @($versions | Where-Object variantId -CEQ $expected.variantId)
        $artifact = @($artifacts | Where-Object variantId -CEQ $expected.variantId)
        if ($version.Count -ne 1 -or $artifact.Count -ne 1 -or $artifact[0].sha256 -cnotmatch '^[a-f0-9]{64}$' -or
            $artifact[0].gameId -cne $Image.gameId -or $artifact[0].imageId -cne $Image.imageId -or
            $artifact[0].arch -cne $Image.arch -or $artifact[0].sourceVersion -cne $expected.sourceVersion) { throw '移行元の本体と観測版が一致しません' }
        Confirm-AcquisitionImage $artifact[0]
        foreach ($key in @('sourceVersion','gameVersion','steamBuildId','buildId')) {
            if ($version[0].$key -cne $expected.$key) { throw '移行元の観測版が一致しません' }
        }
    }
}
