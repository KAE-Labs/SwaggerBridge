. (Join-Path $PSScriptRoot "inline.ps1")
function Invoke-Build {
    param([string] $Subcommand, [string] $RepoRoot, [string[]] $Rest)
    switch ($Subcommand) {
        "generic" { Build-Generic -RepoRoot $RepoRoot }
        "oauth"   { throw "Not yet implemented ΓÇö see Phase 12" }
        "all"     { Build-Generic -RepoRoot $RepoRoot }   # OAuth iteration added in Phase 12
        default   { throw "Usage: forge.ps1 build [generic|oauth|all]" }
    }
}
function Build-Generic {
    param([string] $RepoRoot)
    $connectorDir = Join-Path $RepoRoot "connectors/SwaggerBridgeGeneric"
    if (-not (Test-Path $connectorDir)) {
        throw "Generic connector dir not found: $connectorDir"
    }
    $sha = Get-CommitSha -RepoRoot $RepoRoot
    Invoke-Inline `
        -ConnectorDir     $connectorDir `
        -OutputName       "SwaggerBridgeGeneric" `
        -SharedParserDir  (Join-Path $RepoRoot "shared/parser") `
        -SharedHelpersDir (Join-Path $RepoRoot "shared/connector-helpers") `
        -CommitSha        $sha
    # Build the .mez via the connector's .proj
    $proj = Join-Path $connectorDir "SwaggerBridgeGeneric.proj"
    $msbuild = Get-MSBuild
    & $msbuild $proj /v:minimal /nologo
    if ($LASTEXITCODE -ne 0) { throw "MSBuild failed with exit code $LASTEXITCODE" }
    # Copy to dist/
    $outBin = Join-Path $connectorDir "bin/AnyCPU/Debug/SwaggerBridgeGeneric.mez"
    $dist   = Join-Path $RepoRoot "dist"
    New-Item -ItemType Directory -Force -Path $dist | Out-Null
    Copy-Item $outBin -Destination (Join-Path $dist "SwaggerBridgeGeneric.mez") -Force
    Write-Output ("Built -> " + (Join-Path $dist "SwaggerBridgeGeneric.mez"))
}
function Get-CommitSha {
    param([string] $RepoRoot)
    $sha = & git -C $RepoRoot rev-parse --short HEAD 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $sha) { return "uncommitted" }
    return $sha.Trim()
}
function Get-MSBuild {
    # PQ SDK installs MSBuild via VS Build Tools / VS; try common locations
    $candidates = @(
        "$env:ProgramFiles\Microsoft Visual Studio\2022\Community\MSBuild\Current\Bin\MSBuild.exe",
        "$env:ProgramFiles\Microsoft Visual Studio\2022\Professional\MSBuild\Current\Bin\MSBuild.exe",
        "$env:ProgramFiles\Microsoft Visual Studio\2022\Enterprise\MSBuild\Current\Bin\MSBuild.exe",
        "${env:ProgramFiles(x86)}\Microsoft Visual Studio\2019\BuildTools\MSBuild\Current\Bin\MSBuild.exe"
    )
    foreach ($c in $candidates) { if (Test-Path $c) { return $c } }
    $cmd = Get-Command msbuild.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    throw "MSBuild.exe not found. Install Visual Studio (Community) or VS Build Tools 2019/2022."
}