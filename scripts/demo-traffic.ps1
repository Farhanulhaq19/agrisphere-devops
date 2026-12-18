<#
.SYNOPSIS
  Sends steady traffic to the app so the Grafana panels have data, and can make some of it
  fail on purpose to show the 5xx error-rate alert.

.DESCRIPTION
  Calls a mix of public API endpoints for -Seconds seconds. With -ErrorPercent above 5,
  that share of the calls goes to GET /api/test-error (answers 500 because the cluster sets
  ALLOW_TEST_ERRORS=true), which keeps the 5xx rate over the 5 % alert threshold: the alert
  "AgriSphere high 5xx error rate" goes Pending, then Firing after 2 minutes.

  Usage:  .\scripts\demo-traffic.ps1                                  (normal traffic, 5 minutes)
          .\scripts\demo-traffic.ps1 -ErrorPercent 20 -Seconds 240    (fire the alert)
          .\scripts\demo-traffic.ps1 -BaseUrl https://<name>.trycloudflare.com
#>
param(
  [string]$BaseUrl = 'http://localhost:30080',
  [int]$Seconds = 300,
  [ValidateRange(0, 100)][int]$ErrorPercent = 0,
  [int]$DelayMs = 150
)

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue' # Invoke-WebRequest is much faster without its progress bar
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$BaseUrl = $BaseUrl.TrimEnd('/')
$paths = @(
  '/health', '/api/version', '/api/health',
  '/api/agri/listings', '/api/agri/market-home', '/api/agri/mandi-rates',
  '/api/agri/machinery', '/api/agri/machinery/categories', '/api/agri/warehouses',
  '/api/agri/fertilizer-plan?crop=Wheat&acres=5', '/api/agri/does-not-exist'
)
$stats = @{}
$end = (Get-Date).AddSeconds($Seconds)
$count = 0
Write-Host "Sending traffic to $BaseUrl for $Seconds s ($ErrorPercent % to /api/test-error). Ctrl+C stops."
while ((Get-Date) -lt $end) {
  $path = if ((Get-Random -Maximum 100) -lt $ErrorPercent) { '/api/test-error' } else { $paths | Get-Random }
  try {
    $code = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 15 -Uri "$BaseUrl$path").StatusCode
  } catch {
    $code = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 'no answer' }
  }
  $stats["$code"] = 1 + [int]$stats["$code"]
  $count++
  if ($count % 50 -eq 0) {
    $line = ($stats.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name): $($_.Value)" }) -join '  '
    Write-Host "$count requests  $line"
  }
  Start-Sleep -Milliseconds $DelayMs
}
$line = ($stats.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name): $($_.Value)" }) -join '  '
Write-Host "Done: $count requests  $line"
