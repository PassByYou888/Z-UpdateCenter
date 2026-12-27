# Z-UpdateCenter — Unified Updater for the Z-Series Tool Family

**One update center for 20–30 independent Z-series desktop tools: unified version checks, verified downloads, safe replacement, backups, one-click rollback, and an audit trail.**

Z-UpdateCenter ships with a Z-series tool suite. A single remote JSON index describes every tool and every release; each tool keeps its own version number, release notes, maintenance record and platform package. Open one window — or call the CLI / MCP service — to see what is up to date and what needs an update, then apply updates with size + SHA-256 verification, automatic backup, and rollback on failure.

> License: MIT · Version: v1.0.0 · Platform: Windows x64 (LCL UI built with Lazarus + FPC 3.2.2)

## Why it exists

- Many independent tools mean many release streams and missed updates. The update center keeps the whole family in one list.
- Upgrades should be reversible. Before replacing a tool, the old directory is copied to `data\backup`; one click restores it.
- Downloads must be trustworthy. Every ZIP is checked against the declared size and SHA-256 before installation; bad packages are rejected and logged.
- It can run unattended. Policies: check on start, check on interval, or manual only; optional auto-apply is designed for updater binaries bundled with a suite.
- Agents can drive it. A standard MCP stdio server exposes status, listing, check, update, update-all, rollback, history and policy tools.

## Features

- Unified tool list with current version, latest version and state (update available / up to date / not installed / local-only).
- Detail panel with summary, release notes, maintenance record, package size and SHA-256 verification info.
- Upgrade installed tools, install tools that exist only in the index, and roll back to the previous version.
- Safe pipeline: download with mirror fallback → size and SHA-256 verification → ZIP extraction with zip-slip protection → backup old files → staged atomic replacement with rollback → registry and history update.
- Settings: run policy, interval, auto-apply, prerelease channel, multiple index URLs, network timeout, theme and data directory description.
- Light and dark palettes shared by the main window and the settings dialog.
- Three entry points: `zupdatecenter.exe` (LCL GUI), `zupdate-cli.exe` (console), `zupdate-mcp.exe` (MCP stdio).
- Portable data layout under `data\` next to the executable; no registry writes.

## Quick start

1. Download `Z-UpdateCenter-1.0.0-win64.zip` from the Releases page and extract it into the suite directory (or let the suite installer drop it next to the tools).
2. Run `zupdatecenter.exe`. On first start it creates `data\` beside the executable and follows the default `on_start` policy to fetch the remote index.
3. Select a tool in the left list to read its details. Use Check for updates, Update selected, Update all, and Rollback.
4. Open Settings to configure run policy, interval, auto-apply, prerelease updates, index sources, timeout and theme.

### Bundling with a tool suite

- Put `zupdatecenter.exe` (plus optional CLI / MCP executables) in the suite root.
- The suite installer installs each tool into `tools\<tool-id>\` and registers it in `data\installed.json`; `installer/register_tool.ps1` can be called by the installer.
- After the suite is installed, the first launch of the update center keeps checking and updating the whole suite according to `data\settings.json`.

### Data layout

- `data\installed.json` — installed tool registry (id, name, version, relative install directory, channel, suite, timestamps).
- `data\settings.json` — theme, policy, interval, auto-apply, prerelease, timeout and index URLs.
- `data\history.jsonl` — append-only update / install / rollback history with SHA-256 and status.
- `data\cache\index-cache.json` — last successfully parsed remote index, used offline.
- `data\cache\staging\` and `data\backup\<tool-id>\<time_version>\` — extraction staging and pre-update backups.
- `tools\<tool-id>\` — installed tool directories (overridable through relative paths in `installed.json`).

Override the data directory with `--data-dir=<folder>` or the `ZUPDATE_DATA_DIR` environment variable.

## Interfaces

### GUI options

`--data-dir=<folder>`, `--index=<url>`, `--theme=dark|light`, `--select=<tool-id>`, `--open-settings`, `--no-auto-check`, `--auto-close-ms=<ms>`, `--smoke`, `--smoke-out=<file>`.

### CLI

```text
zupdate-cli list                          list tools and version states
zupdate-cli check                         fetch the remote index and compare versions
zupdate-cli update <tool-id|all>          refresh index, download, verify and install
zupdate-cli rollback <tool-id>            restore the most recent backup
zupdate-cli history [--limit=N]           show update history
zupdate-cli selftest                      17 built-in self checks
```

Global flags: `--data-dir=<folder>`, `--index=<url>`, `--json`. `update` always refreshes the remote index first.

### MCP stdio server

Run `zupdate-mcp.exe --data-dir=<folder> [--index=<url>]` and exchange newline-delimited JSON-RPC 2.0 messages on stdin/stdout. Tools exposed: `updatecenter_status`, `updatecenter_list_tools`, `updatecenter_check`, `updatecenter_update_tool`, `updatecenter_update_all`, `updatecenter_rollback_tool`, `updatecenter_get_history`, `updatecenter_set_policy`. See [`docs/MCP_API.md`](docs/MCP_API.md).

## Remote index protocol (schema 1)

The update center tries each URL in `settings.index_urls` in order; the first one that parses becomes the active source and is cached locally. Each tool entry has `id`, `name`, `summary`, `homepage`, `channel`, and a `releases` array. A release has `version`, `date`, `notes`, `maintenance`, and `artifacts`. An artifact declares `platform`, `kind` (`zip`), `file`, `url`, optional `mirrors`, a 64-hex `sha256`, and `size` in bytes. Prerelease versions (alpha/beta/rc) are skipped unless enabled in settings. Full schema and lifecycle are documented in [`docs/PRODUCT.md`](docs/PRODUCT.md) and [`docs/RELEASE_FLOW.md`](docs/RELEASE_FLOW.md).

Index maintenance scripts: `tools/publish_entry.ps1`, `tools/build_index.ps1`, `tools/verify_index.ps1`.

## Default index mirrors

- `https://gitee.com/passbyyou888/Z-UpdateCenter/raw/main/index/index.json`
- `https://raw.githubusercontent.com/PassByYou888/Z-UpdateCenter/main/index/index.json`
- `https://zpascal.net/download/pushed/z-updatecenter/index.json`

