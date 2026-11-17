@echo off
setlocal
rem Opens TTS Buddy's settings page in the default browser (docs/settings-page.md). No game needs to be running.
cd /d "%~dp0" || (
  echo Could not open the TTS Buddy folder.
  goto startup_error
)
where.exe node.exe >nul 2>&1 || (
  echo Install Node.js 24 or newer, then open the settings page again.
  goto startup_error
)

node.exe src/index.js --ui --open %*
set "ui_exit=%errorlevel%"
if "%ui_exit%"=="0" exit /b 0
goto show_error

:startup_error
set "ui_exit=1"

:show_error
echo(
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -Command "if (-not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected) { Write-Host 'Press Enter to close.'; [void][Console]::ReadLine() }"
exit /b %ui_exit%
