# Copyright (c) 2026 WhaleLife contributors.
# SPDX-License-Identifier: AGPL-3.0-only
# Additional terms under AGPLv3 Section 7: see LICENSE-ADDITIONAL.
# Offline checks. Never load the production stop helper or execute a process action.
[CmdletBinding()]
param([string]$ScriptPath)
$ErrorActionPreference='Stop'
if(!$ScriptPath){
  $ScriptPath=Join-Path $PSScriptRoot 'watch-ollama.ps1'
  if(!(Test-Path -LiteralPath $ScriptPath -PathType Leaf)){$ScriptPath=Join-Path $PSScriptRoot 'files\watch-ollama.ps1'}
}
$tokens=$null;$errors=$null
$tree=[Management.Automation.Language.Parser]::ParseFile($ScriptPath,[ref]$tokens,[ref]$errors)
if($errors.Count){throw ($errors|Out-String)}
$definitions=@('DesktopLayout','SameServerRecord','LocalCatalog','ServerIdle','CanRelease','DesktopDelay','DesktopPool','InFlight','HasDesktopChild','ProbeEvidence','DesktopProbeDone','ReadOllamaRecord','WriteOllamaFile','SaveOllamaRecord','RepairOllamaRecord')
foreach($fn in $definitions){
  $part=$tree.Find({param($x) $x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $fn},$true)
  if(!$part){throw $fn}
  . ([scriptblock]::Create($part.Extent.Text))
}
function Row($addr,$procId,$state='Listen'){[pscustomobject]@{LocalAddress=$addr;OwningProcess=$procId;State=$state}}
function ReadApi($api,$url){$script:responses[$api]}
function Assert-Case($ok,$label){if(!$ok){throw $label};$script:cases++}
$cases=0
$a=Row '127.0.0.1' 123
$b=Row '::' 456
$c=Row '0.0.0.0' 456
$layout=DesktopLayout @($a,$b)
Assert-Case ($layout.managed -eq 123 -and $layout.desktop -eq 456) 'pair'
Assert-Case ((DesktopLayout @($b)).managed -eq 0) 'desktop alone'
Assert-Case ((DesktopLayout @($a,$c)).desktop -eq 456) 'IPv4'
Assert-Case (!(DesktopLayout @($a))) 'managed alone'
Assert-Case (!(DesktopLayout @($a,$b,$c))) 'extra listener'
Assert-Case (!(DesktopLayout @($a,(Row '::1' 456)))) 'IPv6 local only'
Assert-Case (!(DesktopLayout @($a,(Row '::' 123)))) 'same owner'
Assert-Case (CanRelease $layout @($a,$b)) 'idle'
Assert-Case (!(CanRelease $layout @($a,$b,(Row '127.0.0.1' 123 'Established')))) 'active'
Assert-Case (!(CanRelease $layout @($a,$b,(Row '127.0.0.1' 123 'SynReceived')))) 'connect'
Assert-Case (!(CanRelease $layout @($a))) 'desktop quit'
Assert-Case (!(CanRelease $layout @($a,(Row '::' 789)))) 'PID change'
Assert-Case (!(CanRelease $layout @($a,$c))) 'address change'
$now=[datetime]::UtcNow
$proc=[pscustomobject]@{Id=123;Name='ollama';StartTime=$now}
Assert-Case (SameServerRecord $proc @{pid=123;started=$now.ToString('o')}) 'managed'
Assert-Case (!(SameServerRecord $proc @{pid=123;started=$now.AddTicks(-1).ToString('o')})) 'reused PID'
Assert-Case (!(SameServerRecord $proc @{pid=321;started=$now.ToString('o')})) 'not owned'
$responses=@{version=@{version='1.2.3'};tags=@{models=@([pscustomobject]@{name='qwen3.5:4b';digest='a'*64})};ps=@{models=@()}}
$first=LocalCatalog 'mock'
Assert-Case ($first -and (ServerIdle 'mock')) 'catalog'
$responses.ps.models=@(1)
Assert-Case (!(ServerIdle 'mock')) 'loaded'
$responses.ps=@{}
Assert-Case (!(ServerIdle 'mock')) 'invalid ps'
$responses.tags.models[0].digest='b'*64
Assert-Case ($first -cne (LocalCatalog 'mock')) 'digest change'
$responses.tags.models[0].digest='bad'
Assert-Case (!(LocalCatalog 'mock')) 'invalid digest'
$responses.tags.models[0].name='other'
$responses.tags.models[0].digest='a'*64
Assert-Case (!(LocalCatalog 'mock')) 'model missing'

