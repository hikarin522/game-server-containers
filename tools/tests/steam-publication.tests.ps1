# 公開対象の全イメージと、共有 SteamCMD による本体取得を確認する。
$ErrorActionPreference = 'Stop'
$tools = Split-Path -Parent $PSScriptRoot
. (Join-Path $tools 'get-image-recipes.ps1')
$allImages = @(Get-PublicImageRecipes)
$expectedImages = @(
    'alchemy-factory/ge-proton/x86_64/True'
    'icarus/ge-proton/x86_64/True'
    'minecraft-bedrock/stable/x86_64/True'
    'minecraft-java/java21/arm64/False'
    'minecraft-java/java25/arm64/True'
    'palworld/stable/x86_64/True'
    'satisfactory/latest/x86_64/True'
    'valheim/stable/x86_64/True'
)
$actualImages = @($allImages | ForEach-Object { "$($_.gameId)/$($_.imageId)/$($_.arch)/$($_.isDefault)" } | Sort-Object)
if (($actualImages -join ',') -cne ($expectedImages -join ',')) { throw "公開イメージの一覧が不正: $actualImages" }
& {
    function Get-FileHash($Algorithm, $LiteralPath) {
        if ($packerChanged -and $LiteralPath.EndsWith('pack-game-body.sh')) { return @{ Hash='f'*64 } }
        Microsoft.PowerShell.Utility\Get-FileHash -Algorithm $Algorithm -LiteralPath $LiteralPath
    }
    foreach ($kind in 'steam','installer','official-zip') {
        $packerChanged = $false
        $before = Get-PublicAcquisitionRecipeSha256 $kind
        $packerChanged = $true
        if ((Get-PublicAcquisitionRecipeSha256 $kind) -ceq $before) { throw "共通梱包スクリプトの変更が取得証跡に含まれていない: $kind" }
    }
}
$steamImages = @($allImages | Where-Object { $_.startupCache.kind -ceq 'steam' })
$expectedApps = @{
    'alchemy-factory' = @('4550060', 'windows', 'AlchemyFactoryServer.exe')
    icarus = @('2089300', 'windows', 'Icarus/Binaries/Win64/IcarusServer-Win64-Shipping.exe')
    palworld = @('2394010', 'linux', 'PalServer.sh')
    satisfactory = @('1690800', 'linux', 'FactoryServer.sh')
    valheim = @('896660', 'linux', 'valheim_server.x86_64')
}
if ($steamImages.Count -ne $expectedApps.Count) { throw '共有 SteamCMD の対象タイトルが一致しない' }
foreach ($release in $steamImages) {
    $recipe = $release.startupCache
    $expectedApp = $expectedApps[$release.gameId]
    if (-not $expectedApp -or $recipe.steamAppId -cne $expectedApp[0] -or $recipe.steamPlatform -cne $expectedApp[1] -or
        $recipe.requiredFile -cne $expectedApp[2] -or $release.source -or $recipe.steamCmdPath -or $recipe.installSubPath -or
        $recipe.user -or $recipe.updateProbes.default.kind -cne 'steam-public' -or
        $recipe.updateProbes.default.branch -cne 'public' -or $recipe.acquisitionRecipeSha256 -cnotmatch '^[a-f0-9]{64}\z') {
        throw "共有 SteamCMD の公開レシピが不正: $($release.gameId)"
    }
    $expectedApps.Remove($release.gameId)
}
foreach ($game in 'minecraft-java', 'minecraft-bedrock') {
    $officialReleases = @($allImages | Where-Object { $_.gameId -ceq $game })
    if (-not $officialReleases.Count -or @($officialReleases | Where-Object { $_.startupCache.kind -cnotin @('installer', 'official-zip') }).Count) {
        throw "公式配布を使う公開レシピが不正: $game"
    }
}

function New-BodyFixture([string]$RequiredFile, [string]$VerifyFile, [string]$AppId, [string]$ManifestAppId, [string]$BuildId, [string]$Path) {
    $content = [ordered]@{}
    $content[$RequiredFile] = 'fixture'
    $content[$VerifyFile] = 'hash-me'
    $content["steamapps/appmanifest_$AppId.acf"] = @"
"AppState"
{
    "appid" "$ManifestAppId"
    "buildid" "$BuildId"
}
"@
    $stream = [IO.File]::Create($Path)
    try {
        $gzip = [IO.Compression.GZipStream]::new($stream, [IO.Compression.CompressionLevel]::Optimal, $true)
        try {
            $tar = [System.Formats.Tar.TarWriter]::new($gzip, [System.Formats.Tar.TarEntryFormat]::Ustar, $true)
            $bytes = 0
            try {
                foreach ($file in $content.GetEnumerator()) {
                    $entry = [System.Formats.Tar.UstarTarEntry]::new('RegularFile', "./$($file.Key)")
                    $data = [Text.Encoding]::UTF8.GetBytes($file.Value)
                    $entry.DataStream = [IO.MemoryStream]::new($data)
                    $entry.Mode = [IO.UnixFileMode]::UserRead -bor [IO.UnixFileMode]::UserExecute
                    try { $tar.WriteEntry($entry) } finally { $entry.DataStream.Dispose() }
                    $bytes += $data.Length
                }
            } finally { $tar.Dispose() }
        } finally { $gzip.Dispose() }
    } finally { $stream.Dispose() }
    return @{ steamBuildId = '123'; entryCount = $content.Count; unpackedBytes = $bytes }
}

