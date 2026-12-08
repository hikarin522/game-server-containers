param([switch]$InputsOnly)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/registry.ps1"
$image = $env:CANDIDATE | ConvertFrom-Json
if ($image.gameId -cnotmatch '^[a-z0-9-]+$') { throw 'ゲーム ID が不正です' }
# 配布手順だけを更新したコミットでも、同じビルド入力を使う候補は有効。
git fetch --quiet --no-tags --depth=1 origin refs/heads/main
if ($LASTEXITCODE) { throw '現在の main を照合できません' }
git diff --quiet HEAD FETCH_HEAD -- "games/$($image.gameId)" games/xvfb tools global.json Directory.Build.props Directory.Packages.props nuget.config .dockerignore THIRD-PARTY-NOTICES.txt .github/scripts/registry.ps1 .github/scripts/publish-image.ps1 ':(exclude)tools/tests/**'
if ($LASTEXITCODE -notin @(0,1)) { throw '現在のビルド入力を照合できません' }
$current = $LASTEXITCODE -eq 0
$global:LASTEXITCODE = 0
if ($current -and !$InputsOnly) {
    $plan = Join-Path $env:RUNNER_TEMP current-version.json
    ./tools/probe-versions.ps1 -GameId $image.gameId -ImageId $image.imageId -OutputPath $plan -UserAgent "GameServerContainers/1.0 (https://github.com/$env:GITHUB_REPOSITORY)"
    $observation = (Get-Content -Raw $plan | ConvertFrom-Json).observed
    if ($observation.Count -ne 1) { throw '発行直前の上流版を照合できません' }
    $current = $image.fingerprint -ceq (Get-ReleaseFingerprint $observation[0])
}
"current=$current".ToLowerInvariant() >> $env:GITHUB_OUTPUT
if (!$current) { Write-Host 'ビルド入力または上流版の更新を確認したため、この候補の発行を見送ります' }
