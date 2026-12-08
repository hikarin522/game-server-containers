function Get-PublicImageRecipes {
    $directory = Join-Path $PSScriptRoot '../recipes'
    foreach ($file in Get-ChildItem -LiteralPath $directory -Filter '*.json' -File | Sort-Object Name) {
        $recipe = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable
        if ($recipe.gameId -cne $file.BaseName -or $recipe.gameId -cnotmatch '^[a-z0-9-]+\z' -or
            $recipe.runtimeOs -cne 'linux' -or $recipe.arch -cnotin @('arm64','x86_64')) {
            throw "ゲームレシピの ID または platform が不正: $($file.Name)"
        }
        foreach ($image in $recipe.images) {
            if ($image.imageId -cnotmatch '^[a-z0-9-]+\z' -or $image.source -cnotmatch '^[a-z0-9./:_-]+@sha256:[a-f0-9]{64}\z') {
                throw "イメージ ID または取得元 digest が不正: $($file.Name)"
            }
            @{
                gameId = $recipe.gameId; imageId = $image.imageId; arch = $recipe.arch
                runtimeOs = $recipe.runtimeOs; directEntrypoint = $recipe.directEntrypoint
                requestedVersion = $image.requestedVersion; source = $image.source; startupCache = $recipe.startupCache
            }
        }
    }
}
