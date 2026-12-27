# 界面设计与控件台账 · Z-UpdateCenter

> 说明：v1.0.0 首版在实现过程中反复实测、截图复检并由本页回填成控件与布局台账；后续任何界面新增或调整，先更新本页与 `docs/DESIGN.md`，再修改 `.lfm` 与 `.pas`。

## 窗体清单

### 1. 主窗体 `TUpdateCenterMainForm`

- 设计文件：`src/Z.UpdateCenter.MainForm.lfm`（与 `src/Z.UpdateCenter.MainForm.pas` 成对）。
- 窗体标题：`Z-UpdateCenter · Z 系工具体系统一更新中心`。
- 客户区：1240×780；最小 1220×700；启动位置 `poScreenCenter`。
- 字体：窗体 `Font.Height = -16`（正文 12pt 级）；主标题 20pt 加粗；副标题 10.5pt；统计数字 22pt 加粗；详情标题 16pt 加粗。
- 控件清单：
  - `PnlHeader`（顶部栏 1240×76）：`PnlLogo`（44×44，ZU 标志）、`LblProduct`、`LblSubtitle`、`BtnSettings`（设置）、`BtnUpdateAll`（全部更新）、`BtnCheck`（检查更新）、`BtnTheme`（深色/浅色）。
  - `PnlLine`（1px 分隔线）。
  - 四张统计卡：`PnlStatInstalled`、`PnlStatUpdates`、`PnlStatPolicy`、`PnlStatLast`，各自包含说明标签与数值标签（`LblStatInstalledValue`、`LblStatUpdatesValue`、`LblStatPolicyValue`、`LblStatLastValue`）。
  - 左栏 `PnlListCard`：`LblListTitle`（工具清单）、`LblListSubtitle`、`GridTools`（`TStringGrid`，4 列：工具 / 当前版本 / 最新版本 / 状态；列宽 240 / 110 / 110 / 196；固定表头行）。
  - 右栏 `PnlDetailCard`：`LblDetailName`、`LblDetailState`（状态彩色行）、`LblDetailMeta`（元信息）、`LblNotesTitle` + `MemoNotes`（最新版本说明）、`LblMaintTitle` + `MemoMaintenance`（维护记录）、`BtnUpdateSelected`（更新选中 / 安装选中）、`BtnRollback`（回滚）、`BtnOpenDir`（打开安装目录）。`LblSummaryTitle` + `MemoSummary`（工具简介）。
  - 底部：`ProgressBar`、`LblStatus`、`LblFooter`（`Z-UpdateCenter 1.0.0`）。
  - 计时器：`TmrInterval`（定时检查）、`TmrAuto`（启动策略与自动化开启）。
- 事件绑定：`BtnSettingsClick`、`BtnUpdateAllClick`、`BtnCheckClick`、`BtnThemeClick`、`BtnUpdateSelectedClick`、`BtnRollbackClick`、`BtnOpenDirClick`、`GridToolsClick`、`TmrIntervalTimer`、`TmrAutoTimer`。
- 点击路径（主任务）：
  1. 启动 →「检查更新」（或启动策略自动检查）→ 列表刷新状态与统计。
  2. 选中左侧某行 → 右栏查看简介 / 最新版本说明 / 维护记录 →「更新选中」或「全部更新」。
  3. 更新完成后如需回退：选中工具 →「回滚」。
  4. 需要改策略 / 更新源 / 主题：「设置」→ 修改 →「保存并应用」。
  5. 需要查看工具安装位置：「打开安装目录」。

### 2. 设置窗体 `TUpdateCenterSettingsForm`

- 设计文件：`src/Z.UpdateCenter.SettingsForm.lfm`（与 `src/Z.UpdateCenter.SettingsForm.pas` 成对）。
- 窗体标题：`更新策略与数据源 · Z-UpdateCenter`；客户区 820×680。
- 控件清单：
  - 标题区：`LblTitle`（更新策略与数据源）、`LblSubtitle`。
  - 自动检查与安装：`LblSecBehavior`、`LblPolicy` + `CbPolicy`（仅手动检查 / 启动时检查 / 定时检查）、`LblInterval` + `EdInterval`（分钟）、`ChkAutoApply`、`ChkPrerelease`。
  - 远程更新源：`LblSecSource`、`MemoSources`（每行一个 JSON 索引地址，可换行编辑）、`LblSourceHint`。
  - 数据与外观：`LblSecOther`、`LblDataDirCaption` + `LblDataDir`（只显示语义化描述）、`BtnOpenData`（打开数据目录）、`LblTimeout` + `EdTimeout`（秒）、`LblTheme` + `CbTheme`（浅色 / 深色）。
  - 底部：`LblStatus`、`BtnResetDefaults`（恢复默认）、`BtnCancel`（取消）、`BtnSave`（保存并应用）。
