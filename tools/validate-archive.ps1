# 書き込みを行わず gzip/tar を順に検査し、同梱した公式 manifest から取得版を特定する。
function Get-VerifiedBodyVersion($Recipe, $Manifest, [string]$Archive) {
    if ($Manifest.unpackedBytes -le 0 -or $Manifest.unpackedBytes -gt 50GB -or
        $Manifest.entryCount -le 0 -or $Manifest.entryCount -gt 500000) {
        throw '本体の容量またはファイル数が範囲外'
    }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $rootSeen = $false
    $required = $Manifest.requiredFile
    $verifyFile = $Recipe.fixedImageBuild.verifyFile.archivePath.Replace('{requiredFile}', $required).Replace('{variant}', [string]$Manifest.variantId)
    $fileSha256 = $null
    $steamManifest = "steamapps/appmanifest_$($Recipe.steamAppId).acf"
    $bytes = 0L
    $metadata = $null
    $requiredFound = $false
    $steamVerified = $false
    $stream = [IO.File]::OpenRead($Archive)
    try {
        $zip = [IO.Compression.GZipStream]::new($stream, [IO.Compression.CompressionMode]::Decompress)
        $tar = [System.Formats.Tar.TarReader]::new($zip)
        while ($null -ne ($entry = $tar.GetNextEntry())) {
            $name = $entry.Name -creplace '^\./', ''
            $name = $name.TrimEnd('/')
            $directory = $entry.EntryType -eq 'Directory'
            if (($name -ceq '.' -or $name.Length -eq 0) -and $directory -and -not $rootSeen) { $rootSeen = $true; continue }
            if ($name -match '[\\:\x00-\x1f\x7f]' -or $name.Split('/') -ccontains '' -or $name.Split('/') -ccontains '.' -or
                $name.Split('/') -ccontains '..' -or -not $seen.Add($name) -or $entry.EntryType -notin @('V7RegularFile','RegularFile','Directory') -or
                $seen.Count -gt $Manifest.entryCount -or $entry.Length -gt $Manifest.unpackedBytes - $bytes) {
                throw '本体アーカイブに不正なパス・重複・リンク・容量超過がある'
            }
            if ($Recipe.allowedDataRoots) {
                $parts = $name.Split('/', 2)
                $allowed = $false
                foreach ($pattern in $Recipe.allowedDataRoots) {
                    if ($pattern.EndsWith('/') -ne ($parts.Length -gt 1 -or $directory)) { continue }
                    if ([IO.Enumeration.FileSystemName]::MatchesSimpleExpression($pattern.TrimEnd('/'), $parts[0], $false)) { $allowed = $true; break }
                }
                if (-not $allowed) { throw '本体に許可していないファイルがある' }
            }
            $bytes += $entry.Length
            if ($directory) { continue }
            if ($name -ceq $required) {
                $requiredFound = $entry.Length -gt 0 -and
                    ($Recipe.steamPlatform -cne 'linux' -or ($entry.Mode -band [IO.UnixFileMode]::UserExecute))
            }
            if ($name -ceq $verifyFile -and $entry.Length -gt 0) {
                $fileSha256 = [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($entry.DataStream))
            }
            if ($name -cne $steamManifest -and $name -cnotin $Recipe.versionMetadataFiles) { continue }
            if ($entry.Length -gt 1MB) { throw '取得版の metadata が大きすぎる' }
            $reader = [IO.StreamReader]::new($entry.DataStream,[Text.Encoding]::UTF8,$true,4096,$true)
            try { $content = $reader.ReadToEnd() } finally { $reader.Dispose() }
            if ($name -ceq $steamManifest) {
                $appId = [Regex]::Escape($Recipe.steamAppId)
                $buildId = [Regex]::Escape($Manifest.steamBuildId)
                $steamVerified = $content -match ('"appid"\s+"'+$appId+'"') -and $content -match ('"buildid"\s+"'+$buildId+'"')
            } else {
                $metadata = $content | ConvertFrom-Json -AsHashtable
                if ($metadata[$Recipe.versionMetadataProperty] -cne $Manifest.gameVersion) { throw 'JAR の Minecraft 版と manifest が一致しない' }
            }
        }
    } finally {
        if ($tar) { $tar.Dispose() }
        if ($zip) { $zip.Dispose() }
        $stream.Dispose()
    }
    if ($bytes -ne $Manifest.unpackedBytes -or $seen.Count -ne $Manifest.entryCount -or -not $requiredFound) { throw '本体の容量・件数・必須ファイルが一致しない' }
    if (-not $fileSha256) { throw "本体アーカイブに照合対象のファイルがないか空です: $verifyFile" }
    $Manifest.fileSha256 = $fileSha256
    $key = if ($Manifest.variantId) { $Manifest.variantId } else { 'default' }
    switch ($Recipe.updateProbes[$key].kind) {
        'steam-public' {
            if (-not $steamVerified -or $Manifest.steamBuildId -cnotmatch '^[0-9]+\z') { throw 'Steam の app ID または build ID が一致しない' }
            return "steam:$($Recipe.updateProbes[$key].branch):$($Manifest.steamBuildId)"
        }
        'minecraft-release' {
            if (-not $metadata) { throw 'Vanilla の metadata がない' }
            return "vanilla:$($Manifest.gameVersion)"
        }
        'paper-build' {
            if (-not $metadata -or [string]$metadata.build -cnotmatch '^[1-9][0-9]*\z') { throw 'Paper build が不正' }
            return "paper:$($Manifest.gameVersion):$($metadata.build)"
        }
        'official-links' {
            if ($Manifest.sourceUrl -cnotmatch $Recipe.downloadUrlPattern -or $Matches[1] -cne $Manifest.gameVersion -or
                $Manifest.sourceSha256 -cnotmatch '^[0-9a-f]{64}\z') { throw '公式 ZIP の取得版またはハッシュが不正' }
            return "official-zip:$($Manifest.gameVersion)"
        }
        default { throw '取得版の規則が不明' }
    }
}
