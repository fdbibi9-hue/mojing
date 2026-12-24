#!/usr/bin/env python3
"""墨荆运维面板只读接口冒烟测试（v2.1+）。

用法：
  python3 smoke-test.py [--base https://shushu.cyou/ops] [--pin <PIN>]
不传 --pin 时依次读取环境变量 PANEL_PIN、/run/ziwei-ops-env 中的 PANEL_PIN（仅 root）。
只做登录与 GET 只读检查，不调用任何写接口，不打印 PIN / Cookie。
"""
import argparse, json, os, ssl, sys, urllib.request, urllib.error, http.cookiejar, re

CHECKS = [
    ('/api/overview', 'overview', lambda d: bool(d)),
    ('/api/public-check', 'entry checks', lambda d: isinstance(d.get('entries'), list) and int(d.get('total') or 0) >= 10),
    ('/api/release', 'release manifest', lambda d: isinstance(d.get('manifest'), dict) and bool((d.get('manifest') or {}).get('versionName'))),
    ('/api/release/check', 'release preflight', lambda d: isinstance(d.get('items'), list) and len(d.get('items')) >= 5),
    ('/api/res-releases', 'resource manifest', lambda d: isinstance(d.get('releases'), list) and len(d.get('releases')) >= 1),
    ('/api/materials', 'materials', lambda d: isinstance(d.get('items'), list) and len(d.get('items')) >= 5),
    ('/api/web-info', 'web probe', lambda d: isinstance(d.get('items'), list) and len(d.get('items')) >= 3),
    ('/api/timers', 'timers', lambda d: isinstance(d.get('items'), list)),
    ('/api/backups', 'backups', lambda d: isinstance(d.get('items'), list)),
    ('/api/net-info', 'net info', lambda d: isinstance(d, dict) and ('cert' in d or 'listeners' in d or 'ports' in d)),
    ('/api/audit?limit=5', 'audit log', lambda d: isinstance(d.get('items'), list)),
    ('/api/security', 'security', lambda d: isinstance(d, dict)),
    ('/api/cloud-security', 'cloud security posture', lambda d: isinstance(d, dict) and 'aliyun' in d and 'kkCdn' in d and not d.get('error')),
    ('/api/storage', 'storage', lambda d: isinstance(d, dict)),
    ('/api/config-history', 'config snapshots', lambda d: isinstance(d.get('items'), list)),
    ('/api/alerts', 'alerts', lambda d: isinstance(d, dict)),
    ('/api/model-pool', 'model pool', lambda d: isinstance(d, dict) and ('text' in d or 'vision' in d)),
    ('/api/model-groups', 'model groups', lambda d: isinstance(d, dict) and isinstance(d.get('groups'), list)),
    ('/api/auth-policy', 'auth & platform policy', lambda d: d.get('serviceActive') is True and isinstance(d.get('registration'), dict)),
]

def read_pin(arg):
    if arg: return arg
    if os.environ.get('PANEL_PIN'): return os.environ['PANEL_PIN']
    try:
        for line in open('/run/ziwei-ops-env', encoding='utf-8'):
            m = re.match(r'^PANEL_PIN=(.*)$', line.strip())
            if m:
                return m.group(1).strip().strip('"').strip("'")
    except OSError:
        pass
    return ''

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--base', default='https://shushu.cyou/ops')
    ap.add_argument('--pin', default='')
    args = ap.parse_args()
    pin = read_pin(args.pin)
    if not pin:
        print('FAIL: 缺少 PANEL_PIN（参数或环境变量）'); return 2
    base = args.base.rstrip('/')
    jar = http.cookiejar.CookieJar()
    ctx = ssl.create_default_context()
    opener = urllib.request.build_opener(urllib.request.HTTPSHandler(context=ctx), urllib.request.HTTPCookieProcessor(jar))
    def req(path, data=None, method=None):
        r = urllib.request.Request(base + path, data=data, method=method or ('POST' if data is not None else 'GET'))
        r.add_header('User-Agent', 'MojingOpsSmoke/2.1')
        if data is not None: r.add_header('Content-Type', 'application/json')
        with opener.open(r, timeout=45) as resp:
            raw = resp.read()
            return resp.status, json.loads(raw.decode('utf-8'))
    try:
        code, d = req('/api/login', json.dumps({'pin': pin}).encode(), 'POST')
        if code != 200 or not d.get('ok'): raise RuntimeError('登录失败')
    except Exception as e:
        print('FAIL login:', str(e)[:120]); return 1
    passed = failed = 0
    for path, label, check in CHECKS:
        try:
            code, d = req(path)
            ok = code == 200 and not d.get('error') and bool(check(d))
            print(('PASS ' if ok else 'FAIL ') + f'{path} ({label})' + ('' if ok else ' :: ' + str(d)[:120]))
            passed += 1 if ok else 0; failed += 0 if ok else 1
        except Exception as e:
            print(f'FAIL {path} ({label}) :: {str(e)[:120]}'); failed += 1
    print(f'SUMMARY: {passed} passed, {failed} failed')
    return 0 if failed == 0 else 1

if __name__ == '__main__':
    sys.exit(main())
