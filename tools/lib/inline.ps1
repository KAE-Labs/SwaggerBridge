<#
.SYNOPSIS
  Inline shared parser + connector-helper sources into a connector's src/ to produce a single .pq.
.PARAMETER ConnectorDir
  Absolute path to the connector directory (contains src/ and the output .pq).
.PARAMETER OutputName
  Basename of the output file (e.g. "SwaggerBridgeGeneric") ΓÇö written next to src/.
.PARAMETER SharedParserDir
  Absolute path to shared/parser/ ΓÇö contents replace the `// region: shared-parser` marker.
.PARAMETER SharedHelpersDir
  Absolute path to shared/connector-helpers/ ΓÇö contents replace the `// region: shared-helpers` marker.
.PARAMETER CommitSha
  Short SHA recorded in the banner. Pass "uncommitted" when no commit exists.
#>
function Invoke-Inline {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $ConnectorDir,
        [Parameter(Mandatory)] [string] $OutputName,
        [Parameter(Mandatory)] [string] $SharedParserDir,
        [Parameter(Mandatory)] [string] $SharedHelpersDir,
        [Parameter(Mandatory)] [string] $CommitSha
    )
    $srcDir = Join-Path $ConnectorDir "src"
    if (-not (Test-Path $srcDir)) { throw "src/ not found at $srcDir" }
    # 1. Concatenate connector src/*.pq in lexical order
    $srcFiles = Get-ChildItem -Path $srcDir -Filter "*.pq" -File | Sort-Object Name
    if ($srcFiles.Count -eq 0) { throw "No .pq files found in $srcDir" }
    $assembled = ($srcFiles | ForEach-Object { Get-Content -Raw -Path $_.FullName }) -join "`r`n`r`n"
    # 2. Build the shared-helpers block (lexical order, strip section headers)
    $helpersBlock = Build-Block -Dir $SharedHelpersDir
    # 3. Build the shared-parser block
    $parserBlock = Build-Block -Dir $SharedParserDir
    # 4. Substitute region markers
    if ($assembled -notmatch '// region: shared-helpers') {
        throw "Connector src/ is missing '// region: shared-helpers' marker"
    }
    if ($assembled -notmatch '// region: shared-parser') {
        throw "Connector src/ is missing '// region: shared-parser' marker"
    }
    $assembled = $assembled -replace '// region: shared-helpers', $helpersBlock
    $assembled = $assembled -replace '// region: shared-parser',  $parserBlock
    # 5. Banner (no timestamp; commit SHA only)
    $banner = "// GENERATED from $CommitSha ΓÇö sources: shared/parser, shared/connector-helpers, connectors/$OutputName/src`r`n// DO NOT EDIT BY HAND. Regenerate with: ./tools/forge.ps1 build`r`n`r`n"
    $outPath = Join-Path $ConnectorDir ($OutputName + ".pq")
    [System.IO.File]::WriteAllText($outPath, ($banner + $assembled), [System.Text.UTF8Encoding]::new($false))
    Write-Output ("Inlined -> " + $outPath)
    return $outPath
}
function Build-Block {
    param([string] $Dir)
    if (-not (Test-Path $Dir)) { return "" }
    $files = Get-ChildItem -Path $Dir -Filter "*.pq" -File | Sort-Object Name
    $parts = foreach ($f in $files) {
        $text = Get-Content -Raw -Path $f.FullName
        # Strip leading "section <name>;" line (only one section declaration is allowed per .pq)
        $text = $text -replace '(?m)^\s*section\s+[^;]+;\s*\r?\n', ''
        # Tag the block with its origin for debugging
        ("// ----- inlined: " + (Split-Path -Leaf $f.FullName) + " -----`r`n" + $text)
    }
    return ($parts -join "`r`n`r`n")
}