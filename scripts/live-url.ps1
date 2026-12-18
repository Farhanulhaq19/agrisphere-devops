<#
.SYNOPSIS
  Prints the public URLs of the running app and of Grafana, and the local ones.

.DESCRIPTION
  The public https URLs come from the Cloudflare quick tunnels (k8s/tunnel.yaml and
  monitoring/k8s/grafana-tunnel.yaml). A quick tunnel gets a new random address only when
  its pod starts again, so the URL stays the same across normal releases.
  -GrafanaPassword also prints the Grafana "admin" password from the cluster Secret.

  Usage:  .\scripts\live-url.ps1
          .\scripts\live-url.ps1 -GrafanaPassword
#>
param(
  [string]$Context = 'agrisphere',
  [switch]$GrafanaPassword
)

$ErrorActionPreference = 'Continue'

function Get-TunnelUrl([string]$Namespace, [string]$Deployment) {
  $log = & kubectl --context $Context -n $Namespace logs "deploy/$Deployment" --tail=400 2>$null | Out-String
  $found = [regex]::Matches($log, 'https://[a-z0-9-]+\.trycloudflare\.com')
  if ($found.Count -gt 0) { return $found[$found.Count - 1].Value }
  return '(not ready yet: run this again in a few seconds)'
}

$app = Get-TunnelUrl 'agrisphere' 'cloudflared'
$grafana = Get-TunnelUrl 'monitoring' 'grafana-tunnel'
$version = ''
$health = & kubectl --context $Context -n agrisphere exec deploy/agrisphere-web -c web -- wget -qO- http://127.0.0.1:8080/health 2>$null | Out-String
if ($health.Trim()) { $version = ($health | ConvertFrom-Json).version }

Write-Host ''
Write-Host "Running version : $version"
Write-Host "Public app      : $app"
Write-Host "Health check    : $app/health"
Write-Host "Public Grafana  : $grafana   (dashboard: AgriSphere - Service Overview)"
Write-Host ''
Write-Host 'On this machine : http://localhost:30080 (app)  http://localhost:30300 (Grafana)  http://localhost:30900 (Prometheus)'

if ($GrafanaPassword) {
  $b64 = & kubectl --context $Context -n monitoring get secret grafana-admin -o 'jsonpath={.data.password}' 2>$null
  if ($b64) { Write-Host "Grafana login   : admin / $([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b64)))" }
}
