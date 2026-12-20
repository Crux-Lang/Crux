# scripts/install.ps1: Fail-closed Windows PowerShell installer for Crux
# Enforces TLS 1.2/1.3 and mandatory SHA-256 verification against SHA256SUMS.txt.

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls13

$Version    = if ($env:CRUX_VERSION)     { $env:CRUX_VERSION }     else { "0.1.0" }
$RepoUrl    = if ($env:CRUX_REPO)        { $env:CRUX_REPO }        else { "https://github.com/crux-lang/crux/releases/download/v$Version" }
$InstallDir = if ($env:CRUX_INSTALL_DIR) { $env:CRUX_INSTALL_DIR } else { Join-Path $env:LOCALAPPDATA "crux\bin" }
$Asset      = "crux-windows-x86_64.exe"

$TmpDir = Join-Path ([IO.Path]::GetTempPath()) ("crux-install-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $TmpDir | Out-Null

try {
    $BinPath  = Join-Path $TmpDir $Asset
    $SumsPath = Join-Path $TmpDir "SHA256SUMS.txt"

    if ($env:CRUX_LOCAL_DIR) {
        Copy-Item -Path (Join-Path $env:CRUX_LOCAL_DIR $Asset) -Destination $BinPath
        Copy-Item -Path (Join-Path $env:CRUX_LOCAL_DIR "SHA256SUMS.txt") -Destination $SumsPath
    } else {
        Invoke-WebRequest -Uri "$RepoUrl/$Asset" -OutFile $BinPath -UseBasicParsing
        Invoke-WebRequest -Uri "$RepoUrl/SHA256SUMS.txt" -OutFile $SumsPath -UseBasicParsing
    }

    $Expected = $null
    foreach ($Line in Get-Content $SumsPath) {
        $Parts = $Line -split '\s+'
        if ($Parts.Length -ge 2 -and ($Parts[1] -eq $Asset -or $Parts[1] -eq "*$Asset")) {
            $Expected = $Parts[0].ToLowerInvariant()
            break
        }
    }
    if (-not $Expected) {
        throw "SHA256SUMS.txt does not list $Asset (fail-closed)"
    }
    $Actual = (Get-FileHash -Path $BinPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($Actual -ne $Expected) {
        throw "SHA-256 mismatch for $Asset (expected $Expected, actual $Actual)"
    }

    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
    Copy-Item -Path $BinPath -Destination (Join-Path $InstallDir "crux.exe") -Force
    Write-Host "[PASS] Verified SHA-256 and installed crux.exe to $InstallDir"
} finally {
    Remove-Item -Path $TmpDir -Recurse -Force -ErrorAction SilentlyContinue
}
