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

