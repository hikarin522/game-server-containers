function Get-PublicImageRecipes {
    param([string]$GameId)

    $directory = Join-Path $PSScriptRoot '../games'
    $files = Get-ChildItem -Path (Join-Path $directory '*/compose.yaml') -File | Sort-Object FullName
    foreach ($file in $files) {
        $game = $file.Directory.Name
        if ($GameId -and $game -cne $GameId) { continue }

        # 公開用の版や取得元が開発者の .env や環境変数で変わらないように読む。
        $json = & docker compose --file $file.FullName --profile '*' config --no-interpolate --no-env-resolution --format json
        if ($LASTEXITCODE -ne 0) { throw "Compose の定義を読めない: $game" }
        $compose = $json | ConvertFrom-Json -AsHashtable
        $release = $compose.'x-release'
        if (-not $release.images -or $null -eq $release.startupCache.fixedImageBuild) {
            throw "Compose に公開イメージの設定がない: $game"
        }

        $server = $compose.services.server
        $platform = $release.platform ?? $server.platform
        if ($game -cnotmatch '^[a-z0-9-]+\z' -or $platform -cnotin @('linux/amd64', 'linux/arm64')) {
            throw "ゲームの ID または公開イメージの platform が不正: $game"
        }
        $arch = if ($platform -ceq 'linux/arm64') { 'arm64' } else { 'x86_64' }

        $startupCache = $release.startupCache
        $fixedBuild = $startupCache.fixedImageBuild
        $gameDirectory = "games/$game/"
        if (-not $server.build.dockerfile.StartsWith($gameDirectory, [StringComparison]::Ordinal)) {
            throw "公開イメージの Dockerfile がゲームのディレクトリにない: $game"
        }
        $fixedBuild.dockerfile = $server.build.dockerfile.Substring($gameDirectory.Length)
        $fixedBuild.chiselSlices = $compose.services.'chiseled-root'.build.args.CHISEL_SLICES -split '\s+'
        $fixedBuild.target ??= $server.build.target
        $fixedBuild.arguments ??= @{}
        $fixedBuild.contexts ??= @{}
        if ($startupCache.allowedDataRoots -is [string]) {
            $startupCache.allowedDataRoots = $startupCache.allowedDataRoots -split '\s+'
        }
        if ($startupCache.kind -ceq 'steam') {
            $steam = $compose.services.'steam-body'.build.args
            if ($steam.STEAM_APP_ID -cnotmatch '^[0-9]+\z' -or $steam.GAME_PLATFORM -cnotin @('linux', 'windows') -or
                -not $steam.REQUIRED_FILE) {
                throw "Steam の本体取得設定が不正: $game"
            }
            $startupCache.steamAppId = $steam.STEAM_APP_ID
            $startupCache.steamPlatform = $steam.GAME_PLATFORM
            $startupCache.requiredFile = $steam.REQUIRED_FILE
            $startupCache.updateProbes = @{ default = @{
                kind = 'steam-public'
                branch = 'public'
                probeImage = 'docker.io/steamcmd/steamcmd@sha256:e7f95fe54ba300d6495f3dcadbe2f5f47f420afb878422d4dd965194c44aed92'
                probeCommand = '/usr/bin/steamcmd'
            } }
        }
        $defaultImageId = $release.defaultImageId ?? $release.images[0].imageId
        foreach ($image in $release.images) {
            $source = $image.source
            if ($image.sourceContext) {
                $context = $server.build.additional_contexts[$image.sourceContext]
                if ($context -cnotmatch '^docker-image://') { throw "公開イメージの取得元 context が不正: $game" }
                $source = $context -creplace '^docker-image://', ''
            }
            if ($image.imageId -cnotmatch '^[a-z0-9-]+\z' -or $source -cnotmatch '^[a-z0-9./:_-]+@sha256:[a-f0-9]{64}\z') {
                throw "イメージ ID または取得元 digest が不正: $game"
            }
            @{
                gameId = $game; imageId = $image.imageId; arch = $arch; runtimeOs = 'linux'; directEntrypoint = $true
                isDefault = $image.imageId -ceq $defaultImageId
                requestedVersion = $image.requestedVersion; source = $source; startupCache = $startupCache
            }
        }
    }
}
