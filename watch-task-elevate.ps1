# Elevation helper: run install-watch-task.ps1 or uninstall-watch-task.ps1 with a UAC prompt.
# ASCII-only: Windows PowerShell 5.1 reads .ps1 as ANSI.
param([ValidateSet('install', 'uninstall')][string]$Action = 'install')

$root = 'D:\whalelife'
$script = Join-Path $root 'install-watch-task.ps1'
if ($Action -eq 'uninstall') { $script = Join-Path $root 'uninstall-watch-task.ps1' }
if (-not (Test-Path -LiteralPath $script)) { Write-Host ("missing: " + $script); exit 1 }

Write-Host ("asking for elevation to run " + (Split-Path $script -Leaf) + " ...")
try {
  $proc = Start-Process -FilePath 'powershell.exe' -Verb RunAs -PassThru -Wait `
    -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $script)
  Write-Host ("elevated process exit code: " + $proc.ExitCode)
} catch {
  Write-Host ("elevation refused or failed: " + $_.Exception.Message)
  exit 1
}
