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
$definitions=@('DesktopLayout','SameServerRecord','LocalCatalog','ServerIdle','CanRelease','DesktopDelay','DesktopPool')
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
function Fingerprint($rows){DesktopPool $layout $app ($listen+$rows)}
Assert-Case ((Fingerprint @()) -eq 'empty') 'clear'
Assert-Case ((Fingerprint $one) -match '^62000@') 'sole startup pair'
Assert-Case ((Fingerprint ($one+$two)) -match '^62000@.*,62001@') 'two startup pairs'
Assert-Case (!(Fingerprint ($one+$two+$third))) 'three'
Assert-Case (!(Fingerprint @($one[0]))) 'orphan'
Assert-Case (!(Fingerprint ($one+$one[1]))) 'ambiguous'
Assert-Case (!(Fingerprint ($one+(Row 83 '127.0.0.1' 53456 443 'Established')))) 'outbound'
Assert-Case (!(Fingerprint @($one[0],(Row 99 '127.0.0.1' 62000 11434 'Established')))) 'other client'
Assert-Case (!(Fingerprint @($one[0],(Row 81 '127.0.0.1' 62000 11434 'Established' 11)))) 'late'
Assert-Case (!(Fingerprint @($one[0],(Row 81 '127.0.0.1' 62000 11434 'Established' -1)))) 'pre-existing'
Assert-Case (!(Fingerprint @($one[0],(Row 81 '127.0.0.1' 62000 11434 'SynSent')))) 'connecting'
Assert-Case (!(Fingerprint @($one[0],(Row 81 '127.0.0.2' 62000 11434 'Established')))) 'address'
Assert-Case (!(DesktopPool $layout $app (@($listen[1])+$one))) 'lost desktop server'
Assert-Case (!(DesktopPool $layout $app ($listen+$one+(Row 99 '::1' 11434 0)))) 'unknown listener'
$pr=Row 106 '127.0.0.1' 31000 0 'Listen' -25
$cx=Row 83 '127.0.0.1' 45111 31000 'Established'
$base=$listen+$one+$two+$pr
Assert-Case ((DesktopPool $layout $app ($base+$cx) 31000) -match 'proxy@45111@') 'simultaneous local proxy'
Assert-Case (!(DesktopPool $layout $app ($base+$cx) 31001)) 'wrong proxy'
Assert-Case (!(DesktopPool $layout $app ($base+$cx))) 'proxy not set'
Assert-Case (!(DesktopPool $layout $app ($base+$cx+$cx) 31000)) 'additional outbound'
Assert-Case (!(DesktopPool $layout $app ($listen+$one+$two+$cx) 31000)) 'missing proxy'
Assert-Case (!(DesktopPool $layout $app ($listen+$one+$pr+$cx) 31000)) 'single pair and outbound'
$cx.CreationTime=$born.AddSeconds(3)
Assert-Case (!(DesktopPool $layout $app ($base+$cx) 31000)) 'late outgoing'
$app.HasExited=$true
Assert-Case (!(Fingerprint $one)) 'closed desktop'
$app.HasExited=$false
$one[0].CreationTime=$null
Assert-Case (!(Fingerprint $one)) 'missing time'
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


Write-Output "$cases desktop sharing checks passed"
