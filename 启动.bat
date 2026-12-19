@echo off
rem WhaleLife launcher -- windowless, direct connection, single instance.
rem Why windowless: the old visible console froze the whole app when text was selected
rem in it (QuickEdit) or Ctrl+S was pressed: Node writes logs synchronously, so a blocked
rem console write stalls the event loop and every HTTP request hangs.
rem Why no proxy env: those vars are baked into the process at launch, so a local
rem accelerator (127.0.0.1:36600) that exits later makes every cloud model call fail
rem instantly. Configure per-provider proxies inside WhaleLife instead.
rem Output goes to D:\whalelife\logs\stdout.log ; stop with ??WhaleLife.bat
netstat -ano | findstr ":9270" | findstr "LISTENING" >nul 2>&1
if not errorlevel 1 (
  echo WhaleLife is already running: http://127.0.0.1:9270/
  ping -n 3 127.0.0.1 >nul
  exit /b 0
)
wscript.exe //nologo "%~dp0start-hidden.vbs"
echo WhaleLife started in the background: http://127.0.0.1:9270/
ping -n 3 127.0.0.1 >nul
