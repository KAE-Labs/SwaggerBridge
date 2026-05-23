function Invoke-Scaffold {
    param([string] $Subcommand, [string] $RepoRoot, [string[]] $Rest)
    switch ($Subcommand) {
        "oauth" { New-OAuthConfig -RepoRoot $RepoRoot -Rest $Rest }
        default { throw "Usage: forge.ps1 new oauth --name <api>" }
    }
}

function New-OAuthConfig {
    param([string] $RepoRoot, [string[]] $Rest)

    $name = $null
    for ($i = 0; $i -lt $Rest.Length; $i++) {
        if ($Rest[$i] -eq "--name") { $name = $Rest[$i + 1]; break }
    }
    if (-not $name) { throw "Usage: forge.ps1 new oauth --name <api>" }

    $exampleFile = Join-Path $RepoRoot "oauth-configs/_example.json"
    $targetFile  = Join-Path $RepoRoot ("oauth-configs/" + $name.ToLower() + ".json")

    if (Test-Path $targetFile) { throw "Config already exists: $targetFile" }

    $example = Get-Content -Raw -Path $exampleFile
    # Quick token substitution to nudge the user
    $rendered = $example `
        -replace '"name":\s*"Example"',       ('"name":        "' + $name + '"') `
        -replace '"kind":\s*"SwaggerBridge\.Example"', ('"kind":        "SwaggerBridge.' + $name + '"') `
        -replace '"label":\s*"Example API"',  ('"label":       "' + $name + '"') `
        -replace '"buttonText":\s*"Example API"', ('"buttonText":  "' + $name + '"')

    [System.IO.File]::WriteAllText($targetFile, $rendered, [System.Text.UTF8Encoding]::new($false))
    Write-Output ("Created " + $targetFile + " — edit the OAuth section before building.")
}