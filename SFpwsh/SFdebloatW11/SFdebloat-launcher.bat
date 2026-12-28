@echo off
setlocal EnableExtensions DisableDelayedExpansion
title @SFautomate W11 debloat
color 0A

rem ================================================================
rem @CoNNeC SFautomate @CoNNeC - Windows 11 Debloat Launcher
rem Menu: [1] Test run / [2] Execute / [0] Exit
rem ================================================================

rem --- Step 0: Verify that the PowerShell script exists ---
if not exist "%~dp0SFdebloat.ps1" (
    echo [ERROR] SFdebloat.ps1 was not found next to this BAT file.
    pause
    exit /b 2
)

rem --- Step 1: Get the SID of the account running this launcher ---
for /f "delims=" %%S in ('powershell.exe -NoProfile -Command "[Security.Principal.WindowsIdentity]::GetCurrent().User.Value"') do set "CurrentSID=%%S"
if not defined CurrentSID (
    echo [ERROR] Could not identify the current Windows user.
    pause
    exit /b 3
)

rem --- Step 2: Request elevation, but never accept another account ---
net session >nul 2>&1
if errorlevel 1 (
    if /i "%~1"=="elevated" (
        echo [ERROR] Administrator elevation was not granted.
        pause
        exit /b 4
    )
    echo [INFO] Requesting administrator rights for this SAME user...
    powershell.exe -NoProfile -Command "try { Start-Process -FilePath '%~f0' -ArgumentList ('elevated {0}' -f '%CurrentSID%') -Verb RunAs -ErrorAction Stop } catch { Write-Host '[ERROR] Elevation cancelled or failed.'; exit 1 }"
    if errorlevel 1 pause
    exit /b
)

rem --- Step 3: Reject any change of Windows account during UAC ---
if /i "%~1"=="elevated" (
    if not "%~2"=="%CurrentSID%" (
        echo [ERROR] UAC switched to a different Windows account.
        echo [ERROR] Current-user cleanup has been cancelled for safety.
        echo [INFO] Sign in with an administrator account and launch again.
        pause
        exit /b 5
    )
)

:menu
cls
echo.
echo ===============================================================
echo *#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*
echo #@        @CoNNeC S F A U T O M A T E @CoNNeC            @#
echo #@           Windows 11 Debloat Launcher                 @#
echo #@                       v1.0                            @#
echo *#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*#*
echo ===============================================================
echo.
echo [1] Testrun  - Preview changes only (-WhatIf)
echo [2] Execute  - Debloat Windows 11
echo [0] Exit
echo.
choice /c 120 /n /m "Choose [1, 2, 0]: "
if errorlevel 3 goto goodbye
if errorlevel 2 goto execute
if errorlevel 1 goto testrun

goto menu

:testrun
cls
echo.
echo ===============================================================
echo [1] STARTING Testrun - W11 debloat
echo Just checking what's there, dry run.
echo ===============================================================
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0SFdebloat.ps1" -WhatIf
set "Result=%errorlevel%"
goto result

:execute
cls
echo.
echo ===============================================================
echo [2] STARTING - W11 debloat
echo Debloating Windows - enjoy!
echo ===============================================================
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0SFdebloat.ps1"
set "Result=%errorlevel%"
goto result

:result
echo.
echo ===============================================================
if "%Result%"=="0" (
    echo [DONE] PowerShell exited successfully.
) else (
    color 0C
    echo [ERROR] PowerShell returned exit code %Result%.
)
echo [NOTE] see SFdebloat_DATE_TIME_xxxx.csv (log) for details.
echo ===============================================================
echo.
pause
color 0A
goto menu

:goodbye
echo.
echo ===============================================================
echo @CoNNeC SFautomate @CoNNeC - Goodbye!
echo ===============================================================
set /p bye="   gently press the enter key to close... "
endlocal
exit /b 0
