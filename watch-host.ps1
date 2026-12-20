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

