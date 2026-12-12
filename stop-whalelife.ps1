# Stop WhaleLife: kill the process listening on 9270 and its node/cmd ancestors.
# The old console-frozen instance also matches this (a frozen process still listens).
# Since 2026-12-12 it also stops the openai-edge-tts voice service (5050), which shares
# the watchdog marker and only serves WhaleLife speech.
# ASCII-only on purpose: this runs under Windows PowerShell 5.1, which reads .ps1 as ANSI.
param([int]$Port = 9270)

$listeners = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
if (-not $listeners) {
  Write-Host "WhaleLife is not running (nothing listening on $Port)"
  exit 0
}

$ids = New-Object System.Collections.Generic.List[int]
foreach ($conn in $listeners) {
  $cur = [int]$conn.OwningProcess
  if (-not $ids.Contains($cur)) { $ids.Add($cur) }
  for ($i = 0; $i -lt 6; $i++) {
    $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$cur" -ErrorAction SilentlyContinue
    if (-not $proc) { break }
    $ppid = [int]$proc.ParentProcessId
    if ($ppid -le 0) { break }
    $parent = Get-CimInstance Win32_Process -Filter "ProcessId=$ppid" -ErrorAction SilentlyContinue
    if (-not $parent) { break }
    if ($parent.Name -notmatch '^(node|cmd|conhost|wscript)\.exe$') { break }
    if (-not $ids.Contains($ppid)) { $ids.Add($ppid) }
    $cur = $ppid
  }
}

foreach ($id in $ids) {
  # Stop-Process can be denied (security software / token difference), so try WMI Terminate
  # first: it runs through the WMI service as SYSTEM and always gets through.
  $stopped = $false
  $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$id" -ErrorAction SilentlyContinue
  if ($proc) {
    $res = Invoke-CimMethod -InputObject $proc -MethodName Terminate -ErrorAction SilentlyContinue
    if ($res -and $res.ReturnValue -eq 0) { $stopped = $true }
  } else {
    $stopped = $true
  }
  if (-not $stopped) {
    try {
      Stop-Process -Id $id -Force -ErrorAction Stop
      $stopped = $true
    } catch {
      Write-Host "failed to stop $id : $($_.Exception.Message)"
    }
  }
  if ($stopped) { Write-Host "stopped process $id" }
}

# Also stop the openai-edge-tts voice service (port 5050) - it is only used by WhaleLife speech
# and shares the watchdog marker; an intentional stop must not leave it restarting WhaleLife-less.
$ttsListeners = Get-NetTCPConnection -LocalPort 5050 -State Listen -ErrorAction SilentlyContinue
if ($ttsListeners) {
  $ttsIds = New-Object System.Collections.Generic.List[int]
  foreach ($conn in $ttsListeners) {
    $cur = [int]$conn.OwningProcess
    if (-not $ttsIds.Contains($cur)) { $ttsIds.Add($cur) }
    for ($i = 0; $i -lt 4; $i++) {
      $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$cur" -ErrorAction SilentlyContinue
      if (-not $proc) { break }
      $ppid = [int]$proc.ParentProcessId
      if ($ppid -le 0) { $proc = $null; break }
      if ($proc.Name -match '^pythonw?\.exe$' -or $proc.CommandLine -match 'openai-edge-tts') {
        if (-not $ttsIds.Contains($ppid)) { $ttsIds.Add($ppid) }
        $cur = $ppid
      } else { $proc = $null; break }
    }
  }
  foreach ($id in $ttsIds) {
    $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$id" -ErrorAction SilentlyContinue
    if ($proc) {
      $res = Invoke-CimMethod -InputObject $proc -MethodName Terminate -ErrorAction SilentlyContinue
      if (-not ($res -and $res.ReturnValue -eq 0)) {
        try { Stop-Process -Id $id -Force -ErrorAction Stop } catch { }
      }
      Write-Host "stopped voice service process $id"
    }
  }
  Start-Sleep -Milliseconds 800
  $ttsStill = Get-NetTCPConnection -LocalPort 5050 -State Listen -ErrorAction SilentlyContinue
  if ($ttsStill) { Write-Host "port 5050 still busy: $($ttsStill.OwningProcess)" }
  else { Write-Host "voice service stopped (port 5050 released)" }
}

# Drop the watchdog marker: an intentional stop must not be undone by the auto-restart task.
$marker = Join-Path $PSScriptRoot 'logs\whale-watch.enabled'
if (Test-Path -LiteralPath $marker) {
  Remove-Item -LiteralPath $marker -Force -ErrorAction SilentlyContinue
  Write-Host "watchdog marker removed (task will not restart it)"
}

Start-Sleep -Milliseconds 800
$still = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
if ($still) { Write-Host "port $Port still busy: $($still.OwningProcess)" }
else { Write-Host "WhaleLife stopped (port $Port released)" }
