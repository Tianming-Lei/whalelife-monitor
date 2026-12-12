# 一行命令看后台状态：WhaleLife / 后台守护 / ComfyUI / 显卡守护
# 中文必须存成 UTF-8 带 BOM，否则 Windows PowerShell 5.1 按 ANSI 读会乱码或语法错。
$ErrorActionPreference = 'SilentlyContinue'

function Get-ListenerPid([int]$Port) {
  $c = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c) { return [int]$c.OwningProcess }
  return 0
}

function Test-Http([string]$Url, [int]$TimeoutSec = 5) {
  $sw = [Diagnostics.Stopwatch]::StartNew()
  try {
    $r = Invoke-WebRequest -Uri $Url -TimeoutSec $TimeoutSec -UseBasicParsing -ErrorAction Stop
    return @{ ok = $true; code = [int]$r.StatusCode; ms = $sw.ElapsedMilliseconds }
  } catch {
    $resp = $_.Exception.Response
    if ($resp) {
      $code = 0
      try { $code = [int]$resp.StatusCode } catch { }
      if ($code -eq 401 -or $code -eq 403) { return @{ ok = $true; code = $code; ms = $sw.ElapsedMilliseconds } }
      return @{ ok = $false; code = $code; ms = $sw.ElapsedMilliseconds }
    }
    return @{ ok = $false; code = 0; ms = $sw.ElapsedMilliseconds }
  }
}

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Write-Output ''
Write-Output ('=== ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ===')

# WhaleLife
$whalePid = Get-ListenerPid 9270
if ($whalePid -gt 0) {
  $h = Test-Http 'http://127.0.0.1:9270/api/status'
  if ($h.ok) {
    $codeText = 'HTTP ' + $h.code
    if ($h.code -eq 401 -or $h.code -eq 403) { $codeText = '未登录也算活着' }
    Write-Output ('WhaleLife      正常    pid ' + $whalePid + '    ' + $codeText + ' / ' + $h.ms + ' ms    http://127.0.0.1:9270/')
  } else {
    $ageSec = 999
    $wp = Get-Process -Id $whalePid -ErrorAction SilentlyContinue
    if ($wp -and $wp.StartTime) { $ageSec = [int]((Get-Date) - $wp.StartTime).TotalSeconds }
    if ($ageSec -lt 60) {
      Write-Output ('WhaleLife      启动中  pid ' + $whalePid + '    已经 ' + $ageSec + ' 秒，还在装载插件')
    } else {
      Write-Output ('WhaleLife      卡住！  pid ' + $whalePid + '    端口在听但不出话（等后台守护，最多 5 分钟）')
    }
  }
} else {
  Write-Output 'WhaleLife      没在跑（双击 启动.bat；后台守护若在跑，它也会自动拉起）'
}

# 后台守护（任务计划：每 5 分钟检查一次，平时没有任何常驻进程）
$marker = Join-Path $root 'logs\whale-watch.enabled'
$armed = Test-Path -LiteralPath $marker
$task = Get-ScheduledTask -TaskName 'WhaleLifeWatch' -ErrorAction SilentlyContinue
if ($task) {
  $info = Get-ScheduledTaskInfo -TaskName 'WhaleLifeWatch' -ErrorAction SilentlyContinue
  $text = '任务计划已装（' + $task.State + '）'
  if ($info) {
    $lastText = '从没跑过'
    if ($info.LastRunTime.Year -gt 2000) { $lastText = $info.LastRunTime.ToString('HH:mm:ss') + ' 结果 ' + $info.LastTaskResult }
    $text += '    上次 ' + $lastText + '    下次 ' + $info.NextRunTime.ToString('MM-dd HH:mm')
  }
  Write-Output ('后台守护       ' + $text)
  if ($armed) {
    Write-Output '  自动重启      已启用（WhaleLife 挂了/卡住，5 分钟内自动拉起并弹通知）'
  } else {
    Write-Output '  自动重启      未启用（这次不是用 启动.bat 起的，或者你刚手动停过它）'
  }
} else {
  Write-Output '后台守护       没装（双击 watchdog-on.bat 安装计划任务）'
}
$watchLog = Join-Path $root 'logs\whale-watch.log'
if (Test-Path -LiteralPath $watchLog) {
  Write-Output '  最近记录：'
  Get-Content -LiteralPath $watchLog -Tail 3 | ForEach-Object { Write-Output ('    ' + $_) }
}

# ComfyUI
$comfyPid = Get-ListenerPid 8188
if ($comfyPid -gt 0) {
  $c = Test-Http 'http://127.0.0.1:8188/system_stats'
  if ($c.ok) {
    Write-Output ('ComfyUI        正常    pid ' + $comfyPid + '    HTTP ' + $c.code + ' / ' + $c.ms + ' ms')
  } else {
    Write-Output ('ComfyUI        没响应  pid ' + $comfyPid)
  }
} else {
  Write-Output 'ComfyUI        没在跑（闲置 1 小时会自动关；下次本地出图会自己拉起，约 20-60 秒）'
}

# 语音引擎（Breeze，8139）
$breeze = @(Get-Process breeze-server -ErrorAction SilentlyContinue)
if ($breeze.Count -gt 0) {
  $b = Test-Http 'http://127.0.0.1:8139/health'
  $breezeText = '没响应'
  if ($b.ok) { $breezeText = 'HTTP ' + $b.code + ' / ' + $b.ms + ' ms' }
  Write-Output ('语音引擎      在跑    pid ' + $breeze[0].Id + '    ' + $breezeText)
} else {
  Write-Output '语音引擎      没在跑（闲置 300 秒自动关；下次说话会自动拉起，约 12 秒）'
}

# 显卡守护
$gpuPidFile = Join-Path $root 'logs\gpu-watch.pid'
$gpuPid = 0
if (Test-Path -LiteralPath $gpuPidFile) { $gpuPid = [int](Get-Content -LiteralPath $gpuPidFile | Select-Object -First 1) }
$gpuProc = Get-Process -Id $gpuPid -ErrorAction SilentlyContinue
if ($gpuProc -and $gpuProc.ProcessName -eq 'powershell') {
  Write-Output ('显卡守护       在跑    pid ' + $gpuPid + '    （ComfyUI > 语音 > Ollama 显存仲裁；闲置 1 小时关 ComfyUI）')
} else {
  Write-Output '显卡守护       没在跑（双击 启动显卡守护.vbs）'
}

# 显存
$nvidia = 'C:\Windows\System32\nvidia-smi.exe'
if (-not (Test-Path -LiteralPath $nvidia)) { $nvidia = 'nvidia-smi' }
try {
  $smi = & $nvidia --query-gpu=memory.used,memory.total --format=csv,noheader,nounits 2>$null
  if ($smi) { Write-Output ('显存           ' + ($smi | Select-Object -First 1).Trim() + ' MiB') }
} catch { }
Write-Output ''
