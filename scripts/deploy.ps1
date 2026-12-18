<#
.SYNOPSIS
  Deploys AgriSphere to the Kubernetes cluster and checks the live version.
  Used by the "Deploy to Kubernetes" job of .github/workflows/cicd.yml (self-hosted runner),
  and can be run by hand:  .\scripts\deploy.ps1 -Tag 1a2b3c4

.DESCRIPTION
  1. creates the namespaces and the Secrets (from GitHub repository secrets passed as
     environment variables; existing values are kept, missing ones are created at random)
  2. applies k8s/ with the images set to ghcr.io/<owner>/agrisphere-{api,web}:<Tag>
  3. applies monitoring/ (Prometheus, Loki, Promtail, Grafana, dashboards, alert rules)
  4. waits for the rolling updates to finish (stops at once on a crash loop or a refused
     image pull; keeps waiting while a big image is still downloading)
  5. asks the running app for its version and compares it with src/backend/config/version.js
  6. prints the public URLs of the app and of Grafana (Cloudflare quick tunnels)

  REGISTRY_USER / REGISTRY_TOKEN (the deploy job passes its own short-lived token) let the
  cluster pull the images while the GHCR packages are still private. The login is removed
  again when the script ends, so no registry credential stays in the cluster.
#>
param(
  [string]$Tag = 'latest',
  [string]$Owner = 'farhanulhaq19',
  [string]$Context = 'agrisphere',
  [int]$RolloutTimeoutSeconds = 3600,
  [switch]$SkipMonitoring
)

$ErrorActionPreference = 'Stop'
$OutputEncoding = New-Object System.Text.UTF8Encoding $false
$root = Split-Path -Parent $PSScriptRoot
$Owner = $Owner.ToLowerInvariant()

function Invoke-Kube {
  & kubectl --context $Context @args
  if ($LASTEXITCODE -ne 0) { throw "kubectl $($args -join ' ') failed (exit code $LASTEXITCODE)" }
}

function Get-SecretValue([string]$Namespace, [string]$Name, [string]$Key) {
  $b64 = & kubectl --context $Context -n $Namespace get secret $Name -o "jsonpath={.data.$Key}" --ignore-not-found
  if ($LASTEXITCODE -ne 0 -or -not $b64) { return '' }
  return [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b64))
}

function New-RandomText([int]$Length = 40) {
  $chars = [char[]]'abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'
  $bytes = New-Object byte[] $Length
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
  return -join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] })
}

function Set-SecretFromValues([string]$Namespace, [string]$Name, [hashtable]$Values) {
  # values go through a temporary env file, so they never appear on a command line or in the log
  $file = Join-Path ([IO.Path]::GetTempPath()) ("agrisphere-" + [guid]::NewGuid().ToString('N') + '.env')
  try {
    $lines = $Values.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }
    [IO.File]::WriteAllLines($file, [string[]]$lines, (New-Object System.Text.UTF8Encoding $false))
    $yaml = & kubectl --context $Context -n $Namespace create secret generic $Name --from-env-file=$file --dry-run=client -o yaml
    if ($LASTEXITCODE -ne 0) { throw "could not build Secret $Name" }
    $yaml | & kubectl --context $Context apply -f - | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "could not apply Secret $Name" }
  } finally {
    Remove-Item -Force $file -ErrorAction SilentlyContinue
  }
}

function Set-PullSecret([string]$User, [string]$Token) {
  # Secret agrisphere/ghcr-pull (type dockerconfigjson). Without a token it holds no login,
  # so the images are pulled anonymously (public packages, or images already on the node).
  $auths = @{}
  if ($Token) {
    $pair = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("${User}:$Token"))
    $auths['ghcr.io'] = @{ auth = $pair }
  }
  $file = Join-Path ([IO.Path]::GetTempPath()) ("agrisphere-" + [guid]::NewGuid().ToString('N') + '.json')
  try {
    [IO.File]::WriteAllText($file, (@{ auths = $auths } | ConvertTo-Json -Depth 5 -Compress), (New-Object System.Text.UTF8Encoding $false))
    $yaml = & kubectl --context $Context -n agrisphere create secret docker-registry ghcr-pull "--from-file=.dockerconfigjson=$file" --dry-run=client -o yaml
    if ($LASTEXITCODE -ne 0) { throw 'could not build Secret ghcr-pull' }
    $yaml | & kubectl --context $Context apply -f - | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'could not apply Secret ghcr-pull' }
  } finally {
    Remove-Item -Force $file -ErrorAction SilentlyContinue
  }
}

