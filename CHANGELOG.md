# 变更记录 / Changelog

本文件记录 Z-UpdateCenter 各版本的用户可感知变化、验证结果与已知边界。格式遵循 Keep a Changelog 风格，版本号遵循 SemVer。

## v1.0.0 — 2026-12-27

### 新增

- 首个公开版本：Z 系工具体系统一更新中心，面向 20~30 个独立版本工具的统一检查、统一更新、统一回滚与统一留痕。
- 标题栏式主界面（1240×780，最小 1220×700）：四张统计卡（已安装工具 / 可用更新 / 更新策略 / 上次检查）、左侧 4 列工具清单（工具 / 当前版本 / 最新版本 / 状态）、右侧详情面板（简介、最新版本说明、维护记录、更新选中 / 回滚 / 打开安装目录）、顶部设置 / 全部更新 / 检查更新 / 主题按钮、底部进度条与状态栏。
- 设置窗口（820×680）：运行方式（仅手动检查 / 启动时检查 / 定时检查）、定时间隔、自动下载并安装、接收预览版、远程更新源多行编辑、网络超时、界面主题、数据目录说明、恢复默认 / 取消 / 保存并应用。
- 浅色与深色两套高对比主题，主界面与设置窗口共享同一套调色板。
- 更新内核：多源索引回退与本地缓存、SemVer 风格版本比较、预发布版本过滤、ZIP 平台制品挑选、镜像下载回退、大小与 SHA-256 双重校验、ZIP 安全解压（禁止路径穿越）、更新前备份、原子替换与失败回滚、注册表与历史追加写入。
- 首次安装：索引中存在但本机未安装的工具可直接安装到 `tools\<工具id>\`。
- 回滚：从最近一次备份恢复旧版本文件并写回注册表与历史，成功后消费该备份。
- 命令行 `zupdate-cli.exe`：`list` / `check` / `update <id|all>` / `rollback <id>` / `history` / `selftest`，支持 `--json`、`--data-dir`、`--index`、`--limit`。`update` 执行前强制刷新远程索引。
- MCP stdio 服务 `zupdate-mcp.exe`：`initialize` / `ping` / `tools/list` / `tools/call` / `resources/list` / `prompts/list`，提供 8 个更新中心工具；支持 Z-AgentHub 与任意标准 MCP 客户端。
- 随套件捆绑能力：便携数据目录、`installer/register_tool.ps1` 注册辅助脚本、索引维护脚本 `tools/publish_entry.ps1` / `tools/build_index.ps1` / `tools/verify_index.ps1`、发行脚本 `tools/build_release.ps1` / `tools/build_bundle.ps1`。
- 文档与证据：中英文 README、`docs/PRODUCT.md`、`docs/DESIGN.md`、`docs/UI_DESIGN.md`、`docs/ARCHITECTURE.md`、`docs/MCP_API.md`、`docs/verification.md`、`docs/RELEASE_FLOW.md`、`PLATFORM_COMPATIBILITY.md`、`llms.txt`，以及 4 张真实客户区截图（浅色主界面、深色主界面、设置窗口、空状态）。

### 验证

- `zupdate-cli.exe selftest`：17 项内置自检全部通过。
- `tests/e2e_local.ps1`：本地 HTTP 端到端 30/30 通过（检查更新、覆盖升级、坏 SHA-256 拒绝、更新后回滚、全部更新、历史条数、MCP stdio 往返）。
- GUI `--smoke`：空数据 12 项、演示套件 14 项检查全部通过（10 个索引工具、8 个已安装、3 个可用更新）。
- 真实更新源索引初始条目：Z-Snap v2.0.0、Z-FontBuilder v1.1.0 与 Z-UpdateCenter v1.0.0；全部下载地址与 SHA-256 现场核实。

### 已知边界

- v1.0.0 只支持 Windows x64 的 ZIP 制品更新；不支持 EXE 安装器静默升级与增量补丁。
- 更新过程中不启动外部子进程（解压与替换均在进程内完成）；符合同步更新器不引入子进程操控的边界。后续若增加安装器自动运行或崩溃自恢复守护，将按 Z 系主进程带子进程工艺使用 zShell + LingoFuse 并补做端到端验收。
- 索引解析、下载与安装的完整流程在 Windows x64 上验证；非 Windows 平台仅保留单元层编译边界说明（WinHTTP 网络层在非 Windows 返回明确错误）。
- 本轮未执行真实生产远端索引的在线自动升级（Z-Snap / Z-FontBuilder / Z-UpdateCenter 的下载地址与哈希已用 HTTP HEAD 与本地/下载文件校验核实；在线检查由更新中心用户端触发）。
- Gitee Release 附件上传受平台接口限制时，索引镜像优先使用 Gitee 原始索引 JSON 与 GitHub 制品地址，保证默认三个更新源可用。