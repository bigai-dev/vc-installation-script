@echo off
REM ============================================================
REM  VIBE CODING ACADEMY - OFFICIAL SETUP
REM  (c) 2026 Vibe Coding Academy. All Rights Reserved.
REM  For authorised Vibe Coding Academy participants only.
REM ============================================================
REM  The file Claude opens for the student (see CLAUDE_SETUP_GUIDE.md).
REM  Same setup as run-fixer.bat, but it starts straight away.
REM
REM  Keep this file simple: no labels, no goto, no ( ) blocks.
REM  Claude downloads it straight from GitHub, where it has Unix
REM  line endings, and cmd.exe can lose its place in a file like
REM  that as soon as it has to jump to a label.
REM
REM  Do NOT start it with "Run as administrator": it must run as the
REM  student's own Windows account. The setup asks for permission
REM  by itself when it needs it.
REM ============================================================
title Vibe Coding Academy - Setup
cd /d "%~dp0"
echo.
echo  Vibe Coding Academy - Workshop Setup
echo  Keep this window open. It takes 10-30 minutes.
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0fix-vibecode.ps1"
echo.
echo  =================================================================
echo    This window has finished. Go back to Claude now.
echo    You can close this window.
echo  =================================================================
pause >nul
