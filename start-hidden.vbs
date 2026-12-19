' WhaleLife hidden start: no console window, console output appended to logs\stdout.log.
' A visible console froze the whole app when text was selected in it (QuickEdit): Node
' writes logs synchronously, so a blocked console write stalls the event loop.
' Proxy is OPT-IN. Default (WHALE_USE_PROXY not "1"): the proxy env vars are cleared,
' because they are baked in at launch -- a local accelerator that exits later would make
' every cloud model call fail instantly. Start through the proxy .bat (it sets
' WHALE_USE_PROXY=1 in the same cmd line) to keep the caller's HTTPS_PROXY/HTTP_PROXY.
' Per-provider proxies are configured inside WhaleLife either way.
' Also drops the watchdog marker so the scheduled task knows WhaleLife is supposed to run.
Dim sh, fso, proxyFlag, keepProxy, envPart, cmdLine
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
On Error Resume Next
If Not fso.FolderExists("D:\whalelife\logs") Then fso.CreateFolder "D:\whalelife\logs"
fso.CreateTextFile("D:\whalelife\logs\whale-watch.enabled", True).Close
On Error GoTo 0

proxyFlag = sh.Environment("PROCESS")("WHALE_USE_PROXY")
keepProxy = (proxyFlag = "1")
If keepProxy Then
  mode = "proxy"
  envPart = ""
  LogLine "launcher: mode=proxy (WHALE_USE_PROXY=1), caller proxy env kept, HTTPS_PROXY set=" & CStr(sh.Environment("PROCESS")("HTTPS_PROXY") <> "")
Else
  mode = "direct"
  envPart = " && set NODE_USE_ENV_PROXY= && set HTTP_PROXY= && set HTTPS_PROXY= && set ALL_PROXY="
  LogLine "launcher: mode=direct (WHALE_USE_PROXY=" & proxyFlag & "), proxy env cleared for this run"
End If

sh.CurrentDirectory = "D:\whalelife"
cmdLine = "cmd /c cd /d D:\whalelife" & envPart & _
          " && ""D:\nodejs\node-v24.24.0-win-x64\node.exe"" core\index.ts" & _
          " >> ""D:\whalelife\logs\stdout.log"" 2>&1"
sh.Run cmdLine, 0, False

' Append one line to logs\stdout.log (FSO only: MSXML in a hidden script gets flagged).
Sub LogLine(msg)
  On Error Resume Next
  Dim f, d, stamp
  d = Now
  stamp = Year(d) & "-" & Pad2(Month(d)) & "-" & Pad2(Day(d)) & " " & Pad2(Hour(d)) & ":" & Pad2(Minute(d)) & ":" & Pad2(Second(d))
  Set f = fso.OpenTextFile("D:\whalelife\logs\stdout.log", 8, True)
  f.WriteLine "[" & stamp & "] " & msg
  f.Close
  On Error GoTo 0
End Sub

Function Pad2(n)
  Pad2 = Right("0" & CStr(n), 2)
End Function
