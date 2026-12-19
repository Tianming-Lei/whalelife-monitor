# WhaleLife watchdog: health-check the console on 9270 and restart it when it dies or hangs.
# "Hangs" counts too: a frozen event loop still listens on the port but never answers /api/status.
# Since 2026-12-12 it also supervises the local openai-edge-tts voice service on 5050
# (D:\openai-edge-tts, started by start.bat): same marker, same schedule, one shared wake-up.
#
# Two ways to run it:
#   -Once      single check, used by the scheduled task "WhaleLifeWatch" (every 5 minutes, no resident memory)
#   (default)  resident loop, ~150 MB RAM, checks every IntervalSeconds
#
# It only restarts services when the marker file logs\whale-watch.enabled exists.
# That marker is created by start-hidden.vbs (i.e. you started WhaleLife) and removed by
# stop-whalelife.ps1 (i.e. you stopped it on purpose), so after a reboot the watchdog stays
# quiet until you open WhaleLife yourself. openai-edge-tts rides on the same marker:
# WhaleLife's voice speech depends on it, so it is watched whenever WhaleLife is.
#
# Chinese text requires this file to stay UTF-8 **with BOM** (Windows PowerShell 5.1).
param(
  [switch]$Once,
  [switch]$LoginFallback,
  [int]$Port = 9270,
  [int]$TtsPort = 5050,
  [string]$TtsRoot = 'D:\openai-edge-tts',
  [int]$IntervalSeconds = 20,
  [int]$StartTimeoutSeconds = 150,
  [int]$TtsStartTimeoutSeconds = 60,
  [int]$MaxRestartsPerHour = 6,
  [int]$TtsMaxRestartsPerHour = 12,
  [int]$ProbeRetryDelay = 5,
  [string]$Root = 'D:\whalelife'
)

$ErrorActionPreference = 'SilentlyContinue'
$logDir = Join-Path $Root 'logs'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$log = Join-Path $logDir 'whale-watch.log'
$pidFile = Join-Path $logDir 'whale-watch.pid'
$stateFile = Join-Path $logDir 'whale-watch-state.json'
$marker = Join-Path $logDir 'whale-watch.enabled'

function Write-Log([string]$msg) {
  Add-Content -LiteralPath $log -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $msg) -Encoding UTF8
}

function Show-Toast([string]$title, [string]$text, [bool]$warning = $false) {
  try {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    $icon = [System.Drawing.SystemIcons]::Information
    if ($warning) { $icon = [System.Drawing.SystemIcons]::Warning }
    $ni = New-Object System.Windows.Forms.NotifyIcon
    $ni.Icon = $icon
    $ni.BalloonTipTitle = $title
    $ni.BalloonTipText = $text
    $ni.Visible = $true
    $ni.ShowBalloonTip(10000)
    Start-Sleep -Seconds 6
    $ni.Visible = $false
    $ni.Dispose()
  } catch {
    Write-Log ('toast failed: ' + $_.Exception.Message)
  }
}

function Test-ConsoleAlive {
  $busy = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
  if (-not $busy) { return $false }
  try {
    $r = Invoke-WebRequest -Uri ("http://127.0.0.1:" + $Port + "/api/status") -TimeoutSec 8 -UseBasicParsing
    if ($r.StatusCode -eq 200) { return $true }
    return $false
  } catch {
    $resp = $_.Exception.Response
    if ($resp) {
      $code = 0
      try { $code = [int]$resp.StatusCode } catch { }
      if ($code -eq 401 -or $code -eq 403) { return $true }
    }
    return $false
  }
}

# openai-edge-tts: local Flask server, /v1/models is answered without touching Microsoft,
# so this probe measures our process, not the network.
function Test-TtsAlive {
  $busy = Get-NetTCPConnection -LocalPort $TtsPort -State Listen -ErrorAction SilentlyContinue
  if (-not $busy) { return $false }
  try {
    $r = Invoke-WebRequest -Uri ("http://127.0.0.1:" + $TtsPort + "/v1/models") -TimeoutSec 6 -UseBasicParsing
    if ($r.StatusCode -lt 500) { return $true }
    return $false
  } catch {
    $resp = $_.Exception.Response
    if ($resp) {
      $code = 0
      try { $code = [int]$resp.StatusCode } catch { }
      if ($code -eq 401 -or $code -eq 403) { return $true }
    }
    return $false
  }
}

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

