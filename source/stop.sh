#!/data/data/com.termux/files/usr/bin/bash
# Resolve the project-level static directory (<project>/static),
# even when this script lives under <project>/source/ or source/server/.
_SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
PROJECT_ROOT="$_SCRIPT_DIR"
while [ ! -d "$PROJECT_ROOT/static" ] && [ "$PROJECT_ROOT" != "/" ]; do
  PROJECT_ROOT="$(dirname "$PROJECT_ROOT")"
done
STATIC_DIR="$PROJECT_ROOT/static"
export PROJECT_ROOT STATIC_DIR
cd "$(dirname "$0")"
cfg() { node -p "require('./src/config/database.json').$1"; }
redis-cli -h 127.0.0.1 -p 6379 shutdown nosave 2>/dev/null
"$(command -v mariadb-admin || command -v mysqladmin)" -uroot -p"$(cfg mariadb.password)" shutdown 2>/dev/null
command -v termux-wake-unlock >/dev/null 2>&1 && termux-wake-unlock
exit 0
