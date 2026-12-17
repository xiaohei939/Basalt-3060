<#
  stop-basalt.ps1 — stop the Basalt server started by start-basalt.ps1.

  Order: graceful (the server's own SIGTERM path via Stop-Process, which lets the engine flush) -> wait -> force kill.
  Also kills a leftover engine child if the server died first, and clears serve.pid.

  Usage
    .\stop-basalt.ps1              # graceful, then force after -TimeoutSeconds
    .\stop-basalt.ps1 -TimeoutSeconds 30
    .\stop-basalt.ps1 -Force       # kill immediately
#>
#requires -Version 5.1
param(
  [int]$TimeoutSeconds = 20,
  [switch]$Force
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$pidFile = Join-Path $root 'serve.pid'

$targets = @()

if (Test-Path -LiteralPath $pidFile) {
  $raw = (Get-Content -LiteralPath $pidFile -TotalCount 1).Trim()
  if ($raw -match '^\d+$') {
    $p = Get-Process -Id ([int]$raw) -ErrorAction SilentlyContinue
    if ($p) { $targets += $p }
  }
}
# any basalt process still holding the tree (server or engine child)
Get-Process -Name 'basalt' -ErrorAction SilentlyContinue | ForEach-Object {
  if ($targets.Id -notcontains $_.Id) { $targets += $_ }
}

if (-not $targets) {
  Write-Host "no Basalt process is running." -ForegroundColor Yellow
  Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
  exit 0
}

foreach ($p in $targets) {
  Write-Host ("stopping pid {0} ({1})" -f $p.Id, $p.ProcessName) -ForegroundColor Cyan
  if ($Force) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
  else { $p.CloseMainWindow() | Out-Null; Stop-Process -Id $p.Id -ErrorAction SilentlyContinue }
}

# wait for them to go
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
while ((Get-Date) -lt $deadline) {
  $alive = @($targets | Where-Object { Get-Process -Id $_.Id -ErrorAction SilentlyContinue })
  if (-not $alive) { break }
  Start-Sleep -Seconds 1
}
$alive = @($targets | Where-Object { Get-Process -Id $_.Id -ErrorAction SilentlyContinue })
if ($alive) {
  Write-Host ("force-killing {0} process(es) after {1}s" -f $alive.Count, $TimeoutSeconds) -ForegroundColor Yellow
  $alive | ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue }
  Start-Sleep -Seconds 2
}
Get-Process -Name 'basalt' -ErrorAction SilentlyContinue | ForEach-Object {
  Write-Host ("force-killing leftover pid {0}" -f $_.Id) -ForegroundColor Yellow
  Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
}

Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue

$port = 8080
try { $port = [int]((Get-Content -LiteralPath (Join-Path $root 'basalt_config.json') -Raw | ConvertFrom-Json).server.port) } catch { }
Start-Sleep -Seconds 1
$busy = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
if ($busy) { Write-Host "warning: port $port still listening (pid $($busy.OwningProcess))" -ForegroundColor Yellow }
else { Write-Host "stopped; port $port is free." -ForegroundColor Green }
