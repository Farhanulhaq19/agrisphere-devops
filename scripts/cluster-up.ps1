<#
.SYNOPSIS
  Starts the local Kubernetes cluster that runs the live app: a minikube profile called
  "agrisphere" (Docker driver, containerd). Creates it the first time.

.DESCRIPTION
  - The NodePorts 30080 (web app), 30300 (Grafana) and 30900 (Prometheus) are published on
    127.0.0.1 of this machine, so http://localhost:30080 works without "minikube service".
    (Ports can only be chosen when the profile is created.)
  - -LoadImages copies images from Docker Desktop into the cluster, so the cluster node does not
    have to download them (the laptop's own connection is usually much faster than the one inside
    the node): the images the manifests use, plus ghcr.io/<owner>/agrisphere-api and -web with the
    tag -AppTag (for images you built yourself). An image that Docker Desktop does not have yet is
    downloaded first. Docker Desktop cannot export some pulled images as they are (it may keep
    them only unpacked): for those it makes a thin copy of the image (one label added) and exports
    that. If even that fails, the cluster downloads the image itself.
  - The kubectl context gets the same name as the profile: "agrisphere".

  Usage:  .\scripts\cluster-up.ps1
          .\scripts\cluster-up.ps1 -LoadImages -AppTag local    (then: .\scripts\deploy.ps1 -Tag local)
#>
param(
  [string]$Name = 'agrisphere',
  [int]$Cpus = 4,
  [int]$MemoryMB = 5120,
  [string]$KubernetesVersion = 'v1.37.0',
  [switch]$LoadImages,
  [string]$AppTag = 'latest',
  [string]$Owner = 'farhanulhaq19'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

function Write-Step([string]$Text) { Write-Host "==> $Text" -ForegroundColor Cyan }

# runs a program and drops its error output ("not found" answers are expected here)
function Invoke-Quiet([string]$Exe, [string[]]$Arguments) {
  $ErrorActionPreference = 'Continue'
  & $Exe @Arguments 2>$null
}

# Downloads an image into Docker Desktop, trying again when the connection drops.
function Get-DockerImage([string]$Image, [int]$Attempts = 5) {
  $ErrorActionPreference = 'Continue'
  for ($try = 1; $try -le $Attempts; $try++) {
    & docker pull $Image | Out-Host
    if ($LASTEXITCODE -eq 0) { return $true }
    if ($try -lt $Attempts) { Write-Host "  download of $Image stopped, trying again ($try of $Attempts)"; Start-Sleep -Seconds 5 }
  }
  return $false
}

# Exports an image from Docker Desktop to a file. False when the file holds no layers: Docker
# Desktop may keep a pulled image only unpacked, and then exports a few KB without the layers.
function Save-DockerImage([string]$Image, [string]$File) {
  Invoke-Quiet docker @('save', '--platform', 'linux/amd64', '-o', $File, $Image) | Out-Null
  if ($LASTEXITCODE -ne 0) { Invoke-Quiet docker @('save', '-o', $File, $Image) | Out-Null }
  return (($LASTEXITCODE -eq 0) -and (Test-Path $File) -and ((Get-Item $File).Length -ge 1MB))
}

# Copies one image from Docker Desktop into the cluster, downloading it first when it is missing.
function Import-ClusterImage([string]$Image, [string]$ClusterName) {
  Invoke-Quiet docker @('image', 'inspect', $Image) | Out-Null
  if ($LASTEXITCODE -ne 0) {
    Write-Host "  downloading $Image"
    # the app images may not exist in the registry yet (or be private): one attempt is enough
    $attempts = if ($Image -like 'ghcr.io/*') { 1 } else { 5 }
    if (-not (Get-DockerImage $Image $attempts)) {
      Write-Host "  could not download $Image here; the cluster will download it"
      return
    }
  }
  Write-Host "  loading $Image"
  # "minikube image load <name>" can fail or hang with Docker Desktop's containerd image store,
  # so the image goes through a file (only its linux/amd64 part).
  $tar = Join-Path ([IO.Path]::GetTempPath()) ('agrisphere-image-' + [guid]::NewGuid().ToString('N') + '.tar')
  try {
    if (-not (Save-DockerImage $Image $tar)) {
      Write-Host "  repacking $Image so that Docker Desktop can export it"
      $ErrorActionPreference = 'Continue'
      "FROM $Image`nLABEL agrisphere.local-load=1" | & docker build --quiet --tag $Image - 2>$null | Out-Null
      if ($LASTEXITCODE -ne 0 -or -not (Save-DockerImage $Image $tar)) {
        Write-Host "  Docker Desktop cannot export $Image; the cluster will download it"
        return
      }
    }
    & minikube -p $ClusterName image load $tar
    if ($LASTEXITCODE -ne 0) { Write-Warning "could not load $Image; the cluster will download it" }
  } finally {
    Remove-Item -Force $tar -ErrorAction SilentlyContinue
  }
}

foreach ($tool in 'docker', 'minikube', 'kubectl') {
  if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "$tool is not installed or not on PATH" }
}

$profiles = (Invoke-Quiet minikube @('profile', 'list', '-o', 'json') | Out-String)
$exists = $false
if ($profiles.Trim()) {
  $exists = @((ConvertFrom-Json $profiles).valid | Where-Object { $_.Name -eq $Name }).Count -gt 0
}

if ($exists) {
  Write-Step "Starting minikube profile '$Name'"
  & minikube start -p $Name
} else {
  Write-Step "Creating minikube profile '$Name' ($Cpus CPUs, $MemoryMB MB, Kubernetes $KubernetesVersion)"
  & minikube start -p $Name --driver=docker --container-runtime=containerd `
      "--kubernetes-version=$KubernetesVersion" "--cpus=$Cpus" "--memory=$MemoryMB" --disk-size=30g `
      --ports=127.0.0.1:30080:30080 --ports=127.0.0.1:30300:30300 --ports=127.0.0.1:30900:30900
}
if ($LASTEXITCODE -ne 0) { throw "minikube start failed (exit code $LASTEXITCODE)" }

& kubectl config use-context $Name | Out-Null
& kubectl --context $Name get nodes -o wide

if ($LoadImages) {
  Write-Step 'Copying images from Docker Desktop into the cluster'
  $images = foreach ($dir in 'k8s', 'monitoring') {
    & kubectl kustomize (Join-Path $root $dir) | Select-String -Pattern '^\s+image:\s*(\S+)' |
      ForEach-Object { $_.Matches[0].Groups[1].Value }
  }
  $owner = $Owner.ToLowerInvariant()
  $images = @($images | Where-Object { $_ -notmatch '/agrisphere-(api|web):' }) +
            "ghcr.io/$owner/agrisphere-api:$AppTag", "ghcr.io/$owner/agrisphere-web:$AppTag"
  $inCluster = (Invoke-Quiet minikube @('-p', $Name, 'image', 'ls') | Out-String)
  foreach ($img in ($images | Sort-Object -Unique)) {
    $short = $img -replace '^docker\.io/(library/)?', ''
    if ($inCluster -match [regex]::Escape($short)) { Write-Host "  already in the cluster: $img"; continue }
    Import-ClusterImage $img $Name
  }
}

Write-Host ''
Write-Host "Cluster '$Name' is running. Next:  .\scripts\deploy.ps1 -Tag <short-sha|latest>"
Write-Host 'Local URLs once deployed: http://localhost:30080 (app), http://localhost:30300 (Grafana), http://localhost:30900 (Prometheus)'