- 校验：定时间隔 5~10080；超时 5~300；更新源至少一条且以 `http://` 或 `https://` 开头；错误在设置窗体状态标签显示，不关闭窗口。
- 保存后：写入 `data\settings.json`，主题与定时器立即在主窗体生效。
- 点击路径：主窗体「设置」→ 调整「运行方式 / 定时间隔 / 自动下载并安装 / 接收预览版 / 远程更新源 / 网络超时 / 界面主题」→「保存并应用」；点击「恢复默认」恢复默认设置；「取消」放弃本次修改。

## 控件使用与台账回写

- 使用的 LCL 标准控件：`TForm`、`TPanel`、`TLabel`、`TButton`、`TStringGrid`、`TMemo`、`TEdit`、`TComboBox`、`TCheckBox`、`TProgressBar`、`TTimer`。
- 未引入需要新登记的自定义绘制控件或第三方控件；以上控件均来自 Lazarus LCL 标准组件页，已在现有控件台账覆盖范围内，无需新增控件条目。
- 主题样式统一由 `src/Z.UpdateCenter.Theme.pas` 的 `StyleLabel`、`StylePanel`、`StyleInput`、`StyleMemo`、`StyleGrid` 应用，不在窗体事件中散落硬编码颜色。

## 状态与文案

- 列表状态：发现更新、已是最新、未安装、仅本地登记、状态未知；空列表时显示占位行「尚未登记工具 / 等待检查更新」。
- 详情状态行前缀使用「●」并配合颜色：发现更新（警示）、已是最新（成功）、未安装（弱化）、仅本地登记（弱化）。
- 底部状态栏：就绪（正文色）、检查成功且有更新（警示色）、全部最新（成功色）、检查失败（危险色）。
- 主题按钮：浅色主题显示「深色」，深色主题显示「浅色」。
- 更新选中按钮：对未安装工具显示「安装选中」，否则显示「更新选中」；无可更新时禁用；回滚按钮仅在存在备份时启用。

## 截图清单

- `docs/screenshots/01_main_light.png`：浅色主界面，演示套件（8 个已安装、3 个可用更新、2 个未安装、1 个仅本地登记），选中 Z-AgentChat，展示简介 / 更新说明 / 维护记录。
- `docs/screenshots/02_main_dark.png`：同一数据的深色主界面。
- `docs/screenshots/03_settings_light.png`：设置窗口（浅色），展示运行方式、间隔、来源、数据目录说明、超时、主题与底部按钮。
- `docs/screenshots/04_empty_light.png`：空状态（全新便携目录），展示零统计、占位行与引导文案。

截图均由 `scripts/capture_screenshots.ps1` 调用 `scripts/capture_window.ps1` 真实启动程序后使用 PrintWindow 截取单一窗口客户区（1240×780、820×680），不含标题栏、桌面、任务栏、托盘、其他窗口或鼠标指针；截图内容不包含豆包 / Doubao 信息、盘符、用户名、机器名或 Token。

## GUI 冒烟（`--smoke`）

- 空数据：12 项检查通过（窗体创建、4 列表头、统计标签初始化、空状态引导、主题切换与恢复、设置控件绑定等）。
- 演示套件：14 项检查通过（增加详情名称、详情说明非空、详情状态彩色行等），`views=10`、`updates=3`、`installed=8`、`theme=light`、`selected=z-agentchat`。
- 冒烟输出样例见 `docs/verification.md`。

## 布局复核记录

- 浅色 / 深色主界面：统计卡、工具清单 10 行完整可见；详情区三个文本框均可滚动；按钮与底栏无遮挡。
- 设置窗口：所有标签与输入控件对齐，来源多行文本完整显示三行默认镜像；底部按钮层级清晰（恢复默认在左，取消 / 保存并应用在右）。
- 空状态：列表占位行与右侧引导文案完整显示；操作按钮在无可选项时正确禁用。
- 已知可优化项（不阻塞 v1.0.0）：深色主题下表格隔行底色对比度可进一步降低；启动时未检查前进度条为空槽，属于正常空闲状态。