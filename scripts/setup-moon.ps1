#Requires -Version 7.2
# Install a pinned native SDK into a fresh directory for this shell only.
[CmdletBinding()]
param([string]$Destination = (Join-Path $PSScriptRoot '../.local/moon'))

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'This helper supports Windows and Linux x64 only.'
}
$release = '1.0.0-rc3%2B59b6157b9'
if ($IsWindows) {
    $sdk = 'moonbit-windows-x86_64.zip'
    $sdkHash = '185e2d51d0e8f64fbd08b78927f5f3ef10c88b7207adcb3771ecd3222edae1b2'
    $core = "core-$release.zip"
    $coreHash = 'c296c4cc51ad9f683c655687c7675af5aee628d781f499fe08b64330d9dc01ff'
    $curl = 'curl.exe'
} elseif ($IsLinux) {
    $sdk = 'moonbit-linux-x86_64.tar.gz'
    $sdkHash = '578dae6dfa7abb5d2a3e7c5072457daeacfeb0ae025623a987a576d43cc10e74'
    $core = "core-$release.tar.gz"
    $coreHash = '29b5deb23d0deee17dfac59f71a68e74df41d5c6fc3a94a8029a50404c88c5e8'
    $curl = 'curl'
} else {
    throw 'Use the MoonBit installer for your platform.'
}

function Expand-VerifiedMoonArchive {
    param([string]$RemotePath, [string]$Hash, [string]$Archive, [string]$Output)
    $uri = "https://cli.moonbitlang.com/$RemotePath"
    & $curl --fail --silent --show-error --location --proto '=https' --retry 3 --retry-all-errors --max-time 300 $uri --output $Archive
    if ($LASTEXITCODE) { throw "Download failed for $RemotePath" }
    if ((Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash -ne $Hash) {
        throw "Checksum mismatch for $RemotePath"
    }
    tar -xf $Archive -C $Output
    if ($LASTEXITCODE) { throw "Extraction failed for $RemotePath" }
}

if (Test-Path -LiteralPath $Destination) {
    throw "Destination already exists. Choose a new -Destination to avoid overwriting $Destination"
}
$root = (New-Item -ItemType Directory -Path $Destination).FullName
Expand-VerifiedMoonArchive "binaries/$release/$sdk" $sdkHash (Join-Path $root $sdk) $root
Expand-VerifiedMoonArchive "cores/$core" $coreHash (Join-Path $root $core) (Join-Path $root 'lib')
$bin = Join-Path $root 'bin'
if ($IsLinux) {
    $tools = Get-ChildItem -LiteralPath $bin -File -Recurse
    chmod u+x -- $tools.FullName
    if ($LASTEXITCODE) { throw 'Cannot mark the downloaded SDK tools executable.' }
}
$env:MOON_HOME = $root
$env:MOON_TOOLCHAIN_ROOT = $root
$env:PATH = $bin + [IO.Path]::PathSeparator + $env:PATH
moon -C (Join-Path $root 'lib/core') bundle --warn-list -a --all
if ($LASTEXITCODE) { throw 'Failed to bundle core.' }
moon version --all
if ($LASTEXITCODE) { throw 'Failed to start the installed SDK.' }
