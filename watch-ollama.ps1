# Local Ollama service for WhaleLifeWatch. No model preload or cloud requests.
[CmdletBinding()]
param([ValidateSet('Check','Enable','Pause','Observe')][string]$Action='Check')
$ErrorActionPreference='Stop'
$logs=Join-Path $PSScriptRoot 'logs'
$enabled=Join-Path $logs 'ollama-watch.enabled'
if($Action -eq 'Pause'){
  if(Test-Path -LiteralPath $enabled -PathType Leaf){Remove-Item -LiteralPath $enabled}
  return 'paused'
}
if($Action -eq 'Enable'){
  [IO.Directory]::CreateDirectory($logs)|Out-Null
  if(!(Test-Path -LiteralPath $enabled)){[IO.File]::WriteAllText($enabled,'')}
  return 'enabled'
}
if(!(Test-Path -LiteralPath $enabled -PathType Leaf)){return 'off'}
$exe=Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama.exe'
if(!(Test-Path -LiteralPath $exe -PathType Leaf)){
  $app=Get-Command ollama.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if($app){$exe=$app.Source}
}
$state=Join-Path $logs 'ollama-watch.json'
$endpoint='http://127.0.0.1:11434'
function EnabledNow {
  (Test-Path -LiteralPath $enabled -PathType Leaf) -and (Test-Path -LiteralPath (Join-Path $logs 'whale-watch.enabled') -PathType Leaf)
}
function ReadApi($api,$baseUrl=$endpoint){
      $req=[Net.HttpWebRequest]::Create("$baseUrl/api/$api")
      $req.Proxy=$null
      $req.AllowAutoRedirect=$false
      $req.Timeout=3500
      $req.ReadWriteTimeout=3500
      $req.KeepAlive=$false
      $r=$req.GetResponse()
      try{
        if([int]$r.StatusCode -ne 200){throw "Unexpected Ollama response"}
        $reader=New-Object IO.StreamReader($r.GetResponseStream())
        try{$reply=$reader.ReadToEnd()|ConvertFrom-Json}finally{$reader.Dispose()}
      }finally{$r.Dispose()}
  return $reply
}
$self=$PSCommandPath
$observerName='Local\WhaleLifeOllama11434Observer'
$setupPath=Join-Path $env:LOCALAPPDATA 'Ollama\OllamaSetup.exe'
$upgradeLog=Join-Path $env:LOCALAPPDATA 'Ollama\upgrade.log'
function RetryLoop($appLog,$serverLog,$born,$now){
  if(($now-$born).TotalSeconds -gt 240 -or ($now-$born).TotalSeconds -lt 5){return $false}
  if(!(Test-Path -LiteralPath $appLog) -or !(Test-Path -LiteralPath $serverLog)){return $false}
  $failures=@(Get-Content -LiteralPath $appLog -Tail 20 | Where-Object {
    $_ -match '^time=(\S+) .*msg="ollama exited" err="exit status 1"' -and ([datetimeoffset]$Matches[1]).UtcDateTime -ge $born
  })
  if($failures.Count -lt 5 -or ($now-([datetimeoffset]($failures[-1].Split(' ')[0].Substring(5))).UtcDateTime).TotalSeconds -gt 5){return $false}
  if([IO.File]::GetLastWriteTimeUtc($serverLog) -lt $born){return $false}
  return [bool](Get-Content -LiteralPath $serverLog -Tail 5 | Where-Object {$_ -match '^Error: mkdir .*\\models\\blobs: .*ensure path elements are traversable'})
}
function OtherClient($appId,$ownerId){
  $pairs=@(Get-NetTCPConnection -State Established -ErrorAction Stop | Where-Object {$_.LocalPort -eq 11434 -or $_.RemotePort -eq 11434})
  $clients=@($pairs|Where-Object RemotePort -eq 11434)
  $servers=@($pairs|Where-Object LocalPort -eq 11434)
  if($clients.Count -ne $servers.Count){return $true}
  foreach($c in $clients){
    if($c.OwningProcess -ne $appId -or $c.LocalAddress -ne '127.0.0.1' -or $c.RemoteAddress -ne '127.0.0.1'){return $true}
    $reverse=@($servers|Where-Object {$_.RemotePort -eq $c.LocalPort -and $_.OwningProcess -eq $ownerId -and $_.LocalAddress -eq $c.RemoteAddress -and $_.RemoteAddress -eq $c.LocalAddress})
    if($reverse.Count -ne 1){return $true}
  }
  return $false
}

