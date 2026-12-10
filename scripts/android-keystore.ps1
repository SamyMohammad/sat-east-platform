<#
.SYNOPSIS
  Generate the Android upload keystore and store it in the `android-release`
  GitHub environment secrets (A1, docs/setup/android.md).

.DESCRIPTION
  - keytool RSA 4096, 10000 days, alias `upload`, random passwords.
  - Keystore + README.txt are written OUTSIDE the repo (default
    %USERPROFILE%\sat-android-upload). Back them up in a password manager,
    then delete the folder. Losing the key means a Play support reset.
  - Secrets are passed to `gh secret set --body` and never printed.
  - Refuses to overwrite an existing keystore.

.PARAMETER OutDir
  Folder for the keystore and README.txt.
.PARAMETER Repo
  owner/name; defaults to the current gh repo.
#>
[CmdletBinding()]
param(
  [string]$OutDir = (Join-Path $env:USERPROFILE 'sat-android-upload'),
  [string]$Repo
)
$ErrorActionPreference = 'Stop'

function New-RandomSecret([int]$Bytes = 24) {
  $buf = New-Object byte[] $Bytes
  $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
  try { $rng.GetBytes($buf) } finally { $rng.Dispose() }
  # Hex keeps it safe for keytool / properties files / shells.
  return -join ($buf | ForEach-Object { $_.ToString('x2') })
}

if (-not $Repo) { $Repo = (gh repo view --json nameWithOwner --jq .nameWithOwner).Trim() }
$jks = Join-Path $OutDir 'upload.jks'
if (Test-Path $jks) { throw "$jks already exists; refusing to overwrite. Move it away first." }
New-Item -ItemType Directory -Force $OutDir | Out-Null

$alias = 'upload'
$storePass = New-RandomSecret
$keyPass = $storePass # PKCS12 uses one password for store and key.

& keytool -genkeypair -v -storetype PKCS12 -keystore $jks -alias $alias `
  -keyalg RSA -keysize 4096 -validity 10000 `
  -storepass $storePass -keypass $keyPass `
  -dname 'CN=Elmenshawy Math, O=Elmenshawy, C=EG' | Out-Null
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $jks)) { throw 'keytool failed' }

# GitHub environment (idempotent).
gh api --method PUT "repos/$Repo/environments/android-release" | Out-Null

$b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($jks))
$secrets = [ordered]@{
  ANDROID_KEYSTORE_BASE64   = $b64
  ANDROID_KEYSTORE_PASSWORD = $storePass
  ANDROID_KEY_ALIAS         = $alias
  ANDROID_KEY_PASSWORD      = $keyPass
}
foreach ($name in $secrets.Keys) {
  # --body, not a pipe: PowerShell piping appends CRLF, which corrupts the secret.
  gh secret set $name --env android-release --repo $Repo --body $secrets[$name]
  if ($LASTEXITCODE -ne 0) { throw "gh secret set $name failed" }
}

@"
Android upload keystore for com.elmenshawy.math (created $(Get-Date -Format s))

File:      upload.jks (PKCS12)
Alias:     $alias
Store and key password: $storePass

Same values are stored as secrets in the GitHub environment android-release
of $Repo (ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD,
ANDROID_KEY_ALIAS, ANDROID_KEY_PASSWORD).

TODO: move this whole folder into a password manager, then delete it from disk.
Do not commit it. Play App Signing holds the real app signing key; this is
only the upload key (resettable through Play support if lost).
"@ | Set-Content -Encoding utf8 (Join-Path $OutDir 'README.txt')

Write-Host "Keystore written to $OutDir; secrets set in $Repo (environment android-release)."
Write-Host 'Back up the folder in a password manager, then delete it.'
