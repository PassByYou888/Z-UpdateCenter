# 架构设计 · Z-UpdateCenter

## 总览

Z-UpdateCenter v1.0.0 是单进程桌面工具 + 两个同内核控制台入口（CLI、MCP stdio）。更新过程不启动任何子进程：网络下载使用 Windows WinHTTP，ZIP 解压使用 FPC `zipper`，目录备份与替换使用文件系统 API，因此不触发 Z 系「主进程带子进程」的多进程集成契约；若未来增加安装器自动运行、异常退出守护或独立解压子进程，必须改用 zShell + LingoFuse 并按对应知识库工艺验收。

```mermaid
flowchart TD
  GUI["zupdatecenter.exe (LCL GUI)"] --> ENGINE[TUpdateEngine 更新内核]
  CLI["zupdate-cli.exe"] --> ENGINE
  MCP["zupdate-mcp.exe (stdio JSON-RPC)"] --> ENGINE
  ENGINE --> STORAGE[Storage: settings.json / installed.json / history.jsonl]
  ENGINE --> NET[Net: WinHTTP GET 与同流式下载]
  ENGINE --> PKG[Package: 解压 / 备份 / 替换 / 回滚]
  ENGINE --> VER[Version 语义化版本比较]
  ENGINE --> SHA[SHA256 纯 Pascal 实现]
  NET --> MIRRORS[远程索引与包镜像 Gitee / GitHub / zpascal.net]
  PKG --> DISK[data/backup, data/cache/staging, tools/<id>]
```

## 源码分层

- `src/Z.UpdateCenter.Types.pas`：数据模型（制品、发布、索引工具、已安装工具、历史、检查结果、设置）与默认设置、状态到中文文案、文件大小格式化、安全文件名。
- `src/Z.UpdateCenter.Version.pas`：语义化版本解析与比较（支持 `v` 前缀、数字段、预发布后缀）。
- `src/Z.UpdateCenter.SHA256.pas`：纯 Pascal SHA-256（字符串、缓冲、流、文件）。
- `src/Z.UpdateCenter.JsonUtil.pas`：基于 `fpjson` 的字段读取与格式化辅助。
- `src/Z.UpdateCenter.Storage.pas`：数据目录解析（`--data-dir` / `ZUPDATE_DATA_DIR` / exe 目录下 `data`）、settings / registry / history 读写、安装目录相对化。
- `src/Z.UpdateCenter.Net.pas`：WinHTTP 封装（URL 解析、重定向、超时、GET 文本、流式下载与进度回调）。
- `src/Z.UpdateCenter.Package.pas`：目录树复制/删除、ZIP 安全解压、备份创建、原子替换与失败回滚、备份查找与恢复。
- `src/Z.UpdateCenter.Engine.pas`：更新编排核心（索引获取与缓存、视图构建、检查、下载校验、应用更新、全部更新、回滚、历史）。
- `src/Z.UpdateCenter.Theme.pas`：浅色/深色调色板与控件样式应用。
- `src/Z.UpdateCenter.AppOptions.pas`：GUI 自动化参数解析。
- `src/Z.UpdateCenter.MainForm.pas` + `.lfm`：主窗体事件、绑定与展示逻辑。
- `src/Z.UpdateCenter.SettingsForm.pas` + `.lfm`：设置窗体与输入校验。
- `src/Z.UpdateCenter.Mcp.pas`：MCP stdio 服务实现（JSON-RPC 2.0 换行分帧）。
- `app/zupdate-cli.lpr`、`app/zupdate-mcp.lpr`、`app/zupdatecenter.lpr`：三个程序入口。

## 数据流