function Wait-Rollout([string]$Kind, [string]$Name, [string]$Selector) {
  # Like "kubectl rollout status", but gives up at once when a new pod can never start.
  $ErrorActionPreference = 'Continue'
  $deadline = (Get-Date).AddSeconds($RolloutTimeoutSeconds)
  $fatalPull = 'unauthorized|denied|forbidden|not found|manifest unknown|invalid reference'
  while ($true) {
    & kubectl --context $Context -n agrisphere rollout status "$Kind/$Name" --timeout=20s 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { Write-Host "$Kind/$Name is up to date"; return }
    $pods = (& kubectl --context $Context -n agrisphere get pods -l $Selector -o json | Out-String | ConvertFrom-Json).items
    foreach ($pod in $pods) {
      foreach ($c in @($pod.status.initContainerStatuses) + @($pod.status.containerStatuses)) {
        $w = if ($c) { $c.state.waiting } else { $null }
        if (-not $w) { continue }
        $fatal = ($w.reason -in 'CrashLoopBackOff', 'CreateContainerConfigError', 'InvalidImageName') -or
                 ($w.reason -in 'ErrImagePull', 'ImagePullBackOff' -and "$($w.message)" -match $fatalPull)
        if ($fatal) {
          & kubectl --context $Context -n agrisphere get pods -o wide
          & kubectl --context $Context -n agrisphere logs $pod.metadata.name -c $c.name --tail=30 2>$null
          throw "$($pod.metadata.name) ($($c.name)): $($w.reason) $($w.message)"
        }
      }
    }
    if ((Get-Date) -gt $deadline) {
      & kubectl --context $Context -n agrisphere get pods -o wide
      throw "$Kind/$Name did not finish its rolling update within $RolloutTimeoutSeconds seconds"
    }
    Write-Host "  $Kind/$Name is still rolling out (new pods starting or images downloading)"
    Start-Sleep -Seconds 5
  }
}

function Write-Step([string]$Text) { Write-Host "==> $Text" -ForegroundColor Cyan }

# ---------------------------------------------------------------------------- 0. checks
Write-Step "Cluster context '$Context', images ghcr.io/$Owner/agrisphere-{api,web}:$Tag"
Invoke-Kube version -o json | Out-Null

# ---------------------------------------------------------------------------- 1. namespaces + secrets
Invoke-Kube apply -f (Join-Path $root 'k8s/namespace.yaml') -f (Join-Path $root 'monitoring/k8s/namespace.yaml')

$mongoUser = Get-SecretValue 'agrisphere' 'agrisphere-secrets' 'MONGO_ROOT_USERNAME'
$mongoPass = Get-SecretValue 'agrisphere' 'agrisphere-secrets' 'MONGO_ROOT_PASSWORD'
if ($mongoPass) {
  # MongoDB keeps the password it was first started with, so an existing one is never replaced
  if ($env:MONGO_ROOT_PASSWORD -and $env:MONGO_ROOT_PASSWORD -ne $mongoPass) {
    Write-Warning 'MONGO_ROOT_PASSWORD differs from the one the database was created with; keeping the existing one.'
  }
} else {
  $mongoUser = 'agrisphere'
  $mongoPass = if ($env:MONGO_ROOT_PASSWORD) { $env:MONGO_ROOT_PASSWORD } else { New-RandomText 32 }
}
if (-not $mongoUser) { $mongoUser = 'agrisphere' }

$jwt = if ($env:JWT_SECRET) { $env:JWT_SECRET } else { Get-SecretValue 'agrisphere' 'agrisphere-secrets' 'JWT_SECRET' }
if (-not $jwt) { $jwt = New-RandomText 48 }

$appSecret = @{
  MONGO_ROOT_USERNAME = $mongoUser
  MONGO_ROOT_PASSWORD = $mongoPass
  MONGO_URI = "mongodb://${mongoUser}:$([uri]::EscapeDataString($mongoPass))@mongo-0.mongo.agrisphere.svc.cluster.local:27017/agrisphere?authSource=admin"
  JWT_SECRET = $jwt
}
foreach ($k in 'EMAIL_USER', 'EMAIL_PASS', 'ADMIN_EMAILS') {
  $v = [Environment]::GetEnvironmentVariable($k)
  if (-not $v) { $v = Get-SecretValue 'agrisphere' 'agrisphere-secrets' $k }
  if ($v) { $appSecret[$k] = $v }
}
Write-Step 'Secret agrisphere/agrisphere-secrets'
Set-SecretFromValues 'agrisphere' 'agrisphere-secrets' $appSecret

$grafanaPass = if ($env:GRAFANA_ADMIN_PASSWORD) { $env:GRAFANA_ADMIN_PASSWORD } else { Get-SecretValue 'monitoring' 'grafana-admin' 'password' }
if (-not $grafanaPass) { $grafanaPass = New-RandomText 24 }
Write-Step 'Secret monitoring/grafana-admin'
Set-SecretFromValues 'monitoring' 'grafana-admin' @{ password = $grafanaPass }

