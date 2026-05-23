function Invoke-Scaffold {
    param([string] $Subcommand, [string] $RepoRoot, [string[]] $Rest)
    switch ($Subcommand) {
        "oauth" { throw "Not yet implemented -- see Phase 12" }
        default { throw "Usage: forge.ps1 new oauth --name <api>" }
    }
}
