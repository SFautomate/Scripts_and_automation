@echo off
setlocal EnableDelayedExpansion
title ping tool
color 0A

:ask
echo What website do you want to ping?
echo   ^(e.g. g.co, google.com, 1.1.1.1 - empty or Q quits^)
set /p "target=Target: "

rem Empty input or Q/q - treat as quit
if not defined target exit /b
if /i "%target%"=="q" exit /b

rem Sanity check: only letters, digits, dots and hyphens allowed
echo %target%| findstr /r "^[a-zA-Z0-9.-]*$" >nul
if errorlevel 1 (
    echo    Invalid input - letters, digits, dots and hyphens only.
    echo.
    set "target="
    goto ask
)

title ping on   %target%
set /a pings=0, lost=0
set "prevstate=OK"
cls

echo pinging %target%  --  Ctrl+C to stop
echo ==========================================

:loop
set /a pings+=1
set "raw="

for /f "tokens=7 delims==: " %%A in ('ping -n 1 -w 2000 %target% ^| find "time="') do set "raw=%%A"

if defined raw (
    set "state=OK"
) else (
    set "state=TIMEOUT"
    set /a lost+=1
)

if not "!state!"=="!prevstate!" (
    if "!state!"=="OK" (color 0A) else (color 0C)
    set "prevstate=!state!"
)

if defined raw (
    echo [%time%]  !raw!
) else (
    echo [%time%]  TIMEOUT -- total lost: !lost!
)

title ping on   !target!   lost !lost!/!pings!

timeout /t 1 >nul
goto loop