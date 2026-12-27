# Tests scripts/windows-package-check.ps1 against tiny fake packages.
# Run: powershell -File scripts/tests/windows-package-check.test.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$check = Join-Path (Split-Path $PSScriptRoot) 'windows-package-check.ps1'
$shell = (Get-Process -Id $PID).Path
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) "msix-check-test-$([guid]::NewGuid())"
New-Item -ItemType Directory $tmp | Out-Null

$publisher = 'CN=Elmenshawy, OID.2.25.311729368913984317654407730594956997722=1'
$runtimeFiles = 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll'
# The runtime files are real ones from this PC, for their version resources.
$oldestRuntime = $runtimeFiles | ForEach-Object {
    $info = (Get-Item (Join-Path $env:SystemRoot "System32\$_")).VersionInfo
    New-Object System.Version($info.FileMajorPart, $info.FileMinorPart)
} | Sort-Object | Select-Object -First 1

# The smallest bytes that carry a PE linker version.
function New-PeStub([System.Version]$Linker) {
    $bytes = New-Object byte[] 512
    $bytes[0] = 0x4D; $bytes[1] = 0x5A      # MZ
    $bytes[0x3C] = 0x80                     # offset of the PE header
    $bytes[0x80] = 0x50; $bytes[0x81] = 0x45  # PE\0\0
    $bytes[0x98] = 0x0B; $bytes[0x99] = 0x02  # PE32+ magic
    $bytes[0x9A] = [byte]$Linker.Major
    $bytes[0x9B] = [byte]$Linker.Minor
    return , $bytes
}

