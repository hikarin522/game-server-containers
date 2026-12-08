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
. (Join-Path $PSScriptRoot 'get-java-release-versions.ps1')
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
    $images = @(Get-PublicImageRecipes -GameId $GameId | Where-Object { -not $ImageId -or $_.imageId -ceq $ImageId })
    if (-not $images.Count) { throw 'レシピがありません' }
    $responses = @{}
    $steamMetadata = $null
    $steamImages = @($images | Where-Object { $_.startupCache.kind -ceq 'steam' })
    if ($steamImages.Count) {
        $tag = 'game-server-download:probe-' + [guid]::NewGuid().ToString('N')
        try {
            $id = & "$PSScriptRoot/build-acquisition-image.ps1" -Image $steamImages[0] -Tag $tag -Platform linux/amd64
            $arguments = @('run', '--rm', '--pull=never', '--platform', 'linux/amd64', '--entrypoint', '/usr/local/bin/steamcmd', $id,
                '+@ShutdownOnFailedCommand', '1', '+@NoPromptForPassword', '1', '+login', 'anonymous', '+app_info_update', '1')
            foreach ($appId in @($steamImages | ForEach-Object { $_.startupCache.steamAppId } | Sort-Object -Unique)) {
                if ($appId -cnotmatch '^[0-9]+\z') { throw 'Steam app ID が不正です' }
                $arguments += @('+app_info_print', $appId)
            }
            $response = & docker @arguments '+quit' 2>&1
            if ($LASTEXITCODE) { throw 'SteamCMD で app_info を取得できませんでした' }
            $steamMetadata = Join-Path $temporary 'steam-appinfo.txt'
            [IO.File]::WriteAllText($steamMetadata, ($response -join [Environment]::NewLine))
        } catch {
            Write-Warning $_.Exception.Message
        } finally {
            & docker image rm --no-prune $tag 2>$null | Out-Null
        }
    }
    $observations = [Collections.Generic.List[object]]::new()
    $failed = [Collections.Generic.List[string]]::new()
    foreach ($image in $images) {
        try {
            if ($image.startupCache.kind -ceq 'installer') {
                $versions = @(Get-MinecraftVersionPair $image $UserAgent)
                $observations.Add(@{ gameId = $image.gameId; imageId = $image.imageId; arch = $image.arch; versions = $versions })
                continue
            }
            $versions = foreach ($entry in $image.startupCache.updateProbes.GetEnumerator()) {
                $probe = @{} + $entry.Value
                $version = $image.requestedVersion
                switch -CaseSensitive ($probe.kind) {
                    'steam-public' {
                        $path = $steamMetadata
                        if (-not $path) { throw 'SteamCMD で app_info を取得できませんでした' }
                        $probe.appId = [string]$image.startupCache.steamAppId
                    }
                    'official-links' {
                        if ($version -cne 'LATEST') { throw '公式リンクから確認できるのは最新版のみです' }
                        $probe.linkType = $image.startupCache.downloadType
                        $probe.urlPattern = $image.startupCache.downloadUrlPattern
                        $path = Read-ProbeResponse $probe.metadataUrl
                    }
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
