# 平台兼容性与验证边界

## 已验证平台

- 操作系统：Windows x64（桌面会话）。
- 编译器：FPC 3.2.2（x86_64-win64）+ Lazarus LCL。
- 构建入口：PascalMake `pmmake.pms`（CLI / MCP 为 console 工程，GUI 为 LCL 工程）。
- 运行验证：GUI `--smoke`、CLI `selftest`、本地 HTTP 端到端 30 项、MCP stdio 往返、真实客户区截图采集。

## 组件平台边界

- **GUI（`zupdatecenter.exe`）**：LCL 控件实现，Windows x64 实测；其他平台的 LCL 桌面可编译边界未验证。
- **CLI（`zupdate-cli.exe`）**：Windows x64 实测；控制台逻辑使用 FCL，网络与包管理部分在非 Windows 返回明确错误。
- **MCP（`zupdate-mcp.exe`）**：Windows x64 实测 stdio 往返；协议本身与平台无关。
- **网络层（`Z.UpdateCenter.Net.pas`）**：Windows 使用系统自带 WinHTTP（`winhttp.dll`），支持 HTTP/HTTPS GET、重定向与超时；非 Windows 平台 `HttpGet` / `HttpDownloadFile` 返回错误码 0 与「当前平台未实现 WinHTTP 网络层」，不静默失败。
- **压缩层（`Z.UpdateCenter.Package.pas`）**：使用 FPC 自带 `zipper` 单元解压 ZIP，纯 Pascal/系统 zlib 依赖由 FPC 运行时提供；Windows x64 实测。
- **备份与替换**：使用文件系统目录拷贝、重命名与删除，无平台专属 API；Windows x64 实测。

## 依赖自包含

- 运行时仅依赖 Windows 自带 WinHTTP 与可执行文件静态链接的 LCL/FPC 运行时。
- 不依赖开发者本机路径、用户目录、注册表或第三方 DLL；`pmmake.pms` 全部使用相对路径。
- 构建仅依赖 Lazarus 发行版自带的 LCL、LazUtils、FCL、FCL-JSON 与 Zipper。

## 未覆盖与不承诺边界

- 不支持非 Windows 平台的实际网络更新与图形界面运行验收。
- 不支持 EXE 安装器静默升级、MSI、差分补丁、签名校验（v1.0.0 只做 SHA-256 完整性校验，不验证代码签名）。
- 不自动创建系统计划任务或 Windows 服务；定时检查发生在更新中心进程存活期间，随套件启动运行。
- 未做高并发大规模套件（数百工具）压力测试；演示与端到端使用 10 个索引工具 / 8 个已安装工具的套件，设计目标为 20~30 个工具。
- 不验证代理自动发现与系统证书钉扎；使用 WinHTTP 默认代理与系统证书库。