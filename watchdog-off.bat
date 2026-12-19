@echo off
rem Remove the WhaleLife watchdog scheduled task (Windows will ask for the UAC prompt).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0watch-task-elevate.ps1" -Action uninstall
echo.
pause
