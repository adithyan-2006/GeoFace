# ==============================================================================
# GeoFace - Local One-Key Startup Script (VS Code Ctrl+Shift+B)
# Ensures Docker Desktop is running, verifies web assets, starts stack,
# and waits until the local API & portals are healthy.
# ==============================================================================

$ErrorActionPreference = "Continue"
$ProjectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $ProjectRoot

Write-Host ""
Write-Host "==================================================" -ForegroundColor Cyan
Write-Host "  GeoFace - Starting Local Environment" -ForegroundColor Cyan
Write-Host "==================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Verify .env exists
if (-not (Test-Path ".env")) {
    if (Test-Path ".env.example") {
        Copy-Item ".env.example" ".env"
        Write-Host "[WARN] Created .env from .env.example. Verify secrets inside .env." -ForegroundColor Yellow
    } else {
        Write-Host "[ERROR] .env file is missing." -ForegroundColor Red
        exit 1
    }
}

# 2. Ensure Docker daemon is running
Write-Host "[1/4] Checking Docker Desktop..." -ForegroundColor Yellow
$dockerReady = $false
$null = docker info 2>$null
if ($LASTEXITCODE -eq 0) {
    $dockerReady = $true
} else {
    $dockerExe = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
    if (Test-Path $dockerExe) {
        Write-Host "      Docker Desktop is not running. Launching Docker Desktop..." -ForegroundColor Yellow
        Start-Process $dockerExe
    } else {
        Write-Host "      Starting Docker Desktop via CLI..." -ForegroundColor Yellow
        Start-Process "docker" -ArgumentList "desktop start" -WindowStyle Hidden
    }

    $maxWait = 120
    $elapsed = 0
    while ($elapsed -lt $maxWait) {
        Start-Sleep -Seconds 3
        $elapsed += 3
        $null = docker info 2>$null
        if ($LASTEXITCODE -eq 0) {
            $dockerReady = $true
            break
        }
        Write-Host "      Waiting for Docker engine... (${elapsed}s/${maxWait}s)" -ForegroundColor DarkGray
    }
}

if (-not $dockerReady) {
    Write-Host "[ERROR] Docker Desktop did not become ready within 120s." -ForegroundColor Red
    exit 1
}
Write-Host "      Docker engine is ready." -ForegroundColor Green

# 3. Ensure Flutter Web build exists for Nginx /teacher/
if (-not (Test-Path "mobile\build\web\index.html")) {
    Write-Host "[2/4] Building Flutter Web portal (first run)..." -ForegroundColor Yellow
    Push-Location "mobile"
    try {
        flutter build web --release
        if ($LASTEXITCODE -ne 0) {
            throw "flutter build web failed."
        }
    } finally {
        Pop-Location
    }
    Write-Host "      Flutter Web build complete." -ForegroundColor Green
} else {
    Write-Host "[2/4] Flutter Web build found (mobile/build/web)." -ForegroundColor Green
}

# 4. Start Docker Compose stack
Write-Host "[3/4] Starting Docker containers (proxy, api, db, redis)..." -ForegroundColor Yellow
docker-compose up -d --remove-orphans
if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] docker-compose up -d failed." -ForegroundColor Red
    exit 1
}

# 5. Wait for API health check through Nginx
Write-Host "[4/4] Waiting for local API health check..." -ForegroundColor Yellow
$healthy = $false
for ($i = 0; $i -lt 30; $i++) {
    try {
        $resp = Invoke-WebRequest -Uri "http://localhost/api/health" -UseBasicParsing -TimeoutSec 3
        if ($resp.StatusCode -eq 200) {
            $healthy = $true
            break
        }
    } catch {
        # API still booting
    }
    Start-Sleep -Seconds 2
}

Write-Host ""
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
Write-Host ""

$lanIp = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.InterfaceAlias -match "^(Wi-Fi|Ethernet)" -and $_.InterfaceAlias -notmatch "vEthernet|WSL|Hyper-V" -and $_.IPAddress -notmatch "^169\.254\." } |
    Select-Object -First 1 -ExpandProperty IPAddress)

if ($healthy) {
    Write-Host "==================================================" -ForegroundColor Green
    Write-Host "  GeoFace Local Stack is LIVE!" -ForegroundColor Green
    Write-Host "  Admin Portal:   http://localhost/admin/" -ForegroundColor White
    Write-Host "  Teacher Portal: http://localhost/teacher/" -ForegroundColor White
    Write-Host "  API Health:     http://localhost/api/health" -ForegroundColor White
    if ($lanIp) {
        Write-Host "  Mobile App URL: http://${lanIp}/api" -ForegroundColor Cyan
    }
    Write-Host "==================================================" -ForegroundColor Green
    Write-Host ""
} else {
    Write-Host "[WARN] Containers started, but /api/health is still warming up." -ForegroundColor Yellow
    Write-Host "       Check logs with: docker logs geoface_api" -ForegroundColor Yellow
}
