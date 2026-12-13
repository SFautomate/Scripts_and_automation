<#
.SYNOPSIS
    Locks down Windows Update so it can notify about updates but never
    install + reboot on its own. Run manually after each Windows feature
    update, which resets these policy keys.

.DESCRIPTION
    Sets three policy values under
    HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU :

      NoAutoUpdate               = 0 : automatic downloads/installs
      AUOptions                  = 2 : notify only ("check for updates")
      NoAutoRebootWithLoggedOnUsers = 1 : never auto-reboot while a user is on

    Use -Revert to restore Windows defaults (auto install + reboot).

.NOTES
    Needs an elevated PowerShell (Administrator).
#>

#requires -RunAsAdministrator

[CmdletBinding()]
param(
    [switch]$Revert   # restores default Windows Update behaviour
)

$auPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'
$parent = Split-Path $auPath

# --- 1. Make sure the key path exists (New-Item -Force = mkdir -p style) ---
if (-not (Test-Path $auPath)) {
    New-Item -Path $auPath -Force | Out-Null
}

# --- 2. Define the desired values depending on mode ---
$values = if ($Revert) {
    @{
        NoAutoUpdate                  = 0   # default: automatic updates on
        AUOptions                     = 4   # default: download + install
        NoAutoRebootWithLoggedOnUsers = 0   # default: auto-reboot allowed
    }
}
else {
    @{
        NoAutoUpdate                  = 1   # updates never install themselves
        AUOptions                     = 2   # notify only
        NoAutoRebootWithLoggedOnUsers = 1   # no reboot while logged on
    }
}

# --- 3. Apply each value (Set-ItemProperty works like reg add) ---
foreach ($name in $values.Keys) {
    try {
        Set-ItemProperty -Path $auPath -Name $name -Value $values[$name] `
            -Type DWord -ErrorAction Stop
        Write-Host ("OK    {0} = {1}" -f $name, $values[$name]) -ForegroundColor Green
    }
    catch {
        Write-Host ("FAIL  {0} : {1}" -f $name, $_.Exception.Message) -ForegroundColor Red
    }
}

# --- 4. Show the final state so you can trust but also verify ---
Write-Host "`nCurrent state of $auPath :" -ForegroundColor Cyan
Get-ItemProperty -Path $auPath |
    Select-Object NoAutoUpdate, AUOptions, NoAutoRebootWithLoggedOnUsers |
    Format-List

if ($Revert) {
    Write-Host 'Windows Update restored to fully automatic. Bold move.' -ForegroundColor Yellow
}
else {
    Write-Host 'Windows Update is now on a short leash: notify only, no self-service reboots.' -ForegroundColor Yellow
    Write-Host 'Remember your new chore: Settings -> Windows Update, once a week, click install yourself.'
}
