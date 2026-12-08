param(
    [Parameter(Mandatory)][System.Collections.IDictionary]$Image,
    [string]$VariantId = '',
    [System.Collections.IDictionary]$ObservedVersion,
    [Parameter(Mandatory)][string]$OutputDirectory
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'validate-archive.ps1')
$recipe = $Image.startupCache
$output = [IO.Path]::GetFullPath($OutputDirectory)
if (Test-Path -LiteralPath $output) { throw '本体の出力先が既に存在する' }
[void][IO.Directory]::CreateDirectory($output)
$platform = if ($Image.arch -ceq 'arm64') { 'linux/arm64' } else { 'linux/amd64' }
$ImageReference = $Image.source
$requestedVersion = $Image.requestedVersion
$containerName = 'game-download-' + [guid]::NewGuid().ToString('N')
if ($recipe.kind -ceq 'installer') {
    . (Join-Path $PSScriptRoot 'acquire-installer.ps1')
} else {
    . (Join-Path $PSScriptRoot 'acquire-steam-or-zip.ps1')
}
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
