# scripts/install.ps1: Fail-closed Windows PowerShell installer for Crux
# Enforces TLS 1.2/1.3 and mandatory SHA-256 verification against SHA256SUMS.txt.
# Supports local offline verification mode via `$env:CRUX_LOCAL_DIR = "C:\path\to\dist"`.

$ErrorActionPreference = "Stop"
$OldProgress = $ProgressPreference
$ProgressPreference = "SilentlyContinue"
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

function Test-PathHasDir {
    param([string]$PathStr, [string]$Dir)
    if (-not $PathStr) { return $false }
    $Target = $Dir.TrimEnd('\')
    foreach ($Entry in ($PathStr -split ';')) {
        if ($Entry.Trim().TrimEnd('\') -ieq $Target) { return $true }
    }
    return $false
}

function Install-BinarySafe {
    param([string]$Src, [string]$Dest)
    $OldPath = "$Dest.old"
    Remove-Item -Path $OldPath -Force -ErrorAction SilentlyContinue
    try {
        Copy-Item -Path $Src -Destination $Dest -Force
        return
    } catch {
        # Windows locks running executables (e.g. `crux lsp` spawned by VS Code).
        Get-Process -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -and ($_.Path -ieq $Dest) } |
            Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 250
        try {
            Copy-Item -Path $Src -Destination $Dest -Force
            return
        } catch {
            if (Test-Path $Dest) {
                Move-Item -Path $Dest -Destination $OldPath -Force
            }
            Copy-Item -Path $Src -Destination $Dest -Force
            Remove-Item -Path $OldPath -Force -ErrorAction SilentlyContinue
        }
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
    $CruxExe = Join-Path $InstallDir "crux.exe"
    Install-BinarySafe -Src $BinPath -Dest $CruxExe
    Write-Host "[PASS] Verified SHA-256 and installed crux.exe to $InstallDir"

    $ToolsExpected = Get-ExpectedHash -SumsFile $SumsPath -AssetName $ToolsAsset
    if ($ToolsExpected) {
        $ToolsPath = Join-Path $TmpDir $ToolsAsset
        Fetch-ReleaseFile -Name $ToolsAsset -Dest $ToolsPath
        $ToolsActual = (Get-FileHash -Path $ToolsPath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($ToolsActual -ne $ToolsExpected) {
            throw "SHA-256 mismatch for $ToolsAsset (expected $ToolsExpected, actual $ToolsActual)"
        }
        Install-BinarySafe -Src $ToolsPath -Dest (Join-Path $InstallDir "crux-tools.exe")
        Write-Host "[PASS] Verified SHA-256 and installed crux-tools.exe to $InstallDir"
    }

    $StdAsset = "crux-std.zip"
    $StdExpected = Get-ExpectedHash -SumsFile $SumsPath -AssetName $StdAsset
    if ($StdExpected) {
        $StdZip = Join-Path $TmpDir $StdAsset
        Fetch-ReleaseFile -Name $StdAsset -Dest $StdZip
        $StdActual = (Get-FileHash -Path $StdZip -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($StdActual -ne $StdExpected) {
            throw "SHA-256 mismatch for $StdAsset (expected $StdExpected, actual $StdActual)"
        }
        $Leaf = Split-Path $InstallDir -Leaf
        $ShareDir = if ($Leaf -ieq "bin") {
            Join-Path (Split-Path $InstallDir -Parent) "share\crux"
        } else {
            Join-Path $InstallDir "share\crux"
        }
        New-Item -ItemType Directory -Path $ShareDir -Force | Out-Null
        Expand-Archive -Path $StdZip -DestinationPath $ShareDir -Force
        Write-Host "[PASS] Verified SHA-256 and installed Crux stdlib to $ShareDir"
    }

    if ($env:CRUX_NO_MODIFY_PATH -ne "1") {
        if (-not (Test-PathHasDir -PathStr $env:Path -Dir $InstallDir)) {
            $env:Path = "$InstallDir;$env:Path"
        }
        if (-not $env:CRUX_LOCAL_DIR) {
            $UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
            if (-not (Test-PathHasDir -PathStr $UserPath -Dir $InstallDir)) {
                $NewUserPath = if ([string]::IsNullOrWhiteSpace($UserPath)) { $InstallDir } else { "$UserPath;$InstallDir" }
                [Environment]::SetEnvironmentVariable("Path", $NewUserPath, "User")
                Write-Host "[PASS] Added $InstallDir to your User PATH (active now and in new terminals)"
            }
        }
    }

    & $CruxExe version
} finally {
    $ProgressPreference = $OldProgress
    Remove-Item -Path $TmpDir -Recurse -Force -ErrorAction SilentlyContinue
}
