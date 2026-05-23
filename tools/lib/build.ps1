. (Join-Path $PSScriptRoot "inline.ps1")
function Invoke-Build {
    param([string] $Subcommand, [string] $RepoRoot, [string[]] $Rest)
    switch ($Subcommand) {
        "generic" { Build-Generic -RepoRoot $RepoRoot }
        "oauth"   { Build-OAuth   -RepoRoot $RepoRoot -Rest $Rest }
        "all"     { Build-All     -RepoRoot $RepoRoot }
        default   { throw "Usage: forge.ps1 build [generic|oauth|all]" }
    }
}

function Build-All {
    param([string] $RepoRoot)
    Build-Generic -RepoRoot $RepoRoot
    $configsDir = Join-Path $RepoRoot "oauth-configs"
    if (-not (Test-Path $configsDir)) { return }
    $configs = Get-ChildItem -Path $configsDir -Filter "*.json" -File |
               Where-Object { $_.Name -ne "_example.json" }
    foreach ($cfg in $configs) {
        Build-OAuth -RepoRoot $RepoRoot -Rest @("--config", $cfg.FullName)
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
    $proj = Join-Path $connectorDir "SwaggerBridgeGeneric.proj"
    $msbuild = Get-MSBuild -ErrorAction SilentlyContinue
    if ($msbuild) {
        & $msbuild $proj /v:minimal /nologo
        if ($LASTEXITCODE -ne 0) { throw "MSBuild failed with exit code $LASTEXITCODE" }
        $outBin = Join-Path $connectorDir "bin/AnyCPU/Debug/SwaggerBridgeGeneric.mez"
        New-Item -ItemType Directory -Force -Path $dist | Out-Null
        Copy-Item $outBin -Destination $mez -Force
    } else {
        Write-Warning "MSBuild not found — using PowerShell zip fallback (sufficient for dev/CI)."
        Invoke-ZipMez -ConnectorDir $connectorDir -ProjFile $proj -OutputMez $mez
    }
    Write-Output ("Built -> $mez")
}

function Build-OAuth {
    param([string] $RepoRoot, [string[]] $Rest)

    $configPath = $null
    for ($i = 0; $i -lt $Rest.Length; $i++) {
        if ($Rest[$i] -eq "--config") { $configPath = $Rest[$i + 1]; break }
    }
    if (-not $configPath) { throw "Usage: forge.ps1 build oauth --config <path>" }
    if (-not (Test-Path $configPath)) { throw "Config not found: $configPath" }

    $config = Get-Content -Raw -Path $configPath | ConvertFrom-Json
    Validate-OAuthConfig -Config $config -RepoRoot $RepoRoot

    $name = $config.name
    $buildDir = Join-Path $RepoRoot ("connectors/oauth-build/" + $name)
    if (Test-Path $buildDir) { Remove-Item $buildDir -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $buildDir | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $buildDir "src") | Out-Null

    # Render template -> src/00-template.pq
    $tmpl = Get-Content -Raw -Path (Join-Path $RepoRoot "connectors/oauth-template/template.pq.tmpl")
    $rendered = Render-Template -Template $tmpl -Config $config
    [System.IO.File]::WriteAllText((Join-Path $buildDir "src/00-template.pq"), $rendered, [System.Text.UTF8Encoding]::new($false))

    # Render .proj
    $projTmpl = Get-Content -Raw -Path (Join-Path $RepoRoot "connectors/oauth-template/template.proj.tmpl")
    $projOut  = $projTmpl.Replace("{{KIND}}", $config.kind)
    $projPath = Join-Path $buildDir ($config.kind + ".proj")
    [System.IO.File]::WriteAllText($projPath, $projOut, [System.Text.UTF8Encoding]::new($false))

    # Render .resx
    $resxTmpl = Get-Content -Raw -Path (Join-Path $RepoRoot "connectors/oauth-template/resources.resx.tmpl")
    $resxOut  = $resxTmpl `
        -replace '\{\{LABEL\}\}',        $config.label `
        -replace '\{\{BUTTON_TITLE\}\}', $config.buttonText `
        -replace '\{\{BUTTON_HELP\}\}',  $config.buttonHelp
    [System.IO.File]::WriteAllText((Join-Path $buildDir "resources.resx"), $resxOut, [System.Text.UTF8Encoding]::new($false))

    # Copy secrets into build dir as Extension.Contents resources
    $clientId     = Get-Secret -Config $config -Field "clientIdFile"     -EnvVar ($name.ToUpper() + "_CLIENT_ID")     -RepoRoot $RepoRoot
    $clientSecret = Get-Secret -Config $config -Field "clientSecretFile" -EnvVar ($name.ToUpper() + "_CLIENT_SECRET") -RepoRoot $RepoRoot
    [System.IO.File]::WriteAllText((Join-Path $buildDir "client_id"),     $clientId,     [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $buildDir "client_secret"), $clientSecret, [System.Text.UTF8Encoding]::new($false))

    # Inline shared
    $sha = Get-CommitSha -RepoRoot $RepoRoot
    Invoke-Inline `
        -ConnectorDir     $buildDir `
        -OutputName       $config.kind `
        -SharedParserDir  (Join-Path $RepoRoot "shared/parser") `
        -SharedHelpersDir (Join-Path $RepoRoot "shared/connector-helpers") `
        -CommitSha        $sha

    # Build .mez — try MSBuild first, fall back to pure-PowerShell zip
    $distOauth = Join-Path $RepoRoot "dist/oauth"
    New-Item -ItemType Directory -Force -Path $distOauth | Out-Null
    $finalPath = Join-Path $distOauth ($config.kind + ".mez")

    $msbuild = Get-MSBuild -ErrorAction SilentlyContinue
    if ($msbuild) {
        & $msbuild $projPath /v:minimal /nologo
        if ($LASTEXITCODE -ne 0) { throw "MSBuild failed with exit code $LASTEXITCODE" }
        $outBin = Join-Path $buildDir ("bin/AnyCPU/Debug/" + $config.kind + ".mez")
        Copy-Item $outBin -Destination $finalPath -Force
    } else {
        Write-Warning "MSBuild not found — using PowerShell zip fallback (sufficient for dev/CI)."
        Invoke-ZipMez -ConnectorDir $buildDir -ProjFile $projPath -OutputMez $finalPath
    }

    # Print summary
    $sha256 = (Get-FileHash $finalPath -Algorithm SHA256).Hash
    Write-Output ""
    Write-Output ("Kind:       " + $config.kind)
    Write-Output ("Version:    " + $config.version)
    Write-Output ("Mez:        " + $finalPath)
    Write-Output ("SHA-256:    " + $sha256)
}

function Validate-OAuthConfig {
    param($Config, [string] $RepoRoot)
    $required = @("name", "kind", "label", "buttonText", "buttonHelp", "specUrl", "version")
    foreach ($f in $required) {
        if (-not $Config.$f) { throw "OAuth config missing required field: $f" }
    }
    if (-not $Config.oauth) { throw "OAuth config missing 'oauth' section" }
    $oauthRequired = @("authorizeUrl", "tokenUrl", "scopes")
    foreach ($f in $oauthRequired) {
        if (-not $Config.oauth.$f) { throw "OAuth config missing required oauth field: $f" }
    }
    if ($Config.kind -notmatch '^SwaggerBridge\.\w+$') {
        throw ('Invalid kind: "' + $Config.kind + '". Must match SwaggerBridge.<Name>.')
    }
}

function Get-Secret {
    param($Config, [string] $Field, [string] $EnvVar, [string] $RepoRoot)
    $relPath = $Config.oauth.$Field
    if ($relPath) {
        $abs = Join-Path $RepoRoot $relPath
        if (Test-Path $abs) { return (Get-Content -Raw -Path $abs).Trim() }
    }
    $envVal = [System.Environment]::GetEnvironmentVariable($EnvVar)
    if ($envVal) { return $envVal }
    throw ("Secret not found. Set " + $Field + " in config (file at $relPath) or env var `$env:$EnvVar.")
}

function Render-Template {
    param([string] $Template, $Config)

    $usePKCE = [bool]$Config.oauth.usePKCE

    # PKCE branch points
    $pkceVerifier = if ($usePKCE) { @"
plainTextCodeVerifier = Text.NewGuid() & Text.NewGuid(),
        codeChallenge = Base64Url.Encode(Crypto.CreateHash(CryptoAlgorithm.SHA256, Text.ToBinary(plainTextCodeVerifier))),
"@ } else { "" }

    $pkceAuthorizeFields = if ($usePKCE) { ",`r`n            code_challenge        = codeChallenge,`r`n            code_challenge_method = ""S256""" } else { "" }
    $pkceContext         = if ($usePKCE) { "plainTextCodeVerifier" } else { "null" }
    $pkceTokenArg        = if ($usePKCE) { ", context" } else { "" }
    $pkceParam           = if ($usePKCE) { ", optional verifier" } else { "" }
    $pkceVerifierField   = if ($usePKCE) { 'verifierField = if verifier <> null then [ code_verifier = verifier ] else [],' } else { "" }
    $pkceQueryMerge      = if ($usePKCE) { '& (if verifier <> null then [ code_verifier = verifier ] else [])' } else { "" }
    $pkceRefreshArg      = if ($usePKCE) { ", null" } else { "" }
    $pkceBase64Helper    = if ($usePKCE) { 'Base64Url.Encode = (s) => Text.Replace(Text.Replace(Text.BeforeDelimiter(Binary.ToText(s,BinaryEncoding.Base64),"="),"+","-"),"/","_");' } else { "" }

    # Convert scopes list to M literal
    $scopesM = "{ " + (($Config.oauth.scopes | ForEach-Object { '"' + $_ + '"' }) -join ", ") + " }"
    $baseUrlOverrideM = if ($Config.baseUrlOverride) { '"' + $Config.baseUrlOverride + '"' } else { "null" }
    $usePKCEM = if ($usePKCE) { "true" } else { "false" }

    $redirectUri    = if ($Config.oauth.redirectUri)    { $Config.oauth.redirectUri }    else { "https://oauth.powerbi.com/views/oauthredirect.html" }
    $tokenAuthMethod = if ($Config.oauth.tokenAuthMethod) { $Config.oauth.tokenAuthMethod } else { "client_secret_basic" }
    $testEndpoint   = if ($Config.oauth.testEndpoint)   { $Config.oauth.testEndpoint }   else { "/" }
    $learnMoreUrl   = if ($Config.learnMoreUrl)         { $Config.learnMoreUrl }         else { "" }

    $rendered = $Template `
        -replace '\{\{KIND\}\}',                 $Config.kind `
        -replace '\{\{VERSION\}\}',              $Config.version `
        -replace '\{\{REDIRECT_URI\}\}',         $redirectUri `
        -replace '\{\{SPEC_URL\}\}',             $Config.specUrl `
        -replace '\{\{BASE_URL_OVERRIDE_M\}\}',  $baseUrlOverrideM `
        -replace '\{\{AUTHORIZE_URL\}\}',        $Config.oauth.authorizeUrl `
        -replace '\{\{TOKEN_URL\}\}',            $Config.oauth.tokenUrl `
        -replace '\{\{SCOPES_M\}\}',             $scopesM `
        -replace '\{\{USE_PKCE_M\}\}',           $usePKCEM `
        -replace '\{\{TOKEN_AUTH_METHOD\}\}',    $tokenAuthMethod `
        -replace '\{\{TEST_ENDPOINT\}\}',        $testEndpoint `
        -replace '\{\{LEARN_MORE_URL\}\}',       $learnMoreUrl `
        -replace '\{\{PKCE_VERIFIER_BLOCK\}\}',   $pkceVerifier `
        -replace '\{\{PKCE_AUTHORIZE_FIELDS\}\}', $pkceAuthorizeFields `
        -replace '\{\{PKCE_CONTEXT\}\}',          $pkceContext `
        -replace '\{\{PKCE_TOKEN_ARG\}\}',        $pkceTokenArg `
        -replace '\{\{PKCE_PARAM\}\}',            $pkceParam `
        -replace '\{\{PKCE_VERIFIER_FIELD\}\}',   $pkceVerifierField `
        -replace '\{\{PKCE_QUERY_MERGE\}\}',      $pkceQueryMerge `
        -replace '\{\{PKCE_REFRESH_ARG\}\}',      $pkceRefreshArg `
        -replace '\{\{PKCE_BASE64URL_HELPER\}\}', $pkceBase64Helper

    return $rendered
}

function Invoke-ZipMez {
    param(
        [Parameter(Mandatory)] [string] $ConnectorDir,
        [Parameter(Mandatory)] [string] $ProjFile,
        [Parameter(Mandatory)] [string] $OutputMez
    )
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    if (-not (Test-Path $ProjFile)) { throw "Project file not found: $ProjFile" }

    # Read .proj, extract every <MezContent Include="..."/> as the canonical file list
    [xml]$proj = Get-Content -Raw -Path $ProjFile
    $items = $proj.SelectNodes("//*[local-name()='MezContent']") | ForEach-Object { $_.Include }
    if (-not $items -or $items.Count -eq 0) {
        throw "No MezContent entries found in $ProjFile"
    }

    $stagingDir = Join-Path $ConnectorDir "obj\MEZ"
    if (Test-Path $stagingDir) { Remove-Item $stagingDir -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $stagingDir | Out-Null

    foreach ($rel in $items) {
        # Normalize separators so backslash-style .proj entries work on PS Core too
        $relNorm = $rel -replace '/', '\'
        $src = Join-Path $ConnectorDir $relNorm
        if (-not (Test-Path $src)) { throw "MEZ source not found: $src" }
        $dest = Join-Path $stagingDir $relNorm
        $destDir = Split-Path -Parent $dest
        if ($destDir -and -not (Test-Path $destDir)) {
            New-Item -ItemType Directory -Force -Path $destDir | Out-Null
        }
        Copy-Item $src -Destination $dest -Force
    }

    $outDir = Split-Path $OutputMez
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
    if (Test-Path $OutputMez) { Remove-Item $OutputMez -Force }

    # Use deterministic timestamps (epoch) so the zip hash is stable across runs.
    # ZipFile::CreateFromDirectory embeds real file mtime, making hashes non-deterministic.
    Add-Type -AssemblyName System.IO.Compression
    $epoch = [System.DateTimeOffset]::new(1980, 1, 1, 0, 0, 0, [System.TimeSpan]::Zero)
    $stream = [System.IO.File]::Open($OutputMez, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
    $archive = [System.IO.Compression.ZipArchive]::new($stream, [System.IO.Compression.ZipArchiveMode]::Create, $false)
    try {
        # Sort entries so the zip is also order-stable
        $files = Get-ChildItem -Path $stagingDir -Recurse -File | Sort-Object FullName
        foreach ($f in $files) {
            $entryName = $f.FullName.Substring($stagingDir.Length).TrimStart('\', '/')
            $entry = $archive.CreateEntry($entryName, [System.IO.Compression.CompressionLevel]::Optimal)
            $entry.LastWriteTime = $epoch
            $entryStream = $entry.Open()
            $srcStream   = [System.IO.File]::OpenRead($f.FullName)
            $srcStream.CopyTo($entryStream)
            $srcStream.Dispose()
            $entryStream.Dispose()
        }
    } finally {
        $archive.Dispose()
        $stream.Dispose()
    }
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