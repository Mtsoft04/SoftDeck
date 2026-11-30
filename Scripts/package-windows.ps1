[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('x64','arm64')][string]$Architecture,
    [Parameter(Mandatory)][string]$Version,
    [string]$Compiler = 'ISCC.exe',
    [string]$Publisher,
    [string]$SigningThumbprint,
    [string]$TimestampUrl,
    [string]$SignTool = 'signtool.exe'
)
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') { throw 'Use a Windows build runner for Inno Setup.' }
$root = Split-Path $PSScriptRoot -Parent
$versionSource = Get-Content (Join-Path $root 'Config/Version.xcconfig') -Raw
$expected = [regex]::Match($versionSource, '(?m)^MARKETING_VERSION *= *([\d.]+)').Groups[1].Value
$build = [regex]::Match($versionSource, '(?m)^CURRENT_PROJECT_VERSION *= *(\d+)').Groups[1].Value
if ($Version -ne $expected -or $Version -notmatch '^\d+\.\d+\.\d+$' -or !$build) {
    throw 'Requested version does not match Config/Version.xcconfig.'
}
$payload = Join-Path $root "dist/windows-$Architecture/Release/publish"
$exe = Join-Path $payload 'SoftDeck.Windows.exe'
$machine = if ($Architecture -eq 'arm64') { 0xaa64 } else { 0x8664 }
foreach ($file in @($exe, (Join-Path $payload 'coreclr.dll'), (Join-Path $payload 'hostfxr.dll'))) {
    $bytes = [IO.File]::ReadAllBytes($file)
    if ($bytes.Length -lt 64 -or [BitConverter]::ToUInt16($bytes, 0) -ne 0x5a4d) {
        throw 'Invalid PE image.'
    }
    $offset = [BitConverter]::ToInt32($bytes, 60)
    if ($offset -lt 64 -or $offset -gt $bytes.Length - 6 -or
        [BitConverter]::ToUInt32($bytes, $offset) -ne 0x4550 -or
        [BitConverter]::ToUInt16($bytes, $offset + 4) -ne $machine) { throw 'Invalid PE architecture.' }
}
if ((Get-Item $exe).VersionInfo.FileVersion -ne "$Version.$build") { throw 'Invalid publish version.' }
foreach ($name in @('SoftDeck.Windows.dll','SoftDeck.Windows.runtimeconfig.json','PresentationFramework.dll',
                   'BouncyCastle.Cryptography.dll','QRCoder.dll')) {
    if (!(Test-Path -LiteralPath (Join-Path $payload $name) -PathType Leaf)) { throw "Missing $name" }
}
if ($Publisher -match '[\r\n"{}]') { throw 'Invalid publisher text.' }
if ($SigningThumbprint -and ($SigningThumbprint -notmatch '^[0-9a-fA-F]{40}$' -or
    $TimestampUrl -notmatch '^https://')) { throw 'Configure an exact signing certificate and HTTPS timestamp URL.' }
$base = Join-Path $root "dist/windows-$Architecture"
$output = Join-Path $base 'installer'
$staging = Join-Path $base ('.installer-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $staging | Out-Null
try {
    if ($SigningThumbprint) {
        $copy = Join-Path $staging 'payload'
        Copy-Item -LiteralPath $payload -Destination $copy -Recurse
        $payload = $copy
        & $SignTool sign /sha1 $SigningThumbprint /fd SHA256 /tr $TimestampUrl /td SHA256 (Join-Path $payload 'SoftDeck.Windows.exe')
        if ($LASTEXITCODE) { throw 'Application signing failed.' }
    }
    $definitions = @("/DReleaseVersion=$Version", "/DReleaseBuild=$build", "/DTargetArch=$Architecture",
                     "/DPayload=$payload", "/DOutputFolder=$staging")
    if ($Publisher) { $definitions += "/DPublisherName=$Publisher" }
    & $Compiler @definitions (Join-Path $root 'Apps/SoftDeck-Windows/Installer/SoftDeck.iss')
    if ($LASTEXITCODE) { throw "Inno Setup failed with exit code $LASTEXITCODE." }
    $name = "SoftDeck-Windows-v$Version-$Architecture-Setup.exe"
    $installer = Join-Path $staging $name
    $info = (Get-Item $installer).VersionInfo
    if ($info.FileVersion -ne "$Version.$build" -or $info.FileDescription -notlike "*($Architecture)*") {
        throw 'Installer metadata mismatch.'
    }
    if ($SigningThumbprint) {
        & $SignTool sign /sha1 $SigningThumbprint /fd SHA256 /tr $TimestampUrl /td SHA256 $installer
        if ($LASTEXITCODE) { throw 'Installer signing failed.' }
    }
    $signature = (Get-AuthenticodeSignature $installer).Status.ToString()
    if (($SigningThumbprint -and $signature -ne 'Valid') -or
        (!$SigningThumbprint -and $signature -ne 'NotSigned')) { throw 'Unexpected installer signature status.' }
    New-Item -ItemType Directory -Path $output -Force | Out-Null
    $hash = (Get-FileHash -Algorithm SHA256 $installer).Hash.ToLowerInvariant()
    "$hash  $name" | Set-Content -Encoding ascii (Join-Path $staging 'SHA256SUMS.txt')
    @{
        version = $Version
        sourceCommit = (& git -C $root rev-parse --verify HEAD 2>$null)
        architecture = $Architecture
        artifact = $name
        signing = $signature
    } | ConvertTo-Json | Set-Content -Encoding utf8 (Join-Path $staging 'build-identity.json')
    foreach ($item in @($name, 'SHA256SUMS.txt', 'build-identity.json')) {
        Move-Item -Force -LiteralPath (Join-Path $staging $item) -Destination (Join-Path $output $item)
    }
} finally {
    Remove-Item -Recurse -Force -LiteralPath $staging
}
