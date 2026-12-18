$ErrorActionPreference = 'Stop'
if ($env:PREPARE_STEAM_DATA_TEST_CONTAINER -ne '1') {
    $repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
    $images = @(docker compose -f games/valheim/compose.yaml config --images init-data)
    if ($images.Count -ne 1) { throw 'init-data イメージが1件ではありません' }
    $image = $images[0]
    docker run --rm --platform linux/amd64 --network none --tmpfs /data -v "${repo}:/workspace:ro" -w /workspace -e PREPARE_STEAM_DATA_TEST_CONTAINER=1 $image pwsh -NoLogo -NoProfile -NonInteractive -File tools/tests/prepare-steam-data.tests.ps1
    if ($LASTEXITCODE -ne 0) { throw "コンテナ内テスト失敗: $LASTEXITCODE" }
    return
}
$script = '/workspace/tools/prepare-steam-data.ps1'
$data = '/data'
$env:SETTINGS_TEMPLATE = "pw={password};admin={adminPassword}`n"
$env:SERVER_PASSWORD = 'server_1'
$env:ADMIN_PASSWORD = 'administrator_123'
& $script -SettingsFile 'settings/nested/config.ini' 'save/world' 'steam'
$config = Join-Path $data 'settings/nested/config.ini'
if (-not (Test-Path -LiteralPath (Join-Path $data 'save/world')) -or -not (Test-Path -LiteralPath (Join-Path $data 'steam'))) { throw '指定ディレクトリが作られない' }
if ((Get-Content -LiteralPath $config -Raw) -cne "pw=server_1;admin=administrator_123`n") { throw '初回設定テンプレートを正しく展開しない' }
[IO.File]::WriteAllText($config, 'keep')
$env:SERVER_PASSWORD = ''
& $script -SettingsFile 'settings/nested/config.ini'
if ((Get-Content -LiteralPath $config -Raw) -cne 'keep') { throw '既存設定を保持しない' }
$env:SERVER_PASSWORD = 'valid_1'
$env:ADMIN_PASSWORD = ''
& $script -SettingsFile 'settings/random.ini'
$randomConfig = Get-Content -LiteralPath (Join-Path $data 'settings/random.ini') -Raw
if ($randomConfig -notmatch '^pw=valid_1;admin=[a-f0-9]{32}\r?\n$') { throw '管理パスワードをランダム生成しない' }
$env:SERVER_PASSWORD = 'bad!'
try { & $script -RequirePassword 'required'; throw '不正なパスワードを許可した' } catch { if ($_.Exception.Message -cne 'SERVER_PASSWORD は半角英数字、_、- の 5〜32 文字で指定してください') { throw } }
try { & $script '../escape'; throw 'データディレクトリ外を許可した' } catch { if ($_.Exception.Message -cne 'データディレクトリの外は指定できません') { throw } }
Write-Output 'Steam data preparation の回帰動作を確認しました。'
