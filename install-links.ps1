# Optional helper for existing WhaleLife-OllamaLaunch installations.
# Copy this script beside OllamaLaunch.exe before using it.
[CmdletBinding(DefaultParameterSetName='Install')]
param(
  [Parameter(Mandatory,ParameterSetName='Migrate')][string]$ImportFrom,
  [Parameter(Mandatory,ParameterSetName='Restore')][switch]$Undo,
  [Parameter(Mandatory,ParameterSetName='Inspect')][switch]$Check
)
$ErrorActionPreference='Stop'
$dest=$PSScriptRoot
$launcher=Join-Path $dest 'OllamaLaunch.exe'
$backup=Join-Path $dest 'original-links'
$allowed=@(
 (Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) 'Ollama.lnk')
 (Join-Path ([Environment]::GetFolderPath('Programs')) 'Ollama.lnk')
 (Join-Path ([Environment]::GetFolderPath('Programs')) 'Ollama\Ollama.lnk')
)
$sh=New-Object -ComObject WScript.Shell
function Fingerprint($file){
  $item=Get-Item -LiteralPath $file -ErrorAction Stop
  if($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw "Unexpected file $file"}
  return (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
}
function Read-Links($dir){
  $seen=@()
  $entries=(Get-Content -LiteralPath (Join-Path $dir 'manifest.json') -Raw -Encoding UTF8|ConvertFrom-Json)
  foreach($e in $entries){
    if($e.file -notin 'desktop.lnk','group.lnk','programs.lnk'){continue}
    if($e.source -notin $allowed -or $e.source -in $seen -or $e.file -in $seen){throw 'Unexpected shortcut path'}
    $seen+=$e.source,$e.file
    $original=Join-Path $dir $e.file
    if((Fingerprint $original) -ne $e.sha256){throw 'Original shortcut checksum mismatch'}
    $ref=$sh.CreateShortcut($original)
    if([IO.Path]::GetFileName($ref.TargetPath) -ne 'ollama app.exe' -or $ref.Arguments){throw 'Unexpected original target'}
    [pscustomobject]@{file=$e.file;source=$e.source;sha256=$e.sha256}
  }
  if($seen.Count -ne 6){throw 'Incomplete shortcut set'}
}
function Same-Settings($a,$b){
  foreach($key in 'Arguments','Description','WorkingDirectory','WindowStyle','Hotkey','IconLocation'){
    if($a.$key -cne $b.$key){return $false}
  }
  return $true
}
function Write-Map($path,$obj){
  [IO.File]::WriteAllText($path,($obj|ConvertTo-Json -Depth 4),[Text.UTF8Encoding]::new($true))
}
if(!$Undo -and !(Test-Path -LiteralPath $launcher -PathType Leaf)){throw 'Copy this file beside OllamaLaunch.exe'}
if($ImportFrom){
  if(Test-Path -LiteralPath $backup){throw 'Originals already exist'}
  $entries=@(Read-Links $ImportFrom)
  $dir=Join-Path $dest ('import-'+[guid]::NewGuid().ToString('N'))
  [void][IO.Directory]::CreateDirectory($dir)
  $map=@{}
  foreach($e in $entries){
    $old=Join-Path $ImportFrom $e.file
    [IO.File]::Copy($old,(Join-Path $dir $e.file),$false)
    $hash=Fingerprint $e.source
    $link=$sh.CreateShortcut($e.source)
    if($link.TargetPath -ne $launcher){throw 'Shortcut has been redirected'}
    if(Same-Settings $link ($sh.CreateShortcut($old))){$map[$e.file]=$hash}
  }
  Write-Map (Join-Path $dir 'manifest.json') $entries
  Write-Map (Join-Path $dir 'installed.json') $map
  $null=Read-Links $dir
  [IO.Directory]::Move($dir,$backup)
  'Saved 3 original shortcuts. Live shortcuts unchanged.'
  return
}
$entries=@(Read-Links $backup)
$mapFile=Join-Path $backup 'installed.json'
$installed=Get-Content -LiteralPath $mapFile -Raw -Encoding UTF8|ConvertFrom-Json
$next=@{}
$plan=@()
$done=@()
$staged=@()
try{
  foreach($e in $entries){
    $path=$e.source
    $key=$e.file
    $original=Join-Path $backup $key
    $ref=$sh.CreateShortcut($original)
    $next[$key]=$installed.$key
    if(!(Test-Path -LiteralPath $path)){Write-Warning "Missing shortcut, skipped $path";continue}
    $hash=Fingerprint $path
    $link=$sh.CreateShortcut($path)
    if($Check){
      [pscustomobject]@{File=$key;Managed=($link.TargetPath -eq $launcher);Unchanged=($hash -eq $installed.$key);Original=($hash -eq $e.sha256)}
      continue
    }
    if($Undo){
      if($link.TargetPath -ne $launcher){Write-Warning "Different target, skipped $path";continue}
      if(!(Test-Path -LiteralPath $ref.TargetPath -PathType Leaf)){throw 'Original application missing'}
      $target=$ref.TargetPath
    }else{
      if($link.TargetPath -eq $launcher){continue}
      if($hash -ne $e.sha256 -or $link.TargetPath -ne $ref.TargetPath){throw "Shortcut changed $path"}
      $target=$launcher
    }
    $tmp=Join-Path (Split-Path $path) ('wl-'+[guid]::NewGuid().ToString('N')+'.lnk')
    $staged+=$tmp
    if($Undo -and $hash -eq $installed.$key -and (Same-Settings $link $ref)){
      [IO.File]::Copy($original,$tmp,$false)
      if((Fingerprint $tmp) -ne $e.sha256){throw 'Changed original'}
    }else{
      # Keep the current description, arguments, icon, working directory and hotkey.
      [IO.File]::Copy($path,$tmp,$false)
      $a=$sh.CreateShortcut($tmp)
      $a.TargetPath=$target
      $a.WorkingDirectory=$link.WorkingDirectory
      $a.Save()
    }
    $result=$sh.CreateShortcut($tmp)
    if($result.TargetPath -ne $target -or !(Same-Settings $result $link)){throw "Could not preserve settings $path"}
    $new=Fingerprint $tmp
    if(!$Undo){$next[$key]=$new}
    $plan+=[pscustomobject]@{file=$path;temp=$tmp;old=($tmp+'.previous');sha=$hash;new=$new}
  }
  if($Check){return}
  foreach($e in $plan){
    if((Fingerprint $e.file) -ne $e.sha){throw 'Concurrent link change'}
    [IO.File]::Replace($e.temp,$e.file,$e.old)
    $done+=$e
    if((Fingerprint $e.old) -ne $e.sha -or (Fingerprint $e.file) -ne $e.new){throw 'Concurrent replacement'}
  }
  if(!$Undo -and $done.Count){
    $tmp=$mapFile+'.'+[guid]::NewGuid().ToString('N')
    $staged+=$tmp
    Write-Map $tmp $next
    [IO.File]::Replace($tmp,$mapFile,($tmp+'.old'))
    $staged+=($tmp+'.old')
  }
}catch{
  [array]::Reverse($done)
  foreach($e in $done){
    if((Fingerprint $e.file) -eq $e.new){[IO.File]::Replace($e.old,$e.file,($e.old+'.failed'))}
  }
  throw
}finally{
  foreach($file in $staged){if([IO.File]::Exists($file)){[IO.File]::Delete($file)}}
}
foreach($e in $done){if((Fingerprint $e.old) -eq $e.sha){[IO.File]::Delete($e.old)}}
"updated $($done.Count) shortcuts"
