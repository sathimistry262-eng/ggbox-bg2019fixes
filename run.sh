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
# Starts MariaDB, Redis and the API (node src/app.js).
cd "$(dirname "$(readlink -f "$0")")/source"
LOGDIR="$PWD/logs"; mkdir -p "$LOGDIR" "$PWD/.redis"
cfg() { node -p "require('./src/config/database.json').$1"; }
ADMIN="$(command -v mariadb-admin || command -v mysqladmin)"
SAFE="$(command -v mariadbd-safe || command -v mysqld_safe)"

command -v termux-wake-lock >/dev/null 2>&1 && termux-wake-lock

if ! "$ADMIN" ping --silent >/dev/null 2>&1; then
  echo "[*] Starting MariaDB..."
  nohup "$SAFE" --bind-address=127.0.0.1 --port=3306 >"$LOGDIR/mariadb.log" 2>&1 &
  for i in $(seq 1 60); do
    "$ADMIN" ping --silent >/dev/null 2>&1 && break
    sleep 1
  done
  "$ADMIN" ping --silent >/dev/null 2>&1 || { echo "[!] MariaDB failed to start, see $LOGDIR/mariadb.log"; exit 1; }
fi

if ! redis-cli -h 127.0.0.1 -p 6379 ping 2>/dev/null | grep -q PONG; then
  echo "[*] Starting Redis (localhost only, no password)..."
  redis-server --daemonize yes --bind 127.0.0.1 --protected-mode yes --port 6379 \
    --dir "$PWD/.redis" --save "" --appendonly no --logfile "$LOGDIR/redis.log"
  READY=0
  for i in $(seq 1 15); do
    if redis-cli -h 127.0.0.1 -p 6379 ping 2>/dev/null | grep -q PONG; then READY=1; break; fi
    sleep 1
  done
  if [ "$READY" -ne 1 ]; then
    echo "[!] Redis did not start. Check $LOGDIR/redis.log"
    exit 1
  fi
else
  echo "[*] Redis is already running."
fi

[ "$1" = "--services-only" ] && exit 0

echo "[*] Starting API..."
exec node src/app.js