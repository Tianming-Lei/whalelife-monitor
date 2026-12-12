# Verify that every packaged patch is present in the install tree.
# Each check looks for a signature string that only exists after that patch is applied.
# ASCII-only: Windows PowerShell 5.1 reads .ps1 as ANSI.
param([string]$Root = 'D:\whalelife', [string]$ComfyRoot = 'D:\ComfyUI')

$checks = @(
  @{ name = 'core/model-http.ts  top-level error body + vlm reject'; file = 'core\model-http.ts'; needle = 'rejectsVlm' },
  @{ name = 'core/model-http.ts  image-unsupported error class'; file = 'core\model-http.ts'; needle = 'ModelImageInputUnsupportedError' },
  @{ name = 'core/session.ts  toolImages fallback'; file = 'core\session.ts'; needle = 'toolPictures' },
  @{ name = 'core/session.ts  vision describer chain'; file = 'core\session.ts'; needle = 'pluginService' },
  @{ name = 'core/session.ts  image capability cache'; file = 'core\session.ts'; needle = 'imageCapability' },
  @{ name = 'core/index.ts  pluginService accessor'; file = 'core\index.ts'; needle = 'pluginService' },
  @{ name = 'studio/providers.ts  siliconflow image branch'; file = 'plugins\studio\lib\providers.ts'; needle = 'runSiliconflow' },
  @{ name = 'studio/providers.ts  size table snapping'; file = 'plugins\studio\lib\providers.ts'; needle = 'SF_SIZE_TABLES' },
  @{ name = 'studio/setup.ts  conhost headless start'; file = 'plugins\studio\lib\setup.ts'; needle = 'conhost.exe' },
  @{ name = 'studio/image  style routing + ensureLocal'; file = 'plugins\studio\sub\image\index.ts'; needle = 'ensureLocal' },
  @{ name = 'studio/image  gallery upload fallback'; file = 'plugins\studio\sub\image\index.ts'; needle = 'galleryUpload' },
  @{ name = 'studio/image  free-gpu before local draw'; file = 'plugins\studio\sub\image\index.ts'; needle = 'free-gpu.ps1' },
  @{ name = 'qq/main.js  strip markdown'; file = 'plugins\qq\main.js'; needle = 'stripChatMarkdown' },
  @{ name = 'qq/main.js  closing-bracket rejoin'; file = 'plugins\qq\main.js'; needle = 'joinClosingBrackets' },
  @{ name = 'qq/main.js  gallery_view hint'; file = 'plugins\qq\main.js'; needle = 'gallery_view({mediaRef})' },
  @{ name = 'qq/main.js  bilibili share card deep scan'; file = 'plugins\qq\main.js'; needle = 'scanStrings' },
  @{ name = 'surf/bilibili  short link hosts'; file = 'plugins\surf\sub\bilibili\src\diagnostics.ts'; needle = 'bili2233.cn' },
  @{ name = 'surf/bilibili  short link resolve branch'; file = 'plugins\surf\sub\bilibili\src\client.ts'; needle = 'isShortLinkHost' },
  @{ name = 'qq/group  strip markdown'; file = 'plugins\qq\sub\group\index.ts'; needle = 'stripChatMarkdown' },
  @{ name = 'qq/group  strip before voice'; file = 'plugins\qq\sub\group\index.ts'; needle = 'stripChatMarkdown(stripSendReceipt(' },
  @{ name = 'gallery  service ingest'; file = 'plugins\gallery\src\index.ts'; needle = 'ingest: (' },
  @{ name = 'gallery  service readOffer'; file = 'plugins\gallery\src\index.ts'; needle = 'readOffer: (' },
  @{ name = 'gallery  multimodal gallery_view'; file = 'plugins\gallery\src\index.ts'; needle = 'registerMultimodal' },
  @{ name = 'vision  describeImages service'; file = 'plugins\vision\src\index.ts'; needle = 'describeImages' },
  @{ name = 'vision  describeImages runtime'; file = 'plugins\vision\src\runtime.ts'; needle = 'async describeImages' },
  @{ name = 'vision  adoptMediaRef interop'; file = 'plugins\vision\src\visual-route.ts'; needle = 'adoptMediaRef' },
  @{ name = 'vision_view  adopt ref'; file = 'plugins\vision\src\view-tool.ts'; needle = 'adoptMediaRef' },
  @{ name = 'media_understand  adopt ref'; file = 'plugins\vision\src\understand-tool.ts'; needle = 'adoptMediaRef' },
  @{ name = 'ComfyUI run-hidden.pyw'; file = 'comfy'; needle = 'run-hidden' },
  @{ name = 'watchdog scripts present'; file = 'watchdog-on.bat'; needle = 'watchdog' },
  @{ name = 'watchdog also supervises voice service (5050)'; file = 'whale-watch.ps1'; needle = 'Test-TtsAlive' },
  @{ name = 'stop script also stops voice service (5050)'; file = 'stop-whalelife.ps1'; needle = 'ttsListeners' },
  @{ name = 'gpu arbiter script present'; file = 'gpu-idle-watch.ps1'; needle = 'BreezeProcess' },
  @{ name = 'free-gpu script present'; file = 'free-gpu.ps1'; needle = 'WMI' },
  @{ name = 'free-gpu keeps Breeze while a voice reply is playing (8139 ESTABLISHED)'; file = 'free-gpu.ps1'; needle = 'ESTABLISHED' },
  @{ name = 'start-hidden.vbs proxy opt-in flag (WHALE_USE_PROXY)'; file = 'start-hidden.vbs'; needle = 'WHALE_USE_PROXY' }
)

