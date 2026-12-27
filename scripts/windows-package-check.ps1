# Unpacks an MSIX and fails unless it is the package we meant to ship (SEC-13).
# Runs under Windows PowerShell 5.1 and pwsh 7.
#
#   scripts/windows-package-check.ps1 -MsixPath <file> -IdentityName <name> -Publisher <dn> -Version X.Y.Z
#
# -SkipRuntimeCheck is for local PCs whose Visual Studio is older than the one
# the video libraries need. CI must not use it.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$MsixPath,
    [Parameter(Mandatory = $true)][string]$IdentityName,
    [Parameter(Mandatory = $true)][string]$Publisher,
    [Parameter(Mandatory = $true)][string]$Version,
    [string]$MinVersion = '10.0.19041.0',
    [switch]$SkipRuntimeCheck
)

$ErrorActionPreference = 'Stop'
trap {
    Write-Host "error: $_"
    exit 1
}

# Paths inside the package, with forward slashes.
$requiredFiles = @(
    'elmenshawy_math.exe',
    'mdk.dll',
    'fvp.dll'
)
# Notices for the video libraries (Windows-only Flutter assets, SEC-13).
$licenceFiles = @(
    'data/flutter_assets/assets/licenses/ffmpeg-notice.txt',
    'data/flutter_assets/assets/licenses/ffmpeg-lgpl-2.1.txt',
    'data/flutter_assets/assets/licenses/libmdk.txt'
)
# File-name patterns that must not ship, in any folder.
$forbiddenFiles = @(
    'mdk-braw*',
    'mdk-r3d*',
    'mdk-nvjp2k*',
    'libass.dll',
    '*.pdb'
)
# The Visual C++ runtime the package must carry, at least as new as the newest
# linker among the other DLLs.
$runtimeFiles = @(
    'msvcp140.dll',
    'vcruntime140.dll',
    'vcruntime140_1.dll'
)
# Every runtime file msix may copy; none of them counts as an app library.
$runtimeNamePattern = '^(concrt140|msvcp140(_[a-z0-9_]+)?|vccorlib140|vcruntime140(_[a-z0-9]+)?)\.dll$'

# The linker version from the PE optional header.
function Get-LinkerVersion([string]$Path) {
    $reader = New-Object System.IO.BinaryReader([System.IO.File]::OpenRead($Path))
    try {
        $stream = $reader.BaseStream
        if ($stream.Length -lt 64 -or $reader.ReadUInt16() -ne 0x5A4D) { return $null }
        $stream.Position = 0x3C
        $peOffset = $reader.ReadInt32()
        if ($peOffset -lt 0 -or $peOffset + 28 -gt $stream.Length) { return $null }
        $stream.Position = $peOffset
        if ($reader.ReadUInt32() -ne 0x4550) { return $null }
        # 20 bytes of file header, then the optional header: magic, major, minor.
        $stream.Position = $peOffset + 24 + 2
        $major = $reader.ReadByte()
        $minor = $reader.ReadByte()
        return New-Object System.Version([int]$major, [int]$minor)
    }
    finally {
        $reader.Dispose()
    }
}

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

if (-not (Test-Path -LiteralPath $MsixPath -PathType Leaf)) {
    throw "package not found: $MsixPath"
}
$packagePath = (Resolve-Path -LiteralPath $MsixPath).ProviderPath

