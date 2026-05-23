. (Join-Path $PSScriptRoot "inline.ps1")
function Invoke-Build {
    param([string] $Subcommand, [string] $RepoRoot, [string[]] $Rest)
    switch ($Subcommand) {
        "generic" { Build-Generic -RepoRoot $RepoRoot }
        "oauth"   { throw "Not yet implemented — see Phase 12" }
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
    # Build the .mez — try MSBuild first, fall back to pure-PowerShell zip
    $dist = Join-Path $RepoRoot "dist"
    $mez  = Join-Path $dist "SwaggerBridgeGeneric.mez"
    $msbuild = Get-MSBuild -ErrorAction SilentlyContinue
    if ($msbuild) {
        $proj = Join-Path $connectorDir "SwaggerBridgeGeneric.proj"
        & $msbuild $proj /v:minimal /nologo
        if ($LASTEXITCODE -ne 0) { throw "MSBuild failed with exit code $LASTEXITCODE" }
        $outBin = Join-Path $connectorDir "bin/AnyCPU/Debug/SwaggerBridgeGeneric.mez"
        New-Item -ItemType Directory -Force -Path $dist | Out-Null
        Copy-Item $outBin -Destination $mez -Force
    } else {
        Write-Warning "MSBuild not found — using PowerShell zip fallback (sufficient for dev/CI)."
        Invoke-ZipMez -ConnectorDir $connectorDir -OutputMez $mez
    }
    Write-Output ("Built -> $mez")
}
function Invoke-ZipMez {
    param([string] $ConnectorDir, [string] $OutputMez)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $stagingDir = Join-Path $ConnectorDir "obj\MEZ"
    if (Test-Path $stagingDir) { Remove-Item $stagingDir -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $stagingDir | Out-Null
    # MezContent items from the .proj: SwaggerBridgeGeneric.pq + resources.resx + icons/*.png
    $sources = @(
        (Join-Path $ConnectorDir "SwaggerBridgeGeneric.pq"),
        (Join-Path $ConnectorDir "resources.resx")
    )
    foreach ($src in $sources) {
        if (-not (Test-Path $src)) { throw "MEZ source not found: $src" }
        Copy-Item $src -Destination $stagingDir -Force
    }
    # Icons go in an icons/ subfolder so Extension.Contents("icons/SwaggerBridge16.png") resolves
    $iconsSrc = Join-Path $ConnectorDir "icons"
    if (Test-Path $iconsSrc) {
        $iconsStaging = Join-Path $stagingDir "icons"
        New-Item -ItemType Directory -Force -Path $iconsStaging | Out-Null
        Get-ChildItem -Path $iconsSrc -Filter "*.png" -File | ForEach-Object {
            Copy-Item $_.FullName -Destination $iconsStaging -Force
        }
    }
    $outDir = Split-Path $OutputMez
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
    if (Test-Path $OutputMez) { Remove-Item $OutputMez -Force }
    [System.IO.Compression.ZipFile]::CreateFromDirectory($stagingDir, $OutputMez)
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
    return $null
}