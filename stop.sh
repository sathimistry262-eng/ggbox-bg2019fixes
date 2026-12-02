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
# Stops game servers, game backends, the API, Redis and MariaDB.
cd "$(dirname "$(readlink -f "$0")")/source"
cfg() { node -p "require('./src/config/database.json').$1" 2>/dev/null; }
DB_PASS="$(cfg mariadb.password)"

for s in $(tmux ls -F '#S' 2>/dev/null | grep -E '^(py|sh)_[0-9]+$'); do tmux kill-session -t "$s"; done
pkill -f GameServer
pkill -f "python inner.py"; pkill -f "python localdb.py"; pkill -f "python monitor.py"
pkill -f nodemon; pkill -f "node src/app.js"
sleep 1

redis-cli -h 127.0.0.1 -p 6379 shutdown nosave 2>/dev/null
"$(command -v mariadb-admin || command -v mysqladmin)" -uroot -p"$DB_PASS" shutdown 2>/dev/null
sleep 2
pkill -9 -f "mariadbd|mysqld|redis-server" 2>/dev/null
command -v termux-wake-unlock >/dev/null 2>&1 && termux-wake-unlock
echo "stopped."