# A pooled desktop connection can remain open after the first three checks.
Assert-Case ((DesktopDelay 'busy' 4 $true 120) -eq 5) 'retry past the third busy check'
Assert-Case ((DesktopDelay 'not-ready' 9 $true 1) -eq 5) 'late HTTP readiness'
Assert-Case ((DesktopDelay 'busy' 9 $true 0) -eq 0) 'bounded window'
Assert-Case ((DesktopDelay 'busy' 3 $false 100) -eq 0) 'desktop closed'
Assert-Case ((DesktopDelay 'port-conflict' 3 $true 120) -eq 0) 'unverified listener'
Assert-Case ((DesktopDelay 'port-conflict' 1 $true 120) -eq 10) 'early retry'
Assert-Case ((DesktopDelay 'healthy' 1 $true 120) -eq 0) 'healthy'
Assert-Case ((DesktopDelay 'off' 1 $true 120) -eq 0) 'disabled'

# Exercise only the inner API validation block with mock responses. Do not
# evaluate the enclosing process-management or mutex code.
$resolve=$tree.Find({param($x) $x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'ResolveDesktop'},$true)
$apiBlock=$resolve.Find({param($x)
  $x -is [Management.Automation.Language.TryStatementAst] -and
  $x.Body.Statements[0].Extent.Text -match '^\$catalog=LocalCatalog' -and $x.CatchClauses.Count -eq 1
},$true)
if(!$apiBlock -or $apiBlock.Extent.Text -match 'Stop\(|Start-Process|Get-Process'){throw 'unexpected API checks'}
$probe=[scriptblock]::Create($apiBlock.Extent.Text+[Environment]::NewLine+'return "ready"')
$desktop=[pscustomobject]@{StartTime=Get-Date;HasExited=$false}
$server=[pscustomobject]@{HasExited=$false}
$alt='desktop';$endpoint='managed'
function ReadApi($api,$url){
  if($url -eq $alt -and $mode -eq 'timeout'){throw [Net.WebException]::new('cold start')}
  if($api -eq 'version'){return @{version='test'}}
  if($api -eq 'tags'){
    $digest='a'*64
    if($url -eq $alt -and $mode -eq 'different'){$digest='b'*64}
    return @{models=@([pscustomobject]@{name='qwen3.5:4b';digest=$digest})}
  }
  if($mode -eq 'loaded' -and $url -eq $endpoint){return @{models=@(1)}}
  return @{models=@()}
}
$mode='timeout'
Assert-Case ((& $probe) -eq 'busy') 'verified pair warming up'
$desktop.StartTime=(Get-Date).AddSeconds(-120)
Assert-Case ((& $probe) -eq 'not-ready') 'HTTP still unavailable'
$mode='different'
Assert-Case ((& $probe) -eq 'port-conflict') 'different catalog'
$mode='loaded'
Assert-Case ((& $probe) -eq 'busy') 'old service still in use'
$mode='same'
Assert-Case ((& $probe) -eq 'ready') 'matching idle servers'