# The proxy launcher has a Chinese file name; build it from code points so this
# script stays pure ASCII (PS 5.1 reads non-BOM .ps1 as ANSI).
$proxyBat = ([char]0x542F + [char]0x52A8 + '-' + [char]0x8D70 + [char]0x4EE3 + [char]0x7406 + '.bat')
$checks += @{ name = 'proxy opt-in launcher present (start-through-proxy .bat)'; file = $proxyBat; needle = 'WHALE_USE_PROXY' }

$ok = 0
$bad = 0
foreach ($c in $checks) {
  if ($c.file -eq 'comfy') {
    $path = Join-Path $ComfyRoot 'run-hidden.pyw'
    $exists = Test-Path -LiteralPath $path
    if ($exists) { Write-Host ('  OK    ' + $c.name); $ok++ } else { Write-Host ('  MISS  ' + $c.name); $bad++ }
    continue
  }
  $path = Join-Path $Root $c.file
  if (-not (Test-Path -LiteralPath $path)) {
    Write-Host ('  MISS  ' + $c.name + '  (no file: ' + $c.file + ')')
    $bad++
    continue
  }
  $hit = Select-String -LiteralPath $path -SimpleMatch -Pattern $c.needle -Quiet -ErrorAction SilentlyContinue
  if ($hit) { Write-Host ('  OK    ' + $c.name); $ok++ }
  else { Write-Host ('  MISS  ' + $c.name + '  (' + $c.file + ')'); $bad++ }
}
Write-Host ''
# ComfyUI torch: any major >= 2 with (major > 2, or minor >= 7) and a cu12x build works;
# the deploy default (2.6.x+cu124) cannot start ComfyUI 0.48. Pinning one exact version
# (2.14.1+cu126) gave false MISSes, so only the version shape is checked here.
$python = Join-Path $ComfyRoot 'venv\Scripts\python.exe'
if (Test-Path -LiteralPath $python) {
  $tv = ((& $python -c "import torch;print(torch.__version__)" 2>$null) -join '').Trim()
  $tm = [regex]::Match($tv, '^(\d+)\.(\d+)\.')
  $major = -1
  $minor = -1
  if ($tm.Success) {
    $major = [int]$tm.Groups[1].Value
    $minor = [int]$tm.Groups[2].Value
  }
  $cu12 = ($tv -match 'cu12\d')
  if ($tm.Success -and $major -ge 2 -and ($major -gt 2 -or $minor -ge 7) -and $cu12) {
    Write-Host ('  OK    ComfyUI torch ' + $tv + '  (major=' + $major + ' minor=' + $minor + ', cu12x)')
    $ok++
  } else {
    if (-not $tv) { $tv = '<no output>' }
    Write-Host ('  MISS  ComfyUI torch ' + $tv + '  (need torch >= 2.7 on a cu12x build; run scripts\fix-comfy-torch.ps1)')
    $bad++
  }
} else { Write-Host '  SKIP  ComfyUI venv missing' }
Write-Host ('passed: ' + $ok + '   missing: ' + $bad)
if ($bad -gt 0) { exit 1 }
