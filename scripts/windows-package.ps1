# Builds the Windows app and packs it as an MSIX (SEC-13). Used locally and by the
# workflows; runs under Windows PowerShell 5.1 and pwsh 7.
#
#   scripts/windows-package.ps1 -Flavor staging -Version 1.0.0 -EnvFile apps/client/env/staging.json
#
# dev and staging have fixed identities and give unsigned packages. prod needs
# -IdentityName, -Publisher and -PublisherDisplayName (Partner Center values) and
# builds a Store package.
# Output: apps/client/build/windows-package/ (.msix, symbols, obfuscation map).
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidateSet('dev', 'staging', 'prod')][string]$Flavor,
    [Parameter(Mandatory = $true)][string]$Version,
    [Parameter(Mandatory = $true)][string]$EnvFile,
    [string]$IdentityName,
    [string]$Publisher,
    [string]$PublisherDisplayName
)

$ErrorActionPreference = 'Stop'
trap {
    Write-Host "error: $_"
    exit 1
}

# The OID Microsoft defines for the publisher of an unsigned package.
$unsignedOid = '2.25.311729368913984317654407730594956997722'

function Invoke-Native([string]$Exe, [string[]]$Arguments) {
    # Native stderr is not a failure; the exit code is.
    $ErrorActionPreference = 'Continue'
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "'$Exe $($Arguments[0]) $($Arguments[1])' failed with exit code $LASTEXITCODE"
    }
}

# ---- Validate everything before the slow build. ----

# Store rules: the first part cannot be 0; the package adds a fourth part, 0.
if ($Version -cnotmatch '\A[1-9][0-9]{0,4}\.(0|[1-9][0-9]{0,4})\.(0|[1-9][0-9]{0,4})\z' -or
    @($Version.Split('.') | Where-Object { [int]$_ -gt 65535 }).Count -gt 0) {
    throw "-Version must be X.Y.Z with X at least 1 and each part at most 65535, got '$Version'"
}
$packageVersion = "$Version.0"

if ($Flavor -eq 'prod') {
    foreach ($name in 'IdentityName', 'Publisher', 'PublisherDisplayName') {
        if ([string]::IsNullOrWhiteSpace((Get-Variable $name -ValueOnly))) {
            throw "prod needs -$name"
        }
    }
    if ($Publisher.Contains($unsignedOid)) {
        throw 'prod -Publisher contains the unsigned-package OID; use the Partner Center publisher'
    }
    $displayName = 'Elmenshawy Math'
}
else {
    if ($IdentityName -or $Publisher -or $PublisherDisplayName) {
        throw "-IdentityName, -Publisher and -PublisherDisplayName are for prod only, not $Flavor"
    }
    $suffix = @{ dev = 'Dev'; staging = 'Staging' }[$Flavor]
    $IdentityName = "Elmenshawy.Math.$suffix"
    $Publisher = "CN=Elmenshawy, OID.$unsignedOid=1"
    $PublisherDisplayName = 'Elmenshawy'
    $displayName = "Elmenshawy Math $suffix"
}

if (-not (Test-Path -LiteralPath $EnvFile -PathType Leaf)) {
    throw "env file not found: $EnvFile"
}
$envPath = (Resolve-Path -LiteralPath $EnvFile).ProviderPath
# The app takes its flavor from this file; it must match the package identity.
try {
    $envFlavor = (Get-Content -LiteralPath $envPath -Raw -Encoding UTF8 | ConvertFrom-Json).FLAVOR
}
catch {
    throw "env file is not valid JSON: $EnvFile"
}
if ($envFlavor -cne $Flavor) {
    throw "env file has FLAVOR '$envFlavor', but -Flavor is '$Flavor'"
}

$flutter = (Get-Command flutter -CommandType Application | Select-Object -First 1).Source
# Flutter's own dart.exe: PATH may hold another SDK, and dart.bat would let cmd
# re-read characters such as & in a publisher name.
$dart = Join-Path (Split-Path $flutter) 'cache\dart-sdk\bin\dart.exe'
if (-not (Test-Path -LiteralPath $dart)) {
    throw "dart.exe not found next to flutter: $dart"
}

# ---- Build and pack. ----

$client = Join-Path (Split-Path $PSScriptRoot) 'apps\client'
$release = Join-Path $client 'build\windows\x64\runner\Release'
$output = Join-Path $client 'build\windows-package'
$msixName = "elmenshawy-math-$Flavor-$packageVersion"
$msix = Join-Path $output "$msixName.msix"

# The CMake install step never removes files, and everything in Release is packed.
foreach ($dir in $release, $output) {
    if (Test-Path -LiteralPath $dir) {
        Remove-Item -LiteralPath $dir -Recurse -Force
    }
}
New-Item -ItemType Directory -Force (Join-Path $output 'symbols') | Out-Null

# The runner takes its ProductName, and so its data folder, from this variable
# (windows/runner/CMakeLists.txt). Without it a build is "... Unpackaged".
$previousProductName = $env:ELMENSHAWY_WINDOWS_PRODUCT_NAME
Push-Location $client
try {
    $env:ELMENSHAWY_WINDOWS_PRODUCT_NAME = $displayName
    Invoke-Native $flutter @(
        'build', 'windows', '--release',
        '--build-name', $Version,
        '--obfuscate', "--split-debug-info=$(Join-Path $output 'symbols')",
        "--extra-gen-snapshot-options=--save-obfuscation-map=$(Join-Path $output 'obfuscation.json')",
        "--dart-define-from-file=$envPath"
    )

    $msixArguments = @(
        'run', 'msix:create',
        '--version', $packageVersion,
        '--identity-name', $IdentityName,
        '--publisher', $Publisher,
        '--publisher-display-name', $PublisherDisplayName,
        '--display-name', $displayName,
        '--output-path', $output,
        '--output-name', $msixName
    )
    if ($Flavor -eq 'prod') {
        $msixArguments += '--store'
    }
    Invoke-Native $dart $msixArguments
}
finally {
    # $null removes the variable again if it was not set before.
    $env:ELMENSHAWY_WINDOWS_PRODUCT_NAME = $previousProductName
    Pop-Location
}

# A cached Flutter build can skip writing these; without them crashes are unreadable.
if (-not (Test-Path (Join-Path $output 'symbols\*')) -or
    -not (Test-Path -LiteralPath (Join-Path $output 'obfuscation.json'))) {
    throw "symbols or obfuscation map missing in $output; run 'flutter clean' and try again"
}
if (-not (Test-Path -LiteralPath $msix)) {
    throw "msix:create reported success but $msix is missing"
}
Write-Host "package: $msix ($([math]::Round((Get-Item -LiteralPath $msix).Length / 1MB, 1)) MB)"
exit 0
