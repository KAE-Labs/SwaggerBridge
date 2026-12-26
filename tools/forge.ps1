<#
.SYNOPSIS
  SwaggerBridge build / test / scaffold tool.

.DESCRIPTION
  Single entry point for all developer workflows. Dispatches to scripts in tools/lib/.

.EXAMPLE
  ./tools/forge.ps1 build generic
  ./tools/forge.ps1 build oauth --config oauth-configs/stripe.json
  ./tools/forge.ps1 build all
  ./tools/forge.ps1 test parser
  ./tools/forge.ps1 test integration
  ./tools/forge.ps1 test live
  ./tools/forge.ps1 test all
  ./tools/forge.ps1 new oauth --name stripe
  ./tools/forge.ps1 clean
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)] [string] $Command,
    [Parameter(Position = 1)] [string] $Subcommand,
    [Parameter(ValueFromRemainingArguments = $true)] [string[]] $Rest
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot  = Split-Path -Parent $ScriptDir
$LibDir    = Join-Path $ScriptDir "lib"

function Show-Help {
    Get-Help -Detailed $PSCommandPath
}

if (-not $Command -or $Command -eq "-?" -or $Command -eq "--help" -or $Command -eq "help") {
    Show-Help
    exit 0
}

switch ($Command) {
    "build" {
        . (Join-Path $LibDir "build.ps1")
        Invoke-Build -Subcommand $Subcommand -RepoRoot $RepoRoot -Rest $Rest
    }
    "test" {
        . (Join-Path $LibDir "test.ps1")
        Invoke-Test -Subcommand $Subcommand -RepoRoot $RepoRoot -Rest $Rest
    }
    "new" {
        . (Join-Path $LibDir "scaffold.ps1")
        Invoke-Scaffold -Subcommand $Subcommand -RepoRoot $RepoRoot -Rest $Rest
    }
    "clean" {
        $dist  = Join-Path $RepoRoot "dist"
        $build = Join-Path $RepoRoot "connectors/oauth-build"
        if (Test-Path $dist)  { Remove-Item $dist  -Recurse -Force; Write-Output "Removed dist/" }
        if (Test-Path $build) { Remove-Item $build -Recurse -Force; Write-Output "Removed connectors/oauth-build/" }
        Get-ChildItem -Path (Join-Path $RepoRoot "connectors") -Recurse -Filter "*.pq" |
            Where-Object { $_.FullName -match "connectors\\[^\\]+\\[^\\]+\.pq$" -and $_.Name -notmatch "\.query\.pq$" } |
            ForEach-Object {
                # Only delete files that match the assembled-output pattern (same basename as containing folder)
                $folder = Split-Path -Leaf $_.Directory.FullName
                if ($_.BaseName -eq $folder) { Remove-Item $_.FullName -Force; Write-Output ("Removed " + $_.FullName) }
            }
    }
    default {
        Write-Error "Unknown command: '$Command'. Run './tools/forge.ps1 -?' for usage."
        exit 1
    }
}
