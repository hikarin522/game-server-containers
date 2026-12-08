function Get-PublicAcquisitionRecipeSha256([string]$Kind) {
    $files = switch -CaseSensitive ($Kind) {
        'steam' { 'steamcmd/Dockerfile'; 'steamcmd/install.sh' }
        'installer' { 'minecraft/Dockerfile'; '../games/minecraft-java/chiseled/acquire.sh' }
        'official-zip' { 'minecraft/Dockerfile'; '../games/minecraft-bedrock/chiseled/acquire.sh' }
        default { throw "本体取得の種類が不正: $Kind" }
    }
    if ($Kind -cne 'steam') { $files += 'minecraft/console/main.go', 'minecraft/rcon/main.go' }
    $files += 'steamcmd/pack-game-body.sh'
    # 取得イメージのビルド入力を固定順で照合する。
    $hashes = foreach ($file in $files) { (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $PSScriptRoot $file)).Hash }
    return [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Convert]::FromHexString($hashes -join '')))
}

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
        $startupCache.acquisitionRecipeSha256 = Get-PublicAcquisitionRecipeSha256 $startupCache.kind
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
        if ($fixedBuild.protonLauncher) {
            $fixedBuild.helperServices = @{}
            $repository = Split-Path -Parent $PSScriptRoot
            $paths = foreach ($contextName in 'proton-source','xvfb-source') {
                $provider = $server.build.additional_contexts[$contextName]
                if ($provider -cnotmatch '^service:([a-z0-9][a-z0-9._-]*)\z') {
                    throw "公開ビルドの $contextName に Compose サービスが必要: $game"
                }
                $service = $Matches[1]
                $helper = $compose.services[$service].build
                if (-not $helper.context) { throw "ビルド元のない Compose サービス: $service" }
                if (($helper.platforms -join ',') -cne $platform) {
                    throw "補助サービスの build.platforms を公開 CPU に合わせてください: $game/$service ($platform)"
                }
                if ($helper.context.Contains('$') -or ($helper.dockerfile -and $helper.dockerfile.Contains('$'))) {
                    throw "公開ビルドの入力パスにはリポジトリ内の固定パスが必要: $game/$service"
                }
                $fixedBuild.helperServices[$contextName] = $service
                $context = [IO.Path]::GetFullPath($helper.context, $file.DirectoryName)
                $inputs = @($context)
                if ($helper.dockerfile) {
                    $dockerfile = [IO.Path]::GetFullPath($helper.dockerfile, $context)
                    $fromContext = [IO.Path]::GetRelativePath($context, $dockerfile).Replace('\','/')
                    if ($fromContext.StartsWith('../') -or [IO.Path]::IsPathRooted($fromContext)) { $inputs += $dockerfile }
                }
                foreach ($inputPath in $inputs) {
                    $relative = [IO.Path]::GetRelativePath($repository, $inputPath).Replace('\','/')
                    if ($relative -ceq '..' -or $relative.StartsWith('../') -or [IO.Path]::IsPathRooted($relative)) {
                        throw "公開ビルドの入力がリポジトリの外にある: $inputPath"
                    }
                    $relative
                }
            }
            $fixedBuild.helperInputPaths = @($paths | Sort-Object -Unique)
        }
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
            } }
        }
        $defaultImageId = $release.defaultImageId ?? $release.images[0].imageId
        foreach ($image in $release.images) {
            $source = $image.source
            if ($image.imageId -cnotmatch '^[a-z0-9-]+\z' -or
                ($startupCache.kind -cne 'steam' -and $source -cnotmatch '^[a-z0-9./:_-]+@sha256:[a-f0-9]{64}\z') -or
                ($startupCache.kind -ceq 'steam' -and ($source -or $image.sourceContext))) {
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
