# Z-UpdateCenter local end-to-end verification.
# Builds a disposable tool suite, serves an update index + ZIP packages over
# local HTTP, then exercises the CLI: list/check/update/rollback/history,
# SHA-256 rejection and "update all". No external network access is required.
param(
  [string]$Root = '',
  [int]$Port = 8765,
  [string]$Python = 'python',
  [switch]$KeepServer
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if ($Root -eq '') { $Root = Join-Path $repo 'Temp\e2e' }
$cli = Join-Path $repo 'bin\zupdate-cli.exe'
$mcp = Join-Path $repo 'bin\zupdate-mcp.exe'
if (-not (Test-Path $cli)) { throw "CLI not built: $cli" }

$suite = Join-Path $Root 'suite'
$data = Join-Path $suite 'data'
$tools = Join-Path $suite 'tools'
$www = Join-Path $Root 'www'
$pkgDir = Join-Path $www 'packages'

$script:Fails = 0
$script:Checks = New-Object System.Collections.ArrayList

function Check([string]$Name, [bool]$Cond) {
  if ($Cond) { Write-Host "[PASS] $Name" -ForegroundColor Green }
  else { Write-Host "[FAIL] $Name" -ForegroundColor Red; $script:Fails++ }
  [void]$script:Checks.Add([ordered]@{ name = $Name; pass = $Cond })
}

function New-DemoZip([string]$TopDir, [string]$ZipPath, [hashtable]$Files) {
  $stage = Join-Path $Root ('stage_' + [guid]::NewGuid().ToString('N'))
  $top = Join-Path $stage $TopDir
  New-Item -ItemType Directory -Force -Path $top | Out-Null
  foreach ($rel in $Files.Keys) {
    $full = Join-Path $top $rel
    New-Item -ItemType Directory -Force -Path (Split-Path $full) | Out-Null
    Set-Content -LiteralPath $full -Value $Files[$rel] -Encoding UTF8
  }
  New-Item -ItemType Directory -Force -Path (Split-Path $ZipPath) | Out-Null
  if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }
  Compress-Archive -Path $top -DestinationPath $ZipPath -CompressionLevel Optimal
  Remove-Item -Recurse -Force $stage
}

function Invoke-Cli([string[]]$CliArgs) {
  $out = & $cli @CliArgs 2>&1 | Out-String
  return [pscustomobject]@{ Code = $LASTEXITCODE; Text = $out }
}

function New-Artifact([string]$FileName, [string]$Version, [hashtable]$Files, [string]$BaseUrl, [string]$Notes, [string]$Maintenance) {
  $zip = Join-Path $pkgDir $FileName
  New-DemoZip ("ZDemo-" + $Version) $zip $Files
  $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash.ToLowerInvariant()
  $size = (Get-Item -LiteralPath $zip).Length
  return [ordered]@{
    version = $Version
    date = '2026-12-27'
    notes = $Notes
    maintenance = $Maintenance
    artifacts = @([ordered]@{
      platform = 'windows-x64'
      kind = 'zip'
      file = $FileName
      url = "$BaseUrl/packages/$FileName"
      mirrors = @()
      sha256 = $hash
      size = $size
    })
  }
}

# --- prepare clean fixture -------------------------------------------------
if (Test-Path (Join-Path $Root 'http.pid')) {
  $oldPid = Get-Content (Join-Path $Root 'http.pid') -ErrorAction SilentlyContinue
  if ($oldPid) { Stop-Process -Id $oldPid -Force -ErrorAction SilentlyContinue }
}
if (Test-Path $Root) { Remove-Item -Recurse -Force $Root }
$dataBackup = Join-Path $data 'backup'
New-Item -ItemType Directory -Force -Path $data, (Join-Path $data 'cache'), $dataBackup, $tools, $pkgDir | Out-Null

