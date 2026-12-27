# 套件捆绑安装说明

Z-UpdateCenter 可随 Z 系工具套件一起分发。推荐套件安装器按以下顺序执行：

1. 创建套件根目录，释放 `zupdatecenter.exe`（可选同时释放 `zupdate-cli.exe`、`zupdate-mcp.exe`）到套件根目录。
2. 把每个工具解压到 `tools\<工具id>\`。
3. 对每个已安装工具调用 `installer\register_tool.ps1`：

```powershell
.\installer\register_tool.ps1 -SuiteRoot <套件根目录> -Id z-snap -Name Z-Snap -Version 2.0.0
```

  脚本会在 `<套件根目录>\data\installed.json` 中新增或更新该工具的登记（相对安装目录默认 `tools\<工具id>`，可传 `-InstallDir` 覆盖）。

4. 可选：预先写入 `<套件根目录>\data\settings.json` 定制运行策略（`policy`: `manual` / `on_start` / `interval`，`interval_minutes`，`auto_apply`，`include_prerelease`，`timeout_seconds`，`index_urls`，`theme`）。
5. 套件首次启动时运行 `zupdatecenter.exe`：更新中心读取注册表与设置，按策略读取远程索引；若开启 `auto_apply` 会自动更新全部有新版的可管理工具。

注意：

- 注册表中的 `install_dir` 应为相对套件根目录的路径，整个套件目录可自由搬移。
- 不需要写入系统注册表或用户目录；所有状态都在 `<套件根目录>\data\`。
- 更新中心只替换工具目录中的文件，不执行安装器、不改系统环境。