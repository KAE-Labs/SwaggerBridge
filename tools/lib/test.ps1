function Invoke-Test {
    param([string] $Subcommand, [string] $RepoRoot, [string[]] $Rest)
    switch ($Subcommand) {
        "parser"      { Test-Parser -RepoRoot $RepoRoot }
        "integration" { Test-Integration -RepoRoot $RepoRoot }
        "all"         { Test-Parser -RepoRoot $RepoRoot; Test-Integration -RepoRoot $RepoRoot }
        default       { throw "Usage: forge.ps1 test [parser|integration|all]" }
    }
}

# ---------------------------------------------------------------------------
# Shared JSON-inspection helper
# Runs pqtest for one query file, writes output to the host, and sets the
# caller-scope $script:lastQueryPassed variable to $true/$false.
#
# Why not return a bool? PowerShell functions collect ALL pipeline output
# (including Write-Output calls) into the return value array.  To avoid
# contaminating the boolean, we pass the result back via a script-scope
# variable instead.
#
# pqtest returns exit code 0 even when:
#   - The M expression has a parse / eval error  (outer Status != "Passed")
#   - A Fact assertion fails inside the harness  (inner Output row Result = "Failure ...")
#   - Facts.Summarize itself errored             (header Result is null)
# We detect all three cases by inspecting the JSON output.
# ---------------------------------------------------------------------------
function Invoke-PqtestQuery {
    param(
        [string] $PQTest,
        [string] $Extension,
        [string] $QueryFile
    )

    $rawOutput = & $PQTest run-test -e $Extension -q $QueryFile 2>&1
    # Write output lines to host so they appear in the console
    $rawOutput | ForEach-Object { Write-Host $_ }

    if ($LASTEXITCODE -ne 0) {
        $script:lastQueryPassed = $false
        return
    }

    $testFailed = $false
    try {
        $results = $rawOutput | ConvertFrom-Json
        foreach ($r in $results) {
            # Outer status: catches parse errors, eval errors
            if ($r.Status -ne "Passed") {
                $errMsg = if ($r.Error) { $r.Error.Message } else { $r.Details }
                Write-Warning ("  Parse/eval error: " + $errMsg)
                $testFailed = $true
            }
            # Inner Output rows: catches Fact assertion failures.
            # The harness sets Result = "Failure ..." on failed facts.
            if ($r.Output) {
                foreach ($row in $r.Output) {
                    if ($row.Result -and $row.Result.TrimStart().StartsWith("Failure")) {
                        Write-Warning ("  Fact failed -- " + $row.Notes + ": " + $row.Details)
                        $testFailed = $true
                    }
                }
                # Also detect a null/missing summary header, which indicates
                # that Facts.Summarize itself errored (e.g. all facts threw).
                $header = $r.Output | Select-Object -First 1
                if ($null -eq $header.Result -and $r.Output.Count -gt 0) {
                    Write-Warning ("  Summary header is null -- at least one Fact threw an error")
                    $testFailed = $true
                }
            }
        }
    } catch {
        # JSON parse failed -- treat as failure so we don't silently pass
        Write-Warning ("  Could not parse pqtest output as JSON: " + $_)
        $testFailed = $true
    }

    $script:lastQueryPassed = (-not $testFailed)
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
            Write-Host ("--- " + $qf.Name)
            # Substitute // @import-assertions sentinel with the inline assertion bindings
            $queryContent = Get-Content -Raw -Path $qf.FullName
            $composed = $queryContent -replace '// @import-assertions', $assertionsBlock
            $tmpQuery = Join-Path $tmpDir $qf.Name
            [System.IO.File]::WriteAllText($tmpQuery, $composed, [System.Text.UTF8Encoding]::new($false))

            $script:lastQueryPassed = $true
            Invoke-PqtestQuery -PQTest $pqtest -Extension $extension -QueryFile $tmpQuery
            if (-not $script:lastQueryPassed) {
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

function Test-Integration {
    param([string] $RepoRoot)
    $pqtest = Get-PQTest
    $extension = Join-Path $RepoRoot "dist/SwaggerBridgeGeneric.mez"
    if (-not (Test-Path $extension)) { throw "$extension not found. Run forge build generic first." }

    $files = Get-ChildItem -Path (Join-Path $RepoRoot "tests/integration") -Filter "*.query.pq" -File
    $failures = 0
    foreach ($qf in $files) {
        Write-Host ("--- " + $qf.Name)
        # Use the shared JSON-inspection helper so that pqtest exit code 0
        # with Status "Failed" or Fact "Failure" is caught, not silently passed.
        $script:lastQueryPassed = $true
        Invoke-PqtestQuery -PQTest $pqtest -Extension $extension -QueryFile $qf.FullName
        if (-not $script:lastQueryPassed) {
            Write-Warning ("FAIL: " + $qf.Name)
            $failures++
        }
    }
    if ($failures -gt 0) { Write-Error ("$failures integration test(s) failed."); exit 1 }
    Write-Output ("All " + $files.Count + " integration test(s) passed.")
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