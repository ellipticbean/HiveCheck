@echo off
rem HiveCheck: drag your music folder onto this file, or double-click it and paste the folder path.
setlocal
title HiveCheck
where ruby >nul 2>nul
if errorlevel 1 (
  echo Ruby is not installed yet. Get it from https://rubyinstaller.org and then run HiveCheck again.
  echo.
  pause
  exit /b 1
)
chcp 65001 >nul
set "MUSIC=%~1"
if not defined MUSIC set /p "MUSIC=Paste the path of your music folder and press Enter: "
if not defined MUSIC exit /b 1
rem "Copy as path" in Explorer adds quotes, so remove them
set "MUSIC=%MUSIC:"=%"
if not defined MUSIC exit /b 1
rem a trailing backslash would escape the closing quote below
if "%MUSIC:~-1%"=="\" set "MUSIC=%MUSIC%."
ruby "%~dp0bin\hivecheck" --output "%~dp0HiveCheck report.html" "%MUSIC%"
echo.
pause
