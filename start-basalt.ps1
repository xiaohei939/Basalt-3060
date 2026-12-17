<#
  start-basalt.ps1 — start the Basalt server for this deployment (Qwen4-35B-A3B NVFP4 on RTX 3060).

  What it does
    * starts D:\Basalt\bin\basalt.exe serve with basalt_config.json (256k ctx, 4 slots, experts in VRAM+RAM)
    * passes the API key from api-key.txt (--api-key-file, so it never shows in the process list)
    * adds D:\cuda\13.5\bin to PATH so the CUDA 13 runtime DLLs resolve
    * writes D:\Basalt\logs\serve-<timestamp>.log and serve.pid
    * refuses to start if a server is already running, or if the port is taken
    * waits for /health "loaded": true (up to -WaitSeconds) and prints the endpoint

  Usage
    .\start-basalt.ps1                 # normal start, waits up to 10 min for "loaded"
    .\start-basalt.ps1 -NoWait         # return immediately after the process starts
    .\start-basalt.ps1 -WaitSeconds 900
#>
#requires -Version 5.1
param(
  [int]$WaitSeconds = 600,
  [switch]$NoWait,
  [switch]$Force
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location -LiteralPath $root

$exe    = Join-Path $root 'bin\basalt.exe'
$cfg    = Join-Path $root 'basalt_config.json'
$keyF   = Join-Path $root 'api-key.txt'
$logDir = Join-Path $root 'logs'
$pidFile= Join-Path $root 'serve.pid'
$cudaBin= 'D:\cuda\13.5\bin'

foreach ($p in @($exe, $cfg, $keyF)) { if (-not (Test-Path -LiteralPath $p)) { throw "missing $p" } }

# --- already running? ---
if (Test-Path -LiteralPath $pidFile) {
  $old = (Get-Content -LiteralPath $pidFile -TotalCount 1).Trim()
  if ($old -match '^\d+$') {
    $proc = Get-Process -Id ([int]$old) -ErrorAction SilentlyContinue
    if ($proc -and $proc.ProcessName -like 'basalt*') {
      if ($Force) {
        Write-Host "stopping the running server (pid $old) first..." -ForegroundColor Yellow
        Stop-Process -Id $proc.Id -Force
        Start-Sleep -Seconds 5
      } else {
        Write-Host "already running (pid $old). Use .\stop-basalt.ps1 first, or -Force." -ForegroundColor Yellow
        exit 0
      }
    }
  }
}
# stray engine processes from an earlier crash
Get-Process -Name 'basalt' -ErrorAction SilentlyContinue | ForEach-Object {
  if ($Force) { Stop-Process -Id $_.Id -Force; Write-Host "killed stray basalt pid $($_.Id)" -ForegroundColor Yellow }
}

# --- port in use? ---
$port = 8080
try { $port = [int]((Get-Content -LiteralPath $cfg -Raw | ConvertFrom-Json).server.port) } catch { }
$busy = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
if ($busy) { throw "port $port is already in use (pid $($busy.OwningProcess)); stop that process first" }

# --- environment ---
if (Test-Path -LiteralPath $cudaBin) { $env:PATH = "$cudaBin;$root\bin;$env:PATH" } else { $env:PATH = "$root\bin;$env:PATH" }
$env:CUDA_PATH = if ($env:CUDA_PATH) { $env:CUDA_PATH } else { 'D:\cuda\13.5' }

New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$out   = Join-Path $logDir "serve-$stamp.log"
$err   = Join-Path $logDir "serve-$stamp.err.log"

Write-Host "starting Basalt..." -ForegroundColor Cyan
$proc = Start-Process -FilePath $exe `
  -ArgumentList @('serve', '--config', $cfg, '--api-key-file', $keyF) `
  -WorkingDirectory $root -PassThru -WindowStyle Hidden `
  -RedirectStandardOutput $out -RedirectStandardError $err

Set-Content -LiteralPath $pidFile -Value $proc.Id -Encoding ASCII
Write-Host ("pid {0}" -f $proc.Id) -ForegroundColor DarkGray
Write-Host ("stdout: {0}" -f $out) -ForegroundColor DarkGray

if ($NoWait) { Write-Host "started (not waiting for load)"; exit 0 }

# --- wait for "loaded" ---
$key = (Get-Content -LiteralPath $keyF -TotalCount 1).Trim()
$headers = @{ Authorization = "Bearer $key" }
$deadline = (Get-Date).AddSeconds($WaitSeconds)
$lastPct = -1
while ((Get-Date) -lt $deadline) {
  if ($proc.HasExited) {
    Write-Host "server exited with code $($proc.ExitCode); tail of $err :" -ForegroundColor Red
    Get-Content -LiteralPath $err -Tail 20 -ErrorAction SilentlyContinue
    Get-Content -LiteralPath $out -Tail 20 -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
    exit 1
  }
  try {
    $h = Invoke-RestMethod -Uri "http://127.0.0.1:$port/health" -Headers $headers -TimeoutSec 5
    if ($h.loaded) {
      Write-Host ""
      Write-Host "READY  http://127.0.0.1:$port/v1" -ForegroundColor Green
      Write-Host "       model: qwen4 (+ aliases deepseek-v4.1-flash, deepseek4.1flsh, deepseek-v4-pro)" -ForegroundColor Green
      Write-Host "       key:   see api-key.txt" -ForegroundColor Green
      exit 0
    }
    if ($null -ne $h.percent -and $h.percent -ne $lastPct) {
      $lastPct = $h.percent
      Write-Host ("  loading... {0}%" -f $lastPct) -ForegroundColor DarkGray
    }
  } catch { }
  Start-Sleep -Seconds 5
}
Write-Host "still loading after $WaitSeconds s. The server keeps starting in the background." -ForegroundColor Yellow
Write-Host "watch: Get-Content '$out' -Tail 20 -Wait" -ForegroundColor DarkGray
exit 0
