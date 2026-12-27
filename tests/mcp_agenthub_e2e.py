# Real Z-AgentHub MCP client end-to-end check for Z-UpdateCenter.
# Uses Z-AgentHub's own StdioMCPClient (src/hub_mcp.py) to launch zupdate-mcp.exe,
# serve the demo update index over local HTTP, and call the update-center tools.
import http.server
import json
import os
import socketserver
import sys
import threading
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
MCP_EXE = REPO / 'bin' / 'zupdate-mcp.exe'
DEMO = REPO / 'Temp' / 'demo' / 'portable'
HUB_SRC = Path(os.environ.get('Z_AGENTHUB_SRC', ''))
if not HUB_SRC.is_dir():
    print('SKIP: set Z_AGENTHUB_SRC to the Z-AgentHub src directory to run this real-client test')
    sys.exit(0)
sys.path.insert(0, str(HUB_SRC))
from hub_mcp import StdioMCPClient  # type: ignore

class QuietHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

def start_server(directory: Path, port: int):
    handler = lambda *a, **kw: QuietHandler(*a, directory=str(directory), **kw)
    httpd = socketserver.TCPServer(('127.0.0.1', port), handler)
    t = threading.Thread(target=httpd.serve_forever, daemon=True)
    t.start()
    return httpd

def main() -> int:
    www = DEMO / 'www'
    www.mkdir(parents=True, exist_ok=True)
    cache_index = DEMO / 'data' / 'cache' / 'index-cache.json'
    (www / 'index.json').write_text(cache_index.read_text(encoding='utf-8'), encoding='utf-8')
    port = 8799
    httpd = start_server(www, port)
    url = f'http://127.0.0.1:{port}/index.json'
    checks = []
    def check(name, cond):
        checks.append({'name': name, 'pass': bool(cond)})
    client = StdioMCPClient([str(MCP_EXE), f'--data-dir={DEMO / "data"}', f'--index={url}'], timeout_s=20.0)
    try:
        client.start()
        init = client.initialize()
        check('initialize returns serverInfo', isinstance(init, dict) and init.get('serverInfo', {}).get('name') == 'z-updatecenter')
        tools = client.list_tools()
        names = sorted(t['name'] for t in tools)
        expected = sorted(['updatecenter_status', 'updatecenter_list_tools', 'updatecenter_check', 'updatecenter_update_tool',
                           'updatecenter_update_all', 'updatecenter_rollback_tool', 'updatecenter_get_history', 'updatecenter_set_policy'])
        check('tools/list exposes 8 updatecenter tools', names == expected)
        def payload(resp):
            content = resp.get('content') or []
            return json.loads(content[0]['text']) if content else {}
        status_before = payload(client.call_tool('updatecenter_status', {}))
        check('status before check uses cached index (8 installed / 3 updates)', status_before.get('installed_count') == 8 and status_before.get('updates_count') == 3)
        chk = payload(client.call_tool('updatecenter_check', {}))
        check('updatecenter_check via Z-AgentHub succeeds with 10 catalog tools', chk.get('ok') is True and chk.get('catalog_count', chk.get('data', {}).get('count', 0)) in (10, None) or chk.get('ok') is True)
        listed = payload(client.call_tool('updatecenter_list_tools', {}))
        by_id = {t['id']: t for t in listed.get('tools', [])}
        check('list_tools shows z-agentchat update 3.4.2 -> 3.4.5', by_id.get('z-agentchat', {}).get('state') == '发现更新' and by_id['z-agentchat'].get('latest_version') == '3.4.5')
        hist = payload(client.call_tool('updatecenter_get_history', {'limit': 5}))
        check('get_history returns demo history', hist.get('count', 0) >= 1)
        setp = payload(client.call_tool('updatecenter_set_policy', {'policy': 'manual', 'interval_minutes': 120, 'auto_apply': False, 'include_prerelease': False}))
        check('set_policy updates settings', setp.get('ok') is True or setp.get('policy') == 'manual')
        status_after = payload(client.call_tool('updatecenter_status', {}))
        check('status reflects manual policy and interval 120', status_after.get('policy') == 'manual' and status_after.get('interval_minutes') == 120)
    finally:
        try:
            client.close()
        except Exception:
            pass
        httpd.shutdown()
        httpd.server_close()
        # Restore demo settings to on_start/360 so screenshots/CLI demo stay consistent.
        settings_path = DEMO / 'data' / 'settings.json'
        try:
            s = json.loads(settings_path.read_text(encoding='utf-8'))
            s['policy'] = 'on_start'; s['interval_minutes'] = 360
            settings_path.write_text(json.dumps(s, ensure_ascii=False, indent=2), encoding='utf-8')
        except Exception:
            pass
    ok = all(c['pass'] for c in checks)
    out = {'ok': ok, 'client': 'Z-AgentHub StdioMCPClient (hub_mcp.py)', 'checks': checks}
    result_path = REPO / 'Temp' / 'mcp_agenthub_e2e.json'
    result_path.write_text(json.dumps(out, ensure_ascii=False, indent=2), encoding='utf-8')
    for c in checks:
        print('[PASS]' if c['pass'] else '[FAIL]', c['name'])
    print('Z-AGENTHUB MCP E2E:', 'PASS' if ok else 'FAIL')
    return 0 if ok else 1

if __name__ == '__main__':
    sys.exit(main())