# Synthetic connection and catalog checks. No live network or process access.
& {
$born=(Get-Date).AddSeconds(-23)
$app=[pscustomobject]@{Id=81;HasExited=$false;StartTime=$born}
function Row($pidToUse,$addr,$lp,$rp,$connstate='Listen',$offset=2){
  [pscustomobject]@{OwningProcess=$pidToUse;LocalAddress=$addr;LocalPort=$lp;RemotePort=$rp;RemoteAddress='127.0.0.1';State=$connstate;CreationTime=$born.AddSeconds($offset)}
}
$listen=@((Row 82 '::' 11434 0),(Row 83 '127.0.0.1' 11434 0))
$layout=DesktopLayout $listen
$one=@((Row 83 '127.0.0.1' 11434 62000 'Established'),(Row 81 '127.0.0.1' 62000 11434 'Established'))
$two=@((Row 83 '127.0.0.1' 11434 62001 'Established'),(Row 81 '127.0.0.1' 62001 11434 'Established'))
$third=@((Row 83 '127.0.0.1' 11434 62002 'Established'),(Row 81 '127.0.0.1' 62002 11434 'Established'))
function Fingerprint($rows){DesktopPool $layout ($listen+$rows)}
Assert-Case ((Fingerprint @()) -eq 'empty') 'clear'
Assert-Case (!(Fingerprint $one)) 'sole startup pair'
Assert-Case (!(Fingerprint ($one+$two))) 'two startup pairs'
Assert-Case (!(Fingerprint ($one+$two+$third))) 'three'
Assert-Case (!(Fingerprint @($one[0]))) 'orphan'
Assert-Case (!(Fingerprint ($one+$one[1]))) 'ambiguous'
Assert-Case (!(Fingerprint ($one+(Row 83 '127.0.0.1' 53456 443 'Established')))) 'outbound'
Assert-Case (!(Fingerprint @($one[0],(Row 99 '127.0.0.1' 62000 11434 'Established')))) 'other client'
Assert-Case (!(Fingerprint @($one[0],(Row 81 '127.0.0.1' 62000 11434 'Established' 11)))) 'late'
Assert-Case (!(Fingerprint @($one[0],(Row 81 '127.0.0.1' 62000 11434 'Established' -1)))) 'pre-existing'
Assert-Case (!(Fingerprint @($one[0],(Row 81 '127.0.0.1' 62000 11434 'SynSent')))) 'connecting'
Assert-Case (!(Fingerprint @($one[0],(Row 81 '127.0.0.2' 62000 11434 'Established')))) 'address'
Assert-Case (!(DesktopPool $layout (@($listen[1])+$one))) 'lost desktop server'
Assert-Case (!(DesktopPool $layout ($listen+$one+(Row 99 '::1' 11434 0)))) 'unknown listener'
$pr=Row 106 '127.0.0.1' 31000 0 'Listen' -25
$cx=Row 83 '127.0.0.1' 45111 31000 'Established'
$base=$listen+$one+$two+$pr
Assert-Case (!(DesktopPool $layout ($base+$cx))) 'simultaneous local proxy'
Assert-Case (!(Fingerprint @((Row 83 '127.0.0.1' 45112 31001 'SynSent')))) 'proxy connecting'
Assert-Case (!(Fingerprint @((Row 83 '127.0.0.1' 45113 443 'CloseWait')))) 'outbound half closed'
Assert-Case (!(DesktopPool $layout ($base+$cx+$cx))) 'additional outbound'
Assert-Case (!(DesktopPool $layout ($listen+$one+$two+$cx))) 'missing proxy'
Assert-Case (!(DesktopPool $layout ($listen+$one+$pr+$cx))) 'single pair and outbound'
$cx.CreationTime=$born.AddSeconds(3)
Assert-Case (!(DesktopPool $layout ($listen+$pr+$cx))) 'outgoing proxy without desktop clients'
Assert-Case (!(Fingerprint @($one[1]))) 'client before accept'
Assert-Case (!(Fingerprint @($cx))) 'outgoing request alone'
function ReadApi($kind,$url){
 if($kind -eq 'version'){return @{version='test'}}
 return @{models=@([pscustomobject]@{name='qwen3.5:4b';digest='a'*64},[pscustomobject]@{name='bad';digest=''})}
}
Assert-Case (!(LocalCatalog 'test')) 'incomplete second model'
}
# Use in-memory observations and file metadata, independent of the host GPU.
& {
  $part=$tree.Find({param($x) $x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'KnownBackend'},$true)
  if(!$part){throw 'KnownBackend missing'}
  $envMock=@{LOCALAPPDATA=$PSScriptRoot;SystemRoot=$PSScriptRoot}
  $exe=Join-Path $PSScriptRoot 'ollama.exe'
  $code=$part.Extent.Text.Replace('$env:','$envMock.')
  . ([scriptblock]::Create($code))
  $manual=$false
  function Test-Path {return $manual}
  function Get-Content {return $lines}
  function Get-Item {if($absent){throw 'missing'};return $fileInfo}
  function GpuLine($at){'time='+$at.ToString('o')+' level=INFO msg="inference compute" library=CUDA name=CUDA0 libdirs=ollama,cuda_v12 driver=12'}
  $now=[datetime]::UtcNow
  $fileInfo=@{Length=1;LastWriteTimeUtc=$now.AddDays(-5);CreationTimeUtc=$now.AddDays(-5)}
  $absent=$false
  $gpuLine=GpuLine $now.AddMinutes(-5)
  $lines=@($gpuLine)
  Assert-Case ((KnownBackend) -eq 'cuda_v12') 'known recent CUDA backend'
  $envMock.OLLAMA_LLM_LIBRARY='cpu'
  Assert-Case (!(KnownBackend)) 'explicit library preference'
  $envMock.Remove('OLLAMA_LLM_LIBRARY')
  $envMock.CUDA_VISIBLE_DEVICES='0'
  Assert-Case (!(KnownBackend)) 'explicit device selection'
  $envMock.Remove('CUDA_VISIBLE_DEVICES')
  foreach($key in 'OLLAMA_IGPU_ENABLE','GPU_DEVICE_ORDINAL','OLLAMA_VULKAN','ROCR_VISIBLE_DEVICES','HIP_VISIBLE_DEVICES','GGML_VK_VISIBLE_DEVICES'){
    $envMock[$key]='0'
    Assert-Case (!(KnownBackend)) $key
    $envMock.Remove($key)
  }
  $manual=$true
  Assert-Case (!(KnownBackend)) 'manual default'
  $manual=$false
  $lines=@($gpuLine,$gpuLine)
  Assert-Case (!(KnownBackend)) 'ambiguous GPUs'
  $lines=@(GpuLine $now.AddDays(-4))
  Assert-Case (!(KnownBackend)) 'stale observation'
  $lines=@($gpuLine.Replace('cuda_v12','cuda_v13'))
  Assert-Case (!(KnownBackend)) 'unverified library'
  $lines=@($gpuLine)
  $fileInfo.LastWriteTimeUtc=$now
  Assert-Case (!(KnownBackend)) 'newer binary'
  $absent=$true
  Assert-Case (!(KnownBackend)) 'missing files'
}



