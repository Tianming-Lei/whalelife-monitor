@echo off
rem WhaleLife launcher -- windowless, THROUGH the local proxy. This is OPT-IN.
rem The default launcher stays DIRECT on purpose: proxy env vars are baked into the
rem process at launch, so an accelerator (127.0.0.1:36600) that exits later makes every
rem cloud model call fail instantly. Use this one only while the proxy is really running.
rem WHALE_USE_PROXY=1 is set and wscript is started on the SAME cmd line below: a child
rem process only inherits variables that are already set when it starts.
setlocal
netstat -ano | findstr ":9270" | findstr "LISTENING" >nul 2>&1
if not errorlevel 1 (
  echo WhaleLife is already running: http://127.0.0.1:9270/
  ping -n 3 127.0.0.1 >nul
  exit /b 0
)
netstat -ano | findstr ":36600" | findstr "LISTENING" >nul 2>&1
if errorlevel 1 (
  echo Proxy is NOT listening on 127.0.0.1:36600.
  echo Use the normal direct start .bat instead.
  ping -n 3 127.0.0.1 >nul
  exit /b 1
)
if not defined HTTPS_PROXY set "HTTPS_PROXY=http://127.0.0.1:36600"
if not defined HTTP_PROXY set "HTTP_PROXY=%HTTPS_PROXY%"
if not defined NODE_USE_ENV_PROXY set "NODE_USE_ENV_PROXY=1"
set "WHALE_USE_PROXY=1" & wscript.exe //nologo "%~dp0start-hidden.vbs"
echo WhaleLife started in the background through the proxy: http://127.0.0.1:9270/
ping -n 3 127.0.0.1 >nul
