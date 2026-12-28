@echo off
setlocal
cd /d "%~dp0"
set "SECONDTHOUGHT_HOME=%CD%"
set "SECONDTHOUGHT_BUNDLED=1"
title SecondThought setup
echo Setting up SecondThought. The first time takes about 5 minutes.
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\install.ps1"
set "SETUP_EXIT=%ERRORLEVEL%"
echo.
pause
exit /b %SETUP_EXIT%
