# 公開レシピだけを使い、必要な場合はビルドしてローカル Docker にゲームを起動する。
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[a-z0-9-]+\z')][string]$GameId,
    [ValidatePattern('^[a-z0-9-]+\z')][string]$ImageId,
    [string]$ReleasePath,
    [string]$DataDirectory,
    [ValidatePattern('^[a-z0-9][a-z0-9_.-]{0,62}\z')][string]$Name = "game-server-$GameId",
    [ipaddress]$BindAddress = '127.0.0.1',
    [ipaddress]$AdvertisedAddress,
    [ValidateSet('paper','vanilla')][string]$JavaVariant = 'paper',
    [string[]]$AllowListUsers = @(),
    [ValidatePattern('^[a-zA-Z0-9_-]{0,32}\z')][string]$Password = '',
    [ValidatePattern('^(?:[a-zA-Z0-9_-]{16,64})?\z')][string]$AdminPassword = '',
    [switch]$AcceptMinecraftEula
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$recipe = Get-Content -LiteralPath (Join-Path $root "recipes/$GameId.json") -Raw | ConvertFrom-Json -AsHashtable
$local = $recipe.localServer
if ($recipe.gameId -cne $GameId -or -not $local) { throw 'ローカル起動用レシピが見つかりません' }
if ($ReleasePath) {
    $release = Get-Content -LiteralPath $ReleasePath -Raw | ConvertFrom-Json
    if ($release.gameId -cne $GameId -or ($ImageId -and $release.imageId -cne $ImageId)) { throw '指定したビルド結果とゲームが一致しません' }
    $ImageId = $release.imageId
}
if (-not $ImageId) { $ImageId = $local.defaultImageId ?? $recipe.images[0].imageId }
if ($recipe.images.imageId -cnotcontains $ImageId) { throw 'レシピにイメージ ID がありません' }
if ($BindAddress.AddressFamily -ne 'InterNetwork') { throw '公開先には Docker ホストの IPv4 を指定してください' }
if (-not $AdvertisedAddress) { $AdvertisedAddress = $BindAddress }
if ($local.environment -and $local.environment.Contains('SERVER_UDP_PORTS') -and
    ($AdvertisedAddress.AddressFamily -ne 'InterNetwork' -or $AdvertisedAddress.Equals([ipaddress]::Any))) {
    throw 'Bedrock クライアントが接続できるホストの IPv4 を -AdvertisedAddress で指定してください'
}

function Invoke-Docker([string[]]$Arguments) {
    & docker @Arguments
    if ($LASTEXITCODE -ne 0) { throw "docker $($Arguments[0]) が失敗しました (exit $LASTEXITCODE)" }
}
function Expand-Setting([string]$Value) {
    return [regex]::Replace($Value, '\{([a-zA-Z]+)\}', {
        param($Match)
        $key = $Match.Groups[1].Value
        if (-not $values.ContainsKey($key)) { throw "未知の設定 $key" }
        return $values[$key]
    })
}
$existing = Invoke-Docker @('container','ls','--all','--filter',"name=^/${Name}$",'--format','{{.ID}}')
if ($existing) {
    $container = (Invoke-Docker @('inspect',$existing) | ConvertFrom-Json)[0]
    if ($container.Config.Labels.'io.github.hikarin522.game-server-containers.local-game' -cne $GameId -or $container.Config.Labels.'io.github.hikarin522.game-server-containers.local-image' -cne $ImageId) { throw "同名の別コンテナが存在します: $Name" }
    if ($ReleasePath -and $container.Image -cne $release.fixedImageId) { throw "既存の $Name は別のビルドです。停止してコンテナを外してから新しいビルドを指定してください" }

    if (-not $container.State.Running) { Invoke-Docker @('start',$existing) | Out-Null }
    Write-Host "$Name は起動済みです。ログは docker logs -f $Name で確認できます。"
    return
}
if ($local.minecraftEula -and -not $AcceptMinecraftEula) { throw 'Minecraft EULA を確認し、同意する場合は -AcceptMinecraftEula を指定してください (https://aka.ms/MinecraftEULA)' }
if ($local.files -and $local.files.Values -match '\{allowListJson\}' -and
    -not (($AllowListUsers -join ',').Trim(' ',','))) { throw '参加する Xbox ゲーマータグを -AllowListUsers で指定してください' }