# Installed tools (older versions).
New-Item -ItemType Directory -Force -Path (Join-Path $tools 'z-demo-note\docs') | Out-Null
Set-Content -LiteralPath (Join-Path $tools 'z-demo-note\VERSION.txt') -Value '1.0.0' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $tools 'z-demo-note\docs\guide.txt') -Value 'Note guide v1.0.0' -Encoding UTF8
New-Item -ItemType Directory -Force -Path (Join-Path $tools 'z-demo-log') | Out-Null
Set-Content -LiteralPath (Join-Path $tools 'z-demo-log\VERSION.txt') -Value '2.0.0' -Encoding UTF8
New-Item -ItemType Directory -Force -Path (Join-Path $tools 'z-demo-calc') | Out-Null
Set-Content -LiteralPath (Join-Path $tools 'z-demo-calc\VERSION.txt') -Value '1.0.0' -Encoding UTF8

$registry = [ordered]@{
  schema = 1
  updated = '2026-12-27T09:00:00'
  tools = @(
    [ordered]@{ id = 'z-demo-note'; name = 'Z-Demo Note'; version = '1.0.0'; install_dir = 'tools\z-demo-note'; channel = 'stable'; suite = 'z-demo-suite'; installed_at = '2026-12-01T10:00:00'; last_updated = '2026-12-01T10:00:00' },
    [ordered]@{ id = 'z-demo-log'; name = 'Z-Demo Log'; version = '2.0.0'; install_dir = 'tools\z-demo-log'; channel = 'stable'; suite = 'z-demo-suite'; installed_at = '2026-12-01T10:00:00'; last_updated = '2026-12-01T10:00:00' },
    [ordered]@{ id = 'z-demo-calc'; name = 'Z-Demo Calc'; version = '1.0.0'; install_dir = 'tools\z-demo-calc'; channel = 'stable'; suite = 'z-demo-suite'; installed_at = '2026-12-01T10:00:00'; last_updated = '2026-12-01T10:00:00' }
  )
}
Set-Content -LiteralPath (Join-Path $data 'installed.json') -Value ($registry | ConvertTo-Json -Depth 8) -Encoding UTF8

$baseUrl = "http://127.0.0.1:$Port"
$relNote = New-Artifact 'zdemo-note-1.2.0.zip' '1.2.0' @{ 'VERSION.txt' = '1.2.0'; 'docs\guide.txt' = 'Note guide v1.2.0'; 'docs\new-feature.txt' = 'New markdown export' } $baseUrl '新增 Markdown 导出与大纲预览；修复高 DPI 下工具栏错位。' '维护人：Z 系工具组；渠道：stable；支持窗口：v1.0.0 以上可直接升级。'
$relLog = New-Artifact 'zdemo-log-2.1.0.zip' '2.1.0' @{ 'VERSION.txt' = '2.1.0'; 'docs\changelog.txt' = 'Log viewer 2.1.0: rate limit and live tail' } $baseUrl '新增实时日志跟随与速率限制；减少 30% 内存占用。' '维护人：Z 系工具组；渠道：stable；支持窗口：v2.0.0 以上可直接升级。'
$relCalc = New-Artifact 'zdemo-calc-1.0.0.zip' '1.0.0' @{ 'VERSION.txt' = '1.0.0' } $baseUrl '当前稳定版。' '维护人：Z 系工具组。'
$relNew = New-Artifact 'zdemo-tool-1.0.0.zip' '1.0.0' @{ 'VERSION.txt' = '1.0.0'; 'docs\readme.txt' = 'Brand new demo tool' } $baseUrl '全新安装的演示工具。' '维护人：Z 系工具组。'