```mermaid
sequenceDiagram
  participant U as 用户 / 智能体
  participant E as TUpdateEngine
  participant N as WinHTTP 网络层
  participant P as Package 包处理
  participant S as Storage 本地数据
  U->>E: CheckForUpdates
  E->>N: 按序 GET 更新源索引
  N-->>E: index.json 文本
  E->>E: ParseIndex + 版本比较 + 构建视图
  E->>S: 写 index-cache.json / 更新 settings.last_check
  E-->>U: 工具状态列表（已安装 / 可更新 / 未安装）
  U->>E: ApplyUpdate(toolId)
  E->>N: 下载主地址（失败依次尝试 mirrors）
  E->>E: 校验大小与 SHA-256（不符则删除并失败）
  E->>P: ExtractZipToDir(staging)
  P->>S: 备份旧目录到 data/backup
  P->>P: 暂存新目录 .new 与旧目录 .old 原子替换（失败回滚）
  E->>S: 更新 installed.json 并追加 history.jsonl
  E-->>U: 完成消息（旧版本 → 新版本）
```

## 关键设计决策

- **数据与安装分离**：`data\` 保存注册表、设置、缓存与备份；工具本体在 `tools\<id>\`。注册表记录相对套件根目录的安装目录，使整个套件可搬移。
- **索引缓存优先展示、联网刷新**：GUI 启动先读取 `data\cache\index-cache.json` 立即呈现上次状态，避免首屏等待；随后由启动策略或用户点击刷新。CLI `update` 与 `check` 总是刷新远程索引，避免缓存掩盖新版本或测试指定索引。
- **可验证的下载缓存**：缓存文件名包含工具 id、版本与原始文件名；复用前必须同时满足当前索引声明的大小与 SHA-256，否则删除重下，防止陈旧或篡改缓存绕过校验。
- **原子替换协议**：新目录先解压到 `data\cache\staging\<id>`，替换前旧目录完整备份；替换时将新目录复制/移动到 `<install>.new`，旧目录改名为 `<install>.old`，再让 `.new` 落位为标准目录；任何步骤失败时删除 `.new` 并恢复 `.old`。
- **回滚消费备份**：回滚选择该工具最近一次备份（按目录时间戳名排序），恢复 `files\` 到安装目录并删除该备份，避免无限循环恢复同一备份。
- **接口无关内核**：GUI、CLI、MCP 都只调用 `TUpdateEngine`；三者共享同一份 settings / registry / history 语义。
- **无子进程**：v1.0.0 不调用 `CreateProcess` / `ShellExecute` / `TProcess`；GUI 的「打开安装目录」仅通过 `SysUtils`/Shell 调用资源管理器打开目录（不用于更新执行链条）。

## 多进程与 zShell 说明

- 更新执行链路（检查、下载、校验、解压、备份、替换、回滚）为进程内同步调用，没有子进程，因此不符合需要 zShell/LingoFuse 的多进程场景。
- MCP 服务由客户端以子进程方式拉起，但本程序自身不派生和管理子进程；协议为标准 stdio JSON-RPC 2.0。
- 后续演进（例如 EXE 安装器静默升级、独立解压/下载子进程、崩溃恢复守护）必须先按知识库主进程带子进程工艺设计，再实现。

## 平台与依赖

- WinHTTP 调用仅在 Windows 生效；非 Windows 返回明确的「当前平台未实现 WinHTTP 网络层」错误。
- `fpjson`、`zipper`、`LCL`、`LazUtils` 均随 FPC/Lazarus 发行版提供，不引入第三方包管理器依赖。
- `pmmake.pms` 定义三个工程与各自单元列表，输出统一在 `bin\`。

## 安全边界

- 拒绝 ZIP 中的绝对路径、盘符路径与 `..` 路径穿越。
- 仅接收 `https?://` 或本地 HTTP 更新源（HttpGet 解析 URL）；设置校验要求更新源以 `http://` 或 `https://` 开头。
- 索引 schema 高于当前支持版本时拒绝解析并提示升级，避免旧客户端误读新格式。
- 下载和安装失败均写历史（状态 `failed`）且不改变已安装旧版本。
- 不执行下载包中的任何可执行文件；更新中心只做文件替换，工具程序由用户或套件启动。