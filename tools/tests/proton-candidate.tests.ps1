# 本体取得と Docker を使わず、公式 manifest を個別 builder の型付き引数まで渡す。
$ErrorActionPreference = 'Stop'
$tools = Split-Path -Parent $PSScriptRoot
. (Join-Path $tools 'get-image-recipes.ps1')
$root = [IO.Directory]::CreateTempSubdirectory('proton-builder-test-')
try {
    $scripts = [IO.Directory]::CreateDirectory((Join-Path $root 'tools')).FullName
    $game = [IO.Directory]::CreateDirectory((Join-Path $root 'games/icarus/chiseled')).FullName
    Copy-Item -LiteralPath (Join-Path $tools 'build-fixed-game-image-candidate.ps1') -Destination $scripts
    $acquire = @'
param($Image,$VariantId,$OutputDirectory)
[void][IO.Directory]::CreateDirectory($OutputDirectory)
$artifact = @{ variantId=''; steamBuildId='123'; sourceVersion='steam:public:123'; sha256='a' * 64 }
[IO.File]::WriteAllText((Join-Path $OutputDirectory 'startup-cache-ge-proton.json'),($artifact | ConvertTo-Json))
'@
    $builder = @'
param($Image,$ArtifactDirectory,[System.Collections.IDictionary]$ExpectedVersion,$OutputDirectory,$TagSuffix)
if ($ExpectedVersion.steamBuildId -cne '123' -or $ExpectedVersion.sourceVersion -cne 'steam:public:123') { throw '取得済み本体の版が違う' }
return @{fixedImageReference='fixture:body';fixedImageId='sha256:'+'b'*64}
'@
    [IO.File]::WriteAllText((Join-Path $scripts 'acquire-image-body.ps1'), $acquire)
    [IO.File]::WriteAllText((Join-Path $game 'build-candidate.ps1'), $builder)
    $image = Get-PublicImageRecipes | Where-Object gameId -ceq 'icarus'
    $output = Join-Path $root 'result'
    & (Join-Path $scripts 'build-fixed-game-image-candidate.ps1') -Image $image -ExpectedVersions @(@{variantId='';sourceVersion='steam:public:123'}) -OutputDirectory $output
    $release = Get-Content -LiteralPath (Join-Path $output 'release-build.json') -Raw | ConvertFrom-Json
    if ($release.fixedImageReference -cne 'fixture:body') { throw '個別 builder の結果が不正' }
    Write-Host '照合済みのSteam build ID が個別 builder に渡ることを確認'
} finally { $root.Delete($true) }
