$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../.github/scripts/registry.ps1"
$env:GITHUB_REPOSITORY_OWNER = 'test-owner'
$env:GAME_IMAGE_PACKAGE = 'test-images'
$package = @{ name='test-images'; owner=@{login='test-owner'}; package_type='container'; visibility='private' }
function gh {
    $global:LASTEXITCODE=0
    if ($args[-1] -like '*/versions?per_page=1') { return ('[{"name":"sha256:' + ('a' * 64) + '"}]') }
    $package | ConvertTo-Json
}
$anonymousStatus = 403
function Invoke-WebRequest {
    if ($args[0] -like '*/token?*') { return @{ StatusCode=200; Content='{"token":"test"}' } }
    return @{StatusCode=$anonymousStatus}
}

if ((Confirm-PrivatePackage) -cne 'ghcr.io/test-owner/test-images') { throw '非公開パッケージの宛先が不正' }
$anonymousStatus = 200
$refused = $false
try { Confirm-PrivatePackage | Out-Null } catch { $refused = $true }
if (!$refused) { throw '匿名で取得できる既存の manifest を受理しました' }
$anonymousStatus = 403
foreach ($field in @('visibility','name','package_type')) {
    $original = $package[$field]
    $package[$field] = 'invalid'
    $refused = $false
    try { Confirm-PrivatePackage | Out-Null } catch { $refused = $true }
    if (!$refused) { throw "不正な $field を受理しました" }
    $package[$field] = $original
}
function skopeo { $global:LASTEXITCODE = $status; $reply }
$status = 1
$reply = 'manifest unknown'
if (Get-ManifestDigest 'test:missing') { throw '未発行タグを見失いました' }
if ($LASTEXITCODE) { throw '未登録タグの終了コードが失敗になっています' }
$reply = 'unauthorized'
$refused = $false
try { Get-ManifestDigest 'test:private' | Out-Null } catch { $refused=$true }
if (!$refused) { throw '権限エラーを未発行タグと誤認しました' }
$status = 0
$reply = 'sha256:' + ('a'*64)
if ((Get-ManifestDigest 'test:published') -cne $reply) { throw 'digest の読み取りに失敗しました' }
$image = @{ gameId='minecraft-java'; versions=@(
    @{variantId='paper';sourceVersion='paper:123'}, @{variantId='vanilla';sourceVersion='vanilla:1.21.11'}
) }
$image.versions = @($image.versions | ForEach-Object { [pscustomobject]$_ })
$first = Get-ReleaseFingerprint $image
$image.helperInputPaths = @('LICENSE')
if ((Get-ReleaseFingerprint $image) -ceq $first) { throw 'Compose の補助ビルド入力が指紋に含まれていません' }
$image.Remove('helperInputPaths')
[array]::Reverse($image.versions)
if ((Get-ReleaseFingerprint $image) -cne $first) { throw 'variant の列挙順で入力 fingerprint が変わりました' }
$image.versions[0].sourceVersion = 'vanilla:1.21.12'
if ((Get-ReleaseFingerprint $image) -ceq $first) { throw '版の変更を検出できません' }
$acquisitionDigest = 'sha256:' + ('a' * 64)
$steamArtifact = @{ steamAppId='896660'; acquisitionImageId=$acquisitionDigest; imageDigest=$acquisitionDigest; acquisitionRecipeSha256='7'*64 }
Confirm-AcquisitionImage $steamArtifact
foreach ($invalid in @(
    @{ steamAppId='896660'; imageDigest=$acquisitionDigest; acquisitionRecipeSha256='7'*64 },
    @{ steamAppId='896660'; acquisitionImageId=$acquisitionDigest; imageDigest='sha256:'+('b'*64); acquisitionRecipeSha256='7'*64 },
    @{ steamAppId='896660'; acquisitionImageId=$acquisitionDigest; imageDigest=$acquisitionDigest }
)) {
    $refused = $false
    try { Confirm-AcquisitionImage $invalid } catch { $refused = $true }
    if (!$refused) { throw '取得イメージの証跡が不正な Steam 本体を受理しました' }
}
Write-Host '発行先、digest、ビルド入力の照合を確認しました'

. "$PSScriptRoot/../../.github/scripts/game-package.ps1"
if ((Get-GamePackageName 'minecraft-java' 'dedicated-server' 'old') -cne 'dedicated-server-minecraft-java') { throw 'ゲーム別の配布先が不正' }
if ((Get-GamePackageName 'minecraft-java' '' 'old') -cne 'old') { throw '移行前の配布先が不正' }
$refused = $false
try { Get-GamePackageName 'missing-recipe' 'distributed' '' | Out-Null } catch { $refused = $true }
if (!$refused) { throw 'レシピがないゲームを受理しました' }
if (!(Test-PublicationNeeded 'digest' 'digest' '' $true)) { throw '既定タグの欠落を見逃しました' }
if (Test-PublicationNeeded 'digest' 'digest' 'another' $false) { throw '別 variant に既定タグを更新させました' }
if (Test-PublicationNeeded 'digest' 'digest' 'digest' $true) { throw '同じ既定タグを重複発行しました' }

