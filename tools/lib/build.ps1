function Invoke-Build {
    param([string] $Subcommand, [string] $RepoRoot, [string[]] $Rest)
    switch ($Subcommand) {
        "generic" { throw "Not yet implemented -- see Task 1.5" }
        "oauth"   { throw "Not yet implemented -- see Phase 12" }
        "all"     { throw "Not yet implemented -- see Phase 12" }
        default   { throw "Usage: forge.ps1 build [generic|oauth|all]" }
    }
}
