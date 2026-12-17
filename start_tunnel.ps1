# ==============================================================================
# GeoFace - Local Cloudflare Quick Tunnel
# Exposes your local http://localhost:80 stack over HTTPS via trycloudflare.com
# without depending on any external domain or third-party tunnel token.
# ==============================================================================

$ProjectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $ProjectRoot

Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "   GeoFace - Cloudflare Quick Tunnel" -ForegroundColor Cyan
Write-Host "================================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "[1/2] Ensuring local Docker stack is running..." -ForegroundColor Yellow
docker-compose up -d

$localAppExe = Join-Path $env:LOCALAPPDATA "cloudflared\cloudflared.exe"
$programFilesExe = "C:\Program Files (x86)\cloudflared\cloudflared.exe"
if (Test-Path $localAppExe) {
    $cloudflaredExe = $localAppExe
} elseif (Test-Path $programFilesExe) {
    $cloudflaredExe = $programFilesExe
} else {
    $dir = Split-Path -Parent $localAppExe
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Write-Host "Downloading official cloudflared binary..." -ForegroundColor Yellow
    curl.exe -L -s -o $localAppExe "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.exe"
    $cloudflaredExe = $localAppExe
}

Write-Host "[2/2] Starting Cloudflare Quick Tunnel to http://localhost:80 ..." -ForegroundColor Yellow
Write-Host "      Copy the *.trycloudflare.com URL below and append /api" -ForegroundColor Gray
Write-Host "      (e.g. https://xxxx.trycloudflare.com/api) into the App Server Settings." -ForegroundColor Gray
Write-Host ""

& $cloudflaredExe tunnel --url http://localhost:80
