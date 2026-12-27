# Builds a deterministic demo suite (portable layout) used for GUI screenshots
# and seeded smoke runs. All data is fictional.
param(
  [string]$SuiteRoot = ''
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if ($SuiteRoot -eq '') { $SuiteRoot = Join-Path $repo 'Temp\demo\portable' }
if (Test-Path $SuiteRoot) { Remove-Item -Recurse -Force $SuiteRoot }
$data = Join-Path $SuiteRoot 'data'
New-Item -ItemType Directory -Force -Path (Join-Path $data 'cache'), (Join-Path $data 'backup'), (Join-Path $SuiteRoot 'tools') | Out-Null

function Sha256-Text([string]$Text) {
  $sha = [System.Security.Cryptography.SHA256]::Create()
  try {
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
    return ([System.BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
  } finally { $sha.Dispose() }
}

function Rel([string]$Version, [string]$Notes, [string]$Maintenance, [string]$Repo, [int]$Size) {
  return [ordered]@{
    version = $Version
    date = '2026-12-27'
    notes = $Notes
    maintenance = $Maintenance
    artifacts = @([ordered]@{
      platform = 'windows-x64'
      kind = 'zip'
      file = "$Repo-$Version-win64.zip"
      url = "https://gitee.com/passbyyou888/$Repo/releases/download/v$Version/$Repo-$Version-win64.zip"
      mirrors = @("https://github.com/PassByYou888/$Repo/releases/download/v$Version/$Repo-$Version-win64.zip")
      sha256 = (Sha256-Text "$Repo@$Version")
      size = $Size
    })
  }
}

$maintStd = "维护人：Z 系工具组`n发布通道：stable`n支持窗口：当前大版本内可直接升级`n回滚策略：更新前自动备份到 data\backup，可在主界面一键回滚"

$tools = @(
  [ordered]@{ id='z-agentchat'; name='Z-AgentChat'; installed='3.4.2'; summary='Z 系多模型对话与智能体工作台。'; homepage='https://github.com/PassByYou888/z-agentchat'; releases=@(
      (Rel '3.4.5' "本次更新聚焦长对话体验与工具调用可观测性。`n`n• 新增多会话标签页，支持按项目分组`n• 新增 MCP 工具调用回放视图`n• 语音输入快捷键可在设置中自定义`n• 修复流式输出在超长对话中的卡顿" "维护人：Z 系工具组`n发布通道：stable`n支持窗口：v3.2.0 及以上可直接升级到 3.4.5`n回滚策略：更新前自动备份到 data\backup，可从主界面一键回滚" 'z-agentchat' 38412044),
      (Rel '3.4.2' "修复高 DPI 下工具栏图标模糊的问题。" $maintStd 'z-agentchat' 37990012)
    ) },
  [ordered]@{ id='z-snap'; name='Z-Snap'; installed='2.0.0'; summary='截图、标注、长图拼接与取色工具。'; homepage='https://github.com/PassByYou888/Z-Snap'; releases=@(
      (Rel '2.0.0' "当前为最新稳定版。`n`n• 长截图拼接改进了重复区域识别`n• 标注工具支持撤销与重做`n• 新增纯客户区截图模式" $maintStd 'Z-Snap' 15820144)
    ) },
  [ordered]@{ id='z-fontbuilder'; name='Z-FontBuilder'; installed='1.1.0'; summary='纯 Pascal 字体子集化与构建工具。'; homepage='https://github.com/PassByYou888/Z-FontBuilder'; releases=@(
      (Rel '1.2.0' "新增字形轮廓差异对比视图，并改进大批量字体构建速度。`n`n• 预览区支持网格与参考线`n• 修复 CFF2 导出时的字重映射错误`n• 批量构建默认启用四路并行子进程" $maintStd 'Z-FontBuilder' 32260009),
      (Rel '1.1.0' "改进字库索引与命令行参数校验。" $maintStd 'Z-FontBuilder' 31900112)
    ) },
  [ordered]@{ id='z-drawengine'; name='Z.DrawEngine'; installed='0.9.0'; summary='跨平台 2D / 3D 自绘渲染引擎。'; homepage='https://github.com/PassByYou888/ZDrawing'; releases=@(
      (Rel '1.0.0' "v1.0 正式版：统一 2D / 3D 渲染管线接口。`n`n• 新增 Vulkan 后端实验支持`n• 提升矢量路径抗锯齿质量`n• 提供离屏渲染与帧截取 API`n• 优化中文字体缓存命中率" "维护人：Z 系工具组`n发布通道：stable`n支持窗口：v0.8.0 及以上可直接升级到 1.0.0`n回滚策略：更新前自动备份到 data\backup，可从主界面一键回滚" 'ZDrawing' 21840033),
      (Rel '0.9.0' "新增 OpenGL 与 GDI 后端切换。" $maintStd 'ZDrawing' 20510088)
    ) },
  [ordered]@{ id='z-supergrid'; name='Z-SuperGrid'; installed='5.2.0'; summary='高性能表格与虚拟列表控件库。'; homepage='https://github.com/PassByYou888/Z-SuperGrid'; releases=@(
      (Rel '5.2.0' "维护版本：修复冻结行列在深色主题下的边框绘制，并优化十万行滚动性能。" $maintStd 'Z-SuperGrid' 432100)
    ) },
  [ordered]@{ id='z-superlisten'; name='Z-SuperListen'; installed='1.3.0'; summary='音频采集、播放与设备热插拔封装。'; homepage='https://github.com/PassByYou888/Z-SuperListen'; releases=@(
      (Rel '1.3.0' "稳定性更新：改进音频设备热插拔检测与异常重连。" $maintStd 'Z-SuperListen' 385200)
    ) },
  [ordered]@{ id='z-lexer'; name='Z-Lexer'; installed='2.4.1'; summary='通用词法分析器生成框架。'; homepage='https://github.com/PassByYou888/Z-Expr'; releases=@(
      (Rel '2.4.1' "词法分析器新增增量解析接口，降低大型脚本的首屏分析耗时。" $maintStd 'Z-Lexer' 214600)
    ) },
  [ordered]@{ id='z-local-notes'; name='Z-Local Notes'; installed='0.8.0'; summary='本地笔记工具（仅登记在本机）。'; homepage=''; localOnly=$true }
)

$catalog = @()
foreach ($t in $tools) {
  $relArr = @()
  if (-not $t.localOnly) { $relArr = $t.releases }
  else { $relArr = @() }
  $catalog += [ordered]@{ id=$t.id; name=$t.name; summary=$t.summary; homepage=$t.homepage; channel='stable'; releases=$relArr }
}
$catalog += [ordered]@{ id='z-fsnotify'; name='Z-FsNotify'; summary='跨平台文件系统变更通知库。'; homepage='https://github.com/PassByYou888/Z-FsNotify'; channel='stable'; releases=@((Rel '1.0.0' "首个公开稳定版：统一 Windows 与 Linux 目录监听接口。" $maintStd 'Z-FsNotify' 184320)) }
$catalog += [ordered]@{ id='z-http-mcp'; name='Z-HTTP-MCP'; summary='将本地工具暴露为 MCP 服务的轻量网关。'; homepage='https://github.com/PassByYou888/Z-HTTP-MCP'; channel='stable'; releases=@((Rel '1.0.0' "首个公开稳定版：支持自动发现本机已登记工具并提供统一 MCP 入口。" $maintStd 'Z-HTTP-MCP' 262144)) }

$index = [ordered]@{ schema = 1; tools = $catalog }
$indexJson = $index | ConvertTo-Json -Depth 12
Set-Content -LiteralPath (Join-Path $data 'cache\index-cache.json') -Value $indexJson -Encoding UTF8

$regTools = @()
foreach ($t in $tools) {
  $toolDir = Join-Path $SuiteRoot ('tools\' + $t.id)
  New-Item -ItemType Directory -Force -Path $toolDir | Out-Null
  Set-Content -LiteralPath (Join-Path $toolDir 'VERSION.txt') -Value $t.installed -Encoding UTF8
  $regTools += [ordered]@{ id=$t.id; name=$t.name; version=$t.installed; install_dir=('tools\' + $t.id); channel='stable'; suite='z-suite'; installed_at='2026-11-18T09:30:00'; last_updated='2026-12-10T14:20:00' }
}
$registry = [ordered]@{ schema = 1; updated = '2026-12-27T20:15:00'; tools = $regTools }
Set-Content -LiteralPath (Join-Path $data 'installed.json') -Value ($registry | ConvertTo-Json -Depth 8) -Encoding UTF8

$settings = [ordered]@{
  schema = 1
  theme = 'light'
  policy = 'on_start'
  interval_minutes = 360
  auto_apply = $false
  include_prerelease = $false
  timeout_seconds = 30
  index_urls = @(
    'https://gitee.com/passbyyou888/Z-UpdateCenter/raw/main/index/index.json',
    'https://raw.githubusercontent.com/PassByYou888/Z-UpdateCenter/main/index/index.json',
    'https://zpascal.net/download/pushed/z-updatecenter/index.json'
  )
  last_check = '2026-12-27T20:15:00'
  last_source = 'https://gitee.com/passbyyou888/Z-UpdateCenter/raw/main/index/index.json'
}
Set-Content -LiteralPath (Join-Path $data 'settings.json') -Value ($settings | ConvertTo-Json -Depth 6) -Encoding UTF8

# A small, truthful demo history (used by CLI/MCP demo only).
$h1 = '{"time":"2026-12-18T10:12:00","tool_id":"z-snap","action":"update","from_version":"1.9.0","to_version":"2.0.0","status":"ok","message":"更新 Z-Snap：1.9.0 → 2.0.0","sha256":"' + (Sha256-Text 'Z-Snap@2.0.0') + '"}'
Set-Content -LiteralPath (Join-Path $data 'history.jsonl') -Value ($h1 + "`n") -Encoding UTF8

Write-Host "Demo suite ready: $SuiteRoot (8 installed, 3 updates available, 2 not installed, 1 local-only)"
exit 0