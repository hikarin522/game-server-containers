# 配布元や Docker ビルドを代替し、2タイトルを公開用の入口から組み立てる。
$ErrorActionPreference = 'Stop'
$tools = Split-Path -Parent $PSScriptRoot
$dockerCli = (Get-Command docker -CommandType Application | Select-Object -First 1).Source
$root = [IO.Directory]::CreateTempSubdirectory('proton-builder-test-')
try {
    $scripts = [IO.Directory]::CreateDirectory((Join-Path $root 'tools')).FullName
    $releaseDirectory = [IO.Directory]::CreateDirectory((Join-Path $scripts 'release')).FullName
    Copy-Item -LiteralPath (Join-Path $tools 'build-fixed-game-image-candidate.ps1') -Destination $scripts
    Copy-Item -LiteralPath (Join-Path $tools 'verify-image-files.ps1') -Destination $scripts
    Copy-Item -LiteralPath (Join-Path $tools 'get-image-recipes.ps1') -Destination $scripts
    Copy-Item -LiteralPath (Join-Path $tools 'steamcmd') -Destination $scripts -Recurse
    foreach ($game in 'alchemy-factory','icarus') {
        Copy-Item -LiteralPath (Join-Path $tools "release/$game.json") -Destination $releaseDirectory
        $dir = [IO.Directory]::CreateDirectory((Join-Path $root "games/$game")).FullName
        $compose = [IO.File]::ReadAllText((Join-Path $tools "../games/$game/compose.yaml")).Replace("`r`n","`n")
        if ($game -ceq 'icarus') {
            # サービス名・context・Dockerfile・引数の変更が公開ビルドにも反映される。
            $compose = $compose.Replace("`n  proton-source:", "`n  renamed-runtime:").Replace('service:proton-source', 'service:renamed-runtime')
            $compose = $compose.Replace('context: ../../shared/wine', "context: ../../shared/moved`n      dockerfile: ../Runtime.Dockerfile`n      args:`n        CHECK_INPUT: from-compose")
        }
        [IO.File]::WriteAllText((Join-Path $dir 'compose.yaml'), $compose)
    }
    . (Join-Path $scripts 'get-image-recipes.ps1')
    $images = @(Get-PublicImageRecipes -GameId 'alchemy-factory'; Get-PublicImageRecipes -GameId 'icarus')
    $icarusFile = Join-Path $root 'games/icarus/compose.yaml'
    $icarusCompose = [IO.File]::ReadAllText($icarusFile)
    foreach ($invalid in @(
        @{ original='platforms: [linux/amd64]'; replacement='platforms: [linux/amd64, linux/arm64]'; error='*build.platforms*' }
        @{ original='context: ../../shared/moved'; replacement='context: ../../../outside'; error='*リポジトリの外*' }
    )) {
        [IO.File]::WriteAllText($icarusFile, $icarusCompose.Replace($invalid.original, $invalid.replacement))
        $failure = $null
        try { Get-PublicImageRecipes -GameId 'icarus' | Out-Null } catch { $failure = $_ }
        if ("$failure" -notlike $invalid.error) { throw "不正な補助サービスの入力を拒否できない: $failure" }
    }
    [IO.File]::WriteAllText($icarusFile, $icarusCompose)
    $acquisitionDigest = 'sha256:' + ('c' * 64)
    [IO.File]::WriteAllText((Join-Path $scripts 'build-acquisition-image.ps1'), @'
param($Image,$Tag,$Platform)
if ($Image.startupCache.kind -cne 'steam' -or $Tag -notlike 'game-server-download:build-*' -or $Platform -cne 'linux/amd64') {
    throw 'SteamCMD のビルド入力が違う'
}
$acquisitionDigest
'@)
    $acquire = @'
param($Image,$VariantId,$OutputDirectory,$AcquisitionImageId)
if ($AcquisitionImageId -cne $acquisitionDigest) { throw '取得にビルド済み SteamCMD を渡していない' }
[void][IO.Directory]::CreateDirectory($OutputDirectory)
$artifact = @{ gameId=$Image.gameId; imageId='ge-proton'; arch='x86_64'; variantId=''
  steamBuildId='123'; steamAppId=$Image.startupCache.steamAppId; sourceVersion='steam:public:123'
  imageDigest=$AcquisitionImageId; acquisitionImageId=$AcquisitionImageId; sha256='a'*64
  acquisitionRecipeSha256=$Image.startupCache.acquisitionRecipeSha256; fileSha256=$expectedSha }
[IO.File]::WriteAllText((Join-Path $OutputDirectory 'startup-cache-ge-proton.json'),($artifact | ConvertTo-Json))
[IO.File]::WriteAllText((Join-Path $OutputDirectory 'startup-cache.tar.gz'),'fixture')
'@
    [IO.File]::WriteAllText((Join-Path $scripts 'acquire-image-body.ps1'), $acquire)
    [IO.File]::WriteAllText((Join-Path $scripts 'build-chiseled-root.ps1'), @'
param($Architecture,$Tag,$Slices,$EvidenceDirectory)
if ($Architecture -cne 'amd64' -or -not $Slices) { throw 'rootfs の構成が違う' }
[void][IO.Directory]::CreateDirectory($EvidenceDirectory)
'@)

    function docker {
        $global:LASTEXITCODE = 0
        if ($args[0] -ceq 'build') {
            $tag = $args[[array]::IndexOf($args, '--tag') + 1]
            $builtTags[$tag] = [string[]]$args
        } elseif ($args[0] -ceq 'buildx') {
            $permits = @($args -like 'fs.*' | Sort-Object)
            $expected = @($helperPaths | ForEach-Object { 'fs.read=' + (Join-Path $root $_) } | Sort-Object)
            if (Compare-Object $permits $expected) { throw "補助サービスの読み取り許可が違う: $permits" }
            $plan = & $dockerCli @args --print | ConvertFrom-Json -AsHashtable
            if ($LASTEXITCODE) { throw 'Compose の build 定義を解決できない' }
            foreach ($target in $plan.target.GetEnumerator()) {
                $config = $target.Value
                if ($config.tags.Count -ne 1 -or ($config.platforms -join ',') -cne 'linux/amd64' -or
                    ($config.output.type -join ',') -cne 'docker') { throw '補助イメージの出力先または CPU が違う' }
                if ($target.Key -ceq 'renamed-runtime' -and ($config.args.CHECK_INPUT -cne 'from-compose' -or
                    $config.context.Replace('\','/') -cne '../../shared/moved' -or $config.dockerfile.Replace('\','/') -cne '../Runtime.Dockerfile')) {
                    throw '変更した Compose の build 設定が使われていない'
                }
                $builtTags[$config.tags[0]] = $target.Key
                if ($labelVersion -ceq 'helper-failure') { $global:LASTEXITCODE = 1; return }
            }
        } elseif ($args[0] -ceq 'create') {
            if (($args -join ' ') -cne "create --platform linux/amd64 --network none $fixedId") { throw '完成イメージの ID から照合していない' }
            return 'verify-container'
        } elseif ($args[0] -ceq 'cp') {
            if ($args[1] -cne "verify-container:$($image.startupCache.fixedImageBuild.verifyFile.imagePath)") { throw '照合する実行ファイルが違う' }
            $checkedFiles.Add($args[2])
            $byte = if ($labelVersion -ceq 'file-mismatch') { 66 } else { 65 }
            [IO.File]::WriteAllBytes($args[2], [byte[]]@($byte))
        } elseif ($args[0] -ceq 'rm') {
            if (($args -join ' ') -cne 'rm -v verify-container') { throw '照合用コンテナの削除対象が違う' }
            $removed.Add($args[-1])
        } elseif ($args[1] -ceq 'rm') {
            $removed.Add($args[-1])
        } elseif ($args[1] -ceq 'inspect') {
            if ($collision -and $args[-1] -like '*-xvfb:*') { return 'existing' }
            if (-not $builtTags.ContainsKey($args[-1])) { $global:LASTEXITCODE = 1; return }
            $labels = @{
                'io.github.hikarin522.game-server-containers.direct-entrypoint'='1'
                'io.github.hikarin522.game-server-containers.source-version'= $(if ($labelVersion -ceq 'file-mismatch') { 'steam:public:123' } else { $labelVersion })
            }
            @{ Id=$fixedId; Os='linux'; Architecture='amd64'; Config=@{ User='1000:1000'
               Entrypoint=@('/usr/bin/tini','--',"/usr/local/bin/$launcher-launch"); Labels=$labels } } | ConvertTo-Json -Depth 5 -Compress
        } else { throw "予期しない Docker コマンド: $args" }
    }

    $fixedId = 'sha256:'+('b'*64)
    $expectedSha = [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([byte[]]@(65)))
    foreach ($image in $images) {
        $launcher = $image.startupCache.fixedImageBuild.protonLauncher
        $helperPaths = $image.startupCache.fixedImageBuild.helperInputPaths
        if ($launcher -ceq 'icarus' -and ($helperPaths -join ',') -cne 'shared/moved,shared/Runtime.Dockerfile,shared/xvfb') {
            throw '移動した context と外部 Dockerfile が公開ビルドの入力に含まれていない'
        }
        $collision = $false
        foreach ($labelVersion in 'steam:public:123','steam:public:999','collision','helper-failure','file-mismatch') {
            $collision = $labelVersion -ceq 'collision'
            $builtTags = @{}
            $removed = [Collections.Generic.List[string]]::new()
            $checkedFiles = [Collections.Generic.List[string]]::new()
            $output = Join-Path $root "$launcher-$($labelVersion.Replace(':','-'))"
            $builder = @{ Image=$image; OutputDirectory=$output; ExpectedVersions=@(@{variantId='';sourceVersion='steam:public:123'}) }
            $failure = $null
            try { & (Join-Path $scripts 'build-fixed-game-image-candidate.ps1') @builder } catch { $failure = $_ }
            if ($collision) {
                if ("$failure" -notlike '*既に存在*' -or $removed.Count -or $builtTags.Count) { throw '既存イメージに干渉した' }
                continue
            }
            if ($labelVersion -ceq 'helper-failure') {
                if ("$failure" -notlike '*buildx*' -or $builtTags.Count -ne 1 -or
                    -not ($removed -like "local-$launcher-xvfb:*") -or -not ($removed -like "local-$launcher-proton:*")) {
                    throw '一部の補助イメージをビルドした後の失敗を片付けられない'
                }
                continue
            }
            if ($labelVersion -ceq 'steam:public:123' -and $failure) { throw $failure }
            $gameTag = @($builtTags.Keys -like "local-$launcher-game:candidate-*")[0]
            $build = $builtTags[$gameTag]
            $argsText = $build -join ' '
            $contexts = $image.startupCache.fixedImageBuild.contexts
            foreach ($context in $contexts.GetEnumerator()) {
                if ($context.Value -ceq 'artifact' -and $build -cnotcontains "$($context.Key)=$(Join-Path $output 'body')") {
                    throw "本体の入力が違う: $argsText"
                }
            }
            $suffix = ($gameTag -split ':candidate-')[1]
            $xvfbTag = "local-$launcher-xvfb:candidate-$suffix"
            $rootTag = "game-server-rootfs:$launcher-$suffix"
            $protonTag = "local-$launcher-proton:candidate-$suffix"
            if ($builtTags.Count -ne 3 -or $builtTags[$protonTag] -cne $image.startupCache.fixedImageBuild.helperServices.'proton-source' -or
                $build -cnotcontains "proton-source=docker-image://$protonTag" -or $removed -cnotcontains $protonTag -or
                $build -cnotcontains "xvfb-source=docker-image://$xvfbTag" -or
                $build -cnotcontains "chiseled-root=docker-image://$rootTag" -or $build -cnotcontains ('BODY_SHA256='+('a'*64)) -or
                $build -cnotcontains 'STEAM_BUILD_ID=123' -or $argsText -notlike '*--target game*' -or
                $removed -cnotcontains $xvfbTag -or $removed -cnotcontains $rootTag -or
                $removed -cnotcontains "game-server-download:build-$suffix" -or
                -not (Test-Path -LiteralPath (Join-Path $output "$launcher-root"))) { throw "ビルド入力または後片付けが違う: $argsText" }
            if ($labelVersion -cin @('steam:public:123','file-mismatch') -and
                ($checkedFiles.Count -ne 1 -or (Test-Path -LiteralPath $checkedFiles[0]) -or $removed -cnotcontains 'verify-container')) {
                throw '本体の照合または一時ファイル・コンテナの後片付けが不正'
            }
            if ($labelVersion -ceq 'file-mismatch') {
                if ("$failure" -notlike '*本体ファイルが取得版と一致しません*' -or $removed -cnotcontains $gameTag -or
                    (Test-Path -LiteralPath (Join-Path $output 'release-build.json'))) { throw '本体が違うイメージを公開候補から除外できない' }
                continue
            }
            if ($labelVersion -cne 'steam:public:123') {
                if ("$failure" -notlike '*証跡*' -or $removed -cnotcontains $gameTag) { throw '版が違うイメージを保持した' }
                continue
            }
            if ($failure) { throw $failure }
            $release = Get-Content -LiteralPath (Join-Path $output 'release-build.json') -Raw | ConvertFrom-Json
            if ($release.fixedImageReference -cne $gameTag -or $removed -ccontains $gameTag) { throw '完成イメージの保持に失敗' }
        }
    }
    Write-Host '2タイトルの WineHQ Wine 11.0 イメージの入力・出力・タグ衝突・後片付けを確認'
} finally { $root.Delete($true) }
