# Z-UpdateCenter · Z 系工具体系统一更新中心

**把 20~30 个各自成派的 Z 系工具，收拢成一个可统一检查、统一更新、统一回滚、统一留痕的更新中心。**

Z-UpdateCenter 是随 Z 系工具套件捆绑安装的桌面更新管理器：它用一份远程 JSON 更新索引描述整个工具家族，每个工具维护自己的版本号、发布说明、维护记录与平台包；用户只需打开一个窗口（或交给命令行 / MCP），就能看到哪些工具已是最新、哪些需要更新，并一键完成下载、SHA-256 校验、备份、替换安装与失败回滚。

> 许可证：MIT · 版本：v1.0.0 · 平台：Windows x64（LCL 界面，Lazarus + FPC 3.2.2）

## 它解决什么问题

- 工具体系多、各自版本独立：20~30 个工具各有版本、维护记录和发布节奏，逐一手动下载更新既慢又容易漏。
- 升级怕破坏现有环境：更新前自动备份旧版本到 `data\backup`，替换失败或升级不满意可以一键回滚。
- 来源与完整性不可信：每个包在安装前必须通过文件大小与 SHA-256 双重校验，坏包直接拒绝并写入失败历史。
- 无人值守也能工作：支持「启动时检查」「定时间隔检查」「仅手动检查」三种策略，可配合「发现更新后自动安装」用于随套件捆绑的更新中心。
- 能被智能体调度：同时提供标准 MCP（stdio）服务，支持 Z-AgentHub 或任意标准 MCP 客户端查询状态、检查更新、执行更新与回滚。

## 核心能力

