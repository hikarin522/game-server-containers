param([string]$Executable)
$ErrorActionPreference = 'Stop'
$project = Join-Path $PSScriptRoot '../UpdateProbe'
$prefix = @()
if (!$Executable) {
    dotnet build $project -c Release --nologo
    if ($LASTEXITCODE) { throw 'UpdateProbe build failed' }
    $Executable = 'dotnet'
    $prefix = @(Join-Path $project 'bin/Release/net11.0/UpdateProbe.dll')
}

$metadata = [IO.Path]::GetTempFileName()
function Test-Probe([string]$Body, [string]$Recipe, [string]$Version, [string]$Expected) {
    [IO.File]::WriteAllText($metadata, $Body)
    $processInfo = [Diagnostics.ProcessStartInfo]::new($Executable)
    $processInfo.UseShellExecute = $false
    $processInfo.RedirectStandardOutput = $true
    $processInfo.RedirectStandardError = $true
    foreach ($argValue in @($prefix) + @($metadata, $Recipe, $Version)) { $processInfo.ArgumentList.Add($argValue) }
    $process = [Diagnostics.Process]::Start($processInfo)
    try {
        $output = $process.StandardOutput.ReadToEndAsync()
        $errorText = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        if ($Expected) {
            if ($process.ExitCode -ne 0 -or $output.Result.TrimEnd() -cne $Expected) {
                throw "Unexpected probe output: $($output.Result) $($errorText.Result)"
            }
        } elseif ($process.ExitCode -eq 0 -or $output.Result.Length -ne 0 -or !$errorText.Result) {
            throw 'Invalid metadata must fail with an error and no observation'
        }
    } finally { $process.Dispose() }
}
try {
    $steam = '"123" { "depots" { "branches" { "public" { "buildid" "000123" } } } }'
    $steamRecipe = '{"kind":"steam-public","appId":"123","branch":"public"}'
    Test-Probe $steam $steamRecipe 'LATEST' '{"sourceVersion":"steam:public:000123","gameVersion":"","steamBuildId":"000123","downloadUrl":"","buildId":""}'
    Test-Probe ($steam.Replace('000123','0')) $steamRecipe 'LATEST' ''
    Test-Probe $steam ($steamRecipe.Replace('"123"','"12a"')) 'LATEST' ''

    $paper = '{"channel":"STABLE","id":132,"downloads":{"server:default":{"url":"https://example.org/paper-1.21-132.jar"}}}'
    $paperRecipe = '{"kind":"paper-build","channel":"STABLE"}'
    Test-Probe "[$paper]" $paperRecipe '1.21' '{"sourceVersion":"paper:1.21:132","gameVersion":"1.21","steamBuildId":"","downloadUrl":"https://example.org/paper-1.21-132.jar","buildId":"132"}'
    Test-Probe "[$paper,$paper]" $paperRecipe '1.21' ''
    Test-Probe "[$($paper.Replace('132','0'))]" $paperRecipe '1.21' ''

    $minecraft = '{"latest":{"release":"1.21"},"versions":[{"id":"1.21","type":"release","url":"https://example.org/manifest.json"}]}'
    Test-Probe $minecraft '{"kind":"minecraft-release"}' 'LATEST' '{"sourceVersion":"vanilla:1.21","gameVersion":"1.21","steamBuildId":"","downloadUrl":"https://example.org/manifest.json","buildId":""}'
    $official = '{"result":{"links":[{"downloadType":"linux","downloadUrl":"https://example.org/server-1.2.zip"}]}}'
    Test-Probe $official '{"kind":"official-links","linkType":"linux","urlPattern":"server-([0-9.]+)[.]zip$"}' 'LATEST' '{"sourceVersion":"official-zip:1.2","gameVersion":"1.2","steamBuildId":"","downloadUrl":"https://example.org/server-1.2.zip","buildId":""}'
    Test-Probe $minecraft '{"KIND":"minecraft-release"}' 'LATEST' ''
    Test-Probe $minecraft '{' 'LATEST' ''
    Write-Output 'UpdateProbe CLI contract passed.'
} finally { [IO.File]::Delete($metadata) }
