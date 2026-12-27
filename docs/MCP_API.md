# MCP API 说明 · Z-UpdateCenter

Z-UpdateCenter 提供标准 MCP（Model Context Protocol）stdio 服务 `zupdate-mcp.exe`，与桌面界面、CLI 共用同一更新内核与同一份数据目录。默认用于 Z-AgentHub 后台联调，也可接入任意标准 MCP 客户端（如 LM Studio、其他 MCP Host 或自建调度器）。

## 启动方式

```text
zupdate-mcp.exe --data-dir=<数据目录> [--index=<索引URL>]
```

- 传输方式：stdio；每行一条 JSON-RPC 2.0 消息（换行分帧，UTF-8）。
- `--data-dir` 指定数据目录，默认使用程序目录下 `data\`；`--index` 指定本次进程使用的索引地址（不写入 settings）。
- 标准握手：`initialize` → `notifications/initialized` → `tools/list` / `tools/call`。
- 同时支持 `ping`、`resources/list`、`prompts/list`（返回空列表），以及未知方法的 JSON-RPC 错误响应。

## 客户端配置示例

### Z-AgentHub（默认推荐）

在 Z-AgentHub 的 MCP 服务配置中加入 stdio 服务：

```json
{
  "name": "z-updatecenter",
  "command": "zupdate-mcp.exe",
  "args": ["--data-dir=<套件数据目录>"],
  "transport": "stdio"
}
```

真实链路已用 Z-AgentHub 自带 `StdioMCPClient` 验证：`initialize`、`tools/list`、`updatecenter_status`、`updatecenter_check`、`updatecenter_list_tools`、`updatecenter_get_history`、`updatecenter_set_policy` 全部通过（详见 `docs/verification.md`）。

### 其他 MCP 客户端（通用接入）

任何支持 stdio MCP 的客户端都可以直接配置命令 `zupdate-mcp.exe` 与参数 `--data-dir=<数据目录>`；也可以手工通过管道发送换行分隔 JSON-RPC 消息进行调试：

```json
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"demo","version":"1"}}}
{"jsonrpc":"2.0","method":"notifications/initialized"}
{"jsonrpc":"2.0","id":2,"method":"tools/list"}
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"updatecenter_status","arguments":{}}}
```

## 工具清单

### 1. `updatecenter_status`

- 参数：无。
- 返回：`product`、`version`、`installed_count`、`updates_count`、`catalog_count`、`last_check`、`source`、`index_warning`、`policy`、`policy_text`、`interval_minutes`、`auto_apply`、`include_prerelease`、`timeout_seconds`、`index_urls`、`theme`。
- 用途：读取更新中心当前总体状态与策略，不触发联网。

### 2. `updatecenter_list_tools`

- 参数：无。
- 返回：`count` 与 `tools[]`（`id`、`name`、`installed`、`current_version`、`latest_version`、`state`、`has_update`、`suite`）。
- 用途：列出全部已安装与索引中工具及版本状态；使用内存视图或本地缓存索引。

### 3. `updatecenter_check`

- 参数：无。
- 行为：联网读取远程索引（按顺序回退更新源），解析并比较版本，写入索引缓存与设置中的 `last_check` / `last_source`。
- 返回：检查结果、可更新工具清单与统计；网络失败时返回错误说明与 `isError=true`。

### 4. `updatecenter_update_tool`

- 参数：`tool_id`（字符串，必填），例如 `z-snap`。
- 行为：刷新索引（若当前无有效检查结果）、下载主地址或镜像、校验大小与 SHA-256、安全解压、备份旧版、替换安装、更新注册表并追加历史。
- 返回：文本消息（如「已更新 Z-Snap：1.9.0 → 2.0.0」或「已安装 …」）；失败返回中文原因并写失败历史。

### 5. `updatecenter_update_all`

- 参数：无。
- 行为：刷新索引后对所有存在可用更新的已安装工具依次执行更新。
- 返回：成功数、失败数与失败详情摘要。

### 6. `updatecenter_rollback_tool`

- 参数：`tool_id`（字符串，必填）。
- 行为：把指定工具恢复到最近一次更新前备份，写回注册表版本并追加回滚历史，消费该备份。
- 返回：回滚消息（如「已回滚 Z-Snap：2.0.0 → 1.9.0」）；无备份时返回错误。

### 7. `updatecenter_get_history`

- 参数：`limit`（整数，可选，默认 20）。
- 返回：`count` 与 `items[]`（`time`、`tool_id`、`action`、`from_version`、`to_version`、`status`、`message`）。

### 8. `updatecenter_set_policy`

- 参数（均可选）：`policy`（`manual` / `on_start` / `interval`）、`interval_minutes`（整数，最小 5）、`auto_apply`（布尔）、`include_prerelease`（布尔）。
- 行为：校验并更新本机 `settings.json`，立即在进程内生效。
- 返回：更新后的策略摘要；非法取值返回错误。

## 错误与安全

- 所有工具调用结果遵循 MCP `content: [{type:"text", text:"..."}]` 格式，内容为 JSON 或中文消息；错误时附 `isError: true`。
- 参数类型错误、缺少必填 `tool_id`、工具不存在、索引不可达、哈希/大小校验失败、无可用备份等均返回可读中文错误，不崩溃、不静默。
- 不提供任意路径读写、命令执行或删除工具能力；回滚只恢复更新中心自己创建的备份目录。
- 服务不写 stdout 日志，协议输出始终为单行 JSON（由 `TJSONObject.AsJSON` 紧凑格式保证）。
- 与 GUI 并发使用同一数据目录时，建议避免同时执行写操作（v1.0.0 无跨进程文件锁）。