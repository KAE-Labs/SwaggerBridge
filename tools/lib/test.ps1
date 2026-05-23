function Invoke-Test {
    param([string] $Subcommand, [string] $RepoRoot, [string[]] $Rest)
    switch ($Subcommand) {
        "parser"      { Test-Parser -RepoRoot $RepoRoot }
        "integration" { throw "Not yet implemented — see Phase 14" }
        "all"         { Test-Parser -RepoRoot $RepoRoot }
        default       { throw "Usage: forge.ps1 test [parser|integration|all]" }
    }
}

function Test-Parser {
    param([string] $RepoRoot)

    $pqtest = Get-PQTest
    $extension = Join-Path $RepoRoot "dist/SwaggerBridgeGeneric.mez"
    if (-not (Test-Path $extension)) {
        throw "$extension not found. Run './tools/forge.ps1 build generic' first."
    }

    $testDir = Join-Path $RepoRoot "tests/parser"
    $assertionsFile = Join-Path $testDir "_assertions.pq"
    $queryFiles = Get-ChildItem -Path $testDir -Filter "*.query.pq" -File |
                  Where-Object { $_.Name -ne "_assertions.pq" }

    # Extract inline assertion block from _assertions.pq (between sentinel comments)
    $assertionsBlock = Get-AssertionsBlock -AssertionsFile $assertionsFile

    $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "swaggerbridge-pqtest-$(Get-Random)"
    New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null

    $failures = 0
    try {
        foreach ($qf in $queryFiles) {
            Write-Output ("--- " + $qf.Name)
            # Substitute // @import-assertions sentinel with the inline assertion bindings
            $queryContent = Get-Content -Raw -Path $qf.FullName
            $composed = $queryContent -replace '// @import-assertions', $assertionsBlock
            $tmpQuery = Join-Path $tmpDir $qf.Name
            [System.IO.File]::WriteAllText($tmpQuery, $composed, [System.Text.UTF8Encoding]::new($false))

            & $pqtest run-test -e $extension -q $tmpQuery
            if ($LASTEXITCODE -ne 0) {
                Write-Warning ("FAIL: " + $qf.Name)
                $failures++
            }
        }
    } finally {
        Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    if ($failures -gt 0) {
        Write-Error ("$failures test file(s) failed.")
        exit 1
    }
    Write-Output ("All " + $queryFiles.Count + " test file(s) passed.")
}

function Get-AssertionsBlock {
    param([string] $AssertionsFile)
    if (-not (Test-Path $AssertionsFile)) { return "" }
    $raw = Get-Content -Raw -Path $AssertionsFile
    $m = [regex]::Match($raw, '(?s)// --- BEGIN ASSERTIONS ---\r?\n(.+?)// --- END ASSERTIONS ---')
    if (-not $m.Success) {
        throw "_assertions.pq is missing '// --- BEGIN ASSERTIONS ---' / '// --- END ASSERTIONS ---' markers"
    }
    return $m.Groups[1].Value
}

function Get-PQTest {
    if ($env:PQTEST_EXE -and (Test-Path $env:PQTEST_EXE)) { return $env:PQTEST_EXE }
    $found = Get-ChildItem -Path "$env:USERPROFILE\.vscode\extensions" -Filter "PQTest.exe" -Recurse -ErrorAction SilentlyContinue |
             Select-Object -First 1 -ExpandProperty FullName
    if (-not $found) {
        throw "PQTest.exe not found. Install the 'Power Query SDK' VS Code extension, or set `$env:PQTEST_EXE."
    }
    return $found
}