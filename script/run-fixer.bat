@echo off
REM ============================================================
REM  VIBE CODING ACADEMY - OFFICIAL SETUP
REM  (c) 2026 Vibe Coding Academy. All Rights Reserved.
REM  For authorised Vibe Coding Academy participants only.
REM  Unauthorised redistribution, resale, rebranding, reproduction,
REM  or use in third-party training is prohibited.
REM  Origin ID: VCA-2026-09-A7F3C8
REM ============================================================
REM  Vibe Code Workshop - One-Click Fixer
REM  Double-click this file. That's it.
REM  (Do NOT use "Run as administrator" - see below.)
REM
REM  run-fixer.bat /auto   starts straight away, without the
REM                        "press any key to start" pause. Used by
REM                        claude-setup.bat (the file Claude opens).
REM ============================================================

title Vibe Coding Academy - Setup
setlocal EnableExtensions

set "SCRIPT_DIR=%~dp0"
set "PS_SCRIPT=%SCRIPT_DIR%fix-vibecode.ps1"
set "AUTO=0"
if /i "%~1"=="/auto" set "AUTO=1"

REM --- Build a log file path (tolerant of weird date/time formats) ---
set "STAMP=%date:/=-%_%time::=-%"
set "STAMP=%STAMP: =0%"
set "STAMP=%STAMP:.=-%"
set "LOG_FILE=%TEMP%\fix-vibecode-bat-%STAMP%.log"

echo [%date% %time%] run-fixer.bat started (auto=%AUTO%) >> "%LOG_FILE%"
echo [%date% %time%] cwd=%cd% >> "%LOG_FILE%"
echo [%date% %time%] script_dir=%SCRIPT_DIR% >> "%LOG_FILE%"

REM --- No "Run as administrator" here, on purpose ---
REM This window must be the student's OWN Windows account: the tools, the
REM PATH and the sign-ins are personal, and an Administrator window can be a
REM different account (another password, or a PIN / fingerprint on Windows 11).
REM The PowerShell script asks Windows for permission by itself, once, only
REM for the tools that install for the whole PC.
cd /d "%SCRIPT_DIR%"

echo.
echo  =================================================================
echo    Vibe Coding Academy - Workshop Setup
echo  =================================================================
echo.
echo   This installs and checks all the workshop tools:
echo     Python 3.14, Node.js LTS, Git, GitHub CLI (gh),
echo     Supabase CLI, Vercel CLI, and Claude Code,
echo   then signs you in to GitHub, Supabase and Vercel.
echo.
echo   WHAT YOU WILL SEE
echo     1. A Windows pop-up asking for permission  - click YES.
echo        A second window opens and closes by itself.
echo     2. Three sign-ins, one after another. Each opens your browser.
echo     3. A short result list at the end.
echo.
echo   Time: 10-30 minutes. Keep this window open.
echo.
echo  =================================================================
echo.
if "%AUTO%"=="1" goto :run
echo  Press any key to start, or close the window to cancel.
pause >nul

:run
if not exist "%PS_SCRIPT%" goto :ps_missing

echo [%date% %time%] launching: powershell -ExecutionPolicy Bypass -File %PS_SCRIPT% >> "%LOG_FILE%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%"
set "EXIT_CODE=%errorLevel%"
echo [%date% %time%] PowerShell exited with code %EXIT_CODE% >> "%LOG_FILE%"

if "%EXIT_CODE%"=="3" goto :wrong_account

echo.
echo  =================================================================
if "%EXIT_CODE%"=="0" (echo    Setup has finished.) else (echo    Setup stopped early. Exit code: %EXIT_CODE%)
echo  =================================================================
echo.
echo    Using Claude? Go back to Claude now - it shows you the result.
echo.
echo    Not using Claude? Look at the VCA SETUP RESULT list above.
echo    Every line [OK] - you are ready, nothing to send.
echo    Any line [X] - send a picture of the list to the VCA team
echo    on WhatsApp, and we will help you.
echo.
echo    Log files (for the team):
echo      .bat side: %LOG_FILE%
echo      .ps1 side: see "Session log:" line above in %%TEMP%%
echo.
echo  =================================================================
echo.
echo  Press any key to close this window...
pause >nul
endlocal & exit /b %EXIT_CODE%


:wrong_account
echo.
echo  ==================================================================
echo   This window was opened as a DIFFERENT Windows account
echo   (it was started with "Run as administrator").
echo  ==================================================================
echo.
echo   Nothing was changed.
echo.
echo   WHAT TO DO
echo     1. Close this window.
echo     2. Double-click run-fixer.bat the normal way.
echo        Do NOT right-click and choose "Run as administrator".
echo.
echo   Log file: %LOG_FILE%
echo.
echo  Press any key to close this window...
pause >nul
endlocal & exit /b 3


:ps_missing
echo [%date% %time%] PS script not found: %PS_SCRIPT% >> "%LOG_FILE%"
cls
echo.
echo  ==================================================================
echo    ERROR: fix-vibecode.ps1 is MISSING from this folder
echo  ==================================================================
echo.
echo    I looked here:
echo      %PS_SCRIPT%
echo.
echo    But this folder only contains:
echo  ------------------------------------------------------------------
dir /b "%SCRIPT_DIR%"
echo  ------------------------------------------------------------------
echo.
echo    HOW TO FIX
echo    ----------
echo    Both files MUST sit side-by-side in the SAME folder:
echo      run-fixer.bat       this file
echo      fix-vibecode.ps1    the PowerShell script
echo.
echo    Most common cause: you only copied run-fixer.bat across --
echo    for example, dragged it alone into Windows Sandbox.
echo.
echo    Easiest fix: go to GitHub, click the green Code button,
echo    pick Download ZIP, unzip it, then run THIS .bat from
echo    inside the unzipped 'script' folder.
echo.
echo      https://github.com/bigai-dev/vc-installation-script
echo.
echo    Log file: %LOG_FILE%
echo.
echo  ==================================================================
echo.
echo  Press any key to close this window...
pause >nul
endlocal
exit /b 1
