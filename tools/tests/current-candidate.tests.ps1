$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path "$PSScriptRoot/../..").Path
. "$repo/.github/scripts/registry.ps1"
$gitBin = (Get-Command git -CommandType Application | Select-Object -First 1).Source
function git {
    if ($args[0] -in @('fetch','diff')) { $global:LASTEXITCODE = 0; return }
    if ($args[0] -eq 'ls-tree' -and $args[2] -eq 'FETCH_HEAD') { $args[2] = 'HEAD' }
    & $gitBin -C $repo @args
}
$temp = [IO.Directory]::CreateTempSubdirectory('candidate-version-')
$env:RUNNER_TEMP = $temp.FullName
$env:GITHUB_OUTPUT = Join-Path $temp.FullName 'output'
try {
    Push-Location $temp.FullName
    [void][IO.Directory]::CreateDirectory("$($temp.FullName)/tools")
    [IO.File]::WriteAllText("$($temp.FullName)/tools/probe-versions.ps1", @'
param($GameId,$ImageId,$OutputPath,$UserAgent)
@{observed=@(@{gameId=$GameId;imageId=$ImageId;versions=@(@{variantId='';sourceVersion=$env:OBSERVED_SOURCE})})} |
    ConvertTo-Json -Depth 7 | Set-Content -LiteralPath $OutputPath
'@)
    $candidate = [pscustomobject]@{
        gameId='icarus'; imageId='ge-proton'; helperInputPaths=@('games/proton','games/xvfb')
        versions=@([pscustomobject]@{variantId='';sourceVersion='steam:public:42'})
    }
    $candidate | Add-Member fingerprint (Get-ReleaseFingerprint $candidate)
    $env:CANDIDATE = $candidate | ConvertTo-Json -Depth 7 -Compress
    foreach ($source in @('steam:public:42','steam:public:43')) {
        $env:OBSERVED_SOURCE = $source
        & "$repo/.github/scripts/current-candidate.ps1"
    }
    if (((Get-Content $env:GITHUB_OUTPUT) -join ',') -cne 'current=true,current=false') {
        throw '補助イメージを使う候補の再照会結果が不正です'
    }
    Write-Host '補助イメージを含むビルド入力で上流版を再確認しました'
} finally { Pop-Location; $temp.Delete($true) }