# The app exe needs a real version resource for its ProductName. The .NET
# Framework compiler is on every Windows PC and runner, under 5.1 and pwsh 7.
$csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$script:exeCache = @{}
function New-AppExe([string]$ProductName, [System.Version]$Linker) {
    if (-not $script:exeCache.ContainsKey($ProductName)) {
        $source = Join-Path $tmp "app$($script:exeCache.Count).cs"
        $target = [System.IO.Path]::ChangeExtension($source, '.exe')
        $code = 'class P { static void Main() {} }'
        if ($ProductName) {
            $code = "[assembly: System.Reflection.AssemblyProduct(`"$ProductName`")] $code"
        }
        Set-Content -LiteralPath $source -Value $code -Encoding UTF8
        & $csc /nologo "/out:$target" $source | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "csc failed for '$ProductName'" }
        $script:exeCache[$ProductName] = [System.IO.File]::ReadAllBytes($target)
    }
    $bytes = [byte[]]$script:exeCache[$ProductName].Clone()
    # Overwrite csc's linker version (PE optional header) with the one under test.
    $pe = [System.BitConverter]::ToInt32($bytes, 0x3C)
    $bytes[$pe + 26] = [byte]$Linker.Major
    $bytes[$pe + 27] = [byte]$Linker.Minor
    return , $bytes
}

function New-FakePackage([string]$Name, [hashtable]$Options) {
    $version = '1.2.3.0'
    $min = '10.0.19041.0'
    $linker = $oldestRuntime
    $product = 'Elmenshawy Math Staging'
    if ($Options.ContainsKey('Product')) { $product = $Options.Product }
    $identityName = 'Elmenshawy.Math.Staging'
    if ($Options.Identity) { $identityName = $Options.Identity }
    if ($Options.Version) { $version = $Options.Version }
    if ($Options.Min) { $min = $Options.Min }
    if ($Options.Linker) { $linker = $Options.Linker }

    $path = Join-Path $tmp "$Name.msix"
    $zip = [System.IO.Compression.ZipFile]::Open($path, 'Create')
    try {
        $files = @{}
        $files['AppxManifest.xml'] = [System.Text.Encoding]::UTF8.GetBytes(@"
<?xml version="1.0" encoding="utf-8"?>
<Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10">
  <Identity Name="$identityName" Version="$version" Publisher="$publisher" />
  <Dependencies><TargetDeviceFamily Name="Windows.Desktop" MinVersion="$min" /></Dependencies>
</Package>
"@)
        $files['elmenshawy_math.exe'] = New-AppExe $product $linker
        foreach ($file in 'mdk.dll', 'fvp.dll') {
            $files[$file] = New-PeStub $linker
        }
        foreach ($file in 'ffmpeg-notice.txt', 'ffmpeg-lgpl-2.1.txt', 'libmdk.txt') {
            $files["data/flutter_assets/assets/licenses/$file"] = [byte[]](0x78)
        }
        foreach ($file in $runtimeFiles) {
            $files[$file] = [System.IO.File]::ReadAllBytes((Join-Path $env:SystemRoot "System32\$file"))
        }
        if ($Options.Remove) { $files.Remove($Options.Remove) }
        if ($Options.Add) { $files[$Options.Add] = New-PeStub $linker }

        foreach ($file in $files.Keys) {
            $stream = $zip.CreateEntry($file).Open()
            $stream.Write($files[$file], 0, $files[$file].Length)
            $stream.Dispose()
        }
    }
    finally {
        $zip.Dispose()
    }
    return $path
}

$script:fails = 0
function Test-Check([string]$Name, [int]$Exit, [string]$Message, [hashtable]$Package = @{},
    [string]$Identity = 'Elmenshawy.Math.Staging', [string[]]$Extra = @(),
    [string]$ExpectedPublisher = $publisher) {
    $msix = New-FakePackage $Name $Package
    $output = & $shell -NoProfile -ExecutionPolicy Bypass -File $check -MsixPath $msix `
        -IdentityName $Identity -Publisher $ExpectedPublisher -Version 1.2.3 @Extra | Out-String
    # Long lines may be wrapped by the child console; match without the breaks.
    $flat = $output -replace '\r?\n', ''
    if ($LASTEXITCODE -eq $Exit -and $flat.Contains($Message)) {
        Write-Host "ok   $Name"
    }
    else {
        Write-Host "FAIL $Name (exit $LASTEXITCODE, want $Exit and '$Message')"
        Write-Host $output
        $script:fails++
    }
}

$newer = New-Object System.Version($oldestRuntime.Major, ($oldestRuntime.Minor + 1))
try {
    Test-Check 'good' 0 'package check passed'
    Test-Check 'wrong_identity' 1 'identity name is' -Identity 'Elmenshawy.Math.Dev'
    Test-Check 'identity_case' 1 'identity name is' -Identity 'elmenshawy.math.staging'
    Test-Check 'wrong_publisher' 1 'publisher is' -ExpectedPublisher 'CN=Someone Else'
    Test-Check 'wrong_version' 1 "version is '1.2.4.0'" @{ Version = '1.2.4.0' }
    Test-Check 'wrong_min_windows' 1 'minimum Windows version is' @{ Min = '10.0.17763.0' }
    Test-Check 'missing_dll' 1 'required file is missing or empty: mdk.dll' @{ Remove = 'mdk.dll' }
    Test-Check 'missing_runtime' 1 'required file is missing or empty: msvcp140.dll' @{ Remove = 'msvcp140.dll' }
    Test-Check 'missing_licence' 1 'required file is missing or empty: data/flutter_assets/assets/licenses/ffmpeg-lgpl-2.1.txt' `
        @{ Remove = 'data/flutter_assets/assets/licenses/ffmpeg-lgpl-2.1.txt' }
    Test-Check 'trimmed_dll' 1 'file must not ship: mdk-braw.dll' @{ Add = 'mdk-braw.dll' }
    Test-Check 'libass_dll' 1 'file must not ship: libass.dll' @{ Add = 'libass.dll' }
    Test-Check 'unpackaged_product' 1 "ProductName is 'Elmenshawy Math Unpackaged', expected 'Elmenshawy Math Staging'" `
        @{ Product = 'Elmenshawy Math Unpackaged' }
    Test-Check 'no_product' 1 "ProductName is" @{ Product = '' }
    Test-Check 'dev_product' 0 'package check passed' @{ Product = 'Elmenshawy Math Dev'; Identity = 'Elmenshawy.Math.Dev' } `
        -Identity 'Elmenshawy.Math.Dev'
    Test-Check 'prod_product' 0 'package check passed' @{ Product = 'Elmenshawy Math'; Identity = 'Contoso.Math' } `
        -Identity 'Contoso.Math'
    Test-Check 'product_skip_runtime' 1 'ProductName is' @{ Product = 'Elmenshawy Math' } -Extra '-SkipRuntimeCheck'
    Test-Check 'old_runtime' 1 'runtime too old' @{ Linker = $newer }
    Test-Check 'skip_runtime' 0 'runtime check skipped' @{ Linker = $newer } -Extra '-SkipRuntimeCheck'
}
finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force
}
if ($script:fails -gt 0) { exit 1 }
exit 0
