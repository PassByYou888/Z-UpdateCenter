# 更新系统运作工艺流程 · Z-UpdateCenter

本页是 Z 系工具体系统一更新系统的运作工艺流程，也是 Z 系所有工具接入统一更新中心的制作、发布、更新与回滚规范。知识库对应核心流程页同步收录同一口径，今后新增或维护任何 Z 系工具，均按本流程接入。

## 角色与职责

- **工具作者 / 维护者**：实现工具功能、构建 Windows x64 ZIP 包、写发布说明与维护记录、登记索引版本并验证可达性。
- **Z-UpdateCenter**：随套件安装的统一更新中心；读取远程索引、管理本机注册表、执行下载校验与备份替换回滚、提供 GUI / CLI / MCP 三入口。
- **套件安装器**：把各工具安装到 `tools\<工具id>\`，调用 `installer/register_tool.ps1` 或等价逻辑登记 `data\installed.json`，并释放 `zupdatecenter.exe`。
- **套件用户 / 智能体**：打开更新中心按策略检查更新，或通过 CLI / MCP 触发检查、更新、回滚与策略调整。

## 工作流程

```mermaid
flowchart LR
  A[工具作者构建新版 ZIP] --> B[计算大小与 SHA-256]
  B --> C[tools/publish_entry.ps1 登记版本片段]
  C --> D[tools/build_index.ps1 合并 index/index.json]
  D --> E[tools/verify_index.ps1 核对下载地址]
  E --> F[推送 Gitee 与 GitHub 并回读 main]
  F --> G[zpascal.net 透明推送更新摘要与真实截图]
  G --> H[用户端 Z-UpdateCenter 按策略读取索引]
  H --> I[下载 主地址 失败回退镜像]
  I --> J[校验大小与 SHA-256 失败拒绝并记历史]
  J --> K[解压 staging 与旧版备份]
  K --> L[原子替换安装 更新注册表与历史]
  L --> M[失败或用户不满可一键回滚]