- **统一清单**：左栏列出全部已安装与索引中的工具，显示当前版本、最新版本与状态（发现更新 / 已是最新 / 未安装 / 仅本地登记）。
- **详情面板**：展示所选工具的简介、更新说明、维护记录、发布包大小与 SHA-256 校验信息。
- **双向更新**：支持已安装工具的覆盖升级、旧版回滚，也支持索引中尚未安装工具的全新安装。
- **安全更新管线**：下载（支持镜像回退）→ 大小与 SHA-256 校验 → ZIP 解压与路径穿越防护 → 旧版备份 → 原子替换与失败回滚 → 更新注册表与历史。
- **策略设置**：运行方式、定时间隔、自动安装、是否接收预览版、多更新源、网络超时、主题与数据目录说明。
- **浅色 / 深色主题**：两套高对比调色板，主界面与设置窗口一致。
- **三套入口**：桌面 GUI（`zupdatecenter.exe`）、命令行（`zupdate-cli.exe`）、MCP stdio 服务（`zupdate-mcp.exe`）。
- **便携数据布局**：默认全部数据存放在程序目录下的 `data\`，不写系统盘符路径与注册表。

## 快速开始

1. 下载 Release 中的 `Z-UpdateCenter-1.0.0-win64.zip` 并解压到套件目录，例如与工具包同级；也可以把它交给套件安装器随工具一起释放。
2. 双击 `zupdatecenter.exe`。首次启动时程序会在自身目录创建 `data\` 数据目录，并按默认策略「启动时检查」读取远程索引。
3. 在左栏选择工具查看详情，点击「检查更新」立即刷新；点击「更新选中」「全部更新」执行更新；需要回退时选中工具点击「回滚」。
4. 点击「设置」配置运行方式、定时间隔、是否自动安装、预览版开关、更新源与主题。

### 随套件捆绑时的推荐布局

- 套件根目录下放置 `zupdatecenter.exe`（以及可选的 CLI / MCP 程序）。
- 各工具由套件安装器安装到套件根目录的 `tools\<工具id>\`，并在 `data\installed.json` 登记工具 id、名称、版本与相对安装目录；本仓库的 `installer/register_tool.ps1` 可供安装器调用。
- 套件安装完成后首次运行更新中心，即按 `data\settings.json` 的策略持续检查与更新整个工具包。

### 数据目录布局

- `data\installed.json`：已安装工具注册表（id、名称、版本、相对安装目录、渠道、套件、安装/更新时间）。
- `data\settings.json`：更新策略、主题、定时间隔、自动安装、预览版开关、超时与更新源列表。
- `data\history.jsonl`：追加写入的更新 / 安装 / 回滚历史，每条含时间、工具、动作、版本变化、状态、说明与 SHA-256。
- `data\cache\index-cache.json`：最近一次成功获取并解析的更新索引缓存，离线时用于展示。
- `data\cache\staging\`：解压暂存区；`data\backup\<工具id>\<时间_版本>\`：更新前备份与元数据。
- `tools\<工具id>\`：工具实际安装目录（可被 `installed.json` 的相对路径覆盖）。

可通过命令行参数 `--data-dir=<目录>` 或环境变量 `ZUPDATE_DATA_DIR` 覆盖数据目录（用于测试、演示或自定义套件布局）。

## 运行方式

### GUI

`zupdatecenter.exe` 支持以下自动化与演示参数：

- `--data-dir=<目录>` 指定数据目录；`--index=<索引URL>` 指定本次使用的更新索引（不写入设置）。
- `--theme=dark|light` 覆盖主题；`--select=<工具id>` 启动后选中指定工具。
- `--open-settings` 启动后打开设置窗口；`--no-auto-check` 禁用启动策略检查（仅展示本地缓存）。
- `--auto-close-ms=<毫秒>` 自动关闭；`--smoke` / `--smoke-out=<文件>` 运行界面冒烟并输出 JSON 结果。

### 命令行

```text
zupdate-cli list                         列出工具与版本状态
zupdate-cli check                        联网检查更新
zupdate-cli update <工具id|all>          先刷新索引，再下载校验并安装更新
zupdate-cli rollback <工具id>            回滚到上一次更新前的备份
zupdate-cli history [--limit=N]          查看更新历史
zupdate-cli selftest                     运行内置自检
```

全局选项：`--data-dir=<目录>`、`--index=<索引URL>`、`--json`。`update` 每次执行前都会重新获取索引，确保使用最新远程状态与本次 `--index` 指定的来源。

### MCP 服务

`zupdate-mcp.exe --data-dir=<目录> [--index=<索引URL>]` 以换行分隔的 JSON-RPC 2.0 通过标准输入输出提供 8 个工具：`updatecenter_status`、`updatecenter_list_tools`、`updatecenter_check`、`updatecenter_update_tool`、`updatecenter_update_all`、`updatecenter_rollback_tool`、`updatecenter_get_history`、`updatecenter_set_policy`。详见 [`docs/MCP_API.md`](docs/MCP_API.md)。

## 远程更新索引协议（schema 1）

更新中心从 `settings.json` 的 `index_urls` 按顺序尝试获取索引，第一个成功解析的源生效并写入本地缓存。索引示例：

```json
{
  "schema": 1,
  "tools": [
    {
      "id": "z-snap",
      "name": "Z-Snap",
      "summary": "截图、标注与长图拼接工具。",
      "homepage": "https://github.com/PassByYou888/Z-Snap",
      "channel": "stable",
      "releases": [
        {
          "version": "2.0.0",
          "date": "2026-12-20",
          "notes": "本次更新内容……",
          "maintenance": "维护人、发布通道、支持窗口、回滚策略……",
          "artifacts": [
            {
              "platform": "windows-x64",
              "kind": "zip",
              "file": "ZSnap-2.0.0-win64-portable.zip",
              "url": "https://github.com/PassByYou888/Z-Snap/releases/download/v2.0.0/ZSnap-2.0.0-win64-portable.zip",
              "mirrors": ["https://gitee.com/passbyyou888/Z-Snap/releases/download/v2.0.0/ZSnap-2.0.0-win64-portable.zip"],
              "sha256": "64 位小写十六进制 SHA-256",
              "size": 24084337
            }
          ]
        }
      ]
    }
  ]
}
```

约定：

- 只接受 `kind = "zip"` 且平台为 `windows-x64` / `windows` / `win64` / `any` 的制品；`url` 必须非空，`sha256` 必须为 64 位十六进制，`size` 为字节数。
- 同一工具可有多个 release；引擎在未开启预览版时跳过 `-alpha` / `-beta` / `-rc` 等预发布版本，选择版本号最高且带可用 ZIP 的 release。
- 发布包 ZIP 可以带单一顶层目录（引擎会自动拍平），也可以直接以文件为根；禁止绝对路径与 `..` 路径穿越。
- 发布新版本时，只需往工具条目追加 release 并把 `index/index.json` 推送到 Gitee / GitHub / zpascal.net 三个镜像之一即可，无需改动更新中心程序。

本仓库自带三个索引工具脚本：`tools/publish_entry.ps1`（登记或更新一个工具版本片段）、`tools/build_index.ps1`（合并片段生成 `index/index.json`）、`tools/verify_index.ps1`（逐条核对下载地址可达性）。

## 默认更新源

- `https://gitee.com/passbyyou888/Z-UpdateCenter/raw/main/index/index.json`
- `https://raw.githubusercontent.com/PassByYou888/Z-UpdateCenter/main/index/index.json`
- `https://zpascal.net/download/pushed/z-updatecenter/index.json`

