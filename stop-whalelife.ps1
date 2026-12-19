# Stop WhaleLife: kill the process listening on 9270 only when it matches the application.
# The old console-frozen instance also matches this (a frozen process still listens).
# Since 2026-12-12 it also stops the openai-edge-tts voice service (5050), which shares
# the watchdog marker and only serves WhaleLife speech.
# ASCII-only on purpose: this runs under Windows PowerShell 5.1, which reads .ps1 as ANSI.
param([int]$Port = 9270)

function Test-WhaleListener($proc) {
  if (!$proc -or $proc.Name -ne 'node.exe') { return $false }
  if ($proc.CommandLine) {
    return ($proc.CommandLine -match '(?:^|[\s"\\/])core[\\/](?:index|host-child)\.ts(?:[\s"]|$)' -and
      ($proc.CommandLine -match 'D:[\\/]whalelife[\\/]' -or $proc.CommandLine -match '\s"?core[\\/]index\.ts"?$'))
  }
  # Windows may withhold the command line of a scheduled process.
  # Match the supervisor and this installation's startup log, never just the port.
  if (!$proc.CreationDate -or !$proc.ParentProcessId) { return $false }
  $owner = Get-CimInstance Win32_Process -Filter ("ProcessId=" + $proc.ParentProcessId) -ErrorAction SilentlyContinue
  if (!$owner -or $owner.Name -ne 'node.exe' -or !$owner.CreationDate) { return $false }
  $age = ($proc.CreationDate - $owner.CreationDate).TotalSeconds
  if ($age -lt 0 -or $age -gt 60) { return $false }
  $logFile = Join-Path $PSScriptRoot ('logs\whalelife-' + $proc.CreationDate.ToString('yyyy-MM-dd') + '.log')
  if (!(Test-Path -LiteralPath $logFile)) { return $false }
  $line = Select-String -LiteralPath $logFile -Encoding UTF8 -Pattern '^\S+ \[INFO\] WhaleLife \u542f\u52a8\s*$' | Select-Object -Last 1
  if (!$line) { return $false }
  $delay = ([DateTimeOffset]::Parse($line.Line.Split(' ')[0]).UtcDateTime - $proc.CreationDate.ToUniversalTime()).TotalSeconds
  return ($delay -ge -1 -and $delay -lt 60)
}

# Drop the watchdog marker: an intentional stop must not be undone by the auto-restart task.
$marker = Join-Path $PSScriptRoot 'logs\whale-watch.enabled'
if (Test-Path -LiteralPath $marker) {
  Remove-Item -LiteralPath $marker -Force -ErrorAction SilentlyContinue
  Write-Host "watchdog marker removed (task will not restart it)"
}

$ids = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -ExpandProperty OwningProcess -Unique)
foreach ($id in $ids) {
  # Stop-Process can be denied (security software / token difference), so try WMI Terminate
  # first: it runs through the WMI service as SYSTEM and always gets through.
  $stopped = $false
  $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$id" -ErrorAction SilentlyContinue
  if (!(Test-WhaleListener $proc)) { continue }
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
  $ttsIds = @($ttsListeners | Select-Object -ExpandProperty OwningProcess -Unique)
  foreach ($id in $ttsIds) {
    $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$id" -ErrorAction SilentlyContinue
    if ($proc -and $proc.Name -match '^pythonw?\.exe$' -and $proc.CommandLine -match 'D:\\openai-edge-tts\\app\\server\.py(?:[\s"]|$)') {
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

Start-Sleep -Milliseconds 800
$still = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
if ($still) { Write-Host "port $Port still busy: $($still.OwningProcess)" }
else { Write-Host "WhaleLife stopped (port $Port released)" }
