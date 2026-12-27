# Merge index/tools/*.json fragments into index/index.json (schema 1).
param(
  [string]$RepoRoot = ''
)
$ErrorActionPreference = 'Stop'
if ($RepoRoot -eq '') { $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }
$toolsDir = Join-Path $RepoRoot 'index\tools'
$outFile = Join-Path $RepoRoot 'index\index.json'
$tools = @()
if (Test-Path -LiteralPath $toolsDir) {
  Get-ChildItem -LiteralPath $toolsDir -Filter '*.json' | Sort-Object Name | ForEach-Object {
    $t = Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($t.id) { $tools += $t }
  }
}
$index = [ordered]@{ schema = 1; tools = $tools }
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $outFile) | Out-Null
Set-Content -LiteralPath $outFile -Value ($index | ConvertTo-Json -Depth 14) -Encoding UTF8
Write-Host ("index/index.json written: {0} tool(s)" -f $tools.Count)
foreach ($t in $tools) {
  $versions = @($t.releases | ForEach-Object { $_.version }) -join ', '
  Write-Host ("  - {0} ({1}) releases: {2}" -f $t.id, $t.name, $versions)
}