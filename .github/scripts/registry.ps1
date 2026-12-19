$ErrorActionPreference = 'Stop'
$labelPrefix = 'io.github.hikarin522.game-server-containers'

function Confirm-PrivatePackage {
    $owner = $env:GITHUB_REPOSITORY_OWNER.ToLowerInvariant()
    $name = $env:GAME_IMAGE_PACKAGE
    if ($owner -cnotmatch '^[a-z0-9-]+$' -or $name -cnotmatch '^[a-z0-9]+(?:[.-][a-z0-9]+)*$') {
        throw '発行先のパッケージ名が不正です'
    }
    $scope = if ($env:OWNER_TYPE -ceq 'Organization') { 'orgs' } else { 'users' }
    $response = gh api "/$scope/$owner/packages/container/$name" 2>$null
    if ($LASTEXITCODE) { throw '非公開パッケージを確認できません' }
    $package = $response | ConvertFrom-Json
    if ($package.name -cne $name -or $package.package_type -cne 'container' -or
        $package.owner.login -ine $owner -or $package.visibility -cne 'private') {
        throw '事前に用意した非公開パッケージが必要です'
    }
    # 実在する manifest に、認証情報を渡さない独立したクライアントでアクセスする。
    $versions = gh api "/$scope/$owner/packages/container/$name/versions?per_page=1" 2>$null
    if ($LASTEXITCODE) { throw '既存のパッケージ版を確認できません' }
    $digest = @($versions | ConvertFrom-Json)[0].name
    if ($digest -cnotmatch '^sha256:[a-f0-9]{64}$') { throw '非公開パッケージに既存の manifest が必要です' }
    $tokenUri = "https://ghcr.io/token?service=ghcr.io&scope=repository:${owner}/${name}:pull"
    $token = Invoke-WebRequest $tokenUri -SkipHttpErrorCheck -MaximumRedirection 0 -TimeoutSec 20
    if ($token.StatusCode -notin @(401, 403)) {
        if ($token.StatusCode -ne 200) { throw '匿名アクセスの可否を確認できません' }
        $bearer = ($token.Content | ConvertFrom-Json).token
        if (!$bearer) { throw '匿名トークンの応答が不正です' }
        $headers = @{ Authorization = "Bearer $bearer"; Accept = 'application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json, application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json' }
        $manifest = Invoke-WebRequest "https://ghcr.io/v2/$owner/$name/manifests/$digest" -Method Head -Headers $headers -SkipHttpErrorCheck -MaximumRedirection 0 -TimeoutSec 20
        if ($manifest.StatusCode -notin @(401, 403)) { throw '非公開 manifest の匿名アクセス拒否を確認できません' }
    }
    return "ghcr.io/$owner/$name"
}

function Get-ManifestDigest([string]$Reference) {
    $result = skopeo inspect --no-tags --format '{{.Digest}}' "docker://$Reference" 2>&1
    if ($LASTEXITCODE) {
        if (($result -join ' ') -match '(?i)manifest unknown|manifest_unknown') {
            # 初回発行では未登録タグが正常。Actions の pwsh に失敗コードを残さない。
            $global:LASTEXITCODE = 0
            return $null
        }
        throw 'レジストリから manifest を確認できません'
    }
    if ($result -cnotmatch '^sha256:[a-f0-9]{64}$') { throw 'manifest digest が不正です' }
    return [string]$result
}

function Get-ReleaseInputPaths($Image) {
    $paths = @("games/$($Image.gameId)", 'tools', 'global.json',
        'Directory.Build.props', 'Directory.Packages.props', 'nuget.config', '.dockerignore', 'THIRD-PARTY-NOTICES.txt',
        '.github/scripts/registry.ps1', '.github/scripts/publish-image.ps1')
    if ($Image.helperInputPaths) { $paths += $Image.helperInputPaths }
    return $paths
}

function Get-ReleaseFingerprint($Image, [string]$Revision = 'HEAD') {
    $paths = @(Get-ReleaseInputPaths $Image)
    $releasePath = "tools/release/$($Image.gameId).json"
    $tree = git ls-tree -r $Revision -- @paths | Where-Object {
        $path = ($_ -csplit "`t", 2)[-1]
        $path -cnotlike 'tools/tests/*' -and ($path -cnotlike 'tools/release/*' -or $path -ceq $releasePath)
    }
    if ($LASTEXITCODE -or -not $tree) { throw 'ビルド入力を確認できません' }
    $versions = @($Image.versions | Sort-Object variantId | Select-Object variantId,sourceVersion,gameVersion,steamBuildId,buildId)
    $text = ($tree -join "`n") + "`n" + (ConvertTo-Json -InputObject $versions -Compress)
    return [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))
}

function Confirm-AcquisitionImage($Artifact) {
    if ($Artifact.imageDigest -cnotmatch '^sha256:[a-f0-9]{64}\z' -or
        $Artifact.acquisitionImageId -cnotmatch '^sha256:[a-f0-9]{64}\z' -or
        $Artifact.acquisitionRecipeSha256 -cnotmatch '^[a-f0-9]{64}\z' -or
        ($Artifact.steamAppId -and $Artifact.imageDigest -cne $Artifact.acquisitionImageId)) {
        throw '本体の取得に使ったイメージ ID を確認できません'
    }
}
