#!/usr/bin/env python3
"""systemd 启动包装：解密 /etc/ziwei/env.enc 到 /run 内存盘（tmpfs，重启即清），
逐行解析 KEY=VALUE 注入进程环境（不用 bash source——其会吃掉 JSON 双引号、拆碎含分号的值），
最后 exec 真正的服务命令。明文任何时刻都不落磁盘。
用法：start-with-env.py <run文件> <命令...>
"""
import os
import subprocess
import sys

run = sys.argv[1]
cmd = sys.argv[2:]

data = b''
try:
    data = subprocess.run(
        ['openssl', 'enc', '-d', '-aes-256-cbc', '-pbkdf2', '-iter', '300000',
         '-in', '/etc/ziwei/env.enc', '-pass', 'file:/etc/ziwei/secret.key'],
        capture_output=True, timeout=15,
    ).stdout
except Exception as e:
    print(f'[start-with-env] env.enc decrypt failed: {e}', file=sys.stderr)
if not data:
    try:
        with open('/etc/ziwei/ziwei.env', 'rb') as f:
            data = f.read()
        print('[start-with-env] plaintext env used (temporary restore window)', file=sys.stderr)
    except Exception:
        pass

if data:
    fd = os.open(run, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    os.write(fd, data)
    os.close(fd)
    n = 0
    for line in data.decode('utf-8', 'replace').splitlines():
        line = line.strip()
        if not line or line.startswith('#') or '=' not in line:
            continue
        k, v = line.split('=', 1)
        k = k.strip()
        if len(v) >= 2 and v[0] == v[-1] and v[0] in ('"', chr(39)):
            v = v[1:-1]
        if k:
            os.environ[k] = v
            n += 1
    print(f'[start-with-env] env decrypted -> {run} ({n} vars)')
else:
    print('[start-with-env] WARN: no env available; starting WITHOUT env', file=sys.stderr)

os.execvp(cmd[0], cmd)
