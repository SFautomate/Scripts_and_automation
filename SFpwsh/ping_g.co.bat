@echo off
setlocal EnableDelayedExpansion
title ping on   g.to
color 0A

set "target=g.co"
set /a pings=0, lost=0
set "prevstate=OK"

echo ping on %target%  --  Ctrl+C to stop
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