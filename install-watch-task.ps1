# Install the WhaleLife watchdog as a scheduled task (needs elevation: run through
# watchdog-on.bat, which asks for the UAC prompt).
# Task: "WhaleLifeWatch", every 5 minutes, runs whale-watch-once.vbs (one check, then exits).
# ASCII-only: Windows PowerShell 5.1 reads .ps1 as ANSI.
param([string]$TaskName = 'WhaleLifeWatch', [string]$Root = 'D:\whalelife')

$ErrorActionPreference = 'Stop'
$logDir = Join-Path $Root 'logs'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$log = Join-Path $logDir 'install-task.log'

function Note([string]$msg) {
  $line = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $msg
  Add-Content -LiteralPath $log -Value $line -Encoding UTF8
  Write-Host $line
}

try {
  $vbs = Join-Path $Root 'whale-watch-once.vbs'
  if (-not (Test-Path -LiteralPath $vbs)) { throw "missing $vbs" }

  $action = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ('//nologo "' + $vbs + '"') -WorkingDirectory $Root
  $trigger = New-ScheduledTaskTrigger -Once -At ((Get-Date).AddMinutes(1)) -RepetitionInterval (New-TimeSpan -Minutes 5)
  $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
  $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
  $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited

  $login = New-ScheduledTaskTrigger -AtLogOn -User $user
  Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger @($trigger, $login) -Settings $settings -Principal $principal -Force | Out-Null

  $task = Get-ScheduledTask -TaskName $TaskName
  $rep = $task.Triggers[0].Repetition
  Note ("installed task " + $TaskName + " as " + $user + "  state=" + $task.State + "  interval=" + $rep.Interval + "  duration='" + $rep.Duration + "'")
  Note ("payload: " + $vbs)
  exit 0
} catch {
  Note ("install failed: " + $_.Exception.Message)
  exit 1
}