function Get-WhaleProcessIds {
  $ids = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -ExpandProperty OwningProcess -Unique)
  return $ids
}

function Stop-Whale {
  $ids = @(Get-WhaleProcessIds)
  if ($ids.Count -eq 0) { Write-Log 'nothing to stop (no listener)'; return }
  foreach ($id in $ids) {
    $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$id" -ErrorAction SilentlyContinue
    if (!(Test-WhaleListener $proc)) { continue }
    $termination = Invoke-CimMethod -InputObject $proc -MethodName Terminate -ErrorAction SilentlyContinue
    if ($termination -and $termination.ReturnValue -eq 0) { Write-Log ("stopped pid " + $id) }
    else { Write-Log ("could not stop pid " + $id) }
  }
  Start-Sleep -Milliseconds 800
}

function Start-Whale {
  $vbs = Join-Path $Root 'start-hidden.vbs'
  if (-not (Test-Path -LiteralPath $vbs)) { Write-Log ('launcher missing: ' + $vbs); return }
  Start-Process -FilePath 'wscript.exe' -ArgumentList '//nologo', $vbs -WindowStyle Hidden
  Write-Log 'launcher invoked (wscript start-hidden.vbs)'
}

function Wait-ConsoleAlive([int]$seconds) {
  $deadline = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 1500
    if (Test-ConsoleAlive) { return $true }
  }
  return $false
}

function Wait-TtsAlive([int]$seconds) {
  $deadline = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 1500
    if (Test-TtsAlive) { return $true }
  }
  return $false
}

# throttle bookkeeping is shared in one state file: { restarts: [...], ttsRestarts: [...] }
# (old files only have restarts, which is fine)
function Read-State {
  if (-not (Test-Path -LiteralPath $stateFile)) { return @{ restarts = @(); ttsRestarts = @() } }
  try {
    $state = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
    return @{ restarts = @($state.restarts); ttsRestarts = @($state.ttsRestarts) }
  } catch {
    return @{ restarts = @(); ttsRestarts = @() }
  }
}

function Save-State($hash) {
  try {
    $payload = $hash | ConvertTo-Json -Compress
    [System.IO.File]::WriteAllText($stateFile, $payload, (New-Object System.Text.UTF8Encoding($false)))
  } catch {
    Write-Log ('state save failed: ' + $_.Exception.Message)
  }
}

function Read-RecentRestarts {
  $cut = (Get-Date).AddHours(-1)
  $kept = @()
  foreach ($item in @((Read-State).restarts)) {
    if (-not $item) { continue }
    $t = [datetime]::MinValue
    if ([datetime]::TryParse([string]$item, [ref]$t) -and $t -gt $cut) { $kept += $t.ToString('o') }
  }
  return $kept
}

function Read-RecentTtsRestarts {
  $cut = (Get-Date).AddHours(-1)
  $kept = @()
  foreach ($item in @((Read-State).ttsRestarts)) {
    if (-not $item) { continue }
    $t = [datetime]::MinValue
    if ([datetime]::TryParse([string]$item, [ref]$t) -and $t -gt $cut) { $kept += $t.ToString('o') }
  }
  return $kept
}

function Save-RecentRestarts([string[]]$items) {
  $state = Read-State
  $state.restarts = @($items)
  Save-State $state
}

function Save-RecentTtsRestarts([string[]]$items) {
  $state = Read-State
  $state.ttsRestarts = @($items)
  Save-State $state
}

