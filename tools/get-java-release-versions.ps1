function Get-MinecraftVersionPair($Image, [string]$UserAgent = 'GameServerContainers/1.0 (https://github.com/hikarin522)') {
    $probes = $Image.startupCache.updateProbes
    $selectorPath = Join-Path $PSScriptRoot '../games/minecraft-java/chiseled/resolve-version.sh'
    $selectorEnvironment = @(
        "MINECRAFT_BUILD_VERSION=$($Image.requestedVersion)"
        "JAVA_MOJANG_METADATA_URL=$($probes.vanilla.metadataUrl)"
        "JAVA_PAPER_PROJECT_URL=$($probes.paper.projectUrl)"
        "JAVA_PAPER_METADATA_URL=$($probes.paper.metadataUrl)"
        "JAVA_PAPER_CHANNEL=$($probes.paper.channel)"
        "JAVA_METADATA_USER_AGENT=$UserAgent"
    )
    # 選択処理は Compose と共通。CI ではゲーム用ベースイメージを取り寄せずに照会する。
    if ($IsLinux -and (Get-Command bash -CommandType Application -ErrorAction SilentlyContinue) -and
        (Get-Command curl -CommandType Application -ErrorAction SilentlyContinue) -and
        (Get-Command jq -CommandType Application -ErrorAction SilentlyContinue)) {
        $result = & env @selectorEnvironment bash $selectorPath
    } else {
        $platform = & docker version --format '{{.Server.Os}}/{{.Server.Arch}}'
        if ($LASTEXITCODE -ne 0 -or $platform -cnotin @('linux/amd64', 'linux/arm64')) {
            throw 'Minecraft と Paper の照会には Linux の Docker が必要'
        }
        $arguments = @('run', '--rm', '--platform', $platform, '--entrypoint', '/bin/bash')
        foreach ($entry in $selectorEnvironment) { $arguments += @('--env', $entry) }
        $selector = (Get-Content -LiteralPath $selectorPath -Raw).Replace("`r`n", "`n")
        $tag = 'game-server-download:probe-' + [guid]::NewGuid().ToString('N')
        try {
            $id = & "$PSScriptRoot/build-acquisition-image.ps1" -Image $Image -Tag $tag -Platform $platform
            $result = & docker @arguments --pull=never $id '-c' $selector
            if ($LASTEXITCODE) { throw 'Minecraft と Paper の組み合わせを照合できない' }
        } finally {
            & docker image rm --no-prune $tag 2>$null | Out-Null
        }
    }
    if ($LASTEXITCODE -ne 0) { throw 'Minecraft と Paper の組み合わせを照合できない' }
    $selected = $result | ConvertFrom-Json -AsHashtable
    $version = $selected.version
    $build = $selected.buildId
    if ($version -cnotmatch '^[A-Za-z0-9._-]+\z' -or $build -cnotmatch '^[1-9][0-9]*\z' -or
        ($Image.requestedVersion -cne 'LATEST' -and $version -cne $Image.requestedVersion)) {
        throw '検知した Minecraft の版または Paper build が不正'
    }
    return @{ variantId = 'vanilla'; sourceVersion = "vanilla:$version"; gameVersion = $version; steamBuildId = ''; buildId = '' },
        @{ variantId = 'paper'; sourceVersion = "paper:${version}:$build"; gameVersion = $version; steamBuildId = ''; buildId = $build }
}
