' One watchdog check, used as the scheduled task action "WhaleLifeWatch" every 5 minutes.
' bWaitOnReturn = True keeps wscript alive for the whole check, so the task scheduler can
' refuse overlapping runs (MultipleInstances = IgnoreNew) and no console window shows.
Set sh = CreateObject("WScript.Shell")
sh.Run "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File ""D:\whalelife\whale-watch.ps1"" -Once", 0, True
