# 同じ上流への照会をまとめ、全 variant の版が判明したイメージを出力する。
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutputPath,
    [Parameter(Mandatory)][string]$UserAgent,
    [string]$GameId,
    [string]$ImageId
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'get-image-recipes.ps1')
if ($UserAgent.Length -gt 256 -or $UserAgent -match '[\r\n]' -or $UserAgent -notmatch 'https://|@') { throw '連絡先を含む User-Agent が必要です' }
$parser = Join-Path $PSScriptRoot 'UpdateProbe/bin/Release/net11.0/UpdateProbe.dll'
if (-not (Test-Path -LiteralPath $parser)) { throw '先に dotnet build tools/UpdateProbe -c Release を実行してください' }

function Read-ProbeResponse([string]$Url) {
    $uri = [uri]$Url
    if ($uri.Scheme -cne 'https' -or $uri.UserInfo) { throw 'metadata URL が不正です' }
    if (-not $responses.ContainsKey($Url)) {
        $path = Join-Path $temporary ([guid]::NewGuid().ToString('N'))
        Invoke-WebRequest -Uri $uri -UserAgent $UserAgent -OutFile $path -TimeoutSec 60
        $responses[$Url] = $path
    }
    return $responses[$Url]
}

function Get-Observation([string]$Path, $Probe, [string]$Version) {
    $json = ConvertTo-Json -InputObject $Probe -Compress
    $result = & dotnet $parser $Path $json $Version 2>&1
    if ($LASTEXITCODE -ne 0) { throw "上流 metadata の解析に失敗しました ($($Probe.kind)): $($result -join ' ')" }
    return ($result -join '') | ConvertFrom-Json -AsHashtable
}

$temporary = [IO.Directory]::CreateTempSubdirectory('game-version-probe-').FullName
try {
    $images = @(Get-PublicImageRecipes | Where-Object {
        (-not $GameId -or $_.gameId -ceq $GameId) -and (-not $ImageId -or $_.imageId -ceq $ImageId)
    })
    if (-not $images.Count) { throw 'レシピがありません' }
    $responses = @{}
    $steamMetadata = @{}
    $steamRequests = foreach ($image in $images) {
        foreach ($probe in $image.startupCache.updateProbes.Values) {
            if ($probe.kind -ceq 'steam-public') {
                [pscustomobject]@{ probe = $probe; appId = [string]$image.startupCache.steamAppId }
            }
        }
    }
    foreach ($group in ($steamRequests | Group-Object { $_.probe.probeImage + '|' + $_.probe.probeCommand })) {
        $probe = $group.Group[0].probe
        if ($probe.probeImage -cnotmatch '^[a-z0-9][a-z0-9._/-]+@sha256:[a-f0-9]{64}\z' -or $probe.probeCommand -cnotmatch '^/[A-Za-z0-9._/-]+\z') { throw 'SteamCMD のイメージ指定が不正です' }
        $appIds = @($group.Group.appId | Sort-Object -Unique)
        $arguments = @('run', '--rm', '--platform', 'linux/amd64', '--entrypoint', $probe.probeCommand, $probe.probeImage, '+@ShutdownOnFailedCommand', '1', '+@NoPromptForPassword', '1', '+login', 'anonymous', '+app_info_update', '1')
        foreach ($appId in $appIds) {
            if ($appId -cnotmatch '^[0-9]+\z') { throw 'Steam app ID が不正です' }
            $arguments += @('+app_info_print', $appId)
        }
        $response = & docker @arguments '+quit' 2>&1
        if ($LASTEXITCODE -ne 0) { continue }
        $path = Join-Path $temporary ([guid]::NewGuid().ToString('N'))
        [IO.File]::WriteAllText($path, ($response -join [Environment]::NewLine))
        $steamMetadata[$group.Name] = $path
    }
    $observations = [Collections.Generic.List[object]]::new()
    $failed = [Collections.Generic.List[string]]::new()
    foreach ($image in $images) {
        try {
            $versions = foreach ($entry in $image.startupCache.updateProbes.GetEnumerator()) {
                $probe = @{} + $entry.Value
                $version = $image.requestedVersion
                switch -CaseSensitive ($probe.kind) {
                    'steam-public' {
                        $path = $steamMetadata[$probe.probeImage + '|' + $probe.probeCommand]
                        if (-not $path) { throw 'SteamCMD で app_info を取得できませんでした' }
                        $probe.appId = [string]$image.startupCache.steamAppId
                    }
                    'paper-build' {
                        $resolver = Read-ProbeResponse $probe.resolverUrl
                        $version = (Get-Observation $resolver @{ kind = 'minecraft-release' } $version).gameVersion
                        $path = Read-ProbeResponse ($probe.metadataUrl.Replace('{version}', $version))
                    }
                    'official-links' {
                        if ($version -cne 'LATEST') { throw '公式リンクから確認できるのは最新版のみです' }
                        $probe.linkType = $image.startupCache.downloadType
                        $probe.urlPattern = $image.startupCache.downloadUrlPattern
                        $path = Read-ProbeResponse $probe.metadataUrl
                    }
                    'minecraft-release' { $path = Read-ProbeResponse $probe.metadataUrl }
                    default { throw '未対応の metadata 形式です' }
                }
                $observation = Get-Observation $path $probe $version
                $observation.variantId = if ($entry.Key -ceq 'default') { '' } else { $entry.Key }
                $observation.Remove('downloadUrl')
                $observation
            }
            if (-not $versions) { throw '上流の版を確認するレシピがありません' }
            $observations.Add(@{ gameId = $image.gameId; imageId = $image.imageId; arch = $image.arch; versions = @($versions) })
        }
        catch {
            $key = "$($image.gameId)/$($image.imageId)"
            $failed.Add($key)
            Write-Warning ("{0}: {1}" -f $key, $_.Exception.Message)
        }
    }
    $plan = @{ observed = $observations; failed = $failed }
    [IO.File]::WriteAllText($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath), (ConvertTo-Json $plan -Depth 10))
    # Steam タイトルの障害は failed にまとめ、他タイトルの確認済みの版を返す。
    $global:LASTEXITCODE = 0
}
finally {
    Remove-Item -LiteralPath $temporary -Recurse -Force
}