$index = [ordered]@{
  schema = 1
  tools = @(
    [ordered]@{ id = 'z-demo-note'; name = 'Z-Demo Note'; summary = '演示用笔记工具，验证覆盖升级与回滚。'; homepage = 'https://example.invalid/z-demo-note'; channel = 'stable'; releases = @($relNote, [ordered]@{ version = '1.0.0'; date = '2026-12-01'; notes = '首个稳定版。'; maintenance = ''; artifacts = @() }) },
    [ordered]@{ id = 'z-demo-log'; name = 'Z-Demo Log'; summary = '演示用日志查看器，验证下载校验与失败拒绝。'; homepage = 'https://example.invalid/z-demo-log'; channel = 'stable'; releases = @($relLog) },
    [ordered]@{ id = 'z-demo-calc'; name = 'Z-Demo Calc'; summary = '演示用计算器，验证已是最新状态。'; homepage = 'https://example.invalid/z-demo-calc'; channel = 'stable'; releases = @($relCalc) },
    [ordered]@{ id = 'z-demo-tool'; name = 'Z-Demo Tool'; summary = '演示用未安装工具，验证全新安装。'; homepage = 'https://example.invalid/z-demo-tool'; channel = 'stable'; releases = @($relNew) }
  )
}
Set-Content -LiteralPath (Join-Path $www 'index.json') -Value ($index | ConvertTo-Json -Depth 12) -Encoding UTF8

# Bad-hash index: same schema, but z-demo-log 2.1.0 declares an all-zero hash.
$badIndex = $index | ConvertTo-Json -Depth 12 | ConvertFrom-Json
($badIndex.tools | Where-Object { $_.id -eq 'z-demo-log' }).releases[0].artifacts[0].sha256 = ('0' * 64)
Set-Content -LiteralPath (Join-Path $www 'index-badhash.json') -Value ($badIndex | ConvertTo-Json -Depth 12) -Encoding UTF8
$indexUrl = "$baseUrl/index.json"
$badUrl = "$baseUrl/index-badhash.json"

# Start local static HTTP server.
$pyOut = Join-Path $Root 'http_out.log'
$pyErr = Join-Path $Root 'http_err.log'
$http = Start-Process -FilePath $Python -ArgumentList @('-m', 'http.server', "$Port", '--bind', '127.0.0.1', '--directory', $www) -PassThru -WindowStyle Hidden -RedirectStandardOutput $pyOut -RedirectStandardError $pyErr
Set-Content -LiteralPath (Join-Path $Root 'http.pid') -Value $http.Id -Encoding ASCII
$ready = $false
for ($i = 0; $i -lt 40; $i++) {
  Start-Sleep -Milliseconds 250
  try {
    $r = Invoke-WebRequest -UseBasicParsing -Uri $indexUrl -TimeoutSec 2
    if ($r.StatusCode -eq 200) { $ready = $true; break }
  } catch { }
}
Check 'local HTTP index reachable' $ready
if (-not $ready) {
  Get-Content $pyErr -ErrorAction SilentlyContinue | Write-Host
  throw 'HTTP server did not start'
}