function WatchFinishedWizard {
  # Armed only by a verified post-install retry loop ended in this observer.
  $w=$script:finishedWizard
  if(!$w){return}
  if($w.age.Elapsed.TotalSeconds -gt 300){$script:finishedWizard=$null;return}
  if($w.next -gt $w.age.Elapsed.TotalSeconds){return}
  $w.next=$w.age.Elapsed.TotalSeconds+10
  $tmp=Get-Process -Id $w.tmpId -ErrorAction SilentlyContinue
  $parent=Get-Process -Id $w.parentId -ErrorAction SilentlyContinue
  if(!$tmp -or !$parent -or $tmp.StartTime.ToFileTimeUtc() -ne $w.tmpStamp -or $parent.StartTime.ToFileTimeUtc() -ne $w.parentStamp){
    $script:finishedWizard=$null
    return
  }
  $child=Get-CimInstance Win32_Process -Filter "ProcessId=$($tmp.Id)"
  if(!$child -or $child.ParentProcessId -ne $parent.Id -or $tmp.MainWindowHandle -ne 0 -or
     (Get-CimInstance Win32_Process -Filter "ParentProcessId=$($tmp.Id)") -or
     [WhaleIdleServer]::Image($tmp.Id) -ne $w.path -or [WhaleIdleServer]::Image($parent.Id) -ne $setupPath){
    $w.same=$null
    return
  }
  $sample="$($child.ReadTransferCount)/$($child.WriteTransferCount)/$($child.KernelModeTime)/$($child.UserModeTime)"
  if($w.same -ne $sample){$w.same=$sample;$w.since=$w.age.Elapsed.TotalSeconds;return}
  if(($w.age.Elapsed.TotalSeconds-$w.since) -lt 90){return}
  # Require a signed, idle wizard after the desktop and its shell have exited.
  $sig=Get-AuthenticodeSignature -LiteralPath $w.path
  if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.GetNameInfo('SimpleName',$false) -ne 'Ollama Inc.'){return}
  if((ServiceState) -ne 'healthy' -or !(EnabledNow)){return}
  $record=Get-Content -LiteralPath $state -Raw|ConvertFrom-Json
  if($record.pid -ne $w.serviceId -or (Get-NetTCPConnection -LocalPort 11434 -State Listen).OwningProcess -ne $record.pid -or
     (Get-Process -Id $record.pid).StartTime.ToFileTimeUtc() -ne $w.serviceStamp){return}
  $tmp.Refresh()
  $again=Get-CimInstance Win32_Process -Filter "ProcessId=$($tmp.Id)"
  if(!$again -or "$($again.ReadTransferCount)/$($again.WriteTransferCount)/$($again.KernelModeTime)/$($again.UserModeTime)" -ne $sample -or
     $tmp.MainWindowHandle -ne 0 -or (Get-CimInstance Win32_Process -Filter "ParentProcessId=$($tmp.Id)")){return}
  $script:finishedWizard=$null
  if([WhaleIdleServer]::Stop($tmp.Id,$w.tmpStamp)){WriteStatus 'update-idle-wizard-ended'}
}