$failures = New-Object System.Collections.Generic.List[string]
$temp = Join-Path ([System.IO.Path]::GetTempPath()) "msix-check-$([guid]::NewGuid())"
New-Item -ItemType Directory $temp | Out-Null
$zip = $null
try {
    $zip = [System.IO.Compression.ZipFile]::OpenRead($packagePath)
    # Package path -> entry. makeappx percent-encodes some entry names.
    $entries = @{}
    foreach ($entry in $zip.Entries) {
        $entries[[uri]::UnescapeDataString($entry.FullName)] = $entry
    }

    # ---- Manifest ----
    if (-not $entries.ContainsKey('AppxManifest.xml')) {
        throw 'AppxManifest.xml is missing: not an MSIX package'
    }
    $manifestReader = New-Object System.IO.StreamReader($entries['AppxManifest.xml'].Open())
    try {
        [xml]$manifest = $manifestReader.ReadToEnd()
    }
    finally {
        $manifestReader.Dispose()
    }
    $identity = $manifest.Package.Identity
    if ($identity.Name -cne $IdentityName) {
        $failures.Add("identity name is '$($identity.Name)', expected '$IdentityName'")
    }
    if ($identity.Publisher -cne $Publisher) {
        $failures.Add("publisher is '$($identity.Publisher)', expected '$Publisher'")
    }
    if ($identity.Version -cne "$Version.0") {
        $failures.Add("version is '$($identity.Version)', expected '$Version.0'")
    }
    $actualMin = $manifest.Package.Dependencies.TargetDeviceFamily.MinVersion
    if ($actualMin -cne $MinVersion) {
        $failures.Add("minimum Windows version is '$actualMin', expected '$MinVersion'")
    }

    # ---- Files ----
    foreach ($file in $requiredFiles + $runtimeFiles + $licenceFiles) {
        if (-not $entries.ContainsKey($file) -or $entries[$file].Length -eq 0) {
            $failures.Add("required file is missing or empty: $file")
        }
    }
    foreach ($path in $entries.Keys) {
        $leaf = $path.Split('/')[-1]
        if (@($forbiddenFiles | Where-Object { $leaf -like $_ }).Count -gt 0) {
            $failures.Add("file must not ship: $path")
        }
    }

    # ---- ProductName ----
    # It names the data folder under %APPDATA%; a package that shares it with an
    # unpackaged build can hang on start-up (SEC-13). The names match
    # windows-package.ps1; any other identity is the Store one.
    $expectedProduct = 'Elmenshawy Math'
    if ($IdentityName -ceq 'Elmenshawy.Math.Dev') { $expectedProduct = 'Elmenshawy Math Dev' }
    if ($IdentityName -ceq 'Elmenshawy.Math.Staging') { $expectedProduct = 'Elmenshawy Math Staging' }
    if ($entries.ContainsKey('elmenshawy_math.exe')) {
        $exe = Join-Path $temp 'app.exe'
        [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entries['elmenshawy_math.exe'], $exe)
        $product = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($exe).ProductName
        if ($product -cne $expectedProduct) {
            $failures.Add("ProductName is '$product', expected '$expectedProduct'")
        }
    }

    # ---- Visual C++ runtime ----
    if ($SkipRuntimeCheck) {
        Write-Host 'warning: runtime check skipped (-SkipRuntimeCheck); this package is not proven to start'
    }
    else {
        $extracted = @{}
        foreach ($path in @($entries.Keys | Where-Object { $_ -like '*.dll' })) {
            $target = Join-Path $temp "$($extracted.Count).dll"
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entries[$path], $target)
            $extracted[$path] = $target
        }

        $newest = $null
        $newestName = $null
        foreach ($path in $extracted.Keys) {
            if ($path.Split('/')[-1] -match $runtimeNamePattern) { continue }
            $linker = Get-LinkerVersion $extracted[$path]
            if ($null -eq $linker) {
                $failures.Add("cannot read the linker version of $path")
            }
            elseif ($null -eq $newest -or $linker -gt $newest) {
                $newest = $linker
                $newestName = $path
            }
        }

        if ($null -ne $newest) {
            Write-Host "newest linker: $newest ($newestName)"
            foreach ($file in $runtimeFiles) {
                if (-not $extracted.ContainsKey($file)) { continue }  # reported as missing
                $info = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($extracted[$file])
                $runtime = New-Object System.Version($info.FileMajorPart, $info.FileMinorPart)
                if ($runtime -lt $newest) {
                    $failures.Add("runtime too old: $file is $($info.FileVersion), but $newestName needs $newest or newer")
                }
            }
        }
    }
}
finally {
    if ($null -ne $zip) { $zip.Dispose() }
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host "FAIL: $_" }
    exit 1
}
Write-Host "package check passed: $packagePath"
exit 0
