# Generate dist/bundle.json for zpascal.net transparent push (zops push bundle).
param(
  [string]$RepoRoot = '',
  [string]$GithubRepo = 'https://github.com/PassByYou888/Z-UpdateCenter',
  [string]$GiteeRepo = 'https://gitee.com/passbyyou888/Z-UpdateCenter'
)
$ErrorActionPreference = 'Stop'
if ($RepoRoot -eq '') { $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }
$info = Get-Content -LiteralPath (Join-Path $RepoRoot 'dist\release-info.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$zipAbs = Join-Path $RepoRoot ("dist\" + $info.file)
if (-not (Test-Path -LiteralPath $zipAbs)) { throw 'Run tools/build_release.ps1 first.' }
$shotDir = Join-Path $RepoRoot 'docs\screenshots'
$bundle = [ordered]@{
  project = [ordered]@{
    id = 'z-updatecenter'
    title = 'Z-UpdateCenter · Z 系工具体系统一更新中心'
    title_en = 'Z-UpdateCenter — Unified Updater for the Z-Series Tool Family'
    summary = '随 Z 系工具套件捆绑的桌面更新中心：一份远程 JSON 索引统一管理 20~30 个独立版本工具，统一检查、SHA-256 校验下载、备份替换、一键回滚与历史留痕，并提供 CLI 与标准 MCP 服务。'
    summary_en = 'Unified updater bundled with Z-series tool suites: one remote JSON index manages 20-30 independently versioned tools with verified downloads, backup/replace, one-click rollback, history, CLI and MCP.'
    product = 'z-updatecenter'
    category = 'tools'
    categories = @('tools/desktop-apps', 'dev/tools', 'agents/mcp-tools')
    repo = $GithubRepo
    gitee = $GiteeRepo
    homepage = 'https://zpascal.net/project.html?id=z-updatecenter'
    tags = @('pascal', 'lazarus', 'fpc', 'updater', 'mcp', 'desktop', 'z-series')
    caps = @('z-updatecenter', 'unified-updater', 'mcp-stdio', 'rollback', 'sha256-verify')
    version = $info.version
    license = 'MIT'
    platform = 'Windows x64'
  }
  packages = @(
    [ordered]@{
      name = 'Windows x64 便携成品包（含 GUI / CLI / MCP 与文档）'
      desc = '解压即用：zupdatecenter.exe、zupdate-cli.exe、zupdate-mcp.exe、README 与 docs。'
      platform = 'Windows x64'
      version = $info.version
      size = $info.size
      sha256 = $info.sha256
      local_file = $zipAbs
      links = @(
        [ordered]@{ kind = 'github'; url = "$GithubRepo/releases/download/v$($info.version)/$($info.file)"; label_zh = 'GitHub 下载'; label_en = 'GitHub download' },
        [ordered]@{ kind = 'gitee'; url = "$GiteeRepo/releases/download/v$($info.version)/$($info.file)"; label_zh = 'Gitee 下载'; label_en = 'Gitee download' }
      )
    }
  )
  dependencies = @(
    [ordered]@{ name = 'Lazarus + FPC 3.2.2'; kind = 'runtime'; desc = '仅在从源码重新编译时需要；成品包已静态包含运行时。'; links = @('https://www.lazarus-ide.org/') },
    [ordered]@{ name = 'Windows 系统自带 WinHTTP'; kind = 'runtime'; desc = 'Windows 自带，无需额外安装。' }
  )
  images = @(
    [ordered]@{ file = (Join-Path $shotDir '01_main_light.png'); title = '浅色主界面：统一工具清单与详情'; title_en = 'Light main window: unified tool list and details' },
    [ordered]@{ file = (Join-Path $shotDir '02_main_dark.png'); title = '深色主界面：同一套件的夜间主题'; title_en = 'Dark main window: night theme' },
    [ordered]@{ file = (Join-Path $shotDir '03_settings_light.png'); title = '设置窗口：更新策略与数据源'; title_en = 'Settings dialog: update policy and sources' },
    [ordered]@{ file = (Join-Path $shotDir '04_empty_light.png'); title = '空状态：首次使用引导'; title_en = 'Empty state: first-run guidance' }
  )
  links = @(
    [ordered]@{ kind = 'site'; url = 'https://zpascal.net/project.html?id=z-updatecenter'; label_zh = 'zpascal.net 项目页'; label_en = 'Project page' },
    [ordered]@{ kind = 'github'; url = $GithubRepo; label_zh = 'GitHub 仓库'; label_en = 'GitHub repository' },
    [ordered]@{ kind = 'gitee'; url = $GiteeRepo; label_zh = 'Gitee 仓库'; label_en = 'Gitee repository' },
    [ordered]@{ kind = 'index'; url = 'https://raw.githubusercontent.com/PassByYou888/Z-UpdateCenter/main/index/index.json'; label_zh = '更新索引（GitHub 镜像）'; label_en = 'Update index (GitHub mirror)' }
  )
}
$outFile = Join-Path $RepoRoot 'dist\bundle.json'
Set-Content -LiteralPath $outFile -Value ($bundle | ConvertTo-Json -Depth 12) -Encoding UTF8
Write-Host "Bundle written: dist/bundle.json (package $($info.file), $($info.size) bytes)"