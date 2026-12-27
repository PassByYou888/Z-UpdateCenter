# 验证记录 · Z-UpdateCenter v1.0.0

验证日期：2026-12-27。以下结果全部来自本机真实执行，不含 mock 或只看配置成功。

## 1. 构建

- 工具链：Lazarus + FPC 3.2.2，`pmmake.pms` 定义 CLI / MCP / GUI 三个工程。
- 全量构建：`pmmake pmmake.pms --build --mode=Release --rebuild` 通过；期间使用 `lazbuild app\zupdatecenter.lpi`、`lazbuild app\zupdate-cli.lpi`、`lazbuild app\zupdate-mcp.lpi` 逐个排错直至 0 Error。
- 产物：`bin\zupdatecenter.exe`（LCL GUI）、`bin\zupdate-cli.exe`、`bin\zupdate-mcp.exe`。

## 2. CLI 内置自检

命令：`zupdate-cli.exe selftest`。结果：17 项全部 `[PASS]`，覆盖：

- SHA-256 标准向量（空串、`abc` 等）与文件哈希一致性。
- 语义化版本比较（主/次/修订号、`v` 前缀、预发布后缀）。
- 设置、注册表、历史 JSON 读写往返。
- 目录树复制与删除、路径拼接与安全文件名。

## 3. 本地 HTTP 端到端（30/30 通过）

脚本：`tests\e2e_local.ps1`；索引与 ZIP 包由本地静态 HTTP 服务提供，套件含 3 个已安装旧版本工具（z-demo-note 1.0.0、z-demo-log 2.0.0、z-demo-calc 1.0.0）与 1 个索引未安装工具（z-demo-tool 1.0.0）。实际输出摘要：

```text
[PASS] local HTTP index reachable
[PASS] CLI selftest exits 0
[PASS] CLI selftest has 17 PASS lines
[PASS] CLI list --json ok before remote check
[PASS] CLI check returns 4 catalog tools
[PASS] z-demo-note marked update available 1.0.0 -> 1.2.0
[PASS] z-demo-log marked update available 2.0.0 -> 2.1.0
[PASS] z-demo-calc up to date
[PASS] z-demo-tool not installed
[PASS] settings.json last_check and last_source persisted
[PASS] update z-demo-note succeeds
[PASS] z-demo-note files replaced with 1.2.0
[PASS] z-demo-note new file exists and old-only content gone
[PASS] registry version updated to 1.2.0
[PASS] backup created for previous 1.0.0
[PASS] update with bad SHA-256 rejected
[PASS] z-demo-log files stay at 2.0.0 after rejected update
[PASS] history records SHA-256 failure
[PASS] update z-demo-log succeeds
[PASS] rollback z-demo-note succeeds
[PASS] rollback restores 1.0.0 files
[PASS] rollback removes new-only file
[PASS] rollback consumes previous backup
[PASS] registry version rolled back to 1.0.0
[PASS] update all exits 0
[PASS] update all upgraded note back to 1.2.0
[PASS] update all keeps log 2.1.0 and calc 1.0.0
[PASS] history contains 5 entries (update, failed, update, rollback, update all)
[PASS] MCP stdio returns 4 responses + tool list
[PASS] MCP status reports 3 installed and 0 pending updates
E2E RESULT: 30/30 passed, failed=0
```

该测试还暴露并修复了两个真实缺陷：

- CLI `EmitResult` 对 JSON 子对象重复释放导致退出码异常（已改为由 JSON 对象树统一持有）。
- CLI `update` 曾优先复用本地缓存索引而忽略本次 `--index` 与远程最新状态；已改为执行前强制刷新远程索引，并由坏哈希用例验证。

## 4. MCP stdio 冒烟

直接通过管道向 `zupdate-mcp.exe --data-dir=<临时目录>` 发送 `initialize`、`notifications/initialized`、`tools/list`、`tools/call(updatecenter_status)`、`tools/call(updatecenter_list_tools)`：返回 `serverInfo.name=z-updatecenter`、版本 `1.0.0`，`tools/list` 返回 8 个工具，`status` 与 `list_tools` 均返回合法 JSON。退出码 0。

## 5. Z-AgentHub 真实 MCP 客户端端到端（8/8 通过）

脚本：`tests\mcp_agenthub_e2e.py`，通过环境变量 `Z_AGENTHUB_SRC` 指向 Z-AgentHub 源码目录，使用其真实 `StdioMCPClient`（`src/hub_mcp.py`）拉起 `zupdate-mcp.exe`，本地 HTTP 提供演示套件索引。输出：

```text
[PASS] initialize returns serverInfo
[PASS] tools/list exposes 8 updatecenter tools
[PASS] status before check uses cached index (8 installed / 3 updates)
[PASS] updatecenter_check via Z-AgentHub succeeds with 10 catalog tools
[PASS] list_tools shows z-agentchat update 3.4.2 -> 3.4.5
[PASS] get_history returns demo history
[PASS] set_policy updates settings
[PASS] status reflects manual policy and interval 120
Z-AGENTHUB MCP E2E: PASS
```

## 6. GUI `--smoke`

- 空数据目录（`--snapshot` 暗色主题）：12 项检查全部通过，`views=0`、`installed=0`、`theme=dark`、空状态详情正确。
- 演示套件（浅色主题、选中 `z-agentchat`）：14 项检查全部通过，`views=10`、`updates=3`、`installed=8`、`theme=light`、`selected=z-agentchat`、`detail_title=Z-AgentChat`；验证主窗体创建、4 列表头、统计标签、详情名称/说明/状态彩色行、主题切换与恢复、设置窗口 4 项控件绑定。

## 7. 截图与视觉复检

- 脚本：`scripts\capture_screenshots.ps1` → `scripts\capture_window.ps1`（Win32 PrintWindow 截取单窗口客户区；裁剪到客户区坐标，不含标题栏/桌面/任务栏/托盘/其他窗口/鼠标指针）。
- 产物：`docs\screenshots\01_main_light.png`（1240×780）、`02_main_dark.png`（1240×780）、`03_settings_light.png`（820×680）、`04_empty_light.png`（1240×780）。
- 逐张读取复检：浅色与深色主题下文字清晰、无截断遮挡；设置窗体控件对齐；空状态引导完整；全部截图无豆包 / Doubao 信息、无盘符、无用户名、无机器名、无 Token。

## 8. 索引与发布包核实

- Z-Snap v2.0.0：GitHub 与 Gitee Release 下载地址 HTTP HEAD 均 200，长度 24,084,337；SHA-256 由本地发布包计算并与索引写入值一致。
- Z-FontBuilder v1.1.0：GitHub 与 Gitee Release 下载地址 HTTP HEAD 均 200，长度 32,260,009；Gitee 包下载后计算 SHA-256 写入索引。
- Z-UpdateCenter v1.0.0：本仓库 Release 制品，索引中的 SHA-256 与大小来自 `tools/build_release.ps1` 实时计算。
- `tools/verify_index.ps1` 在发布前核对 `index/index.json` 中每个制品地址可达。

## 9. 未覆盖边界

- 未做真实生产远端索引在线升级演示（索引条目工件大小较大，且在线升级会修改演示套件）；下载校验链路已由本地 HTTP 端到端覆盖，远端地址与哈希已单独核实。
- 未做数十工具并发下载压力测试。
- 未验证 Windows 之外的运行平台与高 DPI（>100%）多显示器缩放布局。
- 未实现代码签名验证与安装器 EXE 静默升级。