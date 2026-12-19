# 公開用の取得が観測済みの版と build を使い、違う取得結果を拒否することを確かめる。
$ErrorActionPreference = 'Stop'
$tools = Split-Path -Parent $PSScriptRoot
$fixture = [IO.Directory]::CreateTempSubdirectory('java-release-version-test-')
$acquisitionDigest = 'sha256:' + ('b' * 64)
$baseDigest = 'sha256:' + ('a' * 64)
$paper = @{ variantId = 'paper'; gameVersion = '26.3'; buildId = '273'; sourceVersion = 'paper:26.3:273' }
$vanilla = @{ variantId = 'vanilla'; gameVersion = '26.3'; sourceVersion = 'vanilla:26.3' }
$image = @{
    gameId = 'minecraft-java'; imageId = 'java25'; arch = 'arm64'; runtimeOs = 'linux'; directEntrypoint = $true
    requestedVersion = 'LATEST'; source = 'fixture/image:25-jre-noble'
    startupCache = @{
        kind = 'installer'; fixedImageBuild = @{ buildWrapper = $true; verifyFile = @{ archivePath = 'server.jar'; imagePath = '/server.jar' } }; acquisitionRecipeSha256 = '7' * 64
        variantCommands = @{ paper = 'install-paper'; vanilla = 'install-vanilla' }
        updateProbes = @{ paper = @{ kind = 'paper-build' }; vanilla = @{ kind = 'minecraft-release' } }
        requiredFile = '*.jar'
        versionMetadataFiles = @('.papermc-manifest.json', '.vanilla-manifest.json')
        versionMetadataProperty = 'minecraftVersion'
    }
}

function docker {
    switch ($args[0]) {
        'buildx' {
            if ($args[3] -cne $image.source) { throw 'レシピの取得元タグを解決していない' }
            $baseDigest
        }
        'build' {
            if ($args -cnotcontains "SOURCE_IMAGE=$($image.source)@$baseDigest" -or
                $args -cnotcontains "org.opencontainers.image.base.digest=$baseDigest") { throw '取得元の digest がビルド引数と証跡で異なる' }
        }
        'run' {
            if ($args -cnotcontains $acquisitionDigest -or
                ($args[-$expectedArguments.Count..-1] -join '|') -cne ($expectedArguments -join '|')) {
                throw 'installer の引数が観測結果と違う'
            }
        }
        'image' {
            if ($args[1] -ceq 'inspect' -and $args[-1] -ceq 'fixture:acquire') { $global:LASTEXITCODE = 0; return $acquisitionDigest }
            if ($args[1] -ceq 'inspect' -and $args[-1] -ceq $acquisitionDigest) { $global:LASTEXITCODE = 0; return $baseDigest }
            if ($args[1] -ceq 'inspect') { $global:LASTEXITCODE = 1; return }
            if ($args[1] -cne 'rm') { throw "予期しない docker image サブコマンド: $($args[1])" }
        }
        'cp' {
            if ($args[1].EndsWith('/startup-cache.tar.gz')) {
                $file = [IO.File]::Create($args[2])
                $zip = [IO.Compression.GZipStream]::new($file, [IO.Compression.CompressionLevel]::Fastest)
                $tar = [System.Formats.Tar.TarWriter]::new($zip, [System.Formats.Tar.TarEntryFormat]::Ustar)
                try {
                    foreach ($name in $files.Keys) {
                        $entry = [System.Formats.Tar.UstarTarEntry]::new([System.Formats.Tar.TarEntryType]::RegularFile, $name)
                        $entry.DataStream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($files[$name]))
                        $tar.WriteEntry($entry)
                        $entry.DataStream.Dispose()
                    }
                } finally { $tar.Dispose() }
            } else {
                $info = @{
                    gameVersion = '26.3'; requiredFile = 'server.jar'; entryCount = $files.Count
                    unpackedBytes = ($files.Values | ForEach-Object { [Text.Encoding]::UTF8.GetByteCount($_) } | Measure-Object -Sum).Sum
                }
                [IO.File]::WriteAllText($args[2], ($info | ConvertTo-Json))
            }
        }
        'rm' {}
        default { throw "予期しない docker サブコマンド: $($args[0])" }
    }
    $global:LASTEXITCODE = 0
}

try {
    $built = & (Join-Path $tools 'build-acquisition-image.ps1') -Image $image -Tag fixture:acquire -Platform linux/arm64
    if ($built -cne $acquisitionDigest) { throw '取得イメージの ID が一致しない' }
    foreach ($observed in $paper, $vanilla) {
        $variant = $observed.variantId
        $expectedArguments = @($image.startupCache.variantCommands[$variant], '26.3')
        $files = @{ 'server.jar' = 'fixture' }
        if ($variant -ceq 'paper') {
            $expectedArguments += @('--build', '273')
            $files['.papermc-manifest.json'] = '{"minecraftVersion":"26.3","build":273}'
        } else {
            $files['.vanilla-manifest.json'] = '{"minecraftVersion":"26.3"}'
        }
        $output = Join-Path $fixture.FullName $variant
        & (Join-Path $tools 'acquire-image-body.ps1') -Image $image -AcquisitionImageId $acquisitionDigest -VariantId $variant -ObservedVersion $observed -OutputDirectory $output
        $manifest = Get-Content -LiteralPath (Join-Path $output "startup-cache-java25-$variant.json") -Raw | ConvertFrom-Json
        if ($manifest.imageDigest -cne $baseDigest) { throw '取得元の digest が証跡と異なる' }
        if ($manifest.sourceVersion -cne $observed.sourceVersion) { throw '取得した版が観測結果と違う' }
    }

    $expectedArguments = @('install-paper', '26.3', '--build', '273')
    $files = @{ 'server.jar' = 'fixture'; '.papermc-manifest.json' = '{"minecraftVersion":"26.3","build":274}' }
    try {
        & (Join-Path $tools 'acquire-image-body.ps1') -Image $image -AcquisitionImageId $acquisitionDigest -VariantId paper -ObservedVersion $paper -OutputDirectory (Join-Path $fixture.FullName 'wrong-build')
        throw '別の Paper build を受け入れた'
    } catch {
        if ($_.Exception.Message -cne '検知版と取得した本体版が一致しない') { throw }
    }

    $vanilla.gameVersion = '26.4'
    try {
        & (Join-Path $tools 'build-fixed-game-image-candidate.ps1') -Image $image -ExpectedVersions @($paper, $vanilla) -OutputDirectory (Join-Path $fixture.FullName 'different-versions')
        throw 'Vanilla と Paper の別々の版を受け入れた'
    } catch {
        if ($_.Exception.Message -cnotlike 'Vanilla と Paper の観測結果は同じ対象版が必要:*') { throw }
    }

    $scriptDirectory = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'tools')).FullName
    Copy-Item -LiteralPath (Join-Path $tools 'build-fixed-game-image-candidate.ps1') -Destination $scriptDirectory
    $selector = @'
