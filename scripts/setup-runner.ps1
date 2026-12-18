<#
.SYNOPSIS
  Installs the GitHub Actions self-hosted runner that runs the "Deploy to Kubernetes" job on
  this machine, next to the minikube cluster.

.DESCRIPTION
  1. downloads the newest runner for Windows x64 into %USERPROFILE%\actions-runner and checks
     it against the SHA-256 that GitHub publishes for the release (a broken download resumes)
  2. registers it for the repository with the label "minikube" (the deploy job asks for
     [self-hosted, minikube]) and with self-update off, so it never downloads itself again
     in the middle of a deploy
  Needs the GitHub CLI signed in as the repository owner (gh auth login).

  -DownloadOnly only downloads and checks the runner (about 70 MB), without registering it, so it can
  be done before the repository exists. Run the script again later (without it) to register.

  Start the runner afterwards, and keep that window open while you want deploys to run:
     & "$env:USERPROFILE\actions-runner\run.cmd"
  The runner uses your own kubectl context ("agrisphere"), so run it as your normal user.
  GitHub only accepts runners up to about a month behind the newest release: if the deploy
  job waits for a runner that is shown as offline or outdated, run this script again.
#>
param(
  [string]$Repo = 'Farhanulhaq19/agrisphere-devops',
  [string]$Folder = (Join-Path $env:USERPROFILE 'actions-runner'),
  [string]$Name = "$($env:COMPUTERNAME.ToLowerInvariant())-minikube",
  [switch]$DownloadOnly
)

$ErrorActionPreference = 'Stop'

function Invoke-Gh {
  $out = & gh @args
  if ($LASTEXITCODE -ne 0) { throw "gh $($args -join ' ') failed (exit code $LASTEXITCODE)" }
  return ($out | Out-String)
}

$release = Invoke-Gh api repos/actions/runner/releases/latest | ConvertFrom-Json
$version = $release.tag_name.TrimStart('v')
$assetName = "actions-runner-win-x64-$version.zip"
$asset = $release.assets | Where-Object { $_.name -eq $assetName }
if (-not $asset) { throw "release $($release.tag_name) has no $assetName" }
$expected = if ($asset.digest) { $asset.digest -replace '^sha256:', '' } else {
  [regex]::Match($release.body, '<!-- BEGIN SHA win-x64 -->([0-9a-f]{64})<!-- END SHA win-x64 -->').Groups[1].Value
}
if ($expected -notmatch '^[0-9a-fA-F]{64}$') { throw 'could not find the SHA-256 of the runner download' }
$expected = $expected.ToUpperInvariant()

New-Item -ItemType Directory -Force -Path $Folder | Out-Null
$zip = Join-Path $Folder $assetName
$have = if (Test-Path $zip) { (Get-FileHash -Algorithm SHA256 $zip).Hash } else { '' }
if ($have -ne $expected) {
  Write-Host "Downloading runner $version (about 100 MB; resumes if it is cut off)"
  for ($try = 1; $try -le 5; $try++) {
    & curl.exe -fL --retry 5 --retry-delay 5 -C - -o $zip $asset.browser_download_url
    if ($LASTEXITCODE -eq 0) { break }
    Write-Warning "download stopped (curl exit code $LASTEXITCODE), resuming ($try of 5)"
  }
  $have = (Get-FileHash -Algorithm SHA256 $zip).Hash
}
if ($have -ne $expected) { throw "SHA-256 of $assetName does not match the release ($have)" }
Write-Host "Runner $version checked (SHA-256 $expected)"
if ($DownloadOnly) {
  Write-Host "Downloaded to $zip. Run .\scripts\setup-runner.ps1 again, without -DownloadOnly, to register it."
  return
}

if (Test-Path (Join-Path $Folder '.runner')) {
  Write-Host 'Removing the old registration of this folder first'
  $removeToken = (Invoke-Gh api -X POST "repos/$Repo/actions/runners/remove-token" --jq .token).Trim()
  & (Join-Path $Folder 'config.cmd') remove --token $removeToken
}
Expand-Archive -Force -Path $zip -DestinationPath $Folder

$token = (Invoke-Gh api -X POST "repos/$Repo/actions/runners/registration-token" --jq .token).Trim()
& (Join-Path $Folder 'config.cmd') --unattended --url "https://github.com/$Repo" --token $token `
    --name $Name --labels minikube --work _work --disableupdate --replace
if ($LASTEXITCODE -ne 0) { throw "runner registration failed (exit code $LASTEXITCODE)" }

Write-Host ''
Write-Host "Runner '$Name' is registered for $Repo with the label 'minikube'."
Write-Host "Start it now (and before each demo):  & `"$Folder\run.cmd`""
