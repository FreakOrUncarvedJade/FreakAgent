#!/bin/bash
# Applies docs/mysql/*.sql in order, substituting the app password placeholder.
# Wired into /docker-entrypoint-initdb.d so a fresh MySQL data volume is self-initializing.
set -euo pipefail

for f in $(ls /sql/*.sql | sort); do
  echo "[mysql-init] applying ${f}"
  # 005–007 的迁移脚本没有 USE 语句，必须显式指定库，否则在 005 处中断（set -e）。
  sed "s/__AF_MYSQL_APP_PASSWORD__/${AF_MYSQL_APP_PASSWORD:-afpass123}/g" "${f}" \
    | mysql --protocol=socket -uroot -p"${MYSQL_ROOT_PASSWORD}" -D allfusion
done

echo "[mysql-init] done"
