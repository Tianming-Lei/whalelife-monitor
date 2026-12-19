@echo off
rem Stop WhaleLife (works even when the old visible-console instance is frozen).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0stop-whalelife.ps1"
echo.
pause
