$ErrorActionPreference='Stop'
$root=$PSScriptRoot
$startup=[Environment]::GetFolderPath('Startup')
$known=ConvertFrom-Json '{"gpu-idle-watch.ps1": ["90f0836c5a17f35489577783c28205f3ee0ed92e4f4abdc0ab529cf38df1654c", "f1ea04c4f914ba5c4ed3fdba03004c832def62acfeba51b2a1af1dd29458f137"], "install-watch-task.ps1": ["0400152626117c68da3373dd257d7e64f2745534d7819ad26925b7143a6bc5a9"], "qq-keepalive-manager.ps1": ["1c8bdcbf177f742b182357d94cc87bc3fee81e7867cb3d6045a8f7a9e2f4eb03", "1d055244963c8089a8e8351bbe89420d853205b6c8f226cb56f0c636d2fc9435", "31412ec2f845ad71e621c4f53733c23aa1b5365021401f5604e543f648949817", "9b4066ce3d4914716b10233de0cec2bf9d963f6c8c5b882c5f36229ece7ee985"], "qq-keepalive.ps1": ["62a4cfb18ff191f76e88587cb533ce6188c2025624633abdc9d281479c38090a"], "QQ保活管理.bat": ["1e80197eb1a81ec2f2dd1de2e2aa08f0465ba700ca728f4f9733384e5c16ece6"], "stop-whale-watch.ps1": ["b880558815b1accd1f4500b46a74b72c6d4e8861d203f226815cb3855a3c5ef3"], "uninstall-watch-task.ps1": ["5a768e5596a90289c68c7532cec85e85f4476e5993084ab1ca7158b7fca63dad"], "voice-idle-watch.ps1": ["927fe3a307116abec702adfbaca0d6b6e7cba1d180337831d464cdd81249b652"], "watch-task-elevate.ps1": ["f05d039dbdb0790aaa0938285a798aa0f011c87fb756a99c15551e3f39e7b4ff"], "watchdog-off.bat": ["6c090b7becdaa884d77b6b2f943c3f648a7555db846be95b2edb555c0c60999a", "bd6fe8b6ed7757f60710d98b02c60ce1f79acd12de2b491423c38b123ab2b403"], "watchdog-on.bat": ["926b20f097ccaf6427032509f3cddcc98961d7de9f415b003cae9360e7c963eb", "f2f1d2a070527d3dcb5a493ab484a1bc2ae405f22cfe12877a23b83bdf585c51"], "whale-watch-once.vbs": ["e45298be2b8502ccf1268b9a31f719bea2934a581a8d71366dc5e20e1d05c06f"], "whale-watch.before-qq.txt": ["56ed130914348013383a5255684d8ec46b3d3a738ea5a582169da5d2f74d96c4", "e4565dc60cd118f1b0a8aebee4d429992b805e8e80220c6ee8d848a286ce6146"], "whale-watch.ps1": ["8eef0915dedbc7008f899c9a28491fd8329e8653068e3373d82a4ac52e0f5145", "56ed130914348013383a5255684d8ec46b3d3a738ea5a582169da5d2f74d96c4", "cbb154a6c5d38ce65c6eac997622ee8301d34e16fcface8814d491f3a01f2546", "e4565dc60cd118f1b0a8aebee4d429992b805e8e80220c6ee8d848a286ce6146"], "停止显卡守护.bat": ["8a05533e0ac1f1fa4546c9e5b8c891a5eb7316b1bbc265756caa532fdec6a896"], "启动显卡守护.vbs": ["4d6c6fa70a39c4f114591d6152fd4f9b13ce6e215ee623f6dec8f00a14da0474", "e2022f0662b8dceebbdc6e7d74ce5eee2040a9e197ac31d0ea502a28e0a130d3"], "启动语音守护.vbs": ["022570bee2993d625796b8a6b817c06d4f2fd179484912e3fed6a2bfe340de92"], "Startup\\WhaleLifeWatch.vbs": ["e45298be2b8502ccf1268b9a31f719bea2934a581a8d71366dc5e20e1d05c06f"], "Startup\\WhaleLife显卡守护.vbs": ["4d6c6fa70a39c4f114591d6152fd4f9b13ce6e215ee623f6dec8f00a14da0474", "865b533831bdada468c72eb31dc2d7eb97446c484ca45d20e232cc0ad52585c6", "e2022f0662b8dceebbdc6e7d74ce5eee2040a9e197ac31d0ea502a28e0a130d3"], "Startup\\WhaleLife语音守护.vbs": ["022570bee2993d625796b8a6b817c06d4f2fd179484912e3fed6a2bfe340de92"], "watch-host.ps1": ["9bfb22e09dee4f19dddba344d791b28d781f92ccc0174a214a4f70ba1e466930"], "watch-edge.ps1": ["77190d8dff6a2c26199666e13e073e95e18d51a002910442e5be32e44ff5e8cd"], "watch-modules.mjs": ["4b704d193326f89339e621580425db95a3726ce6e58657c39a4a8685b97676da"], "watch-ollama.ps1": ["e18976dfecdb9b50fd20429e829f8e1b7b3aa7eb3fd8b15ba7ecd82baef5c979", "0bbb918a58fe39786b40a0831398cb18097a5ad241648496e64c6915caf4b25a", "001c84bf63c10e8e6bef0cf67e98362b6d27478c3c3a984dc4ee170a1e73cd4e", "12e9b5479bd1c30066a8fbb0a5c95e441ab134be7041d130553862c08473e41c", "6c75614bbdfc6d1d13d0201911c432574c400c5ce7d56075b3d59f975035be52", "296ca9eb70cef90645684b2e2eaaa2ce100badfd10618edeaf1fa8259bcd0ba5", "564e4354378a32776a51e39c82554afbd3bfcd399ed5db129229630d0e5c410d"], "qq-keepalive-once.vbs": ["ff9c007358df5c3077fd1d1e5cdaaaca721a2fd0959c66b4e2085ddaa49e1bad"], "卸载鲸鱼守护.bat": ["13b31a55c0204f98eea919a3804c10631ffd8f1b2d673eac39a762de152e0502"], "core/plugin-process.ts": ["686af457c79413b0b4c6e19577f0285b7d011bc84699057c259ae56d3cf4d221"], "core/runtime.ts": ["7775afab5710420e1e607230251083b579fe84eefe1f9b2da6cb5abea6e1e891"]}'
function Digest($file){
 $h=[Security.Cryptography.SHA256]::Create()
 try{[BitConverter]::ToString($h.ComputeHash([IO.File]::ReadAllBytes($file))).Replace('-','')}finally{$h.Dispose()}
}
function Has($name){Test-Path -LiteralPath (Join-Path $root $name) -PathType Leaf}
function WatchProcesses($type){
 $path=[regex]::Escape((Join-Path $root "$type-idle-watch.ps1"))
 Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object {
   $_.SessionId -eq [Diagnostics.Process]::GetCurrentProcess().SessionId -and
   $_.CommandLine -match ('\s-File\s+"?'+$path+'"?(?:\s|$)')
 }
}
$names=@('鲸鱼主程序自动拉起','Edge TTS 自动拉起','QQ 独立保活','显卡闲置守护','Breeze 语音闲置守护','全部守护','全模块智能保活','Ollama 本地识图服务')
$parts=@('watch-host.ps1','watch-edge.ps1','qq-keepalive.ps1','gpu-idle-watch.ps1','voice-idle-watch.ps1','','watch-modules.mjs','watch-ollama.ps1')
Write-Host '鲸鱼守护卸载工具'
foreach($n in @(1,2,3,4,5,7,8)){
 $state=if(Has $parts[$n-1]){'已安装'}else{'未安装'}
 Write-Host "$n  $($names[$n-1])  [$state]"
}
Write-Host '6  全部卸载（含共享计划任务和三个登录入口）'
Write-Host '0  退出'
Write-Host '保留鲸鱼、QQ 插件、模型、语音引擎及手动启动功能。'
$c=Read-Host '选择要卸载的项目'
if($c -notmatch '^[1-8]$'){return}
$all=$c -eq '6'
$idx=[int]$c-1
if(!$all -and !(Has $parts[$idx])){Write-Host '该项已卸载';return}
$shared=$all -or ($idx -in 0,1,2,6,7 -and !(@(0,1,2,6,7|Where-Object {$_ -ne $idx -and (Has $parts[$_])}).Count))
if($c -eq '3' -and !$shared){ if(@($known.'qq-keepalive-manager.ps1') -notcontains (Digest (Join-Path $root 'qq-keepalive-manager.ps1'))){throw 'QQ 管理工具版本不匹配'}; & (Join-Path $root 'qq-keepalive-manager.ps1') -Action Remove; return }
$what=if($all){'全部守护'}else{$names[$idx]}
if($shared){Write-Host '将一并注销共享任务。如果权限不足，请右键以管理员身份运行。'}
if((Read-Host "卸载 $what 并备份，输入 YES 确认") -cne 'YES'){Write-Host '已取消';return}
if($c -eq '8' -or $all){Write-Host '将移除 Ollama 自动拉起，不删除模型，不中断已运行的服务。'}
$locks=@()
try{
 $lockNames=@('Local\WhaleLifeWatch-9270','Local\WhaleQQKeepalive9270')
 if($all -or $c -eq '8'){$lockNames+='Local\WhaleLifeOllama11434'}
 foreach($name in $lockNames){
  $m=New-Object Threading.Mutex($false,$name)
  try{$held=$m.WaitOne(5000)}catch [Threading.AbandonedMutexException]{$held=$true}
  if(!$held){$m.Dispose();throw '巡检正在运行，请稍后重试。'}
  $locks+=$m
 }
 $files=@();$starts=@();$workers=@()
 if($all -or $c -eq '8'){$files+=@('watch-ollama.ps1','logs\ollama-watch.enabled','logs\ollama-watch.json','logs\ollama-watch.json.lastgood','logs\ollama-watch.json.invalid','logs\ollama-watch.log')}
 if($all -or $c -eq '7'){$files+=@('watch-modules.mjs','logs\modules-watch.log','logs\modules-watch.json','logs\modules-watch.json.tmp')}
 if($all -or $c -eq '1'){$files+='watch-host.ps1'}
 if($all -or $c -eq '2'){$files+='watch-edge.ps1'}
 if($shared){
  $files+=@('whale-watch.ps1','whale-watch-once.vbs','whale-watch.before-qq.txt','qq-keepalive.ps1','qq-keepalive-once.vbs','qq-keepalive-manager.ps1','QQ保活管理.bat','install-watch-task.ps1','uninstall-watch-task.ps1','watch-task-elevate.ps1','watchdog-off.bat','watchdog-on.bat','stop-whale-watch.ps1','logs\qq-keepalive.enabled','logs\qq-keepalive.disabled','logs\qq-keepalive.log','logs\qq-keepalive-9270.json','logs\whale-watch-state.json','logs\whale-watch.enabled','logs\whale-watch.log')
  $starts+='WhaleLifeWatch.vbs'
 }
 if($all -or $c -eq '4'){
  $files+=@('gpu-idle-watch.ps1','启动显卡守护.vbs','停止显卡守护.bat','logs\gpu-watch.pid','logs\gpu-idle.log')
  $starts+='WhaleLife显卡守护.vbs';$workers+='gpu'
 }
 if($all -or $c -eq '5'){
  $files+=@('voice-idle-watch.ps1','启动语音守护.vbs','logs\voice-watch.pid','logs\breeze-idle.log')
  $starts+='WhaleLife语音守护.vbs';$workers+='voice'
 }
 $backup=Join-Path $root ('backups\watch-removed-'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
 $plan=@()
 foreach($f in ($files+$starts)){
  $login=$starts -contains $f
  $path=if($login){Join-Path $startup $f}else{Join-Path $root $f}
  if(!(Test-Path -LiteralPath $path)){continue}
  $key=if($login){"Startup\$f"}else{$f}
  if((Get-Item -LiteralPath $path).Attributes -band [IO.FileAttributes]::ReparsePoint){throw "发现链接，已中止 $path"}
  if(!$key.StartsWith('logs\') -and @($known.$key) -notcontains (Digest $path)){throw "文件版本发生变化，已中止 $path"}
  $dest=Join-Path $backup $key
  $plan+=@([pscustomobject]@{src=$path;dst=$dest})
 }
 $task=$null
 if($shared){
  $task=Get-ScheduledTask -TaskPath '\' | Where-Object TaskName -eq 'WhaleLifeWatch'
  if($task -and ($task.Actions.Count -ne 1 -or $task.Actions[0].Execute -ne 'wscript.exe' -or $task.Actions[0].Arguments -ne '//nologo "D:\whalelife\whale-watch-once.vbs"' -or $root -ne 'D:\whalelife')){throw '计划任务归属不匹配，已中止。'}
 }
 if($task -and !([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw '请右键以管理员身份运行卸载工具。尚未更改文件。'}
 [IO.Directory]::CreateDirectory($backup)|Out-Null
 if($task){Export-ScheduledTask -TaskName WhaleLifeWatch -TaskPath '\' | Set-Content -LiteralPath (Join-Path $backup 'task.xml') -Encoding Unicode}
 foreach($p in $plan){[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($p.dst))|Out-Null}
 $done=@();$stopped=@()
 try{
  foreach($type in $workers){
   foreach($proc in @(WatchProcesses $type)){
    $target=Get-Process -Id $proc.ProcessId -ErrorAction SilentlyContinue
    if(!$target){continue}
    if([math]::Abs(($target.StartTime-$proc.CreationDate).TotalSeconds) -gt 1){throw '守护进程发生变化'}
    Stop-Process -InputObject $target -Force
    if(!$target.WaitForExit(5000)){throw '守护未能退出'}
    $stopped+=$type
   }
  }
  foreach($p in $plan){[IO.File]::Move($p.src,$p.dst);$done+=$p}
  if($task){Unregister-ScheduledTask -TaskName WhaleLifeWatch -TaskPath '\' -Confirm:$false -ErrorAction Stop}
 }catch{
  [array]::Reverse($done)
  foreach($p in $done){[IO.File]::Move($p.dst,$p.src)}
  foreach($type in ($stopped|Select-Object -Unique)){
   Start-Process powershell.exe -WindowStyle Hidden -ArgumentList ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "'+(Join-Path $root "$type-idle-watch.ps1")+'"')
  }
  throw
 }
 Write-Host "已卸载 $what 。备份位置 $backup"
}finally{foreach($m in $locks){$m.ReleaseMutex();$m.Dispose()}}
