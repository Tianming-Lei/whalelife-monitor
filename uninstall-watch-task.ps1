# Remove the WhaleLife watchdog scheduled task (needs elevation: run through watchdog-off.bat).
# ASCII-only: Windows PowerShell 5.1 reads .ps1 as ANSI.
param([string]$TaskName = 'WhaleLifeWatch', [string]$Root = 'D:\whalelife')

$logDir = Join-Path $Root 'logs'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$log = Join-Path $logDir 'install-task.log'

function Note([string]$msg) {
  $line = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $msg
  Add-Content -LiteralPath $log -Value $line -Encoding UTF8
  Write-Host $line
}

try {
  $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
  if (-not $task) {
    Note ("task " + $TaskName + " was not installed, nothing to do")
    exit 0
  }
  Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
  Note ("removed task " + $TaskName)
  exit 0
} catch {
  Note ("remove failed: " + $_.Exception.Message)
  exit 1
}
