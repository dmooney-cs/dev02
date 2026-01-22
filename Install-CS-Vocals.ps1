#requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# ============================================================
# CS Vocals Bootstrap Installer (Download -> Extract -> Unblock -> Launch)
# ============================================================

$ZipUrl      = "https://github.com/dmooney-cs/dev02/raw/refs/heads/main/CS-Vocals-App.zip"
$InstallRoot = "C:\CS-vocals"
$AppRoot     = Join-Path $InstallRoot "app"
$DownloadDir = Join-Path $InstallRoot "downloads"
$ZipPath     = Join-Path $DownloadDir "CS-Vocals-App.zip"
$MainScript  = Join-Path $AppRoot "CS-Vocals.ps1"

function Ensure-Folder([string]$Path) {
  if (!(Test-Path $Path)) { New-Item -ItemType Directory -Path $Path | Out-Null }
}

function Enable-Tls12 {
  try {
    # Ensure modern TLS for GitHub downloads on older Windows / PS 5.1
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.ServicePointManager]::SecurityProtocol
  } catch {}
}

function Download-File([string]$Url, [string]$OutFile) {
  Write-Host "Downloading:"
  Write-Host "  $Url"
  Write-Host "To:"
  Write-Host "  $OutFile"
  Write-Host ""

  Enable-Tls12

  try {
    # Fast path
    Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing
    return
  } catch {
    Write-Host "Invoke-WebRequest failed, trying BITS..." -ForegroundColor Yellow
  }

  # Fallback: BITS (more resilient on flaky networks)
  try {
    Start-BitsTransfer -Source $Url -Destination $OutFile -ErrorAction Stop
  } catch {
    throw "Download failed using both Invoke-WebRequest and BITS. Last error: $($_.Exception.Message)"
  }
}

function Extract-Zip([string]$ZipFile, [string]$DestFolder) {
  Add-Type -AssemblyName System.IO.Compression.FileSystem | Out-Null
  Write-Host "Extracting zip to:"
  Write-Host "  $DestFolder"
  Write-Host ""

  # Overwrite existing files if present
  [System.IO.Compression.ZipFile]::ExtractToDirectory($ZipFile, $DestFolder, $true)
}

function Unblock-Folder([string]$Folder) {
  Write-Host "Unblocking downloaded files under:"
  Write-Host "  $Folder"
  Write-Host ""
  Get-ChildItem -Path $Folder -Recurse -File -ErrorAction SilentlyContinue |
    ForEach-Object {
      try { Unblock-File -Path $_.FullName -ErrorAction Stop } catch {}
    }
}

# ============================================================
# 1) Create required folder structure (forced root)
# ============================================================
Write-Host "Installing CS Vocals under:"
Write-Host "  $InstallRoot"
Write-Host ""

$folders = @(
  $InstallRoot,
  $AppRoot,
  $DownloadDir,
  (Join-Path $InstallRoot "bin"),
  (Join-Path $InstallRoot "models"),
  (Join-Path $InstallRoot "models\whisper"),
  (Join-Path $InstallRoot "models\llm"),
  (Join-Path $InstallRoot "temp"),
  (Join-Path $InstallRoot "jobs"),
  (Join-Path $InstallRoot "logs")
)

foreach ($f in $folders) { Ensure-Folder $f }

# ============================================================
# 2) Download zip
# ============================================================
Download-File -Url $ZipUrl -OutFile $ZipPath

if (!(Test-Path $ZipPath)) {
  throw "Download finished but zip not found: $ZipPath"
}

Write-Host "Downloaded zip size: $([Math]::Round((Get-Item $ZipPath).Length / 1MB, 2)) MB"
Write-Host ""

# ============================================================
# 3) Extract into C:\CS-vocals\app
# ============================================================
Extract-Zip -ZipFile $ZipPath -DestFolder $AppRoot

# ============================================================
# 4) Unblock extracted files (prevents 'downloaded from internet' warnings)
# ============================================================
Unblock-Folder -Folder $AppRoot

# ============================================================
# 5) Launch tool
# ============================================================
if (!(Test-Path $MainScript)) {
  throw "Main script not found after extract: $MainScript"
}

Write-Host "Launching CS Vocals:"
Write-Host "  $MainScript"
Write-Host ""

# Launch in a new PowerShell so this installer can exit cleanly
Start-Process -FilePath "powershell.exe" -ArgumentList @(
  "-ExecutionPolicy", "Bypass",
  "-NoProfile",
  "-File", "`"$MainScript`""
)

Write-Host "Done."
Write-Host ""
Write-Host "Notes:"
Write-Host "  - Place required tools in: C:\CS-vocals\bin\"
Write-Host "    (ffmpeg.exe, ffprobe.exe, whisper-cli.exe, optional llama-cli.exe)"
Write-Host "  - Models go in: C:\CS-vocals\models\whisper\ and C:\CS-vocals\models\llm\"
