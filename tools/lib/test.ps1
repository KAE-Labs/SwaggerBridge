# Test tiers
#   parser       hermetic unit tests of the shared parser
#   integration  the built connector against a local mock API (tests/mock/server.mjs, needs Node)
#   live         the built connector against public APIs
#
# Integration and live tests say which credentials they need in header comments:
#   // credential: <Anonymous|Key|UsernamePassword> <spec url>
# and a test that should fail says so with "// expect-error: <part of the message>".
# Credentials go into a temporary credential file. The developer's own credential store isn't touched.

function Invoke-Test {
    param([string] $Subcommand, [string] $RepoRoot, [string[]] $Rest)
    $suites = switch ($Subcommand) {
        "parser"      { , "parser" }
        "integration" { , "integration" }
        "live"        { , "live" }
        "all"         { "parser", "integration", "live" }
        default       { throw "Usage: forge.ps1 test [parser|integration|live|all]" }
    }
    $failed = 0
    foreach ($suite in $suites) { $failed += Test-Suite -Suite $suite -RepoRoot $RepoRoot }
    if ($failed -gt 0) { Write-Host "$failed test file(s) failed."; exit 1 }
    # PQTest's own exit code is non-zero after a test that is meant to fail.
    exit 0
}

# Runs every query in tests/<suite> with one PQTest process. Returns the number of failed files.
function Test-Suite {
    param([string] $Suite, [string] $RepoRoot)

    $pqtest = Get-PQTest
    $extension = Join-Path $RepoRoot "dist/SwaggerBridgeGeneric.mez"
    if (-not (Test-Path $extension)) { throw "$extension not found. Run './tools/forge.ps1 build generic' first." }

    # A connector that doesn't compile otherwise shows up as "name wasn't recognized" in every test.
    $compileError = ((& $pqtest info -e $extension) -join "`n" | ConvertFrom-Json | ForEach-Object { $_ }).ErrorStatus
    if ($compileError) { throw "The connector doesn't compile: $compileError" }

    $files = @(Get-ChildItem -Path (Join-Path $RepoRoot "tests/$Suite") -Filter "*.query.pq" -File)
    $assertions = Get-AssertionsBlock -AssertionsFile (Join-Path $RepoRoot "tests/parser/_assertions.pq")
    $utf8 = [System.Text.UTF8Encoding]::new($false)

    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) "swaggerbridge-$Suite-$([guid]::NewGuid())"
    $queries = Join-Path $tmp "queries"
    $credentialFile = Join-Path $tmp "credentials.json"
    New-Item -ItemType Directory -Force -Path $queries | Out-Null
    $mock = $null
    try {
        if ($Suite -eq "integration") { $mock = Start-MockApi -RepoRoot $RepoRoot -LogDir $tmp }

        $credentials = @{}
        foreach ($f in $files) {
            $text = [System.IO.File]::ReadAllText($f.FullName)
            foreach ($m in [regex]::Matches($text, '(?m)^// credential: (\w+) (\S+)')) {
                $credentials[$m.Groups[2].Value] = $m.Groups[1].Value
            }
            [System.IO.File]::WriteAllText((Join-Path $queries $f.Name), $text.Replace("// @import-assertions", $assertions), $utf8)
        }
        foreach ($url in $credentials.Keys) {
            Set-TestCredential -PQTest $pqtest -Extension $extension -Kind $credentials[$url] -Url $url -CredentialFile $credentialFile -TempDir $tmp
        }

        $raw = & $pqtest run-test -e $extension -q $queries -cfp $credentialFile
        try { $results = @(($raw -join "`n") | ConvertFrom-Json | ForEach-Object { $_ }) }
        catch { Write-Host ($raw -join "`n"); throw "PQTest didn't return JSON for the $Suite suite." }

        $failed = 0
        foreach ($f in $files) {
            $r = $results | Where-Object { $_.Name -eq $f.Name } | Select-Object -First 1
            $expected = [regex]::Match([System.IO.File]::ReadAllText($f.FullName), '(?m)^// expect-error: (.+?)\r?$').Groups[1].Value
            if ($expected) {
                $note = "Failed as expected"
                $problems = @(if (-not "$($r.Error.Message)".Contains($expected)) { "expected the error '$expected', got: $($r.Status) $($r.Error.Message)" })
            } else {
                $note = if ($r.Output) { $r.Output[0].Notes }
                $problems = @(Get-TestProblems -Result $r)
            }
            if ($problems.Count -eq 0) { Write-Host ("  ok    {0,-40} {1}" -f $f.Name, $note) }
            else {
                $failed++
                Write-Host ("  FAIL  " + $f.Name)
                $problems | ForEach-Object { Write-Host ("          " + $_) }
            }
        }
        Write-Host ("{0}: {1} of {2} test files passed" -f $Suite, ($files.Count - $failed), $files.Count)
        return $failed
    } finally {
        if ($mock) { Stop-Process -Id $mock.Id -Force -ErrorAction SilentlyContinue; $mock.WaitForExit(5000) | Out-Null }
        Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# PQTest exits 0 and reports "Passed" even when a Fact fails, so the output rows are checked too.
function Get-TestProblems {
    param($Result)
    if (-not $Result) { return "no result returned" }
    if ($Result.Status -ne "Passed") {
        if ($Result.Error) { return $Result.Error.Message } else { return $Result.Details }
    }
    if (-not $Result.Output -or -not $Result.Output[0].Result) { return "no summary row: a Fact threw an error" }
    $Result.Output | Select-Object -Skip 1 | Where-Object { "$($_.Result)".Trim() -ne "Success" } |
        ForEach-Object { "$($_.Notes): $($_.Details) $($_.Result)" }
}

function Set-TestCredential {
    param([string] $PQTest, [string] $Extension, [string] $Kind, [string] $Url, [string] $CredentialFile, [string] $TempDir)
    $query = Join-Path $TempDir "credential.query.pq"
    [System.IO.File]::WriteAllText($query, "SwaggerBridgeGeneric.Contents(""$Url"")", [System.Text.UTF8Encoding]::new($false))
    # The values the mock API accepts. Live tests are anonymous.
    $template = switch ($Kind) {
        "Anonymous"        { '{"AuthenticationKind":"Anonymous","AuthenticationProperties":{},"PrivacySetting":"None","Permissions":[]}' }
        "Key"              { '{"AuthenticationKind":"Key","AuthenticationProperties":{"Key":"s3cret"},"PrivacySetting":"None","Permissions":[]}' }
        "UsernamePassword" { '{"AuthenticationKind":"UsernamePassword","AuthenticationProperties":{"Username":"user","Password":"pass"},"PrivacySetting":"None","Permissions":[]}' }
        default            { throw "Unknown credential kind '$Kind'" }
    }
    $out = $template | & $PQTest set-credential -e $Extension -q $query -cfp $CredentialFile
    if (($out -join "") -notmatch '"Status":\s*"Success"') { throw "Couldn't set the test credential for ${Url}: $out" }
}

function Start-MockApi {
    param([string] $RepoRoot, [string] $LogDir)
    $script = Join-Path $RepoRoot "tests/mock/server.mjs"
    $process = Start-Process node -ArgumentList "`"$script`"", "8099" -PassThru -WindowStyle Hidden `
        -RedirectStandardOutput (Join-Path $LogDir "mock.out") -RedirectStandardError (Join-Path $LogDir "mock.err")
    foreach ($i in 1..50) {
        if ($process.HasExited) { throw "The mock API didn't start: $(Get-Content -Raw (Join-Path $LogDir 'mock.err'))" }
        try { Invoke-WebRequest "http://localhost:8099/specs/main.json" -UseBasicParsing -TimeoutSec 2 | Out-Null; return $process } catch { Start-Sleep -Milliseconds 100 }
    }
    Stop-Process -Id $process.Id -Force
    throw "The mock API didn't respond on port 8099."
}

function Get-AssertionsBlock {
    param([string] $AssertionsFile)
    $m = [regex]::Match([System.IO.File]::ReadAllText($AssertionsFile), '(?s)// --- BEGIN ASSERTIONS ---\r?\n(.+?)// --- END ASSERTIONS ---')
    if (-not $m.Success) { throw "_assertions.pq is missing its BEGIN / END ASSERTIONS markers" }
    return $m.Groups[1].Value
}

function Get-PQTest {
    if ($env:PQTEST_EXE -and (Test-Path $env:PQTEST_EXE)) { return $env:PQTEST_EXE }
    $found = Get-ChildItem -Path "$env:USERPROFILE\.vscode\extensions" -Filter "PQTest.exe" -Recurse -ErrorAction SilentlyContinue |
             Select-Object -First 1 -ExpandProperty FullName
    if (-not $found) { throw "PQTest.exe not found. Install the 'Power Query SDK' VS Code extension, or set `$env:PQTEST_EXE." }
    return $found
}
