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
function ReadApi($api){
      $req=[Net.HttpWebRequest]::Create("$endpoint/api/$api")
      $req.Proxy=$null
      $req.AllowAutoRedirect=$false
      $req.Timeout=3500
      $req.ReadWriteTimeout=3500
      $req.KeepAlive=$false
      $r=$req.GetResponse()
      try{
        $reader=New-Object IO.StreamReader($r.GetResponseStream())
        try{$reply=$reader.ReadToEnd()|ConvertFrom-Json}finally{$reader.Dispose()}
      }finally{$r.Dispose()}
  return $reply
}
$self=$PSCommandPath
$observerName='Local\WhaleLifeOllama11434Observer'
$setupPath=Join-Path $env:LOCALAPPDATA 'Ollama\OllamaSetup.exe'
$upgradeLog=Join-Path $env:LOCALAPPDATA 'Ollama\upgrade.log'
function UpdateActive {
  # The auto-updater leaves both files behind. Require a live setup and its own log.
  foreach($p in [Diagnostics.Process]::GetProcessesByName('OllamaSetup')){
    try{
      if($p.SessionId -ne [Diagnostics.Process]::GetCurrentProcess().SessionId){continue}
      $head=Get-Content -LiteralPath $upgradeLog -TotalCount 4
      if($head.Count -lt 4 -or !$head[2].EndsWith("Original Setup EXE: $setupPath",[StringComparison]::OrdinalIgnoreCase)){continue}
      $opened=[datetime]::ParseExact($head[0].Substring(0,23),'yyyy-MM-dd HH:mm:ss.fff',[Globalization.CultureInfo]::InvariantCulture)
      if(($opened-$p.StartTime).TotalSeconds -lt -0.01 -or ($opened-$p.StartTime).TotalSeconds -gt 120){continue}
      InitializeStop
      if([WhaleIdleServer]::Image($p.Id) -ne $setupPath -or [Diagnostics.FileVersionInfo]::GetVersionInfo($setupPath).FileDescription.Trim() -ne 'Ollama Setup'){continue}
      $tail=Get-Content -LiteralPath $upgradeLog -Tail 80
      if(($tail -match 'Installation process succeeded\.') -and ($tail -match 'Need to restart Windows\? No')){continue}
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
    if([WhaleIdleServer]::Stop($server.Id,$stamp)){return 'stopped'}
    return 'stop-failed'
  }finally{
    if($taken){$gate.ReleaseMutex()}
    $gate.Dispose()
  }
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
    while((EnabledNow) -and [IO.File]::GetLastWriteTimeUtc($self) -eq $revision){
      if(UpdateActive){
        $pending=$true
        $guard=New-Object Threading.Mutex($false,'Local\WhaleLifeOllama11434')
        $taken=$false
        try{
          try{$taken=$guard.WaitOne(0)}catch [Threading.AbandonedMutexException]{$taken=$true}
          if($taken){
            try{$why=StopIdleServer}catch{$why='error-'+$_.InvocationInfo.ScriptLineNumber}
            if($why -ne $last){WriteStatus "update-$why";$last=$why}
          }
        }finally{
          if($taken){$guard.ReleaseMutex()}
          $guard.Dispose()
        }
      }elseif($pending){
        Start-Sleep 3
        if((EnabledNow) -and !(UpdateActive) -and [IO.File]::GetLastWriteTimeUtc($self) -eq $revision){
          WriteStatus 'update-resume'
          $answer=& $self
          $pending=$answer -eq 'busy'
          $last=''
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
  if($status -ne 'down'){return $status}
  if(!(Test-Path -LiteralPath $exe -PathType Leaf)){return 'missing-exe'}
  $sig=Get-AuthenticodeSignature -LiteralPath $exe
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
