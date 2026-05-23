function Invoke-Test {
    param([string] $Subcommand, [string] $RepoRoot, [string[]] $Rest)
    switch ($Subcommand) {
        "parser"      { throw "Not yet implemented -- see Task 2.3" }
        "integration" { throw "Not yet implemented -- see Phase 14" }
        "all"         { throw "Not yet implemented -- see Phase 14" }
        default       { throw "Usage: forge.ps1 test [parser|integration|all]" }
    }
}
