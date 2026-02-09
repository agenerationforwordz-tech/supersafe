# =====================================================
# LOCKDOWN QUARANTINE DRIVE
# =====================================================
# SuperSafe v1.1
# Copyright (c) 2026 A Generation Forwordz Foundation (501c3)
# https://github.com/agenerationforwordz-tech/supersafe
# Licensed under PolyForm Noncommercial 1.0.0 - Do not sell.
# =====================================================
# Prevents execution of any files on the quarantine drive.
# Files can still be read, moved, and deleted - but never run.
# Run this as Administrator!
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
$driveLetter = $config.emergency_eject_drive
if (-not $driveLetter) {
    Write-Host "[ERROR] Missing 'emergency_eject_drive' in config.json" -ForegroundColor Red
    pause
    exit 1
}
$driveLetter = $driveLetter.ToUpper()
if ($driveLetter.Length -ne 1 -or $driveLetter -notmatch '^[A-Z]$') {
    Write-Host "[ERROR] emergency_eject_drive must be a single letter (e.g., 'F'), got: '$driveLetter'" -ForegroundColor Red
    pause
    exit 1
}
$drivePath = "${driveLetter}:\"

Write-Host ""
Write-Host "================================================" -ForegroundColor Yellow
Write-Host "  LOCKING DOWN QUARANTINE DRIVE: $drivePath" -ForegroundColor Yellow
Write-Host "================================================" -ForegroundColor Yellow
Write-Host ""

# Check if running as admin
$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "[ERROR] This script must be run as Administrator!" -ForegroundColor Red
    Write-Host "Right-click PowerShell and select 'Run as Administrator'" -ForegroundColor Yellow
    pause
    exit 1
}

# Check if drive exists
if (-not (Test-Path $drivePath)) {
    Write-Host "[ERROR] Drive $drivePath not found! Is the removable drive plugged in?" -ForegroundColor Red
    pause
    exit 1
}

# SAFETY CHECK: Verify this is NOT the system drive
if ($driveLetter -eq $env:SystemDrive[0]) {
    Write-Host "[ABORT] Drive ${driveLetter}: is your SYSTEM DRIVE!" -ForegroundColor Red
    Write-Host "Check 'emergency_eject_drive' in config.json - it must be a removable drive." -ForegroundColor Yellow
    pause
    exit 1
}
try {
    $partition = Get-Partition -DriveLetter $driveLetter -ErrorAction Stop
    $disk = Get-Disk -Number $partition.DiskNumber -ErrorAction Stop
    if ($disk.IsSystem -or $disk.IsBoot) {
        Write-Host "[ABORT] Drive ${driveLetter}: is on your SYSTEM DISK!" -ForegroundColor Red
        Write-Host "Check 'emergency_eject_drive' in config.json - it must be a removable drive." -ForegroundColor Yellow
        pause
        exit 1
    }
} catch {
    Write-Host "[WARNING] Could not verify drive type - proceeding with caution" -ForegroundColor Yellow
}

# Check filesystem type - ACLs only work on NTFS
$volume = Get-Volume -DriveLetter $driveLetter -ErrorAction SilentlyContinue
if ($volume -and $volume.FileSystemType -ne "NTFS") {
    Write-Host "[ERROR] Drive $drivePath is formatted as $($volume.FileSystemType)" -ForegroundColor Red
    Write-Host ""
    Write-Host "Execute lockdown requires NTFS. To convert (no data loss):" -ForegroundColor Yellow
    Write-Host "  convert ${driveLetter}: /fs:ntfs" -ForegroundColor White
    Write-Host ""
    Write-Host "Or format as NTFS (WARNING: erases all data):" -ForegroundColor Yellow
    Write-Host "  Format the drive in File Explorer, select NTFS" -ForegroundColor White
    Write-Host ""
    pause
    exit 1
}

# Get current ACL
$acl = Get-Acl $drivePath

# Create a rule to DENY execute permission for Everyone
$denyExecute = New-Object System.Security.AccessControl.FileSystemAccessRule(
    "Everyone",
    "ExecuteFile",
    "ContainerInherit,ObjectInherit",
    "None",
    "Deny"
)

# Remove existing deny-execute rules to prevent duplicates on repeated runs
$existingDeny = $acl.Access | Where-Object {
    $_.AccessControlType -eq 'Deny' -and $_.FileSystemRights -match 'ExecuteFile'
}
if ($existingDeny) {
    Write-Host "[INFO] Existing execute-deny found, refreshing..." -ForegroundColor Gray
    foreach ($rule in $existingDeny) { $acl.RemoveAccessRule($rule) | Out-Null }
}

# Add the deny rule
$acl.AddAccessRule($denyExecute)

# Apply the ACL with error handling
try {
    Set-Acl -Path $drivePath -AclObject $acl -ErrorAction Stop
} catch {
    Write-Host "[ERROR] Failed to apply ACL: $_" -ForegroundColor Red
    pause
    exit 1
}

# Verify the ACL was actually applied by reading it back
$verifyAcl = Get-Acl $drivePath
$denyRules = $verifyAcl.Access | Where-Object {
    $_.AccessControlType -eq 'Deny' -and $_.FileSystemRights -match 'ExecuteFile'
}
if (-not $denyRules) {
    Write-Host "[ERROR] ACL verification failed - execute deny not found after applying" -ForegroundColor Red
    pause
    exit 1
}

Write-Host "[OK] Execute permission DENIED for all users on $drivePath (verified)" -ForegroundColor Green
Write-Host ""
Write-Host "Files on this drive:" -ForegroundColor Cyan
Write-Host "  - CANNOT be executed (double-click won't work)" -ForegroundColor White
Write-Host "  - CAN be read by the reviewer for analysis" -ForegroundColor White
Write-Host "  - CAN be deleted by the reviewer" -ForegroundColor White
Write-Host "  - CAN be moved to the approved folder" -ForegroundColor White
Write-Host ""
Write-Host "================================================" -ForegroundColor Yellow
Write-Host "  QUARANTINE DRIVE​ IS NOW SECURE" -ForegroundColor Green
Write-Host "================================================" -ForegroundColor Yellow
Write-Host ""

pause
exit 0
