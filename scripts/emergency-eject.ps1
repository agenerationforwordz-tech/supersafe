# =====================================================
# EMERGENCY EJECT QUARANTINE DRIVE
# =====================================================
# SuperSafe v1.1
# Copyright (c) 2026 A Generation Forwordz Foundation (501c3)
# https://github.com/agenerationforwordz-tech/supersafe
# Licensed under PolyForm Noncommercial 1.0.0 - Do not sell.
# =====================================================
# Use this if a dangerous file cannot be deleted.
# This safely ejects the removable quarantine drive,
# physically isolating any threat.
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
    exit 1
}
$driveLetter = $config.emergency_eject_drive
$securityLog = $config.security_log

if (-not $driveLetter) {
    Write-Host "[ERROR] Missing 'emergency_eject_drive' in config.json" -ForegroundColor Red
    exit 1
}
$driveLetter = $driveLetter.ToUpper()
if ($driveLetter.Length -ne 1 -or $driveLetter -notmatch '^[A-Z]$') {
    Write-Host "[ERROR] emergency_eject_drive must be a single letter (e.g., 'F'), got: '$driveLetter'" -ForegroundColor Red
    exit 1
}
if (-not $securityLog) {
    Write-Host "[WARNING] No 'security_log' in config.json - events won't be logged" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "================================================" -ForegroundColor Red
Write-Host "  EMERGENCY EJECT​ - QUARANTINE DRIVE" -ForegroundColor Red
Write-Host "================================================" -ForegroundColor Red
Write-Host ""

# Check if drive exists
if (-not (Test-Path "${driveLetter}:\")) {
    Write-Host "[INFO] Drive ${driveLetter}:\ is already ejected or not present" -ForegroundColor Yellow
    exit 0
}

# SAFETY CHECK: Verify this is NOT the system drive
if ($driveLetter -eq $env:SystemDrive[0]) {
    Write-Host "[ABORT] Drive ${driveLetter}: is your SYSTEM DRIVE!" -ForegroundColor Red
    Write-Host "Check 'emergency_eject_drive' in config.json - it must be a removable drive." -ForegroundColor Yellow
    exit 1
}
try {
    $partition = Get-Partition -DriveLetter $driveLetter -ErrorAction Stop
    $disk = Get-Disk -Number $partition.DiskNumber -ErrorAction Stop
    if ($disk.IsSystem -or $disk.IsBoot) {
        Write-Host "[ABORT] Drive ${driveLetter}: is on your SYSTEM DISK!" -ForegroundColor Red
        Write-Host "Check 'emergency_eject_drive' in config.json - it must be a removable drive." -ForegroundColor Yellow
        exit 1
    }
} catch {
    Write-Host "[WARNING] Could not verify drive type - proceeding with caution" -ForegroundColor Yellow
}

Write-Host "Attempting to safely eject ${driveLetter}:\..." -ForegroundColor Yellow

# Method 1: Use Windows Shell to eject
try {
    $driveEject = New-Object -comObject Shell.Application
    $driveEject.Namespace(17).ParseName("${driveLetter}:").InvokeVerb("Eject")

    Start-Sleep -Seconds 2

    if (-not (Test-Path "${driveLetter}:\")) {
        Write-Host ""
        Write-Host "[SUCCESS] Quarantine drive ejected safely!" -ForegroundColor Green
        Write-Host ""
        Write-Host "The drive can now be physically removed." -ForegroundColor Cyan
        Write-Host "Any dangerous files are isolated on the unplugged drive." -ForegroundColor Cyan
        Write-Host ""

        # Log the event
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        $logEntry = "${timestamp} - EMERGENCY EJECT: Quarantine drive ejected due to security concern"
        $logDir = Split-Path -Parent $securityLog
        if ($logDir -and -not (Test-Path $logDir)) {
            New-Item -ItemType Directory -Path $logDir -Force | Out-Null
        }
        Add-Content -Path $securityLog -Value $logEntry

        exit 0
    }
} catch {
    Write-Host "[WARNING] Shell eject method failed, trying alternative..." -ForegroundColor Yellow
}

# Method 2: Use mountvol to remove the drive letter
try {
    $result = mountvol "${driveLetter}:" /P 2>&1
    Start-Sleep -Seconds 2

    if (-not (Test-Path "${driveLetter}:\")) {
        Write-Host ""
        Write-Host "[SUCCESS] Quarantine drive unmounted!" -ForegroundColor Green

        # Log the event
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        $logEntry = "${timestamp} - EMERGENCY UNMOUNT: Quarantine drive unmounted via mountvol (shell eject failed)"
        $logDir = Split-Path -Parent $securityLog
        if ($logDir -and -not (Test-Path $logDir)) {
            New-Item -ItemType Directory -Path $logDir -Force | Out-Null
        }
        if ($securityLog) { Add-Content -Path $securityLog -Value $logEntry -ErrorAction SilentlyContinue }

        exit 0
    }
} catch {
    Write-Host "[WARNING] Mountvol method failed" -ForegroundColor Yellow
}

# Method 3: Nuclear option - format the entire drive
Write-Host ""
Write-Host "[WARNING] Eject failed - attempting to FORMAT quarantine drive..." -ForegroundColor Red
Write-Host "This will DESTROY all files on ${driveLetter}:\ including the threat." -ForegroundColor Yellow
try {
    Format-Volume -DriveLetter $driveLetter -FileSystem NTFS -Confirm:$false -Force -ErrorAction Stop
    Write-Host ""
    Write-Host "[SUCCESS] Quarantine drive FORMATTED - all threats destroyed!" -ForegroundColor Green
    Write-Host "The drive is now empty. Re-run lockdown-drive.ps1 to restore execute-deny." -ForegroundColor Cyan
    Write-Host ""

    # Log the event
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logEntry = "${timestamp} - EMERGENCY FORMAT: Quarantine drive formatted to destroy threat (eject failed)"
    $logDir = Split-Path -Parent $securityLog
    if ($logDir -and -not (Test-Path $logDir)) {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }
    Add-Content -Path $securityLog -Value $logEntry

    exit 0
} catch {
    Write-Host "[FAILED] Format failed: $_" -ForegroundColor Red
}

# If we get here, everything failed
Write-Host ""
Write-Host "[CRITICAL] Eject AND format both failed!" -ForegroundColor Red
Write-Host ""
Write-Host "MANUAL ACTION‌ REQUIRED:" -ForegroundColor Yellow
Write-Host "  1. Close all programs that might be using ${driveLetter}:\" -ForegroundColor White
Write-Host "  2. Physically unplug the removable drive" -ForegroundColor White
Write-Host "  3. The dangerous file will be isolated on the drive" -ForegroundColor White
Write-Host ""

# Log this critical failure - the worst-case scenario must be recorded
$timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$logEntry = "${timestamp} - CRITICAL FAILURE: All eject/format methods failed on ${driveLetter}: - manual intervention required"
$logDir = Split-Path -Parent $securityLog
if ($logDir -and -not (Test-Path $logDir)) {
    New-Item -ItemType Directory -Path $logDir -Force | Out-Null
}
Add-Content -Path $securityLog -Value $logEntry -ErrorAction SilentlyContinue

exit 1