```

## 工具接入步骤（新增或升级一个工具）

1. **打包**：工具产物打成 Windows x64 ZIP；推荐 ZIP 内带单一顶层目录（引擎会自动拍平），也可直接以文件为根；禁止绝对路径与 `..`。
2. **计算校验值**：计算 ZIP 的 SHA-256（64 位小写十六进制）与字节大小。
3. **写版本片段**：使用 `tools/publish_entry.ps1` 传入工具 id、名称、简介、主页、版本、日期、发布说明、维护记录、文件名、主下载地址、镜像地址、SHA-256、大小；脚本会更新或创建 `index/tools/<id>.json`，同一版本重复登记会覆盖旧记录。
4. **生成总索引**：运行 `tools/build_index.ps1` 合并 `index/tools/*.json` 为 `index/index.json`（schema 1）。
5. **验证索引**：运行 `tools/verify_index.ps1` 检查每个制品的 `url` 与 `mirrors` 是否 HTTP 200/206 可达，并打印大小摘要；不可达的镜像不得写入。
6. **发布**：把 `index/tools/*.json`、`index/index.json` 推送到 Gitee 与 GitHub main 分支并回读 raw 文件；在 GitHub/Gitee 创建对应 tag 与 Release 并上传 ZIP 制品；zpascal.net 透明推送带真实截图（多类别）。
7. **发布说明必填**：`notes` 写用户可感知的变化（新增/修复/改进）；`maintenance` 写维护人、发布通道、支持窗口、回滚策略等，供更新中心详情页「维护记录」区域直接展示。
8. **套件登记**：套件安装器安装工具后调用 `installer/register_tool.ps1` 登记 `data\installed.json`（相对安装目录 `tools\<id>`），保证更新中心首次启动即可显示当前版本与可更新状态。

## 用户端自动更新流程

1. 启动：更新中心加载 `data\settings.json`、`data\installed.json` 与最近的 `data\cache\index-cache.json`，立即显示上次已知状态。
2. 按策略联网：`manual` 不自动检查；`on_start` 启动检查一次；`interval` 启动检查并按间隔重复检查（窗口存活期间）。`auto_apply=true` 时发现更新后自动下载安装。
3. 检查：按 `settings.index_urls` 顺序 GET 索引，第一个成功解析的源生效，写缓存与 `last_check` / `last_source`。
4. 选择版本：跳过预发布版本（除非开启 `include_prerelease`），选版本号最高且带平台匹配 ZIP 制品的 release。
5. 下载：主地址失败、大小不符或哈希不符时删除临时包并尝试镜像；全部失败则追加失败历史，旧版本保持不变。
6. 校验：文件大小与 SHA-256 双重校验；只有通过校验的包才进入解压与安装，缓存复用也必须通过同样校验。
7. 解压：解压到 `data\cache\staging\<id>`，执行 zip-slip 防护。
8. 备份：旧版本目录完整复制到 `data\backup\<id>\<时间_版本>\files\`，写 `meta.json`。
9. 安装：原子替换到 `tools\<id>\`，失败自动恢复旧目录。
10. 收尾：更新 `data\installed.json`，追加 `data\history.jsonl`（动作 install/update、版本变化、状态 ok/failed、说明与 SHA-256），界面与 MCP 状态同步刷新。
11. 回滚：对指定工具找最近一次备份恢复文件，写回注册表与历史，消费该备份；若索引显示仍有更新，界面重新标记为可更新。

## 发布与回退纪律

- 同版本号不得静默改变内容；若包内容变化必须升版本号，否则已安装用户不会触发更新，缓存也可能与索引哈希冲突而被删除重下。
- 索引中的 `sha256` 与 `size` 必须与最终上传到 Release 的文件的字节完全一致；不得凭记忆或旧输出填写，必须现算现核。
- 镜像地址必须实测可达；失效镜像从条目移除。
- 索引结构升级必须提升 `schema`；旧客户端遇到更高 schema 会拒绝并提示升级更新中心。
- 出现坏更新时：先发布新版本或把索引条目回滚到上一可用版本，再通知用户；用户端可用「回滚」恢复上一版本。

## 自动化位

- `tools/publish_entry.ps1`：登记/更新单个工具版本片段。
- `tools/build_index.ps1`：合并片段生成 `index/index.json`。
- `tools/verify_index.ps1`：核对索引中全部下载地址可达。
- `tools/build_release.ps1`：全量构建（可选）、自检、端到端、截图与发行 ZIP 打包。
- `tools/build_bundle.ps1`：生成 zpascal.net 透明推送 bundle.json。
- `installer/register_tool.ps1`：供套件安装器登记已安装工具到 `data\installed.json`。
- `tests/e2e_local.ps1`：本地 HTTP 端到端回归（30 项）。
- `tests/mcp_agenthub_e2e.py`：Z-AgentHub 真实 MCP 客户端端到端（8 项）。
- `scripts/capture_screenshots.ps1`：真实客户区截图生成与视觉复检输入。

## 一图流：状态机

```mermaid
stateDiagram-v2
  [*] --> UpToDate: 已安装且当前版本 = 最新
  [*] --> UpdateAvailable: 已安装且最新版本更高
  [*] --> NotInstalled: 索引存在但本机未登记
  [*] --> LocalOnly: 本机已登记但索引无条目
  UpdateAvailable --> UpToDate: 更新成功
  UpdateAvailable --> UpdateAvailable: 校验失败或下载失败 旧版本不变
  UpToDate --> UpdateAvailable: 新版本发布并检查成功
  UpToDate --> UpToDate: 回滚成功且当前无更高可用版本
  UpdateAvailable --> UpdateAvailable: 回滚成功且索引仍有更高版本
  NotInstalled --> UpToDate: 首次安装成功
```