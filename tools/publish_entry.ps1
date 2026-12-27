# Register or update one tool release in the Z-UpdateCenter index fragments.
# Usage example:
#   .\tools\publish_entry.ps1 -Id z-snap -Name Z-Snap -Summary "..." -Homepage "https://..." `
#     -Version 2.0.0 -Date 2026-12-20 -Notes "..." -Maintenance "..." `
#     -PackagePath .\dist\ZSnap-2.0.0-win64-portable.zip `
#     -Url "https://github.com/PassByYou888/Z-Snap/releases/download/v2.0.0/ZSnap-2.0.0-win64-portable.zip" `
#     -Mirrors @("https://gitee.com/passbyyou888/Z-Snap/releases/download/v2.0.0/ZSnap-2.0.0-win64-portable.zip")
param(
  [Parameter(Mandatory)][string]$Id,
  [string]$Name = '',
  [string]$Summary = '',
  [string]$Homepage = '',
  [string]$Channel = 'stable',
  [Parameter(Mandatory)][string]$Version,
  [string]$Date = (Get-Date -Format 'yyyy-MM-dd'),
  [string]$Notes = '',
  [string]$Maintenance = '',
  [string]$PackagePath = '',
  [string]$File = '',
  [Parameter(Mandatory)][string]$Url,
  [string[]]$Mirrors = @(),
  [string]$Sha256 = '',
  [long]$Size = -1,
  [string]$RepoRoot = ''
)
$ErrorActionPreference = 'Stop'
if ($RepoRoot -eq '') { $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }
if ($Id -notmatch '^[a-z0-9][a-z0-9-]*$') { throw "Invalid tool id '$Id' (lowercase letters, digits, hyphens)." }
if ($PackagePath -ne '') {
  if (-not (Test-Path -LiteralPath $PackagePath)) { throw "Package not found: $PackagePath" }
  if ($File -eq '') { $File = Split-Path -Leaf $PackagePath }
  $Sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $PackagePath).Hash.ToLowerInvariant()
  $Size = (Get-Item -LiteralPath $PackagePath).Length
}
if ($File -eq '') { $File = ($Url -split '/')[-1] }
if ($Sha256 -notmatch '^[0-9a-fA-F]{64}$') { throw 'sha256 must be 64 hex characters; pass -PackagePath or -Sha256.' }
if ($Size -lt 0) { throw 'size is required; pass -PackagePath or -Size.' }
if ($Url -notmatch '^https?://') { throw 'url must start with http:// or https://' }

$toolDir = Join-Path $RepoRoot 'index\tools'
New-Item -ItemType Directory -Force -Path $toolDir | Out-Null
$toolFile = Join-Path $toolDir ($Id + '.json')
if (Test-Path -LiteralPath $toolFile) {
  $tool = Get-Content -LiteralPath $toolFile -Raw -Encoding UTF8 | ConvertFrom-Json
} else {
  $tool = [pscustomobject]@{ id = $Id; name = $Id; summary = ''; homepage = ''; channel = 'stable'; releases = @() }
}
if ($Name -ne '') { $tool.name = $Name } elseif (-not $tool.name) { $tool.name = $Id }
if ($Summary -ne '') { $tool.summary = $Summary }
if ($Homepage -ne '') { $tool.homepage = $Homepage }
if ($Channel -ne '') { $tool.channel = $Channel }

$artifact = [ordered]@{
  platform = 'windows-x64'
  kind = 'zip'
  file = $File
  url = $Url
  mirrors = @($Mirrors | Where-Object { $_ -and $_.Trim() -ne '' })
  sha256 = $Sha256.ToLowerInvariant()
  size = $Size
}
$release = [ordered]@{
  version = $Version
  date = $Date
  notes = $Notes
  maintenance = $Maintenance
  artifacts = @($artifact)
}
$releases = @()
$replaced = $false
foreach ($r in @($tool.releases)) {
  if ($r -and $r.version -eq $Version) { $releases += $release; $replaced = $true }
  elseif ($r) { $releases += $r }
}
if (-not $replaced) { $releases = @($release) + $releases }
$tool.releases = $releases
Set-Content -LiteralPath $toolFile -Value ($tool | ConvertTo-Json -Depth 12) -Encoding UTF8
Write-Host ("Entry saved: index/tools/{0}.json (version {1}, {2} bytes, replaced={3})" -f $Id, $Version, $Size, $replaced)