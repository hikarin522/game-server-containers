$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/registry.ps1"
. "$PSScriptRoot/game-package.ps1"
. "$PSScriptRoot/../../tools/get-image-recipes.ps1"
$shared = $env:GAME_IMAGE_PACKAGE
$planPath = Join-Path $env:RUNNER_TEMP observations.json
$options = @{ OutputPath = $planPath; UserAgent = "GameServerContainers/1.0 (https://github.com/$env:GITHUB_REPOSITORY)" }
if ($env:GAME_FILTER) { $options.GameId = $env:GAME_FILTER }
if ($env:IMAGE_FILTER) { $options.ImageId = $env:IMAGE_FILTER }
./tools/probe-versions.ps1 @options
$plan = Get-Content -Raw $planPath | ConvertFrom-Json
$recipes = @(Get-PublicImageRecipes -GameId $env:GAME_FILTER)
$registries = @{}
$jobs = foreach ($image in $plan.observed) {
    $recipe = @($recipes | Where-Object { $_.gameId -ceq $image.gameId -and $_.imageId -ceq $image.imageId -and $_.arch -ceq $image.arch })
    $defaults = @($recipes | Where-Object { $_.gameId -ceq $image.gameId -and $_.isDefault })
    if ($recipe.Count -ne 1 -or $defaults.Count -ne 1) { throw 'ゲームの既定イメージを特定できません' }
    $target = Get-GamePackageName $image.gameId $env:GAME_IMAGE_PACKAGE_PREFIX $shared
    if (!$registries.ContainsKey($target)) {
        $env:GAME_IMAGE_PACKAGE = $target
        $registries[$target] = Confirm-PrivatePackage
    }
    $registry = $registries[$target]
    $candidate = @{
        gameId = $image.gameId; imageId = $image.imageId; arch = $image.arch
        versions = @($image.versions); isDefault = $recipe[0].isDefault
        helperInputPaths = $recipe[0].startupCache.fixedImageBuild.helperInputPaths
    }
    $candidate.fingerprint = Get-ReleaseFingerprint $candidate
    $channel = "$($image.gameId)-$($image.imageId)-$($image.arch)"
    $current = Get-ManifestDigest "${registry}:$channel"
    $expected = Get-ManifestDigest "${registry}:$channel-$($candidate.fingerprint)"
    $useLatest = [bool]$env:GAME_IMAGE_PACKAGE_PREFIX -and $recipe[0].isDefault
    $latest = if ($useLatest) { Get-ManifestDigest "${registry}:latest" }
    if (Test-PublicationNeeded $expected $current $latest $useLatest) {
        $candidate
    }
}
$pending = @($jobs | Where-Object { $_ })
"pending=$($pending.Count -gt 0)".ToLowerInvariant() >> $env:GITHUB_OUTPUT
"matrix=$(ConvertTo-Json -InputObject @{include=$pending} -Depth 8 -Compress)" >> $env:GITHUB_OUTPUT
if ($plan.failed.Count) { throw "上流の版を確認できませんでした ($($plan.failed -join ', '))" }