try {
  # CLI built-in selftest.
  $r = Invoke-Cli @('selftest')
  Check 'CLI selftest exits 0' ($r.Code -eq 0)
  Check 'CLI selftest has 17 PASS lines' ((($r.Text -split "`n") | Where-Object { $_ -match '^\[PASS\]' }).Count -ge 17)

  # list before check: shows local registry only.
  $r = Invoke-Cli @('list', "--data-dir=$data", '--json')
  $j = $r.Text | ConvertFrom-Json
  Check 'CLI list --json ok before remote check' ($r.Code -eq 0 -and $j.ok -and $j.data.count -eq 3)

  # check: 3 installed, 2 updates available, 4 catalog tools.
  $r = Invoke-Cli @('check', "--data-dir=$data", "--index=$indexUrl", '--json')
  $j = $r.Text | ConvertFrom-Json
  $note = $j.data.tools | Where-Object { $_.id -eq 'z-demo-note' }
  $log = $j.data.tools | Where-Object { $_.id -eq 'z-demo-log' }
  $calc = $j.data.tools | Where-Object { $_.id -eq 'z-demo-calc' }
  $new = $j.data.tools | Where-Object { $_.id -eq 'z-demo-tool' }
  Check 'CLI check returns 4 catalog tools' ($r.Code -eq 0 -and $j.ok -and $j.data.count -eq 4)
  Check 'z-demo-note marked update available 1.0.0 -> 1.2.0' ($note.has_update -and $note.latest_version -eq '1.2.0')
  Check 'z-demo-log marked update available 2.0.0 -> 2.1.0' ($log.has_update -and $log.latest_version -eq '2.1.0')
  Check 'z-demo-calc up to date' ($calc.has_update -eq $false -and $calc.state -eq '已是最新')
  Check 'z-demo-tool not installed' ($new.installed -eq $false -and $new.state -eq '未安装')
  Check 'settings.json last_check and last_source persisted' ((Test-Path (Join-Path $data 'settings.json')) -and ((Get-Content (Join-Path $data 'settings.json') -Raw -Encoding UTF8 | ConvertFrom-Json).last_source -eq $indexUrl))

  # apply update to z-demo-note.
  $r = Invoke-Cli @('update', 'z-demo-note', "--data-dir=$data", "--index=$indexUrl", '--json')
  $j = $r.Text | ConvertFrom-Json
  Check 'update z-demo-note succeeds' ($r.Code -eq 0 -and $j.ok)
  Check 'z-demo-note files replaced with 1.2.0' ((Get-Content (Join-Path $tools 'z-demo-note\VERSION.txt') -Raw).Trim() -eq '1.2.0')
  Check 'z-demo-note new file exists and old-only content gone' ((Test-Path (Join-Path $tools 'z-demo-note\docs\new-feature.txt')) -and ((Get-Content (Join-Path $tools 'z-demo-note\docs\guide.txt') -Raw) -match '1\.2\.0'))
  $reg = Get-Content (Join-Path $data 'installed.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  Check 'registry version updated to 1.2.0' ((($reg.tools | Where-Object { $_.id -eq 'z-demo-note' }).version) -eq '1.2.0')
  $backupNote = Get-ChildItem (Join-Path $data 'backup\z-demo-note') -Directory -ErrorAction SilentlyContinue | Select-Object -First 1
  Check 'backup created for previous 1.0.0' ($null -ne $backupNote -and (Test-Path (Join-Path $backupNote.FullName 'meta.json')) -and ((Get-Content (Join-Path $backupNote.FullName 'files\VERSION.txt') -Raw).Trim() -eq '1.0.0'))

  # bad hash must be rejected and leave files untouched.
  $r = Invoke-Cli @('update', 'z-demo-log', "--data-dir=$data", "--index=$badUrl", '--json')
  Check 'update with bad SHA-256 rejected' ($r.Code -ne 0)
  Check 'z-demo-log files stay at 2.0.0 after rejected update' ((Get-Content (Join-Path $tools 'z-demo-log\VERSION.txt') -Raw).Trim() -eq '2.0.0')
  $hist = (Get-Content (Join-Path $data 'history.jsonl') -Encoding UTF8 | ForEach-Object { $_ | ConvertFrom-Json })
  Check 'history records SHA-256 failure' (@($hist | Where-Object { $_.tool_id -eq 'z-demo-log' -and $_.status -eq 'failed' }).Count -eq 1)

  # real update for z-demo-log.
  $r = Invoke-Cli @('update', 'z-demo-log', "--data-dir=$data", "--index=$indexUrl", '--json')
  Check 'update z-demo-log succeeds' ($r.Code -eq 0 -and (Get-Content (Join-Path $tools 'z-demo-log\VERSION.txt') -Raw).Trim() -eq '2.1.0')

  # rollback z-demo-note to 1.0.0.
  $r = Invoke-Cli @('rollback', 'z-demo-note', "--data-dir=$data", '--json')
  $j = $r.Text | ConvertFrom-Json
  Check 'rollback z-demo-note succeeds' ($r.Code -eq 0 -and $j.ok)
  Check 'rollback restores 1.0.0 files' ((Get-Content (Join-Path $tools 'z-demo-note\VERSION.txt') -Raw).Trim() -eq '1.0.0')
  Check 'rollback removes new-only file' (-not (Test-Path (Join-Path $tools 'z-demo-note\docs\new-feature.txt')))
  Check 'rollback removes consumed backup' (@(Get-ChildItem (Join-Path $data 'backup\z-demo-note') -Directory -ErrorAction SilentlyContinue).Count -eq 0)
  $reg = Get-Content (Join-Path $data 'installed.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  Check 'registry version rolled back to 1.0.0' ((($reg.tools | Where-Object { $_.id -eq 'z-demo-note' }).version) -eq '1.0.0')

  # update all: should re-upgrade note and install nothing else.
  $r = Invoke-Cli @('update', 'all', "--data-dir=$data", "--index=$indexUrl")
  Check 'update all exits 0' ($r.Code -eq 0)
  Check 'update all upgraded note back to 1.2.0' ((Get-Content (Join-Path $tools 'z-demo-note\VERSION.txt') -Raw).Trim() -eq '1.2.0')
  Check 'update all keeps log 2.1.0 and calc 1.0.0' (((Get-Content (Join-Path $tools 'z-demo-log\VERSION.txt') -Raw).Trim() -eq '2.1.0') -and ((Get-Content (Join-Path $tools 'z-demo-calc\VERSION.txt') -Raw).Trim() -eq '1.0.0'))

  # history --json.
  $r = Invoke-Cli @('history', "--data-dir=$data", '--json')
  $j = $r.Text | ConvertFrom-Json
  Check 'history contains 4 entries (update, failed, update, rollback, update all = 5)' ($r.Code -eq 0 -and $j.data.count -eq 5)

  # MCP stdio round-trip against the same suite.
  $lines = @(
    '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"e2e","version":"1"}}}',
    '{"jsonrpc":"2.0","method":"notifications/initialized"}',
    '{"jsonrpc":"2.0","id":2,"method":"tools/list"}',
    '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"updatecenter_status","arguments":{}}}',
    '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"updatecenter_list_tools","arguments":{}}}'
  )
  $mcpOut = $lines | & $mcp "--data-dir=$data" 2>&1
  $mcpLines = @($mcpOut | Where-Object { $_.ToString().Trim().StartsWith('{') })
  $toolsResp = $mcpLines[1] | ConvertFrom-Json
  $statusResp = $mcpLines[2] | ConvertFrom-Json
  $statusPayload = ($statusResp.result.content[0].text | ConvertFrom-Json)
  Check 'MCP stdio returns 4 responses + tool list' ($mcpLines.Count -eq 4 -and $toolsResp.result.tools.Count -ge 8)
  Check 'MCP status reports 3 installed and 0 pending updates' ($statusPayload.installed_count -eq 3 -and $statusPayload.updates_count -eq 0)

  $result = [ordered]@{ ok = ($script:Fails -eq 0); total = $script:Checks.Count; failed = $script:Fails; checks = $script:Checks }
  Set-Content -LiteralPath (Join-Path $Root 'e2e_result.json') -Value ($result | ConvertTo-Json -Depth 6) -Encoding UTF8
  Write-Host ("E2E RESULT: {0}/{1} passed, failed={2}" -f ($script:Checks.Count - $script:Fails), $script:Checks.Count, $script:Fails)
}
finally {
  if (-not $KeepServer) {
    Stop-Process -Id $http.Id -Force -ErrorAction SilentlyContinue
    Remove-Item (Join-Path $Root 'http.pid') -ErrorAction SilentlyContinue
  }
}
if ($script:Fails -gt 0) { exit 1 }
exit 0