function docker {
    $global:LASTEXITCODE = 0
    $commands.Add([string[]]$args)
    switch -CaseSensitive ($args[0]) {
        'build' { }
        'image' {
            if ($args[1] -cne 'inspect') { throw "予期しない Docker コマンド: $args" }
            $digest
        }
        'run' { }
        'cp' {
            switch -Wildcard ($args[1]) {
                '*:/tmp/startup-cache.tar.gz' { Copy-Item -LiteralPath $fixture -Destination $args[2] }
                '*:/tmp/startup-cache-info.json' { $info | ConvertTo-Json | Set-Content -LiteralPath $args[2] }
                default { throw "予期しない Docker のコピー元: $($args[1])" }
            }
        }
        'rm' { }
        default { throw "予期しない Docker コマンド: $args" }
    }
}
$root = [IO.Directory]::CreateTempSubdirectory('steam-publication-test-')
$digest = 'sha256:' + ('b' * 64)
try {
    $commands = [Collections.Generic.List[string[]]]::new()
    $tag = 'test-steamcmd:fixture'
    $id = & (Join-Path $tools 'build-acquisition-image.ps1') -Image $steamImages[0] -Tag $tag -Platform linux/amd64
    if ($id -cne $digest -or $commands.Count -ne 2 -or $commands[0][0] -cne 'build' -or
        ($commands[0] -join ' ') -cnotlike '*--target steamcmd*' -or $commands[0][-1] -cne (Join-Path $tools 'steamcmd') -or
        $commands[0] -cnotcontains $tag -or $commands[1][-1] -cne $tag) {
        throw '公開取得・上流版確認用の SteamCMD ビルドが不正'
    }
    $fixture = Join-Path $root 'body.tar.gz'
    foreach ($release in $steamImages) {
        $recipe = $release.startupCache
        foreach ($scenario in 'verified', 'different-app', 'different-build') {
            $commands = [Collections.Generic.List[string[]]]::new()
            $manifestAppId = if ($scenario -ceq 'different-app') { '1' } else { $recipe.steamAppId }
            $buildId = if ($scenario -ceq 'different-build') { '456' } else { '123' }
            $info = New-BodyFixture $recipe.requiredFile $recipe.fixedImageBuild.verifyFile.archivePath $recipe.steamAppId $manifestAppId $buildId $fixture
            $output = Join-Path $root "$($release.gameId)-$scenario"
            $failure = $null
            try {
                & (Join-Path $tools 'acquire-image-body.ps1') -Image $release -AcquisitionImageId $digest -OutputDirectory $output |
                    Out-Null
            } catch { $failure = $_ }
            $path = Join-Path $output "startup-cache-$($release.imageId).json"
            if ($scenario -cne 'verified') {
                if ("$failure" -notlike '*Steam の app ID または build ID が一致しない*') {
                    throw "不正な Steam manifest に対する結果が違う: $scenario $failure"
                }
                if (Test-Path -LiteralPath $path) { throw '不正な Steam manifest を受理した' }
            } else {
                if ($failure) { throw $failure }
                $manifest = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
                if ($manifest.sourceVersion -cne 'steam:public:123' -or $manifest.steamAppId -cne $recipe.steamAppId -or
                    $manifest.imageDigest -cne $digest -or $manifest.acquisitionImageId -cne $digest -or
                    $manifest.acquisitionRecipeSha256 -cne $recipe.acquisitionRecipeSha256 -or
                    $manifest.fileSha256 -cne ([Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes('hash-me'))))) {
                    throw '共有 SteamCMD で取得した本体の証跡が違う'
                }
            }
            $run = @($commands.Where({ $_[0] -ceq 'run' }))
            $clean = @($commands.Where({ $_[0] -ceq 'rm' -and $_ -ccontains '--volumes' }))
            if ($run.Count -ne 1 -or $run[0] -cnotcontains $digest -or
                $run[0] -cnotcontains '/usr/local/bin/install-game' -or $run[0] -cnotcontains $recipe.steamAppId -or
                $run[0] -cnotcontains $recipe.steamPlatform -or $run[0] -cnotcontains $recipe.requiredFile -or
                $clean.Count -ne 1 -or $clean[0][-1] -cne $run[0][2]) {
                throw '共有 SteamCMD の取得コマンドまたは後片付けが違う'
            }
        }
    }
    Write-Host '5タイトルの共有 SteamCMD 取得、Steam manifest の照合、後片付けを確認しました'
} finally { $root.Delete($true) }
