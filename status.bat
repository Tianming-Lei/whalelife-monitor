@echo off
rem Show whether WhaleLife, the watchdog, ComfyUI and the GPU watcher are alive.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0status.ps1"
echo.
pause