# 最新タグ用ジョブと発行ジョブの双方が使う、main の変更判定を確認する。
& {
    function git {
        $global:LASTEXITCODE = 0
        if ($args[0] -ceq 'fetch') { return }
        if ($args[0] -cne 'ls-tree' -or $args[2] -cnotin @('HEAD','FETCH_HEAD')) { throw "想定外の Git 操作: $args" }
        "100644 blob game-input`t$($args[4])/compose.yaml"
        if ($args -ccontains 'shared/wine') {
            $wineBlob = if ($changedInput -ceq 'wine' -and $args[2] -ceq 'FETCH_HEAD') { 'new-wine' } else { 'old-wine' }
            "100644 blob $wineBlob`tshared/wine/Dockerfile"
        }
        if ($args -ccontains 'shared/xvfb') {
            $xvfbBlob = if ($changedInput -ceq 'xvfb' -and $args[2] -ceq 'FETCH_HEAD') { 'new-xvfb' } else { 'old-xvfb' }
            "100644 blob $xvfbBlob`tshared/xvfb/xvfb-exec-xkbcomp.patch"
        }
        if ($args -ccontains 'tools') {
            foreach ($game in 'icarus','satisfactory') {
                if ($changedInput -ceq "removed-$game" -and $args[2] -ceq 'FETCH_HEAD') { continue }
                $releaseBlob = if ($changedInput -ceq $game -and $args[2] -ceq 'FETCH_HEAD') { 'new-release' } else { 'old-release' }
                "100644 blob $releaseBlob`ttools/release/$game.json"
            }
        }
    }
    $savedCandidate = $env:CANDIDATE
    $savedOutput = $env:GITHUB_OUTPUT
    $savedTemp = $env:RUNNER_TEMP
    $output = [IO.Path]::GetTempFileName()
    $fixture = [IO.Directory]::CreateTempSubdirectory('current-candidate-test-')
    try {
        $env:GITHUB_OUTPUT = $output
        $env:RUNNER_TEMP = $fixture.FullName
        Push-Location $fixture
        try {
            $localGame = [IO.Directory]::CreateDirectory((Join-Path $fixture 'games/local-game')).FullName
            [IO.File]::WriteAllText((Join-Path $localGame 'compose.yaml'), 'services: {}')
            $refused = $false
            try { Get-GamePackageName 'local-game' 'distributed' '' | Out-Null } catch { $refused = $true }
            if (!$refused) { throw 'Compose だけがあるゲームを公開対象として受理しました' }
        } finally { Pop-Location }
        foreach ($changedInput in 'wine','xvfb','icarus','satisfactory','removed-icarus') {
            foreach ($case in @(
                @{ gameId='icarus'; imageId='ge-proton'; helperInputPaths=@('shared/wine','shared/xvfb'); inputs=@('wine','xvfb','icarus','removed-icarus') },
                @{ gameId='satisfactory'; imageId='latest'; helperInputPaths=@(); inputs=@('satisfactory') }
            )) {
                $candidate = @{ gameId=$case.gameId; imageId=$case.imageId; versions=@([pscustomobject]@{ variantId=''; sourceVersion='steam:public:123' }) }
                $candidate.helperInputPaths = $case.helperInputPaths
                $candidate.fingerprint = Get-ReleaseFingerprint $candidate
                $env:CANDIDATE = $candidate | ConvertTo-Json -Depth 5
                [IO.File]::WriteAllText($output, '')
                & "$PSScriptRoot/../../.github/scripts/current-candidate.ps1" -InputsOnly
                $expected = if ($case.inputs -ccontains $changedInput) { 'current=false' } else { 'current=true' }
                if ((Get-Content -LiteralPath $output) -cne $expected) { throw "公開ビルド入力の変更判定が不正: $changedInput → $($case.gameId)" }
            }
        }
        $changedInput = ''
        $fixtureTools = [IO.Directory]::CreateDirectory((Join-Path $fixture 'tools'))
        [IO.File]::WriteAllText((Join-Path $fixtureTools 'probe-versions.ps1'), @'
param($GameId,$ImageId,$OutputPath,$UserAgent)
$observation = @{ gameId=$GameId; imageId=$ImageId; arch='x86_64'; versions=@(@{ variantId=''; sourceVersion=$probeVersion }) }
[IO.File]::WriteAllText($OutputPath, (@{ observed=@($observation) } | ConvertTo-Json -Depth 5))
'@)
        $candidate = @{ gameId='icarus'; imageId='ge-proton'; arch='x86_64'; helperInputPaths=@('shared/wine','shared/xvfb')
            versions=@([pscustomobject]@{ variantId=''; sourceVersion='steam:public:123' }) }
        $candidate.fingerprint = Get-ReleaseFingerprint $candidate
        $env:CANDIDATE = $candidate | ConvertTo-Json -Depth 5
        Push-Location $fixture
        try {
            foreach ($probeVersion in 'steam:public:123','steam:public:124') {
                [IO.File]::WriteAllText($output, '')
                & "$PSScriptRoot/../../.github/scripts/current-candidate.ps1"
                $expected = if ($probeVersion -ceq 'steam:public:123') { 'current=true' } else { 'current=false' }
                if ((Get-Content -LiteralPath $output) -cne $expected) { throw '上流版の再照会時に補助サービスの入力を保持できない' }
            }
        } finally { Pop-Location }
    } finally {
        $env:CANDIDATE = $savedCandidate
        $env:GITHUB_OUTPUT = $savedOutput
        $env:RUNNER_TEMP = $savedTemp
        [IO.File]::Delete($output)
        $fixture.Delete($true)
    }
}
