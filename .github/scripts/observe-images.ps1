$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/registry.ps1"
$registry = Confirm-PrivatePackage
$planPath = Join-Path $env:RUNNER_TEMP observations.json
$options = @{ OutputPath = $planPath; UserAgent = "GameServerContainers/1.0 (https://github.com/$env:GITHUB_REPOSITORY)" }
if ($env:GAME_FILTER) { $options.GameId = $env:GAME_FILTER }
if ($env:IMAGE_FILTER) { $options.ImageId = $env:IMAGE_FILTER }
./tools/probe-versions.ps1 @options
$plan = Get-Content -Raw $planPath | ConvertFrom-Json
$jobs = foreach ($image in $plan.observed) {
    $fingerprint = Get-ReleaseFingerprint $image
    $channel = "$($image.gameId)-$($image.imageId)-$($image.arch)"
    $current = Get-ManifestDigest "${registry}:$channel"
    $expected = Get-ManifestDigest "${registry}:$channel-$fingerprint"
    if (!$expected -or $current -cne $expected) {
        @{ gameId = $image.gameId; imageId = $image.imageId; arch = $image.arch; versions = @($image.versions); fingerprint = $fingerprint }
    }
}
$pending = @($jobs | Where-Object { $_ })
"pending=$($pending.Count -gt 0)".ToLowerInvariant() >> $env:GITHUB_OUTPUT
"matrix=$(ConvertTo-Json -InputObject @{include=$pending} -Depth 8 -Compress)" >> $env:GITHUB_OUTPUT
if ($plan.failed.Count) { throw "上流の版を確認できませんでした ($($plan.failed -join ', '))" }
