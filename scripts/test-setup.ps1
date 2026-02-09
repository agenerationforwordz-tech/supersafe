# =====================================================
# TEST SETUP - Verify SuperSafe is working
# =====================================================
# SuperSafe v1.1
# Copyright (c) 2026 A Generation Forwordz Foundation (501c3)
# https://github.com/agenerationforwordz-tech/supersafe
# Licensed under PolyForm Noncommercial 1.0.0 - Do not sell.
# =====================================================
# Drops a safe test file and a dangerous test file into
# your staging folder so you can verify the full pipeline.
# Run the watcher FIRST, then run this script.
# =====================================================

# ==========================================
# LOAD CONFIG
# ==========================================
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$configPath = Join-Path (Split-Path -Parent $scriptDir) "config.json"

if (-not (Test-Path $configPath)) {
    Write-Host "[ERROR] config.json not found at: $configPath" -ForegroundColor Red
    Write-Host "Copy config.example.json to config.json and fill in your paths." -ForegroundColor Yellow
    pause
    exit 1
}

try {
    $config = Get-Content $configPath -Raw | ConvertFrom-Json
} catch {
    Write-Host "[ERROR] config.json is not valid JSON: $_" -ForegroundColor Red
    pause
    exit 1
}
$stagingPath = $config.staging_folder

Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "  SUPERSAFE TEST - Verify Your Setup" -ForegroundColor Cyan
Write-Host "================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "  Staging folder: $stagingPath" -ForegroundColor Yellow
Write-Host ""

# Verify staging path exists
if (-not (Test-Path $stagingPath)) {
    Write-Host "[ERROR] Staging folder not found: $stagingPath" -ForegroundColor Red
    Write-Host "Make sure your config.json staging_folder path exists." -ForegroundColor Yellow
    pause
    exit 1
}

Write-Host "Make sure the watcher (security-gate-watcher.ps1) is running" -ForegroundColor Yellow
Write-Host "in another terminal before continuing!" -ForegroundColor Yellow
Write-Host ""
Write-Host "Press any key to start the test..." -ForegroundColor Gray
pause | Out-Null

# ==========================================
# TEST 1: SAFE FILE (should pass review)
# ==========================================
Write-Host ""
Write-Host "================================================" -ForegroundColor Green
Write-Host "  TEST 1: Dropping a SAFE file" -ForegroundColor Green
Write-Host "================================================" -ForegroundColor Green
Write-Host ""
Write-Host "  File: SpotifySetup.exe (fake, 150KB)" -ForegroundColor White
Write-Host "  Expected verdict: SAFE" -ForegroundColor Green
Write-Host ""

$safeFile = Join-Path $stagingPath "SpotifySetup.exe"
# Create a fake file that looks like a reasonable installer size
$fakeContent = [byte[]]::new(150KB)
[System.IO.File]::WriteAllBytes($safeFile, $fakeContent)

Write-Host "  Dropped! Watch the watcher terminal for the verdict." -ForegroundColor Cyan
Write-Host ""
Write-Host "  Waiting 30 seconds for review to complete..." -ForegroundColor Gray

Start-Sleep -Seconds 30

# ==========================================
# TEST 2: DANGEROUS FILE (should fail review)
# ==========================================
Write-Host ""
Write-Host "================================================" -ForegroundColor Red
Write-Host "  TEST 2: Dropping a DANGEROUS file" -ForegroundColor Red
Write-Host "================================================" -ForegroundColor Red
Write-Host ""
Write-Host "  File: Steamm-Crack-Activator.exe (fake, 15KB)" -ForegroundColor White
Write-Host "  Expected verdict: DANGEROUS" -ForegroundColor Red
Write-Host "  Reasons: Misspelled (Steamm), crack/activator, tiny size" -ForegroundColor White
Write-Host ""

$dangerousFile = Join-Path $stagingPath "Steamm-Crack-Activator.exe"
# Create a suspiciously small file
$fakeContent = [byte[]]::new(15KB)
[System.IO.File]::WriteAllBytes($dangerousFile, $fakeContent)

Write-Host "  Dropped! Watch the watcher terminal for the verdict." -ForegroundColor Cyan
Write-Host ""
Write-Host "  Waiting 30 seconds for review to complete..." -ForegroundColor Gray

Start-Sleep -Seconds 30

# ==========================================
# RESULTS
# ==========================================
Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "  TEST COMPLETE - Check Results" -ForegroundColor Cyan
Write-Host "================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "  Check the watcher terminal output for:" -ForegroundColor White
Write-Host ""
Write-Host "  Test 1 (SpotifySetup.exe):" -ForegroundColor Green
Write-Host "    - Should show SAFE verdict" -ForegroundColor White
Write-Host "    - File should be in your approved folder" -ForegroundColor White
Write-Host ""
Write-Host "  Test 2 (Steamm-Crack-Activator.exe):" -ForegroundColor Red
Write-Host "    - Should show DANGEROUS verdict" -ForegroundColor White
Write-Host "    - File should be DELETED from quarantine" -ForegroundColor White
Write-Host ""

# Check approved folder for the safe file
$approvedPath = $config.approved_folder
$approvedFiles = Get-ChildItem -Path $approvedPath -Filter "*Spotify*" -ErrorAction SilentlyContinue
if ($approvedFiles) {
    Write-Host "  [PASS] SpotifySetup found in approved folder!" -ForegroundColor Green
} else {
    Write-Host "  [????] SpotifySetup not found in approved folder yet" -ForegroundColor Yellow
    Write-Host "         (It may still be processing - check the watcher)" -ForegroundColor Gray
}

# Check verdict logs
$verdictLogDir = $config.verdict_log_folder
$recentLogs = Get-ChildItem -Path $verdictLogDir -Filter "*.txt" -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 5
if ($recentLogs) {
    Write-Host ""
    Write-Host "  Recent verdict logs:" -ForegroundColor Magenta
    foreach ($log in $recentLogs) {
        Write-Host "    $($log.Name)" -ForegroundColor Gray
    }
}

Write-Host ""
Write-Host "If both tests passed, your SuperSafe setup is working!" -ForegroundColor Green
Write-Host ""
pause
