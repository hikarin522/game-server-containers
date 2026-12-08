# 各レシピのポート・設定準備・マウント・再開経路を Docker の代役で確認する。
$ErrorActionPreference = 'Stop'
$tools = Split-Path -Parent $PSScriptRoot
$testDirectory = [IO.Directory]::CreateTempSubdirectory('game-server-test-')
$releasePath = Join-Path $testDirectory 'release-build.json'
$primaryId = 'sha256:' + ('a' * 64)
$calls = [Collections.Generic.List[object]]::new()
$fixture = @{ game = ''; image = ''; running = $false; containerExists = $false }
function docker {
    $calls.Add([string[]]$args)
    $global:LASTEXITCODE = 0
    if ($args[0] -ceq 'volume') {
        if ($args[1] -ceq 'create') { return $args[-1] }
        if ($args[1] -ceq 'inspect') { return $fixture.game }
    }
    if ($args[0] -ceq 'create') { return 'game-container' }
    if ($args[0] -ceq 'container' -and $args[1] -ceq 'ls' -and $fixture.containerExists) { return 'game-container' }
    if ($args[0] -ceq 'inspect') {
        return ConvertTo-Json -Depth 6 -AsArray @{
            Image = $primaryId; State = @{ Status = 'exited'; Running = $fixture.running }
            Config = @{ Labels = @{ 'io.github.hikarin522.game-server-containers.local-game' = $fixture.game; 'io.github.hikarin522.game-server-containers.local-image' = $fixture.image } }
        }
    }
}
try {
    $games = @(
        @('minecraft-java','java25','25565/tcp'),
        @('minecraft-java','java21','25565/tcp'),
        @('minecraft-bedrock','stable','19132/tcp'),
        @('satisfactory','latest','8888/tcp'),
        @('valheim','stable','2456-2457/udp'),
        @('palworld','stable','8211/udp'),
        @('icarus','ge-proton','17777/udp'),
        @('alchemy-factory','ge-proton','9877/udp')
    )
    foreach ($entry in $games) {
        $fixture.game, $fixture.image, $expectedPort = $entry
        $calls.Clear()
        $metadata = @{ gameId = $fixture.game; imageId = $fixture.image; fixedImageId = $primaryId }

        [IO.File]::WriteAllText($releasePath, (ConvertTo-Json $metadata))
        $options = @{ GameId = $fixture.game; ReleasePath = $releasePath; Name = 'game-test'; DataDirectory = (Join-Path $testDirectory $fixture.game); Password = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(12))
            AcceptMinecraftEula = $true; AllowListUsers = @('Local Player'); JavaVariant = 'vanilla' }
        & "$tools/start-local-game.ps1" @options
        $create = $calls.Find({ param($a) $a[0] -ceq 'run' })
        $range = $expectedPort.Split('/')[0]
        if ($create -cnotcontains "127.0.0.1:${range}:$expectedPort" -or $create -cnotcontains $primaryId -or
            $create -cnotcontains '--mount' -or $create -cnotcontains '--detach') { throw "$($fixture.game) の起動引数が不足" }
        if ($fixture.game -ceq 'minecraft-java' -and $create -cnotcontains '/opt/game-engine/vanilla/server.jar') { throw 'Vanilla の指定が失われた' }
        if ($fixture.game -ceq 'minecraft-bedrock' -and (Get-Content (Join-Path $options.DataDirectory 'allowlist.json') -Raw | ConvertFrom-Json).name -cne 'Local Player') { throw '許可した参加者が設定されなかった' }
        if ($create -cmatch '\{[a-zA-Z]+\}') { throw '未展開の設定値がある' }
        if ($calls[-1][0] -cne 'run') { throw '起動コマンドがありません' }

        $fixture.containerExists = $true
        $calls.Clear()
        & "$tools/start-local-game.ps1" @options
        if ($calls.Count -ne 3 -or $calls[-1][0] -cne 'start') { throw '再開時にビルドまたは設定をやり直した' }
        $fixture.containerExists = $false
    }
    $calls.Clear()
    $fixture.game = 'minecraft-java'
    $fixture.image = 'java21'
    $fixture.containerExists = $true
    & "$tools/start-local-game.ps1" -GameId minecraft-java -Name 'game-test'
    if ($calls[-1][0] -cne 'start') { throw 'Java の既定イメージで再開できません' }
    $fixture.containerExists = $false
    $calls.Clear()
    $denied = $false
    try { & "$tools/start-local-game.ps1" -GameId minecraft-java } catch { $denied = $_.Exception.Message -cmatch 'EULA' }
    if (-not $denied -or $calls.Count -ne 1) { throw 'Minecraft の明示同意が必要' }
    Write-Host '7 タイトル・8 イメージの起動、設定準備、再開、EULA 同意を確認しました。'
}
finally { $testDirectory.Delete($true) }
