# 配布元や Docker ビルドを代替し、2タイトルを公開用の入口から組み立てる。
$ErrorActionPreference = 'Stop'
$tools = Split-Path -Parent $PSScriptRoot
. (Join-Path $tools 'get-image-recipes.ps1')
$images = @(Get-PublicImageRecipes -GameId 'alchemy-factory'; Get-PublicImageRecipes -GameId 'icarus')
$root = [IO.Directory]::CreateTempSubdirectory('proton-builder-test-')
try {
    $scripts = [IO.Directory]::CreateDirectory((Join-Path $root 'tools')).FullName
    Copy-Item -LiteralPath (Join-Path $tools 'build-fixed-game-image-candidate.ps1') -Destination $scripts
    $acquire = @'
param($Image,$VariantId,$OutputDirectory)
[void][IO.Directory]::CreateDirectory($OutputDirectory)
$artifact = @{ gameId=$Image.gameId; imageId='ge-proton'; arch='x86_64'; variantId=''
  steamBuildId='123'; steamAppId=$Image.startupCache.steamAppId; sourceVersion='steam:public:123'
  imageDigest=($Image.source -split '@',2)[1]; sha256='a'*64 }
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
        } elseif ($args[1] -ceq 'rm') {
            $removed.Add($args[-1])
        } elseif ($args[1] -ceq 'inspect') {
            if ($collision -and $args[-1] -like '*-xvfb:*') { return 'existing' }
            if (-not $builtTags.ContainsKey($args[-1])) { $global:LASTEXITCODE = 1; return }
            $labels = @{
                'io.github.hikarin522.game-server-containers.direct-entrypoint'='1'
                'io.github.hikarin522.game-server-containers.source-version'=$labelVersion
            }
            @{ Id='sha256:'+('b'*64); Os='linux'; Architecture='amd64'; Config=@{ User='1000:1000'
               Entrypoint=@('/usr/bin/tini','--',"/usr/local/bin/$launcher-launch"); Labels=$labels } } | ConvertTo-Json -Depth 5 -Compress
        } else { throw "予期しない Docker コマンド: $args" }
    }

    foreach ($image in $images) {
        $launcher = $image.startupCache.fixedImageBuild.protonLauncher
        $collision = $false
        foreach ($labelVersion in 'steam:public:123','steam:public:999','collision') {
            $collision = $labelVersion -ceq 'collision'
            $builtTags = @{}
            $removed = [Collections.Generic.List[string]]::new()
            $output = Join-Path $root "$launcher-$($labelVersion.Replace(':','-'))"
            $builder = @{ Image=$image; OutputDirectory=$output; ExpectedVersions=@(@{variantId='';sourceVersion='steam:public:123'}) }
            $failure = $null
            try { & (Join-Path $scripts 'build-fixed-game-image-candidate.ps1') @builder } catch { $failure = $_ }
            if ($collision) {
                if ("$failure" -notlike '*既に存在*' -or $removed.Count -or $builtTags.Count) { throw '既存イメージに干渉した' }
                continue
            }
            $gameTag = @($builtTags.Keys -like "local-$launcher-game:candidate-*")[0]
            $build = $builtTags[$gameTag]
            $argsText = $build -join ' '
            $contexts = $image.startupCache.fixedImageBuild.contexts
            foreach ($context in $contexts.GetEnumerator()) {
                $source = if ($context.Value -ceq 'source') { "docker-image://$($image.source)" } else { (Join-Path $output 'body') }
                if ($build -cnotcontains "$($context.Key)=$source") { throw "本体の入力が違う: $argsText" }
            }
            $suffix = ($gameTag -split ':candidate-')[1]
            $xvfbTag = "local-$launcher-xvfb:candidate-$suffix"
            $rootTag = "game-server-rootfs:$launcher-$suffix"
            if ($builtTags.Count -ne 2 -or $build -cnotcontains "xvfb-source=docker-image://$xvfbTag" -or
                $build -cnotcontains "chiseled-root=docker-image://$rootTag" -or $build -cnotcontains ('BODY_SHA256='+('a'*64)) -or
                $build -cnotcontains 'STEAM_BUILD_ID=123' -or $argsText -notlike '*--target game*' -or
                $removed -cnotcontains $xvfbTag -or $removed -cnotcontains $rootTag -or
                -not (Test-Path -LiteralPath (Join-Path $output "$launcher-root"))) { throw "ビルド入力または後片付けが違う: $argsText" }
            if ($labelVersion -cne 'steam:public:123') {
                if ("$failure" -notlike '*証跡*' -or $removed -cnotcontains $gameTag) { throw '版が違うイメージを保持した' }
                continue
            }
            if ($failure) { throw $failure }
            $release = Get-Content -LiteralPath (Join-Path $output 'release-build.json') -Raw | ConvertFrom-Json
            if ($release.fixedImageReference -cne $gameTag -or $removed -ccontains $gameTag) { throw '完成イメージの保持に失敗' }
        }
    }
    Write-Host '2タイトルの GE-Proton イメージの入力・出力・タグ衝突・後片付けを確認'
} finally { $root.Delete($true) }
