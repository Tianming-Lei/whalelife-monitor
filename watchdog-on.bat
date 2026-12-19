@echo off
rem Install (or repair) the WhaleLife watchdog as a scheduled task: one health check every
rem 5 minutes, nothing resident in between. Windows will ask for the UAC prompt once.
rem Stop it later with watchdog-off.bat
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0watch-task-elevate.ps1" -Action install
echo.
echo Check the result with status.bat
ping -n 3 127.0.0.1 >nul