## Build

Requirements: Windows x64, Lazarus with LCL, FPC 3.2.2, and PascalMake (`pmmake`).

```powershell
pmmake pmmake.pms --dry-run
pmmake pmmake.pms --build --mode=Release --rebuild
```

Outputs in `bin\`: `zupdatecenter.exe`, `zupdate-cli.exe`, `zupdate-mcp.exe`. The GUI is built from real `.lfm` design files paired with `.pas` units; `.pas` holds only events, business logic and data binding.

## Verification

- `bin\zupdate-cli.exe selftest` — 17 built-in checks.
- `tests\e2e_local.ps1` — 30 local HTTP end-to-end checks covering check, upgrade, bad SHA-256 rejection, rollback, update all, history and MCP stdio.
- `scripts\capture_screenshots.ps1` — real client-area screenshots of light, dark, settings and empty states.
- GUI `--smoke` — form creation, grid headers, detail binding, theme toggle and settings bindings.
- Details and known limitations: [`docs/verification.md`](docs/verification.md).

## Dependencies

- Runtime: none beyond Windows built-in WinHTTP and the LCL runtime shipped with the executable.
- Build: Lazarus + FPC 3.2.2 (LCL, LazUtils, FCL, FCL-JSON, Zipper — all shipped with Lazarus / FPC).
- Build entry: PascalMake (`pmmake.pms`).
- Index hosting: Gitee, GitHub and zpascal.net.

## Token and code statistics

- 18 source and UI design files (13 Pascal units, 2 real `.lfm` form files, 3 `.lpr` program entries), about 6,300 lines including Chinese comments and form resources.
- 2 real `.lfm` design files; no code-only construction of full-page standard controls.
- AI regeneration estimate: roughly 60k–80k tokens of generation budget; no model weights or third-party binaries are bundled.

## Links

- GitHub: <https://github.com/PassByYou888/Z-UpdateCenter>
- Gitee: <https://gitee.com/passbyyou888/Z-UpdateCenter>
- zpascal.net project page: <https://zpascal.net/project.html?id=z-updatecenter>

## License

MIT — see [`LICENSE`](LICENSE). Chinese README: [`README.md`](README.md). Changelog: [`CHANGELOG.md`](CHANGELOG.md). Compatibility: [`PLATFORM_COMPATIBILITY.md`](PLATFORM_COMPATIBILITY.md). Agent summary: [`llms.txt`](llms.txt).

## Screenshot gallery

- Light main window: `docs/screenshots/01_main_light.png`
- Dark main window: `docs/screenshots/02_main_dark.png`
- Settings dialog: `docs/screenshots/03_settings_light.png`
- Empty state: `docs/screenshots/04_empty_light.png`

![Light main window](docs/screenshots/01_main_light.png)

![Dark main window](docs/screenshots/02_main_dark.png)

![Settings dialog](docs/screenshots/03_settings_light.png)

![Empty state](docs/screenshots/04_empty_light.png)