function Invoke-Cycle {
  if (Test-ConsoleAlive) { return 'healthy' }

  Start-Sleep -Seconds $ProbeRetryDelay
  if (Test-ConsoleAlive) {
    Write-Log 'console missed one probe but answered the retry, no action'
    return 'recovered'
  }

  if (-not (Test-Path -LiteralPath $marker)) {
    Write-Log 'console down but watchdog marker missing (WhaleLife was not started by 启动.bat) -> do nothing'
    return 'idle'
  }

  $recent = @(Read-RecentRestarts)

  # A just-launched instance still loads plugins for ~15 s; do not mistake that for a hang.
  $young = @(Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -match 'whalelife' -and $_.CreationDate -and ((Get-Date) - $_.CreationDate).TotalSeconds -lt 60 })
  if ($young.Count -gt 0) {
    Write-Log ('WhaleLife process is only ' + [int]((Get-Date) - $young[0].CreationDate).TotalSeconds + 's old, assuming it is still starting')
    return 'starting'
  }

  if ($recent.Count -ge $MaxRestartsPerHour) {
    Write-Log ('too many restarts in the last hour (' + $recent.Count + '), giving up this round')
    Show-Toast 'WhaleLife 一直起不来' ('一小时内已经自动重启 ' + $recent.Count + ' 次，先不试了。看看 D:\whalelife\logs\stdout.log 和 whale-watch.log') $true
    return 'throttled'
  }

  Write-Log 'WhaleLife unhealthy -> restarting'
  Stop-Whale
  Start-Sleep -Seconds 1
  if (!(Test-Path -LiteralPath $marker) -or @(Get-WhaleProcessIds).Count) { return 'skipped' }
  Start-Whale
  $ok = Wait-ConsoleAlive $StartTimeoutSeconds
  $recent += (Get-Date).ToString('o')
  Save-RecentRestarts $recent

  if ($ok) {
    Write-Log 'restarted, console answering'
    Show-Toast 'WhaleLife 已自动重启' '后台刚才挂了或卡住没响应，已经重新拉起来了，网页可以继续用。'
    return 'restarted'
  }
  Write-Log 'restart failed, console still not answering'
  Show-Toast 'WhaleLife 重启失败' '后台没响应，自动重启也没起来。看看 D:\whalelife\logs\stdout.log 和 whale-watch.log。' $true
  return 'failed'
}

# openai-edge-tts supervisor: same marker, its own throttle counts (a voice service crash-loop
# must not eat into WhaleLife's restart budget and vice versa).
function Start-Tts {
  $py = Join-Path $TtsRoot 'venv\Scripts\python.exe'
  $server = Join-Path $TtsRoot 'app\server.py'
  if (-not (Test-Path -LiteralPath $py)) { Write-Log ('tts interpreter missing: ' + $py); return $false }
  if (-not (Test-Path -LiteralPath $server)) { Write-Log ('tts server missing: ' + $server); return $false }
  # ffmpeg sits in the WinGet user PATH; prepend it explicitly so the mp3->wav conversion
  # subprocess finds it even when the launching shell has a stripped PATH.
  $ffmpegBin = Join-Path $env:LOCALAPPDATA ('Microsoft\WinGet\Packages\Gyan.FFmpeg_Microsoft.Winget.Source_8wekyb3d8bbwe\ffmpeg-9.1-full_build\bin')
  if (Test-Path -LiteralPath (Join-Path $ffmpegBin 'ffmpeg.exe')) {
    $env:PATH = $ffmpegBin + ';' + $env:PATH
  }
  # Launch with the venv python.exe plus -WindowStyle Hidden: the whole service is
  # background by design, and no cmd.exe / bat layer is used (a bat layer would flash a
  # window on every watchdog restart).
  # NB: do NOT use the venv pythonw.exe. The venv launcher is a trampoline that re-execs
  # the real interpreter as a child; when the parent has no console, that child console
  # app allocates a NEW visible console window. python.exe -WindowStyle Hidden gives the
  # child a hidden console to inherit - empirically window=0 for parent and child.
  Start-Process -FilePath (Join-Path $TtsRoot 'venv\Scripts\python.exe') -ArgumentList ('"' + $server + '"') -WorkingDirectory $TtsRoot -WindowStyle Hidden
  Write-Log ('tts launcher invoked: python.exe ' + $server)
  return $true
}