if ($local.requirePassword -and $Password.Length -lt 5) { throw '参加用パスワードは -Password で 5 文字以上を指定してください' }

if (-not $ReleasePath) {
    $cache = Join-Path $root "artifacts/local-game-images/$GameId/$ImageId"
    [void][IO.Directory]::CreateDirectory($cache)
    $cachedRelease = Join-Path $cache 'release-build.json'
    if (Test-Path -LiteralPath $cachedRelease) { $release = Get-Content -LiteralPath $cachedRelease -Raw | ConvertFrom-Json }
    $localIds = @(Invoke-Docker @('image','ls','-aq','--no-trunc'))
    if (-not $release -or $localIds -cnotcontains $release.fixedImageId) {
        $output = Join-Path $cache ([guid]::NewGuid().ToString('N'))
        & "$PSScriptRoot/build-image.ps1" -GameId $GameId -ImageId $ImageId -OutputDirectory $output
        $releaseFile = Join-Path $output 'release-build.json'
        $release = Get-Content -LiteralPath $releaseFile -Raw | ConvertFrom-Json
        $temporary = $output + '.json'
        [IO.File]::Copy($releaseFile, $temporary)
        [IO.File]::Move($temporary, $cachedRelease, $true)
    }
}

$gameImage = $release.fixedImageId
if ($gameImage -cnotmatch '^sha256:[a-f0-9]{64}\z') { throw '本体のローカルイメージ ID が不正です' }
Invoke-Docker @('image','inspect','--format','{{.Id}}',$gameImage) | Out-Null

if (-not $DataDirectory) { $DataDirectory = Join-Path $root "artifacts/local-games/$Name" }
$data = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DataDirectory)
if ($data.Contains(',')) { throw 'データディレクトリにはコンマを含まないパスを指定してください' }
if (-not $AdminPassword) { $AdminPassword = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(16)) }
$players = @($AllowListUsers | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Sort-Object -Unique | ForEach-Object { @{ name = $_; ignoresPlayerLimit = $false } })
$values = @{ javaVariant = $JavaVariant.ToLowerInvariant(); advertisedAddress = $AdvertisedAddress.ToString()
    password = $Password; adminPassword = $AdminPassword; allowListJson = (ConvertTo-Json -InputObject $players -Compress) }

# 初回だけゲーム標準の設定を作り、利用者が編集したファイルは次の起動でも使う。
foreach ($key in $local.files.Keys) {
    $path = Join-Path $data $key
    if (Test-Path -LiteralPath $path -PathType Leaf) { continue }
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    $content = Expand-Setting $local.files[$key]
    $temporary = "$path.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        [IO.File]::WriteAllText($temporary, $content)
        if (-not $IsWindows) { [IO.File]::SetUnixFileMode($temporary, [IO.UnixFileMode]384) }
        [IO.File]::Move($temporary, $path)
    } finally {
        if (Test-Path -LiteralPath $temporary) { [IO.File]::Delete($temporary) }
    }
}

$run = @('run','--detach','--name',$Name,'--stop-timeout','180','--label',"io.github.hikarin522.game-server-containers.local-game=$GameId",
    '--label',"io.github.hikarin522.game-server-containers.local-image=$ImageId",'--user','1000:1000','--tmpfs','/tmp:rw,exec,nosuid,nodev,mode=1777','--pull','never')
if ($local.init) { $run += '--init' }
foreach ($mount in $local.mounts) {
    $path = Join-Path $data $mount.source
    if (-not ($local.files -and $local.files.Contains($mount.source))) { [void][IO.Directory]::CreateDirectory($path) }
    $option = "type=bind,source=$path,target=$($mount.target)"
    if ($mount.readOnly) { $option += ',readonly' }
    $run += @('--mount',$option)
}
foreach ($port in $local.ports) {
    $range = $port.Split('/')[0]
    $run += @('--publish',"$($BindAddress.ToString()):${range}:$port")
}
if ($local.environment) {
    foreach ($item in $local.environment.GetEnumerator()) {
        $run += @('--env', ($item.Key + '=' + (Expand-Setting $item.Value)))
    }
}
$run += $gameImage
foreach ($argument in $local.command) { $run += Expand-Setting $argument }
Invoke-Docker $run | Out-Null
Write-Host "$Name を起動しました。データは $data にあります。ログは docker logs -f $Name で確認できます。"
