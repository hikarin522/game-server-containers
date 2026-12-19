# 採用済みと同じ固定起動の構成で、検証済みの本体から次の候補を作る。
[CmdletBinding(DefaultParameterSetName = 'Observed')]
param(
  [Parameter(Mandatory)]$Image,
  [Parameter(Mandatory, ParameterSetName = 'Observed')][object[]]$ExpectedVersions,
  [Parameter(Mandatory, ParameterSetName = 'Initial')][switch]$UseAcquiredVersions,
  [Parameter(Mandatory)][string]$OutputDirectory
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$gameId = $Image.gameId
$imageId = $Image.imageId
$identity = "$gameId/$imageId"
$recipe = $Image.startupCache.fixedImageBuild
if (-not $recipe -or -not $Image.directEntrypoint) { throw "固定イメージの自動 build レシピが無い: $identity" }
if ($gameId -cnotmatch '^[a-z0-9-]+\z' -or $imageId -cnotmatch '^[a-z0-9-]+\z' -or
    $Image.arch -cnotin @('arm64', 'x86_64') -or $Image.runtimeOs -cne 'linux' -or
    ($Image.startupCache.kind -cne 'steam' -and $Image.source -cnotmatch '^[a-z0-9][a-z0-9./_-]*:[0-9][a-z0-9._-]*\z')) {
  throw "固定イメージの OS / arch / 取得元がレシピと一致しない: $identity"
}
$architecture = if ($Image.arch -ceq 'arm64') { 'arm64' } else { 'amd64' }
$variants = @('')
if ($Image.startupCache.kind -ceq 'installer') { $variants = @($Image.startupCache.variantCommands.Keys | Sort-Object) }
if (-not $variants.Count -or ($recipe.protonLauncher -and $variants.Count -ne 1)) {
  throw "全 variant の検知版が必要: $identity"
}
$usesInstaller = $Image.startupCache.kind -ceq 'installer'
if ($UseAcquiredVersions -and $usesInstaller) {
  . (Join-Path $PSScriptRoot 'get-java-release-versions.ps1')
  $ExpectedVersions = @(Get-MinecraftVersionPair $Image)
}
$verifyObservedVersions = -not $UseAcquiredVersions -or $usesInstaller
if ($verifyObservedVersions) {
  if ($ExpectedVersions.Count -ne $variants.Count) { throw "全 variant の検知版が必要: $identity" }
  foreach ($variant in $variants) {
    $observed = @($ExpectedVersions | Where-Object { ($_.variantId ?? '') -ceq $variant })
    if ($observed.Count -ne 1 -or -not $observed[0].sourceVersion) { throw "検知版が一意でない: $identity/$variant" }
  }
  if ($usesInstaller) {
    $gameVersion = $ExpectedVersions[0].gameVersion
    if ($gameVersion -cnotmatch '^[A-Za-z0-9._-]+\z' -or
        @($ExpectedVersions | Where-Object { $_.gameVersion -cne $gameVersion }).Count -or
        ($Image.requestedVersion -cne 'LATEST' -and $gameVersion -cne $Image.requestedVersion)) {
      throw "Vanilla と Paper の観測結果は同じ対象版が必要: $identity"
    }
  }
}

$output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
if (Test-Path -LiteralPath $output) { throw '固定候補の出力先は未作成ディレクトリが必要' }
[void][IO.Directory]::CreateDirectory($output)
$tagSuffix = [Guid]::NewGuid().ToString('N')
$platform = "linux/$architecture"
$artifactDirectories = [Collections.Generic.List[string]]::new()
$artifacts = @{}
$localTags = [Collections.Generic.List[string]]::new()
$completed = $false

function Invoke-FixedDocker([string[]]$Arguments) {
  $lines = & docker @Arguments
  if ($LASTEXITCODE -ne 0) { throw "固定候補の docker $($Arguments[0]) が失敗: $identity" }
  return $lines
}

try {
  $acquisitionTag = "game-server-download:build-$tagSuffix"
  $rootTag = "game-server-rootfs:fixed-$tagSuffix"
  $reference = "local-game-server/${gameId}:$tagSuffix"
  $evidence = 'chiseled-root'
  $launcher = $recipe.protonLauncher
  if ($launcher) {
    if ($launcher -cnotmatch '^[a-z0-9-]+\z' -or $imageId -cne 'ge-proton' -or $platform -cne 'linux/amd64') {
      throw "WineHQ Wine 11.0 のビルド設定が不正: $identity"
    }
    $rootTag = "game-server-rootfs:$launcher-$tagSuffix"
    $reference = "local-$launcher-game:candidate-$tagSuffix"
    $evidence = "$launcher-root"
    $xvfbTag = "local-$launcher-xvfb:candidate-$tagSuffix"
    $protonTag = "local-$launcher-proton:candidate-$tagSuffix"
    foreach ($tag in @($acquisitionTag, $xvfbTag, $protonTag, $rootTag, $reference)) {
      & docker image inspect $tag 2>$null | Out-Null
      if ($LASTEXITCODE -eq 0) { throw "候補のローカルタグが既に存在する: $tag" }
    }
  }
  $localTags.Add($acquisitionTag)
  $acquisitionId = & "$PSScriptRoot/build-acquisition-image.ps1" -Image $Image -Tag $acquisitionTag -Platform $platform
  foreach ($variant in $variants) {
    $artifactDirectory = Join-Path $output $(if ($variant) { "body-$variant" } else { 'body' })
    $observed = $ExpectedVersions | Where-Object { ($_.variantId ?? '') -ceq $variant }
    $acquisition = @{ Image = $Image; AcquisitionImageId = $acquisitionId; VariantId = $variant; OutputDirectory = $artifactDirectory }
    if ($verifyObservedVersions) {
      $acquisition.ObservedVersion = $observed
    }
    & (Join-Path $PSScriptRoot 'acquire-image-body.ps1') @acquisition | Out-Host
    $name = if ($variant) { "startup-cache-$imageId-$variant.json" } else { "startup-cache-$imageId.json" }
    $artifact = Get-Content -LiteralPath (Join-Path $artifactDirectory $name) -Raw | ConvertFrom-Json -AsHashtable
    if ($artifact.acquisitionImageId -cne $acquisitionId -or $artifact.acquisitionRecipeSha256 -cne $Image.startupCache.acquisitionRecipeSha256) {
      throw "本体取得用のイメージ ID またはレシピが一致しない: $identity"
    }
    if (($artifact.variantId ?? '') -cne $variant -or -not $artifact.sourceVersion -or
        ($verifyObservedVersions -and $artifact.sourceVersion -cne $observed.sourceVersion) -or
        $artifact.sha256 -cnotmatch '^[a-f0-9]{64}\z') {
      throw "検知版と取得した本体版が一致しない: $identity/$variant"
    }
    $artifactDirectories.Add($artifactDirectory)
    $artifacts[$variant] = $artifact
  }

  $gameDirectory = Join-Path $root "games/$gameId"
  if ($launcher) {
    $artifact = $artifacts['']
    if ($artifact.gameId -cne $gameId -or $artifact.imageId -cne $imageId -or $artifact.arch -cne $Image.arch -or
        $Image.startupCache.steamAppId -cnotmatch '^[0-9]+\z' -or $artifact.steamAppId -cne $Image.startupCache.steamAppId -or
        $artifact.steamBuildId -cnotmatch '^[0-9]+\z' -or $artifact.sourceVersion -cne "steam:public:$($artifact.steamBuildId)" -or
        $artifact.imageDigest -cne $acquisitionId -or
        -not (Test-Path -LiteralPath (Join-Path $artifactDirectories[0] 'startup-cache.tar.gz') -PathType Leaf)) {
      throw "WineHQ Wine 11.0 の本体・版・取得元が一致しない: $identity"
    }
    $helperTags = @{ 'xvfb-source' = $xvfbTag; 'proton-source' = $protonTag }
    $services = @($recipe.helperServices.Values | Sort-Object -Unique)
    # Compose の依存関係・Dockerfile・引数をそのまま使い、候補専用のローカルタグだけを書き出す。
    $bake = @('buildx', 'bake', '--file', 'compose.yaml', '--provenance=false')
    foreach ($path in $recipe.helperInputPaths) { $bake += @('--allow', "fs.read=$(Join-Path $root $path)") }
    foreach ($entry in $helperTags.GetEnumerator()) {
      $service = $recipe.helperServices[$entry.Key]
      $localTags.Add($entry.Value)
      $bake += @('--set', "$service.tags=$($entry.Value)")
    }
    foreach ($service in $services) { $bake += @('--set', "$service.output=type=docker") }
    Push-Location -LiteralPath $gameDirectory
    try { Invoke-FixedDocker ($bake + $services) | Out-Host } finally { Pop-Location }
  }
  $localTags.Add($rootTag)
  & (Join-Path $PSScriptRoot 'build-chiseled-root.ps1') -Architecture $architecture -Slices $recipe.chiselSlices `
    -Tag $rootTag -EvidenceDirectory (Join-Path $output $evidence) | Out-Host

  $build = @('build', '--platform', $platform, '--provenance=false', '--build-context', "chiseled-root=docker-image://$rootTag")
  if ($launcher) {
    $build += @('--build-context', "xvfb-source=docker-image://$xvfbTag", '--build-context', "proton-source=docker-image://$protonTag")
  }
  if ($Image.startupCache.kind -ceq 'official-zip') {
    $build += @('--build-context', "minecraft-tools=docker-image://$acquisitionTag")
  }
  if ($recipe.buildWrapper) {
    $wrapper = "game-server-input/${gameId}:$tagSuffix"
    $localTags.Add($wrapper)
    $payload = Join-Path $output 'java-wrapper'
    [void][IO.Directory]::CreateDirectory($payload)
    foreach ($variant in $variants) {
      $destination = Join-Path $payload "payload/$variant"
      [void][IO.Directory]::CreateDirectory($destination)
      $body = Join-Path $output "body-$variant"
      Copy-Item -LiteralPath (Join-Path $body 'startup-cache.tar.gz') -Destination (Join-Path $destination 'body.tar.gz')
      Copy-Item -LiteralPath (Join-Path $body "startup-cache-$imageId-$variant.json") -Destination (Join-Path $destination 'manifest.json')
      [IO.File]::WriteAllText((Join-Path $destination 'body.sha256'), "$($artifacts[$variant].sha256)  body.tar.gz" + [char]10)
    }
    [IO.File]::WriteAllText((Join-Path $payload 'Dockerfile'), "FROM $acquisitionTag" + [char]10 + "COPY payload/ /opt/game-engine/payload/" + [char]10)
    Invoke-FixedDocker @('build', '--network', 'none', '--platform', $platform, '--provenance=false', '--tag', $wrapper, $payload) | Out-Host
    $build += @('--build-context', "game-source=docker-image://$wrapper")
  }
  if ($recipe.dockerfile -cnotmatch '^(?:[a-z0-9-]+/)*Dockerfile(?:\.[a-z0-9-]+)?\z') {
    throw "固定候補の Dockerfile が不正: $identity"
  }
  $dockerfile = Join-Path $gameDirectory $recipe.dockerfile
  $gameTarget = if ($recipe.target) { @('--target', $recipe.target) } else { @() }
  foreach ($context in $recipe.contexts.GetEnumerator()) {
    if ($context.Key -cnotmatch '^[a-z0-9-]+\z') { throw "固定候補の context 名が不正: $identity" }
    $value = switch -CaseSensitive ($context.Value) {
      'artifact' { if (-not $artifacts['']) { throw "本体は単一の variant が必要: $identity" }; $artifactDirectories[0] }
      default { throw "固定候補の context 取得元が不正: $identity" }
    }
    $build += @('--build-context', "$($context.Key)=$value")
  }
  foreach ($argument in $recipe.arguments.GetEnumerator()) {
    if ($argument.Key -cnotmatch '^[A-Z0-9_]+\z') { throw "固定候補の build 引数名が不正: $identity" }
    $value = switch -CaseSensitive ($argument.Value) {
      'artifact.gameVersion' {
        if ($artifacts[''].gameVersion -cnotmatch '^[0-9]+(?:\.[0-9]+)+\z') { throw "取得した版の形式が不正: $identity" }
        $artifacts[''].gameVersion
      }
      'artifact.steamBuildId' {
        if ($artifacts[''].steamBuildId -cnotmatch '^[0-9]+\z') { throw "取得した Steam buildId の形式が不正: $identity" }
        $artifacts[''].steamBuildId
      }
      'artifact.sha256' {
        if (-not $artifacts['']) { throw "本体は単一の variant が必要: $identity" }
        $artifacts[''].sha256
      }
      default {
        if ($argument.Value -cnotmatch '^[a-z0-9][a-z0-9._-]*\z') { throw "固定候補の build 引数が不正: $identity" }
        $argument.Value
      }
    }
    $build += @('--build-arg', "$($argument.Key)=$value")
  }
  $localTags.Add($reference)
  Invoke-FixedDocker ($build + $gameTarget + @('--tag', $reference, '--file', $dockerfile, $root)) | Out-Host
  $builtPlatform = @((Invoke-FixedDocker @('image', 'inspect', '--platform', $platform, $reference)) | ConvertFrom-Json)[0]
  $built = @((Invoke-FixedDocker @('image', 'inspect', $reference)) | ConvertFrom-Json)[0]
  if ($built.Id -cnotmatch '^sha256:[a-f0-9]{64}\z' -or "$($builtPlatform.Os)/$($builtPlatform.Architecture)" -cne $platform -or
      $builtPlatform.Config.Labels.'io.github.hikarin522.game-server-containers.direct-entrypoint' -cne '1') {
    throw '固定候補の local image ID / OS / arch / 起動モードが不正'
  }
  if ($launcher -and ($builtPlatform.Config.User -cne '1000:1000' -or
      ($builtPlatform.Config.Entrypoint -join ',') -cne "/usr/bin/tini,--,/usr/local/bin/$launcher-launch" -or
      $builtPlatform.Config.Labels.'io.github.hikarin522.game-server-containers.source-version' -cne $artifact.sourceVersion)) {
    throw "WineHQ Wine 11.0 候補の起動設定または Steam build の証跡が一致しない: $identity"
  }
  $release = @{ fixedImageReference = $reference; fixedImageId = $built.Id }
  & "$PSScriptRoot/verify-image-files.ps1" -ImageId $built.Id -Platform $platform -ImagePath $recipe.verifyFile.imagePath -Artifacts $artifacts.Values

  $release.artifactDirectories = $artifactDirectories.ToArray()
  $release.gameId = $gameId
  $release.imageId = $imageId
  $json = ($release | ConvertTo-Json -Depth 8).Replace("`r`n", "`n") + "`n"
  [IO.File]::WriteAllText((Join-Path $output 'release-build.json'), $json, [Text.UTF8Encoding]::new($false))
  $completed = $true
}
finally {
  foreach ($tag in $localTags) {
    if ($completed -and $tag -ceq $release.fixedImageReference) { continue }
    # この起動で生成した一意のタグだけを解放する。
    & docker image rm --no-prune $tag 2>$null | Out-Null
  }
}
