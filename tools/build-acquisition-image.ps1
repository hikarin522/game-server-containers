# Compose と同じ取得環境を組み立て、実際に実行するローカルイメージの ID を返す。
param(
    [Parameter(Mandatory)]$Image,
    [Parameter(Mandatory)][string]$Tag,
    [Parameter(Mandatory)][ValidateSet('linux/amd64','linux/arm64')][string]$Platform
)
$ErrorActionPreference = 'Stop'
if ($Image.startupCache.kind -ceq 'steam') {
    if ($Platform -cne 'linux/amd64') { throw 'SteamCMD には linux/amd64 が必要' }
    $context = Join-Path $PSScriptRoot 'steamcmd'
    $arguments = @('--target', 'steamcmd')
    $dockerfile = Join-Path $context 'Dockerfile'
} else {
    if ($Image.startupCache.kind -cnotin @('installer','official-zip') -or
        $Image.source -cnotmatch '^[a-z0-9][a-z0-9./_-]*:[0-9][a-z0-9._-]*\z') { throw 'Minecraft の取得元が不正' }
    $context = Split-Path -Parent $PSScriptRoot
    $dockerfile = Join-Path $PSScriptRoot 'minecraft/Dockerfile'
    # タグが移動しても取得元と証跡が一致するよう、ビルドの直前に一度だけ解決する。
    $sourceDigest = & docker buildx imagetools inspect $Image.source --format '{{.Manifest.Digest}}'
    if ($LASTEXITCODE -or $sourceDigest -cnotmatch '^sha256:[a-f0-9]{64}\z') { throw 'Minecraft の取得元 digest を確認できない' }
    $arguments = @('--build-arg', "SOURCE_IMAGE=$($Image.source)@$sourceDigest",
        '--label', "org.opencontainers.image.base.digest=$sourceDigest")
}
& docker build --platform $Platform --provenance=false --file $dockerfile @arguments --tag $Tag $context | Out-Host
if ($LASTEXITCODE) { throw '本体取得用のイメージをビルドできない' }
$id = & docker image inspect --format '{{.Id}}' $Tag
if ($LASTEXITCODE -or $id -cnotmatch '^sha256:[a-f0-9]{64}\z') { throw '本体取得用のイメージ ID を確認できない' }
return $id
