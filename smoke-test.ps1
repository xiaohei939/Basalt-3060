#requires -Version 5.1
# Smoke test for the Basalt OpenAI-compatible endpoint.
# Usage: .\smoke-test.ps1 [-BaseUrl http://127.0.0.1:8080] [-Model qwen4]

param(
  [string]$BaseUrl = 'http://127.0.0.1:8080',
  [string]$Model   = 'qwen4'
)

$ErrorActionPreference = 'Stop'
$keyFile = Join-Path $PSScriptRoot 'api-key.txt'
$key = (Get-Content -LiteralPath $keyFile -TotalCount 1).Trim()
$headers = @{ Authorization = "Bearer $key" }

Write-Output '--- /health ---'
try { (Invoke-RestMethod -Uri "$BaseUrl/health" -Headers $headers -TimeoutSec 30) | ConvertTo-Json -Depth 5 } catch { Write-Output "health failed: $($_.Exception.Message)" }

Write-Output '--- /v1/models ---'
try { (Invoke-RestMethod -Uri "$BaseUrl/v1/models" -Headers $headers -TimeoutSec 30) | ConvertTo-Json -Depth 5 } catch { Write-Output "models failed: $($_.Exception.Message)" }

Write-Output '--- /v1/chat/completions ---'
$body = @{
  model = $Model
  messages = @(@{ role = 'user'; content = 'Reply with the word ready.' })
  max_tokens = 32
  reasoning_effort = 'none'
} | ConvertTo-Json -Depth 6

try {
  $r = Invoke-RestMethod -Uri "$BaseUrl/v1/chat/completions" -Method Post -Headers $headers -ContentType 'application/json' -Body $body -TimeoutSec 300
  $r.choices[0].message.content
} catch { Write-Output "chat failed: $($_.Exception.Message)" }
