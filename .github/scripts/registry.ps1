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
    return "ghcr.io/$owner/$name"
}

function Get-ManifestDigest([string]$Reference) {
    $result = skopeo inspect --no-tags --format '{{.Digest}}' "docker://$Reference" 2>&1
    if ($LASTEXITCODE) {
        if (($result -join ' ') -match '(?i)manifest unknown|manifest_unknown') { return $null }
        throw 'レジストリから manifest を確認できません'
    }
    if ($result -cnotmatch '^sha256:[a-f0-9]{64}$') { throw 'manifest digest が不正です' }
    return [string]$result
}

function Get-ReleaseFingerprint($Image) {
    $paths = @("recipes/$($Image.gameId).json", "games/$($Image.gameId)", 'games/xvfb', 'tools', 'global.json',
        'Directory.Build.props', 'Directory.Packages.props', 'nuget.config', '.dockerignore', 'THIRD-PARTY-NOTICES.txt',
        '.github/scripts/registry.ps1', '.github/scripts/publish-image.ps1')
    $tree = git ls-tree -r HEAD -- @paths | Where-Object { $_ -cnotmatch '\ttools/tests/' }
    if ($LASTEXITCODE -or -not $tree) { throw 'ビルド入力を確認できません' }
    $versions = @($Image.versions | Sort-Object variantId | Select-Object variantId,sourceVersion,gameVersion,steamBuildId,buildId)
    $text = ($tree -join "`n") + "`n" + (ConvertTo-Json -InputObject $versions -Compress)
    return [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))
}
