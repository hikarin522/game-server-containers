[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[a-z0-9-]+\z')][string]$GameId,
    [string]$ImageId,
    [string]$VersionsFile,
    [Parameter(Mandatory)][string]$OutputDirectory
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'get-image-recipes.ps1')
if (-not $ImageId) {
    $recipePath = Join-Path $PSScriptRoot "../recipes/$GameId.json"
    $recipe = Get-Content -LiteralPath $recipePath -Raw | ConvertFrom-Json -AsHashtable
    $ImageId = $recipe.localServer.defaultImageId ?? $recipe.images[0].imageId
}
$images = @(Get-PublicImageRecipes | Where-Object { $_.gameId -ceq $GameId -and $_.imageId -ceq $ImageId })
if ($images.Count -ne 1) { throw 'ゲームとイメージの組み合わせがレシピにない' }
if ($VersionsFile) {
    $versions = Get-Content -LiteralPath $VersionsFile -Raw | ConvertFrom-Json -AsHashtable -NoEnumerate
} else {
    & dotnet build (Join-Path $PSScriptRoot 'UpdateProbe') -c Release --nologo
    if ($LASTEXITCODE -ne 0) { throw '上流版の解析ツールをビルドできません' }
    $temporary = [IO.Directory]::CreateTempSubdirectory('game-version-')
    try {
        $observations = Join-Path $temporary 'observations.json'
        & "$PSScriptRoot/probe-versions.ps1" -GameId $GameId -ImageId $ImageId -OutputPath $observations -UserAgent 'GameServerContainers/1.0 (https://github.com/hikarin522)'
        $observed = (Get-Content -LiteralPath $observations -Raw | ConvertFrom-Json -AsHashtable).observed
        if ($observed.Count -ne 1) { throw '対象ゲームの上流版を確定できません' }
        $versions = @($observed[0].versions)
    } finally { $temporary.Delete($true) }
}
if ($versions -isnot [array] -or -not $versions.Count) { throw '全 variant の観測版を含む JSON 配列が必要' }
& (Join-Path $PSScriptRoot 'build-fixed-game-image-candidate.ps1') -Image $images[0] -ExpectedVersions $versions -OutputDirectory $OutputDirectory