function Invoke-TtsCycle {
  if (Test-TtsAlive) { return 'healthy' }

  Start-Sleep -Seconds $ProbeRetryDelay
  if (Test-TtsAlive) {
    Write-Log 'tts missed one probe but answered the retry, no action'
    return 'recovered'
  }

  if (-not (Test-Path -LiteralPath $marker)) {
    Write-Log 'tts down but watchdog marker missing (share the WhaleLife marker) -> do nothing'
    return 'idle'
  }

  $recent = @(Read-RecentTtsRestarts)

  # a just-launched instance needs a few seconds to bind the port
  $young = @(Get-CimInstance Win32_Process -Filter "Name='pythonw.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -match 'openai-edge-tts' -and $_.CreationDate -and ((Get-Date) - $_.CreationDate).TotalSeconds -lt 30 })
  if ($young.Count -gt 0) {
    Write-Log ('tts process is only ' + [int]((Get-Date) - $young[0].CreationDate).TotalSeconds + 's old, assuming it is still starting')
    return 'starting'
  }

  if ($recent.Count -ge $TtsMaxRestartsPerHour) {
    Write-Log ('tts too many restarts in the last hour (' + $recent.Count + '), giving up this round')
    Show-Toast '语音服务一直起不来' ('openai-edge-tts 一小时内已自动重启 ' + $recent.Count + ' 次，先不试了。看看 D:\whalelife\logs\whale-watch.log') $true
    return 'throttled'
  }

  Write-Log 'tts unhealthy -> restarting (openai-edge-tts on ' + $TtsPort + ')'
  if (!(Test-Path -LiteralPath $marker) -or (Get-NetTCPConnection -LocalPort $TtsPort -State Listen -ErrorAction SilentlyContinue)) { return 'skipped' }
  $launched = Start-Tts
  $recent = @()
  if ($launched) {
    $ok = Wait-TtsAlive $TtsStartTimeoutSeconds
    $recent += (Get-Date).ToString('o')
    Save-RecentTtsRestarts $recent
    if ($ok) {
      Write-Log 'tts restarted, /v1/models answering'
      Show-Toast '语音服务已自动重启' 'openai-edge-tts 刚才挂了，已重新拉起，鲸鱼可以继续说话。'
      return 'restarted'
    }
    Write-Log 'tts restart failed, still not answering'
    Show-Toast '语音服务重启失败' 'openai-edge-tts 没起来。看看 D:\whalelife\logs\whale-watch.log。' $true
    return 'failed'
  }
  return 'failed'
}

if ($Once) {
  if ($LoginFallback) {
    $task = Get-ScheduledTask -TaskName WhaleLifeWatch -TaskPath '\' -ErrorAction Stop
    if (!$task -or !$task.Settings.Enabled -or ($task.Triggers | Where-Object { $_.Enabled -and $_.CimClass.CimClassName -eq 'MSFT_TaskLogonTrigger' })) { exit 0 }
    $boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
    Write-Log ("startup folder invoked boot=" + $boot.ToString('s'))
    if (!(Test-Path -LiteralPath $marker)) { Write-Log 'startup: intentional stop'; exit 0 }
  }
  $mutex = New-Object Threading.Mutex($false, "Local\WhaleLifeWatch-$Port")
  $held = $false
  try {
    try { $held = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $held = $true }
    if (!$held) { Write-Log 'watchdog check already running'; exit 0 }
    $consoleResult = Invoke-Cycle
    $ttsResult = Invoke-TtsCycle
    if ($LoginFallback -or $consoleResult -ne 'healthy' -or $ttsResult -ne 'healthy') {
      Write-Log ("check console=$consoleResult tts=$ttsResult login=$LoginFallback")
    }
    if ($consoleResult -in 'failed','throttled' -or $ttsResult -in 'failed','throttled') { exit 1 }
  } finally {
    if ($held) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
  }
  exit 0
}

# resident mode: single instance guard
if (Test-Path -LiteralPath $pidFile) {
  $old = Get-Content -LiteralPath $pidFile -ErrorAction SilentlyContinue | Select-Object -First 1
  $oldPid = 0
  if ($old) { $oldPid = [int]$old }
  if ($oldPid -gt 0 -and $oldPid -ne $PID) {
    $oldProc = Get-Process -Id $oldPid -ErrorAction SilentlyContinue
    if ($oldProc -and $oldProc.ProcessName -eq 'powershell') {
      Write-Log ('watchdog already running (pid ' + $oldPid + '), exit')
      return
    }
  }
}
Set-Content -LiteralPath $pidFile -Value $PID -Encoding ASCII
Write-Log ('watchdog resident start: console port=' + $Port + ' tts port=' + $TtsPort + ' interval=' + $IntervalSeconds + 's startTimeout=' + $StartTimeoutSeconds + 's maxRestartsPerHour=' + $MaxRestartsPerHour)

while ($true) {
  $null = Invoke-Cycle
  $null = Invoke-TtsCycle
  Start-Sleep -Seconds $IntervalSeconds
}