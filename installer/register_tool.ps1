# Helper for Z-series suite installers: register or update one installed tool
# in <SuiteRoot>\data\installed.json so Z-UpdateCenter can manage it.
# Example (called by an installer after extracting a tool into <SuiteRoot>\tools\<Id>):
#   .\installer\register_tool.ps1 -SuiteRoot <suite-root> -Id z-snap -Name Z-Snap -Version 2.0.0
param(
  [Parameter(Mandatory)][string]$SuiteRoot,
  [Parameter(Mandatory)][string]$Id,
  [Parameter(Mandatory)][string]$Name,
  [Parameter(Mandatory)][string]$Version,
  [string]$InstallDir = '',
  [string]$Channel = 'stable',
  [string]$Suite = 'z-suite',
  [string]$InstalledAt = ''
)
$ErrorActionPreference = 'Stop'
if ($Id -notmatch '^[a-z0-9][a-z0-9-]*$') { throw "Invalid tool id '$Id'." }
if ($InstallDir -eq '') { $InstallDir = 'tools\' + $Id }
$dataDir = Join-Path $SuiteRoot 'data'
New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
$regFile = Join-Path $dataDir 'installed.json'
$now = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss')
if (Test-Path -LiteralPath $regFile) {
  $reg = Get-Content -LiteralPath $regFile -Raw -Encoding UTF8 | ConvertFrom-Json
  $tools = @($reg.tools)
} else {
  $reg = [pscustomobject]@{ schema = 1; updated = $now; tools = @() }
  $tools = @()
}
$found = $false
$newTools = @()
foreach ($t in $tools) {
  if ($t.id -eq $Id) {
    $found = $true
    $t.name = $Name; $t.version = $Version; $t.install_dir = $InstallDir
    $t.channel = $Channel; $t.suite = $Suite
    if (-not $t.installed_at) { $t.installed_at = if ($InstalledAt) { $InstalledAt } else { $now } }
    $t.last_updated = if ($InstalledAt) { $InstalledAt } else { $now }
    $newTools += $t
  } else { $newTools += $t }
}
if (-not $found) {
  $newTools += [pscustomobject]@{
    id = $Id; name = $Name; version = $Version; install_dir = $InstallDir
    channel = $Channel; suite = $Suite
    installed_at = if ($InstalledAt) { $InstalledAt } else { $now }
    last_updated = if ($InstalledAt) { $InstalledAt } else { $now }
  }
}
$reg.tools = $newTools
$reg.updated = $now
Set-Content -LiteralPath $regFile -Value ($reg | ConvertTo-Json -Depth 8) -Encoding UTF8
Write-Host "Registered $Id $Version -> $InstallDir (data/installed.json)"