Write-Step 'Secret agrisphere/ghcr-pull (registry login for this deploy only)'
Set-PullSecret $env:REGISTRY_USER $env:REGISTRY_TOKEN
try {
  # -------------------------------------------------------------------------- 2. application
  $work = Join-Path ([IO.Path]::GetTempPath()) ('agrisphere-k8s-' + [guid]::NewGuid().ToString('N'))
  Copy-Item -Recurse (Join-Path $root 'k8s') $work
  $kust = Join-Path $work 'kustomization.yaml'
  $text = [IO.File]::ReadAllText($kust)
  $text = $text -replace 'newName: ghcr\.io/[^/\s]+/', "newName: ghcr.io/$Owner/"
  $text = $text -replace 'newTag: \S+', "newTag: $Tag"
  [IO.File]::WriteAllText($kust, $text, (New-Object System.Text.UTF8Encoding $false))
  Write-Step 'kubectl apply -k k8s'
  try { Invoke-Kube apply -k $work } finally { Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue }

  # -------------------------------------------------------------------------- 3. monitoring
  if (-not $SkipMonitoring) {
    Write-Step 'kubectl apply -k monitoring'
    Invoke-Kube apply -k (Join-Path $root 'monitoring')
  }

  # -------------------------------------------------------------------------- 4. rolling updates
  Write-Step 'Waiting for the rolling updates'
  Wait-Rollout 'statefulset' 'mongo' 'app.kubernetes.io/name=mongo'
  Wait-Rollout 'deployment' 'agrisphere-api' 'app.kubernetes.io/name=agrisphere-api'
  Wait-Rollout 'deployment' 'agrisphere-web' 'app.kubernetes.io/name=agrisphere-web'
  Invoke-Kube -n agrisphere get pods -o wide
} finally {
  if ($env:REGISTRY_TOKEN) { Set-PullSecret '' '' }
}

# ---------------------------------------------------------------------------- 5. live version check
$expected = ''
$versionFile = Join-Path $root 'src/backend/config/version.js'
if (Test-Path $versionFile) {
  $m = [regex]::Match([IO.File]::ReadAllText($versionFile), "module\.exports\s*=\s*['""]([^'""]+)['""]")
  if ($m.Success) { $expected = $m.Groups[1].Value }
}
Write-Step 'Asking the running app for its version (web pod -> nginx -> API service)'
$live = ''
for ($i = 0; $i -lt 12 -and -not $live; $i++) {
  $json = & kubectl --context $Context -n agrisphere exec deploy/agrisphere-web -c web -- wget -qO- http://127.0.0.1:8080/health
  if ($LASTEXITCODE -eq 0 -and $json) { $live = ($json | Out-String | ConvertFrom-Json).version } else { Start-Sleep -Seconds 5 }
}
Write-Host "Live version: $live"
if ($expected -and $live -ne $expected) { throw "Live version '$live' is not the committed version '$expected'" }

# ---------------------------------------------------------------------------- 6. public URLs
function Get-TunnelUrl([string]$Namespace, [string]$Deployment) {
  $ErrorActionPreference = 'Continue' # a pod that is still starting writes to stderr; just retry
  for ($i = 0; $i -lt 12; $i++) {
    $log = & kubectl --context $Context -n $Namespace logs "deploy/$Deployment" --tail=400 | Out-String
    $m = [regex]::Matches($log, 'https://[a-z0-9-]+\.trycloudflare\.com')
    if ($m.Count -gt 0) { return $m[$m.Count - 1].Value }
    Start-Sleep -Seconds 5
  }
  return ''
}
$appUrl = Get-TunnelUrl 'agrisphere' 'cloudflared'
$grafanaUrl = if ($SkipMonitoring) { '' } else { Get-TunnelUrl 'monitoring' 'grafana-tunnel' }
Write-Host "Public app URL: $appUrl"
Write-Host "Public Grafana URL: $grafanaUrl"

if ($env:GITHUB_OUTPUT) {
  [IO.File]::AppendAllText($env:GITHUB_OUTPUT, "url=$appUrl`nversion=$live`ngrafana=$grafanaUrl`n")
}
if ($env:GITHUB_STEP_SUMMARY) {
  $summary = @(
    '### Deployed to Kubernetes',
    '',
    "| | |",
    "|---|---|",
    "| Images | ``ghcr.io/$Owner/agrisphere-api:$Tag``, ``ghcr.io/$Owner/agrisphere-web:$Tag`` |",
    "| Live version | **$live** |",
    "| App | $appUrl |",
    "| Health | $appUrl/health |",
    "| Grafana | $grafanaUrl |",
    ''
  ) -join "`n"
  [IO.File]::AppendAllText($env:GITHUB_STEP_SUMMARY, $summary)
}
Write-Step 'Deploy finished'
