#!/bin/bash
set -euo pipefail
cd /opt/faka-stack
umask 077

if [ ! -f .env ]; then
  MYSQL_ROOT_PASSWORD=$(openssl rand -hex 24)
  ACG_DB_PASSWORD=$(openssl rand -hex 24)
  MPAY_DB_PASSWORD=$(openssl rand -hex 24)
  cat > .env <<EOF
MYSQL_ROOT_PASSWORD=${MYSQL_ROOT_PASSWORD}
ACG_DB_PASSWORD=${ACG_DB_PASSWORD}
MPAY_DB_PASSWORD=${MPAY_DB_PASSWORD}
EOF
fi
set -a
# shellcheck disable=SC1091
. ./.env
set +a

python3 - <<'PY'
import os
from pathlib import Path
base = Path('/opt/faka-stack')
tpl = (base / 'mysql-init/01-init.sql.template').read_text()
tpl = tpl.replace('__ACG_DB_PASSWORD__', os.environ['ACG_DB_PASSWORD'])
tpl = tpl.replace('__MPAY_DB_PASSWORD__', os.environ['MPAY_DB_PASSWORD'])
(base / 'mysql-init/01-init.sql').write_text(tpl)
(base / 'mysql-init/01-init.sql').chmod(0o600)
PY

mkdir -p mpay/runtime mpay/public/storage
cat > mpay/.env <<EOF
APP_DEBUG = false
MPAY_ENV = production
DB_HOST = db
DB_PORT = 3306
DB_NAME = mpay_v1
DB_USER = mpay_v1
DB_PASS = ${MPAY_DB_PASSWORD}
DEFAULT_LANG = zh-cn
EOF
chmod 640 mpay/.env
chown 33:33 mpay/.env mpay/runtime mpay/public/storage 2>/dev/null || true

if [ ! -f credentials.txt ]; then
  ACG_PASS=$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | cut -c1-20)
  MPAY_PASS=$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | cut -c1-20)
  cat > credentials.txt <<EOF
acg-faka 管理员
  地址: http://faka.shushu.cyou/admin
  邮箱: admin@shushu.cyou
  密码: ${ACG_PASS}

mpay 管理员
  地址: http://pay.shushu.cyou/admin/login
  账号: admin
  密码: ${MPAY_PASS}
EOF
  chmod 600 credentials.txt
fi

echo "prepared"
