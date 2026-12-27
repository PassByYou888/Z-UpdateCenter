# Verify every artifact URL (primary + mirrors) in index/index.json is reachable.
param(
  [string]$IndexFile = '',
  [string]$RepoRoot = '',
  [int]$TimeoutSec = 25
)
$ErrorActionPreference = 'Stop'
if ($RepoRoot -eq '') { $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }
if ($IndexFile -eq '') { $IndexFile = Join-Path $RepoRoot 'index\index.json' }
$index = Get-Content -LiteralPath $IndexFile -Raw -Encoding UTF8 | ConvertFrom-Json
$total = 0; $failed = 0
foreach ($t in @($index.tools)) {
  foreach ($rel in @($t.releases)) {
    foreach ($a in @($rel.artifacts)) {
      $urls = @($a.url) + @($a.mirrors | Where-Object { $_ })
      foreach ($u in $urls) {
        if (-not $u) { continue }
        $total++
        try {
          $r = Invoke-WebRequest -UseBasicParsing -Method Head -Uri $u -TimeoutSec $TimeoutSec -MaximumRedirection 8
          $len = $r.Headers['Content-Length']
          $status = [int]$r.StatusCode
          if ($status -ge 200 -and $status -lt 400) {
            Write-Host ("[OK]   {0} {1} len={2}" -f $status, $u, $len)
          } else { Write-Host ("[FAIL] HTTP {0} {1}" -f $status, $u); $failed++ }
        } catch {
          $code = ''
          try { $code = $_.Exception.Response.StatusCode.value__ } catch { }
          Write-Host ("[FAIL] {0} {1} ({2})" -f $code, $u, $_.Exception.Message)
          $failed++
        }
      }
      Write-Host ("       expected sha256={0} size={1}" -f $a.sha256, $a.size)
    }
  }
}
Write-Host ("VERIFY INDEX: {0}/{1} URL checks passed, failed={2}" -f ($total - $failed), $total, $failed)
if ($failed -gt 0) { exit 1 }
exit 0