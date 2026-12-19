Option Explicit
Dim sh, args, result
Set sh = CreateObject("WScript.Shell")
args = " -Once"
If LCase(WScript.ScriptName) = "whalelifewatch.vbs" Then args = args & " -LoginFallback"
result = sh.Run("powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File ""D:\whalelife\whale-watch.ps1""" & args, 0, True)
WScript.Quit result