function CheckFailedLaunch($proc,$wizard,$launcher,$wizardPath){
  # Only the desktop launched by this installer after a managed stop.
  $folder=Split-Path $upgradeLog
  $guiPath=Join-Path (Split-Path $exe) 'ollama app.exe'
  $app=Get-Process -Id $proc.ProcessId -ErrorAction Stop
  $born=$app.StartTime.ToUniversalTime()
  if(!(RetryLoop "$folder\app.log" "$folder\server.log" $born ([datetime]::UtcNow))){return}
  $cert=Get-AuthenticodeSignature -LiteralPath $guiPath
  if($cert.Status -ne 'Valid' -or $cert.SignerCertificate.GetNameInfo('SimpleName',$false) -ne 'Ollama Inc.'){return}
  if([WhaleIdleServer]::Image($app.Id) -ne $guiPath -or !(EnabledNow)){return}
  if((ServiceState) -ne 'healthy'){return}
  $record=Get-Content -LiteralPath $state -Raw|ConvertFrom-Json
  $owner=Get-NetTCPConnection -LocalPort 11434 -State Listen
  if($owner.OwningProcess -ne $record.pid -or (Get-Process -Id $record.pid).StartTime.ToFileTimeUtc() -ne ([datetimeoffset]$record.started).UtcDateTime.ToFileTimeUtc()){return}
  if(OtherClient $app.Id $record.pid){return}
  $active=ReadApi 'ps'
  if($null -eq $active.models -or @($active.models).Count -or !(EnabledNow)){return}
  if(!(RetryLoop "$folder\app.log" "$folder\server.log" $born ([datetime]::UtcNow))){return}
  $tmp=Get-Process -Id $wizard.ProcessId
  $ticket=@{parentId=$launcher.Id;parentStamp=$launcher.StartTime.ToFileTimeUtc()
    tmpId=$tmp.Id;tmpStamp=$tmp.StartTime.ToFileTimeUtc();path=$wizardPath
    serviceId=$record.pid;serviceStamp=([datetimeoffset]$record.started).UtcDateTime.ToFileTimeUtc()
    age=[diagnostics.stopwatch]::StartNew();next=3;same=$null;since=0}
  if([WhaleIdleServer]::Stop($app.Id,$born.ToFileTimeUtc())){
    $script:finishedWizard=$ticket
    WriteStatus 'update-desktop-retry-ended'
  }
}
function ManualSetup($p,$checkRetry=$false) {
  # A normal interactive Inno installer does not produce upgrade.log.
  # Require a live child wizard inside this user's temporary directory.
  $temp=[IO.Path]::GetTempPath().TrimEnd('\')
  foreach($child in Get-CimInstance Win32_Process -Filter "ParentProcessId=$($p.Id) AND Name='OllamaSetup.tmp'"){
    if($child.SessionId -ne $p.SessionId){continue}
    $path=[WhaleIdleServer]::Image($child.ProcessId)
    if(!$path -or [IO.Path]::GetFileName($path) -ne 'OllamaSetup.tmp'){continue}
    $dir=[IO.Path]::GetDirectoryName($path)
    if([IO.Path]::GetFullPath([IO.Path]::GetDirectoryName($dir)) -eq $temp -and [IO.Path]::GetFileName($dir) -match '^is-[a-z0-9]+\.tmp$'){
      # A replacement already launched by the guard belongs to the new generation.
      if(!$checkRetry -and (Test-Path -LiteralPath $state)){
        $saved=Get-Content -LiteralPath $state -Raw | ConvertFrom-Json
        if($saved.started -and ([datetimeoffset]$saved.started).UtcDateTime -gt $p.StartTime.ToUniversalTime()){return $false}
      }
      # Inno waits for the post-install desktop process. File replacement is over.
      foreach($shell in Get-CimInstance Win32_Process -Filter "ParentProcessId=$($child.ProcessId) AND Name='cmd.exe'"){
        if($shell.CreationDate -lt $child.CreationDate -or [WhaleIdleServer]::Image($shell.ProcessId) -ne "$env:SystemRoot\System32\cmd.exe"){continue}
        foreach($gui in Get-CimInstance Win32_Process -Filter "ParentProcessId=$($shell.ProcessId) AND Name='ollama app.exe'"){
          if($gui.SessionId -eq $p.SessionId -and $gui.CreationDate -ge $shell.CreationDate -and [WhaleIdleServer]::Image($gui.ProcessId) -eq (Join-Path (Split-Path $exe) 'ollama app.exe')){
            if($checkRetry){CheckFailedLaunch $gui $child $p $path;return $false}
            WriteStatus $key
            return $false
          }
        }
      }
      return $true
    }
  }
  return $false
}
function UpdateActive {
  foreach($p in [Diagnostics.Process]::GetProcessesByName('OllamaSetup')){
    try{
      if($p.SessionId -ne [Diagnostics.Process]::GetCurrentProcess().SessionId){continue}
      InitializeStop
      if([WhaleIdleServer]::Image($p.Id) -ne $setupPath -or [Diagnostics.FileVersionInfo]::GetVersionInfo($setupPath).FileDescription.Trim() -ne 'Ollama Setup'){continue}
      $key="update-finalized $($p.Id) $($p.StartTime.ToFileTimeUtc())"
      $history=Join-Path $logs 'ollama-watch.log'
      # Restore an interrupted observer only with a matching completed installer
      # and a managed stop recorded during that installation.
      if($Action -eq 'Observe' -and $script:drained -ne $key -and (Test-Path -LiteralPath $history)){
        $events=@(Get-Content -LiteralPath $history -Tail 100)
        $final=$events|Where-Object {$_.EndsWith(" $key")}|Select-Object -Last 1
        $stop=$events|Where-Object {$_.EndsWith(' update-stopped')}|Select-Object -Last 1
        if($final -and $stop -and $stop -lt $final -and [datetime]::ParseExact($stop.Substring(0,19),'yyyy-MM-dd HH:mm:ss',$null) -ge $p.StartTime.AddSeconds(-1)){
          $script:drained=$key
          $script:retryUntil=[datetime]::ParseExact($final.Substring(0,19),'yyyy-MM-dd HH:mm:ss',$null).ToUniversalTime().AddSeconds(240)
        }
      }
      if($Action -eq 'Observe' -and $script:drained -eq $key -and $script:retryUntil -gt [datetime]::UtcNow){
        try{$null=ManualSetup $p $true}catch{WriteStatus ('update-desktop-check-error-'+$_.InvocationInfo.ScriptLineNumber)}
      }
      if((Test-Path -LiteralPath $history) -and (Get-Content -LiteralPath $history -Tail 100 | Where-Object {$_.EndsWith(" $key")})){continue}
      $script:setupStarted=$p.StartTime
      $script:setupKey=$key
      $current=$false
      try{
        $head=Get-Content -LiteralPath $upgradeLog -TotalCount 4
        if($head.Count -ge 4 -and $head[2].EndsWith("Original Setup EXE: $setupPath",[StringComparison]::OrdinalIgnoreCase)){
          $opened=[datetime]::ParseExact($head[0].Substring(0,23),'yyyy-MM-dd HH:mm:ss.fff',[Globalization.CultureInfo]::InvariantCulture)
          $current=($opened-$p.StartTime).TotalSeconds -ge -0.01
        }
      }catch{}
      if(!$current){
        if(ManualSetup $p){return $true}
        continue
      }
      try{
        $tail=Get-Content -LiteralPath $upgradeLog -Tail 80
        if(($tail -match 'Installation process succeeded\.') -and ($tail -match 'Need to restart Windows\? No')){WriteStatus $key;continue}
      }catch{}
      return $true
    }catch{continue}finally{$p.Dispose()}
  }
  return $false
}

function InitializeStop {
  if('WhaleIdleServer' -as [type]){return}
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class WhaleIdleServer {
  [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(int access,bool inherit,int pid);
  [DllImport("kernel32.dll")] static extern bool GetProcessTimes(IntPtr h,out long created,out long exit,out long kernel,out long user);
  [DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr h,uint code);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  [DllImport("kernel32.dll",CharSet=CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h,int flags,System.Text.StringBuilder path,ref int size);
  public static string Image(int pid) {
    IntPtr h=OpenProcess(0x1000,false,pid);
    if(h==IntPtr.Zero) return null;
    try {
      int n=32768;
      var path=new System.Text.StringBuilder(n);
      return QueryFullProcessImageName(h,0,path,ref n) ? path.ToString() : null;
    } finally { CloseHandle(h); }
  }
  public static bool Stop(int pid,long stamp) {
    IntPtr h=OpenProcess(0x1001,false,pid);
    if(h==IntPtr.Zero) return false;
    try {
      long started,e,k,u;
      return GetProcessTimes(h,out started,out e,out k,out u) && started==stamp && TerminateProcess(h,0);
    } finally { CloseHandle(h); }
  }
}
'@
}
function StopIdleServer {
  if(!(Test-Path -LiteralPath $state)){return 'unmanaged'}
  $record=Get-Content -LiteralPath $state -Raw|ConvertFrom-Json
  if(!$record.pid -or !$record.started){return 'unmanaged'}
  $stamp=([datetimeoffset]$record.started).UtcDateTime.ToFileTimeUtc()
  $server=Get-Process -Id $record.pid -ErrorAction SilentlyContinue
  if(!$server){return 'down'}
  if($server.Name -ne 'ollama' -or $server.StartTime.ToFileTimeUtc() -ne $stamp -or $server.SessionId -ne [Diagnostics.Process]::GetCurrentProcess().SessionId){return 'unmanaged'}
  $gate=New-Object Threading.Mutex($false,'Local\WhaleLifeLocalInference')
  $taken=$false
  try{
    try{$taken=$gate.WaitOne(0)}catch [Threading.AbandonedMutexException]{$taken=$true}
    if(!$taken){return 'in-use'}
    InitializeStop
    if([WhaleIdleServer]::Image($server.Id) -ne $exe){return 'unmanaged'}
    if((ServiceState) -ne 'healthy'){return 'unverified'}
    $models=ReadApi 'ps'
    if($null -eq $models.models -or @($models.models).Count){return 'in-use'}
    if(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($server.Id) AND Name <> 'conhost.exe'"){return 'in-use'}
    $tcp=@(Get-NetTCPConnection -LocalPort 11434)
    $listen=@($tcp|Where-Object State -eq Listen)
    if($listen.Count -ne 1 -or $listen[0].OwningProcess -ne $server.Id -or $listen[0].LocalAddress -ne '127.0.0.1'){return 'unmanaged'}
    if($tcp|Where-Object State -in Established,SynReceived,CloseWait){return 'in-use'}
    if(!(EnabledNow) -or !(UpdateActive)){return 'cancelled'}
    if(!$script:setupStarted -or $server.StartTime -ge $script:setupStarted){return "newer-service"}
    if([WhaleIdleServer]::Stop($server.Id,$stamp)){return 'stopped'}
    return 'stop-failed'
  }finally{
    if($taken){$gate.ReleaseMutex()}
    $gate.Dispose()
  }
}
# Passive check only. Never use the socket snapshot as permission to stop.
function DesktopOverlap {
  $local=$false
  $wide=$false
  foreach($ep in [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()){
    if($ep.Port -ne 11434){continue}
    if($ep.Address.ToString() -eq '127.0.0.1'){$local=$true}
    if($ep.Address.ToString() -in '::','0.0.0.0'){$wide=$true}
  }
  return $local -and $wide
}
function LoopbackInUse {
  foreach($pair in [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpConnections()){
    if($pair.LocalEndPoint.Port -eq 11434 -and $pair.LocalEndPoint.Address.ToString() -eq '127.0.0.1' -and
       $pair.State.ToString() -notin 'TimeWait','Closed','Bound'){return $true}
  }
  return $false
}
function DesktopDelay($status,$attempts,$open,$remaining){
  if($open -and $remaining -gt 0 -and $status -in 'busy','not-ready'){return 5}
  if($attempts -lt 3 -and $status -in 'busy','not-ready','port-conflict'){return 10}
  return 0
}
function ObserveUpdates {
  $single=New-Object Threading.Mutex($false,$observerName)
  $heldObserver=$false
  try{
    try{$heldObserver=$single.WaitOne(0)}catch [Threading.AbandonedMutexException]{$heldObserver=$true}
    if(!$heldObserver){return}
    $revision=[IO.File]::GetLastWriteTimeUtc($self)
    $pending=$false
    $last=''
    $desktopKey=''
    $desktopUntil=[datetime]::MinValue
    $waitingForClients=$false
    $recheckAt=[datetime]::MaxValue
    $desktopChecks=0
    while((EnabledNow) -and [IO.File]::GetLastWriteTimeUtc($self) -eq $revision){
      if($script:finishedWizard){try{WatchFinishedWizard}catch{$script:finishedWizard=$null;WriteStatus ("update-wizard-check-error-"+$_.InvocationInfo.ScriptLineNumber)}}
      if(UpdateActive){
        $pending=$true
        $retries=0
        $guard=New-Object Threading.Mutex($false,'Local\WhaleLifeOllama11434')
        $taken=$false
        try{
          try{$taken=$guard.WaitOne(0)}catch [Threading.AbandonedMutexException]{$taken=$true}
          if($taken){
            try{$why=StopIdleServer}catch{$why='error-'+$_.InvocationInfo.ScriptLineNumber}
            if($why -eq 'stopped'){$script:drained=$script:setupKey}
            if($why -ne $last){WriteStatus "update-$why";$last=$why}
          }
        }finally{
          if($taken){$guard.ReleaseMutex()}
          $guard.Dispose()
        }
      }elseif($pending){
        Start-Sleep 3
        if((EnabledNow) -and !(UpdateActive) -and [IO.File]::GetLastWriteTimeUtc($self) -eq $revision){
          $script:retryUntil=[datetime]::UtcNow.AddSeconds(240)
          WriteStatus 'update-resume'
          $answer=& $self
          # The installer-launched desktop can briefly bind the socket while retrying.
          $retries++
          $pending=$retries -lt 6 -and ($answer -in 'busy','port-conflict','not-ready','startup-port-conflict','startup-not-ready' -or $answer -like 'error-*')
          $last=''
        }
      }else{
        # A transition gets a bounded recheck. Keep the existing scheduled
        # task as a safety net and never launch here during an upgrade.
        $apps=[Diagnostics.Process]::GetProcessesByName('ollama app')
        try{$key=(@($apps|ForEach-Object {$_.Id}|Sort-Object) -join ',')}
        finally{foreach($appProc in $apps){$appProc.Dispose()}}
        if($key -ne $desktopKey){
          $desktopKey=$key
          $desktopChecks=0
          $waitingForClients=$false
          $desktopUntil=[datetime]::UtcNow.AddSeconds(210)
          $recheckAt=[datetime]::UtcNow.AddSeconds($(if($key){5}else{1}))
        }elseif([datetime]::UtcNow -ge $recheckAt -and (EnabledNow) -and [IO.File]::GetLastWriteTimeUtc($self) -eq $revision){
          # The desktop opens pooled connections to the managed listener
          # before its own server is ready. Wait for those to drain naturally.
          # No inference mutex is held while polling these local snapshots.
          $defer=$false
          if($key -and [datetime]::UtcNow -lt $desktopUntil){
            try{$defer=(DesktopOverlap) -and (LoopbackInUse)}catch{$defer=$false}
          }
          if($defer){
            if(!$waitingForClients){WriteStatus 'desktop-wait-clients';$waitingForClients=$true}
            $recheckAt=[datetime]::UtcNow.AddSeconds(2)
          }else{
            $waitingForClients=$false
            $recheckAt=[datetime]::MaxValue
            $answer=& $self -Action Check
            $desktopChecks++
            $remaining=($desktopUntil-[datetime]::UtcNow).TotalSeconds
            $delay=DesktopDelay $answer $desktopChecks ([bool]$key) $remaining
            if($delay){$recheckAt=[datetime]::UtcNow.AddSeconds($delay)}
          }
        }
      }
      Start-Sleep -Milliseconds 1500
    }
  }finally{
    if($heldObserver){$single.ReleaseMutex()}
    $single.Dispose()
  }
}
function EnsureObserver {
  try{$m=[Threading.Mutex]::OpenExisting($observerName);$m.Dispose();return}
  catch [Threading.WaitHandleCannotBeOpenedException]{}
  Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -WindowStyle Hidden -ArgumentList ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$self+'" -Action Observe')
}
function WriteStatus($message){
  $log=Join-Path $logs 'ollama-watch.log'
  if((Test-Path -LiteralPath $log) -and (Get-Item -LiteralPath $log).Length -gt 1MB){[IO.File]::WriteAllText($log,'')}
  Add-Content -LiteralPath $log -Encoding UTF8 -Value ("$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $message")
}


# Desktop sharing is only recognized for the local app's signed server.
# No changes to network exposure, desktop preferences, or other applications.
function ServerSignature {
  # A Windows PowerShell observer may inherit PS 7's incompatible module path.
  $module=Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Security\Microsoft.PowerShell.Security.psd1'
  Import-Module -Name $module -Scope Local -ErrorAction Stop
  return Microsoft.PowerShell.Security\Get-AuthenticodeSignature -LiteralPath $exe -ErrorAction Stop
}
function DesktopLayout($listeners){
  $wide=@($listeners|Where-Object LocalAddress -in '::','0.0.0.0')
  $loop=@($listeners|Where-Object LocalAddress -eq '127.0.0.1')
  if($wide.Count -ne 1 -or $loop.Count -gt 1 -or @($listeners).Count -ne 1+$loop.Count){return}
  if($loop.Count -and $wide[0].OwningProcess -eq $loop[0].OwningProcess){return}
  return @{desktop=[int]$wide[0].OwningProcess;address=$wide[0].LocalAddress;managed=[int]$loop[0].OwningProcess}
}
function ServerIdentity($idToCheck,$expected){
  $p=Get-Process -Id $idToCheck -ErrorAction SilentlyContinue
  if(!$p -or $p.SessionId -ne [Diagnostics.Process]::GetCurrentProcess().SessionId -or
      !$p.StartTime -or [WhaleIdleServer]::Image($p.Id) -ne $expected){return}
  return $p
}
function DesktopServer($idToCheck){
  $p=ServerIdentity $idToCheck $exe
  if(!$p -or $p.Name -ne 'ollama'){return}
  $child=Get-CimInstance Win32_Process -Filter "ProcessId=$idToCheck"
  if(!$child.ParentProcessId){return}
  $parent=ServerIdentity $child.ParentProcessId (Join-Path (Split-Path $exe) 'ollama app.exe')
  if(!$parent -or $parent.StartTime -gt $p.StartTime){return}
  $sig=ServerSignature
  if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.GetNameInfo('SimpleName',$false) -ne 'Ollama Inc.'){return}
  return $p
}
function SameServerRecord($p,$record){
  if(!$p -or $p.Name -ne 'ollama' -or $record.pid -ne $p.Id -or !$record.started){return $false}
  return ([datetimeoffset]$record.started).UtcDateTime.ToFileTimeUtc() -eq $p.StartTime.ToFileTimeUtc()
}
function LocalCatalog($url){
  $v=ReadApi 'version' $url
  $t=ReadApi 'tags' $url
  if(!$v.version -or @($t.models.name) -notcontains 'qwen3.5:4b'){return}
  $items=foreach($item in $t.models){
    if(!$item.name -or $item.digest -notmatch '^[a-f0-9]{64}$'){return}
    "$($item.name)=$($item.digest)"
  }
  return "$($v.version)|"+(@($items|Sort-Object) -join '|')
}
function ServerIdle($url){
  $info=ReadApi 'ps' $url
  return $null -ne $info.models -and !@($info.models).Count
}
function CanRelease($layout,$connections){
  $now=DesktopLayout @($connections|Where-Object State -eq Listen)
  if(!$now -or !$layout.managed -or $now.managed -ne $layout.managed -or $now.desktop -ne $layout.desktop -or $now.address -ne $layout.address){return $false}
  return !($connections|Where-Object {$_.OwningProcess -eq $layout.managed -and $_.State -notin 'Listen','TimeWait','Closed','Bound'})
}
function ResolveDesktop {
  $layout=DesktopLayout @(Get-NetTCPConnection -LocalPort 11434 -State Listen -ErrorAction Stop)
  if(!$layout){return 'port-conflict'}
  InitializeStop
  $desktop=DesktopServer $layout.desktop
  if(!$desktop){return 'port-conflict'}
  if(!$layout.managed){
    if(!(LocalCatalog $endpoint)){return 'model-missing'}
    if($desktop.HasExited){return 'not-ready'}
    return 'healthy'
  }
  if(!(Test-Path -LiteralPath $state -PathType Leaf)){return 'port-conflict'}
  $server=ServerIdentity $layout.managed $exe
  if(!(SameServerRecord $server (Get-Content -LiteralPath $state -Raw|ConvertFrom-Json))){return 'port-conflict'}
  if(($desktop.StartTime -gt (Get-Date).AddSeconds(-4)) -or (LoopbackInUse)){return 'busy'}
  $stamp=$server.StartTime.ToFileTimeUtc()
  $gate=New-Object Threading.Mutex($false,'Local\WhaleLifeLocalInference')
  $taken=$false
  try{
    try{$taken=$gate.WaitOne(0)}catch [Threading.AbandonedMutexException]{$taken=$true}
    if(!$taken){return 'busy'}
    # A different IPv4 loopback address reaches the wildcard, not the
    # specific 127.0.0.1 binding. An IPv6-only socket cannot take over.
    $alt='http://127.0.0.2:11434'
    try{
      $catalog=LocalCatalog $alt
      if(!$catalog -or (LocalCatalog $endpoint) -cne $catalog){return 'port-conflict'}
      if(!(ServerIdle $alt) -or !(ServerIdle $endpoint)){return 'busy'}
    }catch [Net.WebException]{
      # During GPU discovery the wildcard may listen before it serves HTTP.
      # Only defer a verified pair; all identity and catalog checks still apply.
      if($desktop.StartTime -gt (Get-Date).AddSeconds(-90) -and !$desktop.HasExited -and !$server.HasExited){return 'busy'}
      return 'not-ready'
    }
    if(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($server.Id) AND Name <> 'conhost.exe'"){return 'busy'}
    if(!(EnabledNow) -or (UpdateActive) -or [Diagnostics.Process]::GetProcessesByName('OllamaSetup').Length){return 'busy'}
    if(!(SameServerRecord $server (Get-Content -LiteralPath $state -Raw|ConvertFrom-Json))){return 'port-conflict'}
    if(!(CanRelease $layout @(Get-NetTCPConnection -LocalPort 11434 -ErrorAction Stop))){return 'busy'}
    if($server.HasExited -or $desktop.HasExited -or !(EnabledNow)){return 'busy'}
    if(![WhaleIdleServer]::Stop($server.Id,$stamp)){return 'handoff-failed'}
    WriteStatus 'desktop-handoff'
    for($i=0;$i -lt 8;$i++){
      Start-Sleep -Milliseconds 250
      $current=ServiceState
      if($current -eq 'down'){return 'down'}
      $after=DesktopLayout @(Get-NetTCPConnection -State Listen -LocalPort 11434 -ErrorAction SilentlyContinue)
      if($after -and !$after.managed -and $after.desktop -eq $desktop.Id -and !$desktop.HasExited){
        if((LocalCatalog $endpoint) -ceq $catalog){return 'healthy'}
        return 'not-ready'
      }
    }
    return 'not-ready'
  }finally{
    if($taken){$gate.ReleaseMutex()}
    $gate.Dispose()
  }
}

function ServiceState {
  $sockets=@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object Port -eq 11434)
  if(!$sockets.Count){return 'down'}
  if($sockets.Count -ne 1 -or $sockets[0].Address.ToString() -ne '127.0.0.1'){return 'port-conflict'}
  $listener=@(Get-NetTCPConnection -State Listen -LocalPort 11434 -ErrorAction Stop)
  if($listener.Count -ne 1){return 'port-conflict'}
  $owner=Get-Process -Id $listener[0].OwningProcess -ErrorAction Stop
  if($owner.Name -ne 'ollama'){return 'port-conflict'}
  if($owner.Path){
    if($owner.Path -ne $exe){return 'port-conflict'}
  }else{
    # Scheduled processes can hide the path from a login session. Match both PID and exact creation time.
    if(!(Test-Path -LiteralPath $state)){return 'port-conflict'}
    $saved=Get-Content -LiteralPath $state -Raw|ConvertFrom-Json
    if($saved.started -is [datetime]){$saved.started=$saved.started.ToUniversalTime().ToString('o')}
    if($owner.Id -ne $saved.pid -or !$owner.StartTime -or $owner.StartTime.ToUniversalTime().ToString('o') -ne $saved.started){return 'port-conflict'}
  }
  try{
    foreach($api in 'version','tags'){
      $reply=ReadApi $api
      if($api -eq 'version' -and !$reply.version){return 'not-ready'}
      if($api -eq 'tags' -and @($reply.models.name) -notcontains 'qwen3.5:4b'){return 'model-missing'}
    }
    return 'healthy'
  }catch{return 'not-ready'}
}
function CheckService {
  if(!(EnabledNow)){return 'off'}
  EnsureObserver
  if(UpdateActive){return 'busy'}
  $status=ServiceState
  if($status -eq 'not-ready'){Start-Sleep 2;$status=ServiceState}
  if($status -eq 'port-conflict'){
    try{$status=ResolveDesktop}
    catch [Net.WebException]{return 'not-ready'}
    catch{
      WriteStatus ('desktop-check-error-'+$_.InvocationInfo.ScriptLineNumber)
      return 'port-conflict'
    }
  }
  if($status -ne 'down'){return $status}
  if(!(Test-Path -LiteralPath $exe -PathType Leaf)){return 'missing-exe'}
  $sig=ServerSignature
  if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.GetNameInfo('SimpleName',$false) -ne 'Ollama Inc.'){return 'signature-invalid'}
  $now=[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  $recent=@()
  if(Test-Path -LiteralPath $state){
    $record=Get-Content -LiteralPath $state -Raw|ConvertFrom-Json
    $recent=@($record.attempts | Where-Object {$_ -gt $now-3600 -and $_ -le $now})
  }
  if($recent.Count -ge 6){return 'throttled'}
  if(!(EnabledNow)){return 'off'}
  $status=ServiceState
  if($status -ne 'down'){return $status}
  if(UpdateActive){return 'busy'}
  $record=@{attempts=@($recent)+@($now)}
  $record|ConvertTo-Json -Compress|Set-Content -LiteralPath $state -Encoding ASCII
  $oldHost=$env:OLLAMA_HOST
  $oldCloud=$env:OLLAMA_NO_CLOUD
  $oldContext=$env:OLLAMA_CONTEXT_LENGTH
  try{
  $env:OLLAMA_HOST='127.0.0.1:11434'
  $env:OLLAMA_NO_CLOUD='1'
  $env:OLLAMA_CONTEXT_LENGTH='4096'
  $child=Start-Process -FilePath $exe -ArgumentList 'serve' -WorkingDirectory (Split-Path $exe) -WindowStyle Hidden -PassThru
  }finally{
    $env:OLLAMA_HOST=$oldHost
    $env:OLLAMA_NO_CLOUD=$oldCloud
    $env:OLLAMA_CONTEXT_LENGTH=$oldContext
  }
  $record.pid=$child.Id
  $record.started=$child.StartTime.ToUniversalTime().ToString('o')
  $record|ConvertTo-Json -Compress|Set-Content -LiteralPath $state -Encoding ASCII
  for($i=0;$i -lt 12;$i++){
    Start-Sleep 1
    $status=ServiceState
    if($status -eq 'healthy'){return 'started'}
    if($child.HasExited -or $status -in 'model-missing','port-conflict'){break}
  }
  return "startup-$status"
}
if($Action -eq 'Observe'){ObserveUpdates;return}
$lock=New-Object Threading.Mutex($false,'Local\WhaleLifeOllama11434')
$held=$false
try{
  try{$held=$lock.WaitOne(0)}catch [Threading.AbandonedMutexException]{$held=$true}
  if(!$held){return 'busy'}
  try{$result=CheckService}catch{$result='error-'+$_.Exception.GetType().Name+'-line-'+$_.InvocationInfo.ScriptLineNumber}
  if($result -ne 'off'){
    WriteStatus $result
  }
  return $result
}finally{
  if($held){$lock.ReleaseMutex()}
  $lock.Dispose()
}
