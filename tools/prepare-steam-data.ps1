# Compose で指定したディレクトリを用意し、初回のみ設定ファイルを作る。
[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$SettingsFile,
    [switch]$RequirePassword,
    [Parameter(ValueFromRemainingArguments)]
    [string[]]$Directories
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$dataRoot = '/data'

function Get-Password([string]$Variable, [int]$Minimum, [int]$Maximum) {
    $value = [string][Environment]::GetEnvironmentVariable($Variable)
    if ($value.Length -lt $Minimum -or $value.Length -gt $Maximum -or $value -cmatch '[^a-zA-Z0-9_-]') {
        throw "$Variable は半角英数字、_、- の $Minimum〜$Maximum 文字で指定してください"
    }
    return $value
}

function Initialize-Directory([string]$Directory) {
    if ([IO.Path]::IsPathRooted($Directory)) { throw 'データディレクトリからの相対パスを指定してください' }
    $current = $dataRoot
    foreach ($part in $Directory.Split('/', [StringSplitOptions]::RemoveEmptyEntries)) {
        if ($part -eq '.') { continue }
        if ($part -eq '..') { throw 'データディレクトリの外は指定できません' }
        $current = [IO.Path]::Combine($current, $part)
        if ($null -ne [IO.DirectoryInfo]::new($current).LinkTarget) {
            throw "ディレクトリにシンボリックリンクは指定できません: $current"
        }
        [void][IO.Directory]::CreateDirectory($current)
        chown --no-dereference 1000:1000 -- $current
    }
}

foreach ($directory in $Directories) {
    Initialize-Directory $directory
}
if ($SettingsFile) {
    $parent = [IO.Path]::GetDirectoryName($SettingsFile)
    Initialize-Directory $parent
    $path = [IO.Path]::GetFullPath($SettingsFile, $dataRoot)
    if (-not $path.StartsWith('/data/', [StringComparison]::Ordinal)) {
        throw '設定ファイルはデータディレクトリ内に指定してください'
    }
}
$createSettings = $SettingsFile -and -not [IO.File]::Exists($path)
if (-not $createSettings -and -not $RequirePassword) { return }
$minimum = if ($RequirePassword) { 5 } else { 0 }
$password = Get-Password SERVER_PASSWORD $minimum 32
if (-not $createSettings) { return }

if ($null -eq $env:SETTINGS_TEMPLATE) { throw 'SETTINGS_TEMPLATE が指定されていません' }
$contents = $env:SETTINGS_TEMPLATE.Replace('{password}', $password)
if ($contents.Contains('{adminPassword}')) {
    $admin = if ($env:ADMIN_PASSWORD) {
        Get-Password ADMIN_PASSWORD 16 64
    } else {
        [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(16)).ToLowerInvariant()
    }
    $contents = $contents.Replace('{adminPassword}', $admin)
}

# 同じディレクトリに 0600 で作り、書き終えたファイルだけを公開する。
$tempPath = [IO.Path]::Combine([IO.Path]::GetDirectoryName($path), [IO.Path]::GetRandomFileName())
$options = [IO.FileStreamOptions]::new()
$options.Mode = [IO.FileMode]::CreateNew
$options.Access = [IO.FileAccess]::Write
$options.UnixCreateMode = [IO.UnixFileMode]'UserRead, UserWrite'
$stream = [IO.File]::Open($tempPath, $options)
try {
    try {
        $stream.Write([Text.Encoding]::UTF8.GetBytes($contents))
    } finally {
        $stream.Dispose()
    }
    chown --no-dereference 1000:1000 -- $tempPath
    try {
        [IO.File]::Move($tempPath, $path)
    } catch [IO.IOException] {
        if (-not [IO.File]::Exists($path)) { throw }
    }
} finally {
    [IO.File]::Delete($tempPath)
}
