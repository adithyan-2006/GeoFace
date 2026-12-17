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

$cloudflaredExe = Join-Path $ProjectRoot "cloudflared.exe"
if (-not (Test-Path $cloudflaredExe)) {
    $cloudflaredExe = "cloudflared"
}

Write-Host "[2/2] Starting Cloudflare Quick Tunnel to http://localhost:80 ..." -ForegroundColor Yellow
Write-Host "      Copy the *.trycloudflare.com URL below and append /api" -ForegroundColor Gray
Write-Host "      (e.g. https://xxxx.trycloudflare.com/api) into the App Server Settings." -ForegroundColor Gray
Write-Host ""

& $cloudflaredExe tunnel --url http://localhost:80