## 构建

前置：Windows x64、Lazarus（含 LCL）与 FPC 3.2.2、PascalMake（`pmmake`）。

```powershell
pmmake pmmake.pms --dry-run
pmmake pmmake.pms --build --mode=Release --rebuild
```

产物位于 `bin\`：`zupdatecenter.exe`（LCL GUI）、`zupdate-cli.exe`（控制台）、`zupdate-mcp.exe`（MCP stdio）。也可以直接 `lazbuild app\zupdatecenter.lpi`、`lazbuild app\zupdate-cli.lpi`、`lazbuild app\zupdate-mcp.lpi`。

界面工程全部以 `src\Z.UpdateCenter.MainForm.lfm` / `src\Z.UpdateCenter.SettingsForm.lfm` 与对应 `.pas` 成对实现，`.pas` 只保留事件、业务与数据绑定。

## 验证

- `bin\zupdate-cli.exe selftest`：17 项内置自检（SHA-256 标准向量、版本比较、设置/注册表/历史读写、目录拷贝删除、文件哈希）。
- `tests\e2e_local.ps1`：本地 HTTP 端到端 30 项检查，覆盖检查更新、覆盖升级、坏 SHA-256 拒绝、回滚、全部更新、历史、MCP stdio 往返。
- `scripts\capture_screenshots.ps1`：用演示套件真实启动 GUI，截取纯客户区浅色/深色/设置/空状态四张截图。
- GUI `--smoke`：验证窗体创建、表格表头、详情绑定、主题切换、设置控件绑定等。
- 详细结果与未覆盖边界见 [`docs/verification.md`](docs/verification.md)。

## 项目依赖关系

- 运行时：无第三方运行库；仅使用 Windows 系统自带的 WinHTTP 与 LCL 运行时。
- 编译期：Lazarus + FPC 3.2.2（LCL、LazUtils、FCL、FCL-JSON、Zipper 均为 Lazarus / FPC 发行版自带）。
- 构建入口：PascalMake（`pmmake.pms`）。
- 远程更新源：Gitee / GitHub / zpascal.net 上的本仓库 `index/index.json`。

## Token 与代码统计

- 源码与界面设计文件：18 个（13 个业务单元 + 2 个 `.lfm` 界面设计文件 + 3 个程序入口 `.lpr`），合计约 6,300 行（含中文注释与界面资源定义）。
- 界面设计文件：2 个真实 `.lfm`（主窗体、设置窗体），无纯代码拼装整页控件。
- 文档与脚本：`README.md`、`README_en.md`、`docs/` 下产品/设计/界面/架构/MCP/验证/发布流程文档，`tools/` 与 `tests/` 脚本。
- AI 重生成成本估算：按上述代码规模，约需 6~8 万 token 的生成预算；本仓库不包含任何模型权重或第三方二进制依赖。

## 相关链接

- GitHub：<https://github.com/PassByYou888/Z-UpdateCenter>
- Gitee：<https://gitee.com/passbyyou888/Z-UpdateCenter>
- zpascal.net 项目页：<https://zpascal.net/project.html?id=z-updatecenter>
- 更新流程规范：Z 系知识库核心流程页《Z 系工具统一更新系统运作流程》

## 依赖与许可

- 许可证：MIT（见 [`LICENSE`](LICENSE)）。
- 文档：中文 [`README.md`](README.md) / English [`README_en.md`](README_en.md)。
- 版本记录：[`CHANGELOG.md`](CHANGELOG.md)；平台与边界：[`PLATFORM_COMPATIBILITY.md`](PLATFORM_COMPATIBILITY.md)；智能体摘要：[`llms.txt`](llms.txt)。

## 全部截图（Demo 图库）

- 浅色主界面：`docs/screenshots/01_main_light.png`
- 深色主界面：`docs/screenshots/02_main_dark.png`
- 更新策略与数据源设置：`docs/screenshots/03_settings_light.png`
- 空状态：`docs/screenshots/04_empty_light.png`

![主界面浅色](docs/screenshots/01_main_light.png)

![主界面深色](docs/screenshots/02_main_dark.png)

![设置窗口](docs/screenshots/03_settings_light.png)

![空状态](docs/screenshots/04_empty_light.png)