# ゲーム用 Chiseled イメージのローカル試作で使う rootfs を組み立てる。
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('amd64', 'arm64')][string]$Architecture,
    [Parameter(Mandatory)][ValidatePattern('^[a-z0-9][a-z0-9+.-]*_[a-z0-9][a-z0-9+.-]*$')][string[]]$Slices,
    [Parameter(Mandatory)][ValidatePattern('^game-server-rootfs:[a-z0-9][a-z0-9._-]{0,127}$')][string]$Tag,
    [Parameter(Mandatory)][string]$EvidenceDirectory,
    [ValidatePattern('^[0-9a-fA-F]{64}$')][string]$ExpectedManifestSha256
)

$ErrorActionPreference = 'Stop'
$platform = "linux/$Architecture"
$context = Join-Path $PSScriptRoot 'chisel'
$evidence = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($EvidenceDirectory)
if (Test-Path -LiteralPath $evidence) { throw '証跡の出力先は未作成のディレクトリを指定してください' }

function Invoke-Docker([string[]]$Arguments) {
    $result = & docker @Arguments
    if ($LASTEXITCODE -ne 0) { throw "docker $($Arguments[0]) が失敗しました" }
    return $result
}

[void][IO.Directory]::CreateDirectory($evidence)
$additionalSlices = @($Slices | Sort-Object -Unique)
$buildTag = 'game-server-rootfs:build-' + [guid]::NewGuid().ToString('N')
# Chisel は署名済み Ubuntu archive から DEB を取得するため、この段階では通信が必要。
$buildArguments = @('build', '--platform', $platform, '--tag', $buildTag, '--build-arg', "CHISEL_SLICES=$($additionalSlices -join ' ')", $context)
Invoke-Docker $buildArguments | Out-Host
try {
    $image = (Invoke-Docker @('image', 'inspect', '--platform', $platform, $buildTag)) | ConvertFrom-Json | Select-Object -First 1
    if ("$($image.Os)/$($image.Architecture)" -cne $platform) { throw 'rootfs のアーキテクチャが一致しません' }

    $manifestPath = Join-Path $evidence 'manifest.wall'
    # 最終イメージを実行せず、パッケージ名・版・ハッシュを含む Chisel manifest を取得する。
    $container = Invoke-Docker @('create', '--platform', $platform, '--entrypoint', '/unused', $buildTag)
    try {
        Invoke-Docker @('cp', "${container}:/var/lib/chisel/manifest.wall", $manifestPath) | Out-Null
    } finally {
        Invoke-Docker @('rm', $container) | Out-Null
    }
    $manifestSha = (Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($ExpectedManifestSha256 -and $manifestSha -ine $ExpectedManifestSha256) {
        throw "Chisel manifest の SHA-256 が指定値と一致しません: $manifestSha"
    }
    Invoke-Docker @('image', 'tag', $buildTag, $Tag) | Out-Null
} finally {
    Invoke-Docker @('image', 'rm', $buildTag) | Out-Null
}

$result = [ordered]@{
    tag = $Tag
    imageId = $image.Id
    platform = $platform
    chiselVersion = $image.Config.Labels.'io.github.hikarin522.game-server-containers.chisel.version'
    sliceRelease = $image.Config.Labels.'io.github.hikarin522.game-server-containers.chisel.release'
    slices = @('base-files_base', 'base-files_release-info', 'base-files_chisel') + $additionalSlices
    manifestSha256 = $manifestSha
}
[IO.File]::WriteAllText((Join-Path $evidence 'chiseled-root.json'), (($result | ConvertTo-Json).Replace("`r`n", "`n")) + "`n")
Write-Host "Chiseled rootfs: docker-image://$Tag ($platform)"
Write-Host "Chisel manifest SHA-256: $manifestSha"
