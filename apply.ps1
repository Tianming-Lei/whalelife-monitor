# Apply the packaged WhaleLife patches.
# Copies every file under files\ to the matching place in the install tree,
# after backing up the current version to backup-<timestamp>\.
# ASCII-only: Windows PowerShell 5.1 reads .ps1 as ANSI.
param(
  [string]$Root = 'D:\whalelife',
  [string]$ComfyRoot = 'D:\ComfyUI',
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$files = Join-Path $here 'files'
if (-not (Test-Path -LiteralPath $files)) { Write-Host "files\ not found next to apply.ps1"; exit 1 }

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = Join-Path $here ('backup-' + $stamp)
$applied = 0
$skipped = 0

foreach ($src in Get-ChildItem -LiteralPath $files -Recurse -File) {
  $rel = $src.FullName.Substring($files.Length + 1)
  if ($rel -like 'comfy\*') {
    $target = Join-Path $ComfyRoot ($rel.Substring('comfy\'.Length))
  } else {
    $target = Join-Path $Root $rel
  }
  if (-not (Test-Path -LiteralPath $target)) {
    Write-Host ('SKIP (target missing): ' + $rel)
    $skipped++
    continue
  }
  if (-not $DryRun) {
    $bak = Join-Path $backup $rel
    New-Item -ItemType Directory -Force -Path (Split-Path $bak) | Out-Null
    Copy-Item -LiteralPath $target -Destination $bak -Force
    Copy-Item -LiteralPath $src.FullName -Destination $target -Force
  }
  Write-Host (($(if ($DryRun) { 'would patch: ' } else { 'patched: ' })) + $rel)
  $applied++
}

Write-Host ''
Write-Host ('files: ' + $applied + ' applied, ' + $skipped + ' skipped')
if ($applied -gt 0 -and -not $DryRun) { Write-Host ('originals backed up to: ' + $backup) }
Write-Host ''
Write-Host 'Next steps:'
Write-Host '  1) Reload the changed plugins in the console, or just restart WhaleLife:'
Write-Host '     run the stop .bat, then the start .bat in D:\whalelife'
Write-Host '  2) Core files (core\*.ts) only take effect after a full WhaleLife restart.'
Write-Host '  3) Run verify.ps1 to confirm every patch is in place.'

# --- ComfyUI torch check (read-only; also runs under -DryRun) ------------------
# The studio plugin drives ComfyUI in D:\ComfyUI. ComfyUI 0.48 crashes on the venv
# default torch 2.6.x+cu124 ("infer_schema(func): Parameter stride has unsupported
# type list[int]"), so a usable venv has torch 2.7+ (or any 3.x) built for cu12x.
Write-Host ''
Write-Host 'ComfyUI torch check (read-only):'
$torchPython = Join-Path $ComfyRoot 'venv\Scripts\python.exe'
$torchManual = '         manual: "' + $torchPython + '" -m pip install --upgrade torch torchvision torchaudio --index-url https://download.pytorch.org/whl/cu126'
function Write-TorchHint {
  Write-Host '         fix: run scripts\fix-comfy-torch.ps1'
  Write-Host $torchManual
}

if (-not (Test-Path -LiteralPath $torchPython)) {
  Write-Host ('  WARN  ComfyUI python not found: ' + $torchPython)
  Write-Host '        ComfyUI is not deployed there (or its venv was rebuilt): point -ComfyRoot at the real install,'
  Write-Host '        then make sure torch is a cu126/cu128 build before starting ComfyUI.'
  Write-TorchHint
} else {
  $torchOut = Join-Path $env:TEMP ('comfy-torch-' + [guid]::NewGuid().ToString('N') + '.txt')
  $torchErr = Join-Path $env:TEMP ('comfy-torch-' + [guid]::NewGuid().ToString('N') + '.txt')
  # 2>&1 keeps stderr in the same stream, so an ImportError is visible here too.
  $torchCmd = '""' + $torchPython + '" -c "import torch;print(torch.__version__)" 2>&1"'
  $torchText = ''
  $torchTimedOut = $false
  try {
    $torchProc = Start-Process -FilePath $env:ComSpec -ArgumentList @('/c', $torchCmd) -NoNewWindow -PassThru -RedirectStandardOutput $torchOut -RedirectStandardError $torchErr
    if (-not $torchProc.WaitForExit(30000)) {
      $torchTimedOut = $true
      try { $torchProc.Kill() } catch { }
    }
  } catch {
    $torchText = 'launch failed: ' + $_.Exception.Message
  }
  try {
    if (Test-Path -LiteralPath $torchOut) { $torchText += [System.IO.File]::ReadAllText($torchOut) }
    if (Test-Path -LiteralPath $torchErr) { $torchText += [System.IO.File]::ReadAllText($torchErr) }
  } catch { $torchText += 'probe output unreadable: ' + $_.Exception.Message }
  Remove-Item -LiteralPath $torchOut, $torchErr -Force -ErrorAction SilentlyContinue

  $torchVersion = ''
  foreach ($ln in ($torchText -split "`r?`n")) {
    if ($ln.Trim() -match '^\d+\.\d+\.\d+') { $torchVersion = $ln.Trim(); break }
  }
  if ($torchTimedOut) {
    Write-Host '  WARN  torch check timed out after 30 s (import torch hung)'
    Write-Host '        reinstall torch in the ComfyUI venv:'
    Write-TorchHint
  } elseif (-not $torchVersion) {
    $first = ''
    foreach ($ln in ($torchText -split "`r?`n")) { if ($ln.Trim()) { $first = $ln.Trim(); break } }
    if (-not $first) { $first = 'no output' }
    Write-Host ('  WARN  import torch failed in the ComfyUI venv: ' + $first)
    Write-Host '        ComfyUI cannot start without a working torch build:'
    Write-TorchHint
  } else {
    $torchMajor = -1
    $torchMinor = -1
    $tm = [regex]::Match($torchVersion, '^(\d+)\.(\d+)\.')
    if ($tm.Success) {
      $torchMajor = [int]$tm.Groups[1].Value
      $torchMinor = [int]$tm.Groups[2].Value
    }
    $torchCu12 = [bool]($torchVersion -match 'cu12\d')
    # Accept any major >= 2 where (major > 2) or (minor >= 7), plus a cu12x build.
    $torchOk = $tm.Success -and $torchMajor -ge 2 -and ($torchMajor -gt 2 -or $torchMinor -ge 7) -and $torchCu12
    if ($torchOk) {
      Write-Host ('  OK    torch ' + $torchVersion + ' (cu12x build, major ' + $torchMajor + ', minor ' + $torchMinor + ')')
    } else {
      Write-Host ('  WARN  torch ' + $torchVersion + ' is not usable by ComfyUI 0.48')
      Write-Host '        need torch >= 2.7 (major 2 with minor >= 7, or any major > 2) on a cu12x build (cu126/cu128);'
      Write-Host '        2.6.x+cu124 crashes on startup'
      Write-TorchHint
    }
  }
}
