# ゲームは起動せず、ビルドしたイメージから各 variant の本体を読み出す。
param(
    [Parameter(Mandatory)][ValidatePattern('^sha256:[0-9a-f]{64}\z')][string]$ImageId,
    [Parameter(Mandatory)][string]$Platform,
    [Parameter(Mandatory)][string]$ImagePath,
    [Parameter(Mandatory)][object[]]$Artifacts
)
$ErrorActionPreference = 'Stop'
$container = docker create --platform $Platform --network none $ImageId
if ($LASTEXITCODE -ne 0 -or -not $container) { throw "照合用コンテナを作成できません: $ImageId" }
try {
    foreach ($artifact in $Artifacts) {
        $path = $ImagePath.Replace('{requiredFile}', [string]$artifact.requiredFile).Replace('{variant}', [string]$artifact.variantId)
        if ($path -cnotmatch '^/(?:[a-zA-Z0-9._-]+/)*[a-zA-Z0-9._-]+\z' -or $path.Split('/') -ccontains '..' -or
            $path.Split('/') -ccontains '.' -or $artifact.fileSha256 -cnotmatch '^[0-9a-f]{64}\z') {
            throw "本体ファイルの照合情報が不正です: $path"
        }
        $file = [IO.Path]::GetTempFileName()
        try {
            docker cp "${container}:$path" $file
            if ($LASTEXITCODE -ne 0) { throw "イメージから本体ファイルを読み出せません: $path" }
            $item = Get-Item -LiteralPath $file -Force
            if ($item.LinkType -or $item.PSIsContainer -or (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant() -cne $artifact.fileSha256) {
                throw "イメージ内の本体ファイルが取得版と一致しません: $path"
            }
        } finally {
            [IO.File]::Delete($file)
        }
    }
} finally {
    docker rm -v $container | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "照合用コンテナを削除できません: $container" }
}