# Only synthetic times, PIDs and log lines. No dependence on a running app.
& {
  $since=([datetimeoffset]'2026-03-01T00:00:00Z').UtcDateTime
  $now=$since.AddSeconds(12)
  $listen='time=2026-03-01T00:00:03Z level=INFO msg="Listening on [::]:11434 (v)"'
  $compute='time=2026-03-01T00:00:06Z level=INFO msg="inference compute" library=CUDA name=CUDA0 libdirs=ollama,cuda_v12 driver=12'
  Assert-Case (ProbeEvidence @($listen,$compute) $since $now) 'probe in same run'
  Assert-Case (!(ProbeEvidence @() $since $now)) 'empty log'
  Assert-Case (!(ProbeEvidence @($listen) $since $now)) 'listen alone'
  Assert-Case (!(ProbeEvidence @($compute,$listen) $since $now)) 'reordered log'
  Assert-Case (!(ProbeEvidence @($listen,$compute) $since.AddSeconds(4) $now)) 'previous run'
  Assert-Case (!(ProbeEvidence @($listen,$compute) $since $since.AddSeconds(5))) 'future evidence'
  Assert-Case (!(ProbeEvidence @($listen.Replace('11434','11435'),$compute) $since $now)) 'wrong port'
  Assert-Case (!(ProbeEvidence @($listen,$compute.Replace('cuda_v12','cuda_v13')) $since $now)) 'unknown backend'
  Assert-Case (!(ProbeEvidence @($listen,$compute.Replace('06Z','01Z')) $since $now)) 'compute before listen'
  Assert-Case (!(ProbeEvidence @($listen,$compute.Replace('06Z','invalid')) $since $now)) 'malformed timestamp'
  Assert-Case (!(DesktopProbeDone '12,13')) 'several applications'
  $server=[pscustomobject]@{Id=52;StartTime=$since}
  $old=[pscustomobject]@{ParentProcessId=52;CreationDate=$since.AddMinutes(-5)}
  $new=[pscustomobject]@{ParentProcessId=52;CreationDate=$since.AddSeconds(2)}
  Assert-Case (!(HasDesktopChild $server @())) 'no children'
  Assert-Case (!(HasDesktopChild $server @($old))) 'retired parent PID'
  Assert-Case (HasDesktopChild $server @($old,$new)) 'both generations'
  Assert-Case (HasDesktopChild $server @($new)) 'current child'
  foreach($value in $null,[datetime]::MinValue,$since.AddMilliseconds(-400),$since.AddSeconds(-2),'unknown'){
    $new.CreationDate=$value
    Assert-Case (HasDesktopChild $server @($new)) 'uncertain creation date'
  }
  $old.ParentProcessId=51
  Assert-Case (HasDesktopChild $server @($old)) 'ambiguous parent'
  foreach($name in 'StopIdleServer','ResolveDesktop'){
    $method=$tree.Find({param($x) $x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $name},$true)
    Assert-Case ($method.Extent.Text.Contains('HasDesktopChild $server $children')) 'both paths check parent reuse'
  }
  $r=@{OwningProcess=555;State='SynSent';RemotePort=11434;RemoteAddress='127.0.0.1'}
  Assert-Case (InFlight 52 @($r)) 'connecting before accept'
  $r.RemoteAddress='::ffff:127.0.0.1'
  Assert-Case (InFlight 52 @($r)) 'mapped IPv4'
  $r.RemoteAddress='192.0.2.1'
  Assert-Case (!(InFlight 52 @($r))) 'unrelated peer'
  $r.OwningProcess=52
  Assert-Case (InFlight 52 @($r)) 'outbound pending'
  $r.State='TimeWait'
  Assert-Case (!(InFlight 52 @($r))) 'closed connection'
}
# Exercise production persistence in a unique temporary folder.
& {
  function WriteStatus($msg){$script:observedState=$msg}
  $tmpDir=Join-Path ([IO.Path]::GetTempPath()) ('wl-state-'+[guid]::NewGuid().ToString('N'))
  [void][IO.Directory]::CreateDirectory($tmpDir)
  $state=Join-Path $tmpDir 'test.json'
  try{
    RepairOllamaRecord
    Assert-Case (![IO.File]::Exists($state)) 'clean install'
    $now=[datetimeoffset]::UtcNow.ToUnixTimeSeconds()
    $stamp=([datetimeoffset]'2026-03-01T00:00:00.1234567Z').UtcDateTime.ToString('o')
    SaveOllamaRecord @{pid=51;started=$stamp;attempts=(@($now)*6)}
    $json=[IO.File]::ReadAllText($state)
    Assert-Case ($json -ceq [IO.File]::ReadAllText($state+'.lastgood')) 'mirror'
    foreach($broken in '','{"attempts":[','null','{"attempts":[],"pid":12}','{"attempts":"4"}','{"attempts":[-1]}','{"attempts":[1,2,3,4,5,6,7]}','{"attempts":[],"started":"2026-03-01T00:00:00Z","pid":0}'){
      [IO.File]::WriteAllText($state,$broken)
      Assert-Case (!(ReadOllamaRecord $state)) 'invalid record rejected'
      RepairOllamaRecord
      $r=ReadOllamaRecord $state
      Assert-Case ($r.attempts.Count -eq 6 -and $r.pid -eq 51 -and $r.started -ceq $stamp) 'mirror restores full throttle and start time'
    }
    [IO.File]::Delete($state)
    RepairOllamaRecord
    Assert-Case ([IO.File]::ReadAllText($state) -ceq $json) 'missing primary'
    [IO.File]::WriteAllText($state+'.lastgood','oops')
    RepairOllamaRecord
    Assert-Case ([IO.File]::ReadAllText($state+'.lastgood') -ceq $json) 'bad mirror'
    [IO.File]::WriteAllText($state,'oops')
    [IO.File]::WriteAllText($state+'.lastgood','oops')
    RepairOllamaRecord
    $r=ReadOllamaRecord $state
    Assert-Case (!$r.pid -and $r.attempts.Count -eq 5) 'limited recovery without owner'
    $r.attempts+=@($now)
    SaveOllamaRecord $r
    Assert-Case ((ReadOllamaRecord $state).attempts.Count -eq 6) 'subsequent attempt throttled'
    $failed=$false
    try{SaveOllamaRecord @{pid=55;attempts=@()}}catch{$failed=$true}
    Assert-Case ($failed -and (ReadOllamaRecord $state).attempts.Count -eq 6) 'invalid replacement preserves prior state'
    Assert-Case ([IO.Directory]::GetFiles($tmpDir).Count -eq 3) 'no temporary files left'
  }finally{
    foreach($suffix in '','.lastgood','.invalid'){[IO.File]::Delete($state+$suffix)}
    [IO.Directory]::Delete($tmpDir)
  }
}

Write-Output "$cases desktop sharing checks passed"
