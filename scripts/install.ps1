# scripts/install.ps1: Fail-closed Windows PowerShell installer for Crux
# Enforces TLS 1.2/1.3 and mandatory SHA-256 verification against SHA256SUMS.txt.
# Supports local offline verification mode via `$env:CRUX_LOCAL_DIR = "C:\path\to\dist"`.

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls13

$Version    = if ($env:CRUX_VERSION)     { $env:CRUX_VERSION }     else { "0.1.0" }
$RepoUrl    = if ($env:CRUX_REPO)        { $env:CRUX_REPO }
              elseif ($Version -eq "latest") { "https://github.com/Crux-Lang/Crux/releases/latest/download" }
              else { "https://github.com/Crux-Lang/Crux/releases/download/v$Version" }
$InstallDir = if ($env:CRUX_INSTALL_DIR) { $env:CRUX_INSTALL_DIR } else { Join-Path $env:LOCALAPPDATA "crux\bin" }
$Asset      = "crux-windows-x86_64.exe"
$ToolsAsset = "crux-tools-windows-x86_64.exe"

$TmpDir = Join-Path ([IO.Path]::GetTempPath()) ("crux-install-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $TmpDir | Out-Null

function Get-ExpectedHash {
    param([string]$SumsFile, [string]$AssetName)
    foreach ($Line in Get-Content $SumsFile) {
        $Parts = $Line.Trim() -split '\s+'
        if ($Parts.Length -ge 2 -and ($Parts[1] -eq $AssetName -or $Parts[1] -eq "*$AssetName")) {
            return $Parts[0].ToLowerInvariant()
        }
    }
    return $null
}

function Fetch-ReleaseFile {
    param([string]$Name, [string]$Dest)
    if ($env:CRUX_LOCAL_DIR) {
        Copy-Item -Path (Join-Path $env:CRUX_LOCAL_DIR $Name) -Destination $Dest
    } else {
        Invoke-WebRequest -Uri "$RepoUrl/$Name" -OutFile $Dest -UseBasicParsing
    }
}

try {
    $SumsPath = Join-Path $TmpDir "SHA256SUMS.txt"
    Fetch-ReleaseFile -Name "SHA256SUMS.txt" -Dest $SumsPath

    $Expected = Get-ExpectedHash -SumsFile $SumsPath -AssetName $Asset
    if (-not $Expected) {
        throw "SHA256SUMS.txt does not list $Asset (fail-closed)"
    }
    $BinPath = Join-Path $TmpDir $Asset
    Fetch-ReleaseFile -Name $Asset -Dest $BinPath
    $Actual = (Get-FileHash -Path $BinPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($Actual -ne $Expected) {
        throw "SHA-256 mismatch for $Asset (expected $Expected, actual $Actual)"
    }

    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
    Copy-Item -Path $BinPath -Destination (Join-Path $InstallDir "crux.exe") -Force
    Write-Host "[PASS] Verified SHA-256 and installed crux.exe to $InstallDir"

    $ToolsExpected = Get-ExpectedHash -SumsFile $SumsPath -AssetName $ToolsAsset
    if ($ToolsExpected) {
        $ToolsPath = Join-Path $TmpDir $ToolsAsset
        Fetch-ReleaseFile -Name $ToolsAsset -Dest $ToolsPath
        $ToolsActual = (Get-FileHash -Path $ToolsPath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($ToolsActual -ne $ToolsExpected) {
            throw "SHA-256 mismatch for $ToolsAsset (expected $ToolsExpected, actual $ToolsActual)"
        }
        Copy-Item -Path $ToolsPath -Destination (Join-Path $InstallDir "crux-tools.exe") -Force
        Write-Host "[PASS] Verified SHA-256 and installed crux-tools.exe to $InstallDir"
    }

    if (-not (($env:Path -split ';') -contains $InstallDir)) {
        Write-Host "Note: add $InstallDir to your PATH:"
        Write-Host "  setx PATH `"`$env:PATH;$InstallDir`""
    }
} finally {
    Remove-Item -Path $TmpDir -Recurse -Force -ErrorAction SilentlyContinue
}
