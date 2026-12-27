# Build the release ZIP for Z-UpdateCenter (binaries + docs + license).
# Use -Build to run a full pmmake rebuild first; use -RunTests to run selftest,
# local HTTP e2e, GUI smoke and screenshot recapture before packaging.
param(
  [string]$RepoRoot = '',
  [switch]$Build,
  [switch]$RunTests,
  [switch]$SkipZip
)
$ErrorActionPreference = 'Stop'
if ($RepoRoot -eq '') { $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }
$version = '1.0.0'
Push-Location $RepoRoot
try {
  if ($Build) {
    & pmmake 'pmmake.pms' --build --mode=Release --rebuild
    if ($LASTEXITCODE -ne 0) { throw 'pmmake build failed' }
  }
  foreach ($exe in 'bin\zupdatecenter.exe', 'bin\zupdate-cli.exe', 'bin\zupdate-mcp.exe') {
    if (-not (Test-Path (Join-Path $RepoRoot $exe))) { throw "Missing build artifact: $exe" }
  }
  if ($RunTests) {
    & (Join-Path $RepoRoot 'bin\zupdate-cli.exe') selftest | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'CLI selftest failed' }
    & (Join-Path $RepoRoot 'tests\e2e_local.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'local HTTP e2e failed' }
    & (Join-Path $RepoRoot 'scripts\capture_screenshots.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'screenshot capture failed' }
  }
  $dist = Join-Path $RepoRoot 'dist'
  $stage = Join-Path $dist ("Z-UpdateCenter-$version-win64")
  if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
  New-Item -ItemType Directory -Force -Path $stage | Out-Null
  Copy-Item (Join-Path $RepoRoot 'bin\zupdatecenter.exe'), (Join-Path $RepoRoot 'bin\zupdate-cli.exe'), (Join-Path $RepoRoot 'bin\zupdate-mcp.exe') -Destination $stage
  foreach ($f in 'README.md', 'README_en.md', 'LICENSE', 'CHANGELOG.md', 'PLATFORM_COMPATIBILITY.md', 'llms.txt') {
    Copy-Item (Join-Path $RepoRoot $f) -Destination $stage
  }
  Copy-Item (Join-Path $RepoRoot 'docs') -Destination (Join-Path $stage 'docs') -Recurse
  $zip = Join-Path $dist ("Z-UpdateCenter-$version-win64.zip")
  if (Test-Path $zip) { Remove-Item -Force $zip }
  if (-not $SkipZip) {
    Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -CompressionLevel Optimal
    $info = [ordered]@{
      product = 'Z-UpdateCenter'; version = $version; file = (Split-Path -Leaf $zip)
      size = (Get-Item $zip).Length
      sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash.ToLowerInvariant()
      built_at = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss')
    }
    Set-Content -LiteralPath (Join-Path $dist 'release-info.json') -Value ($info | ConvertTo-Json) -Encoding UTF8
    Write-Host ("RELEASE ZIP: {0} size={1} sha256={2}" -f $zip, $info.size, $info.sha256)
  } else {
    Write-Host "Stage prepared: $stage (zip skipped)"
  }
}
finally { Pop-Location }