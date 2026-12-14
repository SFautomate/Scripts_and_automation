<#
.SYNOPSIS
    Windows Update behaviour switcher - beginner friendly, menu driven.

.DESCRIPTION
    Pick how far Windows Update may go on its own:

      [1] Recommended  - Download only, YOU click install.
                         Updates download in the background so they are
                         ready, but Windows can never install or reboot
                         by itself. Surprise restarts: impossible.

      [2] Strict       - Nothing happens automatically at all.
                         Maximum control, you must check for updates
                         yourself once a week.

      [3] Risky        - Windows installs automatically and should wait
                         for you to reboot. WARNING: on some Windows 11
                         builds the updater ignores this and reboots
                         anyway.

      [4] Stock        - Removes the lockdown, Windows default behaviour.

    Run AFTER every big Windows feature update, because upgrades can
    reset these settings.

    HOW TO RUN (first time):
      1. Right-click PowerShell -> "Run as Administrator"
      2. cd to this file's folder, e.g.:  cd C:\Scripts
      3. powershell -ExecutionPolicy Bypass -File .\Stop-WindowsRestarts.ps1
#>

# ============================================================
#  Helper: are we elevated (Administrator?)
# ============================================================
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
           ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    Write-Host ''
    Write-Host '  This script needs Administrator rights.' -ForegroundColor Red
    Write-Host '  Close this window, right-click PowerShell and choose' -ForegroundColor Red
    Write-Host '  "Run as Administrator", then run the script again.' -ForegroundColor Red
    Write-Host ''
    Read-Host 'Press Enter to close'
    exit 1
}

$auPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'

# ============================================================
#  Helper: apply one registry value with clear OK / FAIL output
# ============================================================
function Set-PolicyValue {
    param(
        [string]$Name,
        [int]$Value
    )
    try {
        Set-ItemProperty -Path $auPath -Name $Name -Value $Value `
            -Type DWord -ErrorAction Stop
        Write-Host ('    OK     {0} = {1}' -f $Name, $Value) -ForegroundColor Green
    }
    catch {
        Write-Host ('    FAIL   {0} : {1}' -f $Name, $_.Exception.Message) -ForegroundColor Red
    }
}

# Helper: remove one value with clear output (used for Stock mode)
function Remove-PolicyValue {
    param([string]$Name)
    try {
        Remove-ItemProperty -Path $auPath -Name $Name -ErrorAction Stop
        Write-Host ('    OK     removed {0}' -f $Name) -ForegroundColor Green
    }
    catch {
        Write-Host ('    SKIP   {0} was not set (nothing to remove)' -f $Name) -ForegroundColor DarkGray
    }
}

# ============================================================
#  Menu
# ============================================================
Write-Host ''
Write-Host '=========================================================' -ForegroundColor Cyan
Write-Host '   WINDOWS UPDATE BEHAVIOUR SWITCHER' -ForegroundColor Cyan
Write-Host '=========================================================' -ForegroundColor Cyan
Write-Host ''
Write-Host '  How far may Windows Update go on its own?' -ForegroundColor White
Write-Host ''
Write-Host '  [1] RECOMMENDED  Download only, YOU click install'  -ForegroundColor Green
Write-Host '      Updates get downloaded so they are ready,' -ForegroundColor DarkGray
Write-Host '      but Windows can never install or reboot alone.' -ForegroundColor DarkGray
Write-Host '      Surprise restarts are impossible.' -ForegroundColor DarkGray
Write-Host ''
Write-Host '  [2] STRICT       Nothing automatic at all' -ForegroundColor Yellow
Write-Host '      You check and install everything manually.' -ForegroundColor DarkGray
Write-Host '      Maximum control, weekly chore for you.' -ForegroundColor DarkGray
Write-Host ''
Write-Host '  [3] RISKY        Auto-install, reboot "should" wait' -ForegroundColor Magenta
Write-Host '      Convenient, BUT some Win11 builds reboot anyway.' -ForegroundColor DarkGray
Write-Host ''
Write-Host '  [4] STOCK        Remove lockdown, Windows default' -ForegroundColor DarkGray
Write-Host ''
Write-Host '---------------------------------------------------------'
$choice = Read-Host '  Choose 1, 2, 3 or 4'

# ============================================================
#  Build the action from the choice
# ============================================================
switch ($choice) {

    '1' {
        $modeTitle = 'RECOMMENDED: download only, you install'
        $values = @{
            NoAutoUpdate                  = 0
            AUOptions                     = 3
            NoAutoRebootWithLoggedOnUsers = 1
        }
        $banner = 'Done. Updates download quietly, nothing installs until YOU click. No surprise reboots possible.'
        $createKey = $true
    }
    '2' {
        $modeTitle = 'STRICT: nothing automatic'
        $values = @{
            NoAutoUpdate                  = 1
            AUOptions                     = 2
            NoAutoRebootWithLoggedOnUsers = 1
        }
        $banner = 'Done. Total manual control. Remember your weekly chore: Settings -> Windows Update.'
        $createKey = $true
    }
    '3' {
        $modeTitle = 'RISKY: auto-install'
        $values = @{
            NoAutoUpdate                  = 0
            AUOptions                     = 4
            NoAutoRebootWithLoggedOnUsers = 1
        }
        $banner = 'Done. Updates auto-install. WARNING: on some builds the updater reboots anyway. You have been warned.'
        $createKey = $true
    }
    '4' {
        $modeTitle = 'STOCK: Windows default'
        $values = $null
        $banner = 'Done. Lockdown removed, Windows Update behaves like a fresh install of Windows.'
        $createKey = $false
    }
    default {
        Write-Host ''
        Write-Host "  '$choice' is not 1, 2, 3 or 4. Nothing was changed." -ForegroundColor Red
        Write-Host ''
        Read-Host 'Press Enter to close'
        exit 1
    }
}

# ============================================================
#  Apply the chosen mode
# ============================================================
Write-Host ''
Write-Host ("  Applying mode: {0}" -f $modeTitle) -ForegroundColor Cyan
Write-Host ''

if ($createKey -and -not (Test-Path $auPath)) {
    # Create the policy key path if it does not exist yet
    New-Item -Path $auPath -Force | Out-Null
}

if ($null -ne $values) {
    foreach ($name in $values.Keys) {
        Set-PolicyValue -Name $name -Value $values[$name]
    }
}
else {
    foreach ($name in 'NoAutoUpdate', 'AUOptions', 'NoAutoRebootWithLoggedOnUsers') {
        Remove-PolicyValue -Name $name
    }
}

# ============================================================
#  Show the resulting state - proof of what was done
# ============================================================
Write-Host ''
Write-Host ('  ' + $banner) -ForegroundColor Yellow
Write-Host ''
Write-Host '  Current registry state (for verification):'

if (Test-Path $auPath) {
    $state = Get-ItemProperty -Path $auPath
    foreach ($name in 'NoAutoUpdate', 'AUOptions', 'NoAutoRebootWithLoggedOnUsers') {
        if ($null -ne $state.$name) {
            Write-Host ('    {0} = {1}' -f $name, $state.$name) -ForegroundColor White
        }
        else {
            Write-Host ('    {0} = (not set)' -f $name) -ForegroundColor DarkGray
        }
    }
}
else {
    Write-Host '    (policy key absent - stock behaviour)' -ForegroundColor DarkGray
}

Write-Host ''
Read-Host 'Press Enter to close'