function Get-MinecraftVersionPair($Image) {
    $file = Join-Path (Split-Path -Parent $PSScriptRoot) 'selection'
    if (Test-Path -LiteralPath $file) { throw '版を二度選択した' }
    [IO.File]::WriteAllText($file, 'selected')
    @{ variantId = 'paper'; gameVersion = '26.3'; buildId = '273'; sourceVersion = 'paper:26.3:273' }
    @{ variantId = 'vanilla'; gameVersion = '26.3'; sourceVersion = 'vanilla:26.3' }
}
'@
    $acquire = @'
param($Image, $VariantId, $ObservedVersion, $OutputDirectory, $AcquisitionImageId)
if ($AcquisitionImageId -cne $acquisitionDigest) { throw '取得にビルド済みのイメージを渡していない' }
if ($ObservedVersion.gameVersion -cne '26.3' -or $ObservedVersion.variantId -cne $VariantId) { throw '選んだ版を取得に渡していない' }
if ($VariantId -ceq 'vanilla') { throw '両方の取得を確認しました' }
if ($ObservedVersion.buildId -cne '273') { throw '選んだ Paper build を取得に渡していない' }
[void][IO.Directory]::CreateDirectory($OutputDirectory)
$manifest = @{
    variantId = $VariantId; sourceVersion = $ObservedVersion.sourceVersion; acquisitionImageId = $AcquisitionImageId
    sha256 = 'a' * 64; acquisitionRecipeSha256 = $Image.startupCache.acquisitionRecipeSha256
}
[IO.File]::WriteAllText((Join-Path $OutputDirectory 'startup-cache-java25-paper.json'), ($manifest | ConvertTo-Json))
'@
    [IO.File]::WriteAllText((Join-Path $scriptDirectory 'get-java-release-versions.ps1'), $selector)
    [IO.File]::WriteAllText((Join-Path $scriptDirectory 'acquire-image-body.ps1'), $acquire)
    [IO.File]::WriteAllText((Join-Path $scriptDirectory 'build-acquisition-image.ps1'), @'
param($Image, $Tag, $Platform)
if ($Image.imageId -cne 'java25' -or $Platform -cne 'linux/arm64') { throw '取得イメージのビルド入力が違う' }
$acquisitionDigest
'@)
    try {
        & (Join-Path $scriptDirectory 'build-fixed-game-image-candidate.ps1') -Image $image -UseAcquiredVersions -OutputDirectory (Join-Path $fixture.FullName 'selected-versions')
        throw '選んだ版で両方の取得を呼び出していない'
    } catch {
        if ($_.Exception.Message -cne '両方の取得を確認しました') { throw }
    }

    # ビルドの既定値を選んだ後は、probe も選んだ 1 イメージだけを照会する。
    Copy-Item -LiteralPath (Join-Path $tools 'build-image.ps1') -Destination $scriptDirectory
    $recipes = @'
function Get-PublicImageRecipes($GameId) {
    @{ imageId = 'java21'; isDefault = $false }
    @{ imageId = 'java25'; isDefault = $true }
}
'@
    $probe = @'
param($GameId, $ImageId, $OutputPath, $UserAgent)
if ($GameId -cne 'minecraft-java' -or $ImageId -cne 'java25') { throw '既定のイメージだけを照会していない' }
$json = '{"observed":[{"versions":[{"variantId":"paper"},{"variantId":"vanilla"}]}]}'
[IO.File]::WriteAllText($OutputPath, $json)
'@
    $builder = @'
param($Image, $ExpectedVersions, $OutputDirectory)
if ($Image.imageId -cne 'java25' -or $ExpectedVersions.Count -ne 2) { throw '既定のイメージと版をビルドに渡していない' }
'@
    [IO.File]::WriteAllText((Join-Path $scriptDirectory 'get-image-recipes.ps1'), $recipes)
    [IO.File]::WriteAllText((Join-Path $scriptDirectory 'probe-versions.ps1'), $probe)
    [IO.File]::WriteAllText((Join-Path $scriptDirectory 'build-fixed-game-image-candidate.ps1'), $builder)
    function dotnet { $global:LASTEXITCODE = 0 }
    & (Join-Path $scriptDirectory 'build-image.ps1') -GameId minecraft-java -OutputDirectory (Join-Path $fixture.FullName 'default-image')

    Write-Output '観測済みの Minecraft と Paper の版で取得し、異なる版と build を拒否することを確認しました。'
} finally { $fixture.Delete($true) }
