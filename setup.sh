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
# Full silent install for BLOCKYFORGE-DEVELOP on a new device (Termux).
# Layout:  <this folder>/setup.sh  and  <this folder>/source/  (the API + server/)
# Run:     bash setup.sh          (from anywhere)
set -e
BASE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"

# ---- packages -------------------------------------------------------
pkg update -y
pkg install -y mariadb redis nodejs curl tmux python unzip zip procps iproute2 net-tools termux-api
pip install --break-system-packages flask 2>/dev/null || pip install flask

# ---- API ------------------------------------------------------------
cd "$BASE/source"

npm install --no-audit --no-fund

# device IP into host.json (replaces any IPv4 that is there)
HOST_IP="${HOST_IP:-$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p' | head -n1)}"
[ -n "$HOST_IP" ] || HOST_IP="$(ifconfig 2>/dev/null | sed -n 's/.*inet \(192\.168\.[0-9.]*\|10\.[0-9.]*\|172\.[0-9.]*\).*/\1/p' | head -n1)"
[ -n "$HOST_IP" ] || HOST_IP="127.0.0.1"
sed -i -E "s#[0-9]{1,3}(\.[0-9]{1,3}){3}#$HOST_IP#g" src/config/host.json

# start.sh / stop.sh (only created when missing)
if [ ! -f start.sh ]; then
cat > start.sh <<'EOS'
#!/data/data/com.termux/files/usr/bin/bash
cd "$(dirname "$0")"
LOGDIR="$PWD/logs"; mkdir -p "$LOGDIR" "$PWD/.redis"
cfg() { node -p "require('./src/config/database.json').$1"; }
ADMIN="$(command -v mariadb-admin || command -v mysqladmin)"
SAFE="$(command -v mariadbd-safe || command -v mysqld_safe)"
command -v termux-wake-lock >/dev/null 2>&1 && termux-wake-lock
if ! "$ADMIN" ping --silent >/dev/null 2>&1; then
  nohup "$SAFE" --bind-address=127.0.0.1 --port=3306 >"$LOGDIR/mariadb.log" 2>&1 &
  for i in $(seq 1 60); do "$ADMIN" ping --silent >/dev/null 2>&1 && break; sleep 1; done
  "$ADMIN" ping --silent >/dev/null 2>&1 || exit 1
fi
if ! redis-cli -h 127.0.0.1 -p 6379 ping 2>/dev/null | grep -q PONG; then
  redis-server --daemonize yes --bind 127.0.0.1 --protected-mode yes --port 6379 \
    --dir "$PWD/.redis" --save "" --appendonly no --logfile "$LOGDIR/redis.log"
  READY=0
  for i in $(seq 1 15); do
    if redis-cli -h 127.0.0.1 -p 6379 ping 2>/dev/null | grep -q PONG; then READY=1; break; fi
    sleep 1
  done
  [ "$READY" -eq 1 ] || { echo "Redis failed; check $LOGDIR/redis.log"; exit 1; }
fi
[ "$1" = "--services-only" ] && exit 0
exec node src/app.js
EOS
fi
if [ ! -f stop.sh ]; then
cat > stop.sh <<'EOS'
#!/data/data/com.termux/files/usr/bin/bash
cd "$(dirname "$0")"
cfg() { node -p "require('./src/config/database.json').$1"; }
redis-cli -h 127.0.0.1 -p 6379 shutdown nosave 2>/dev/null
"$(command -v mariadb-admin || command -v mysqladmin)" -uroot -p"$(cfg mariadb.password)" shutdown 2>/dev/null
command -v termux-wake-unlock >/dev/null 2>&1 && termux-wake-unlock
exit 0
EOS
fi
chmod +x start.sh stop.sh

# ---- MariaDB: init, root password, database, tables ------------------
if [ ! -d "$PREFIX/var/lib/mysql/mysql" ]; then
  "$(command -v mariadb-install-db || command -v mysql_install_db)" --auth-root-authentication-method=normal
fi
./start.sh --services-only

DB_NAME="$(node -p "require('./src/config/database.json').mariadb.database")"
DB_PASS="$(node -p "require('./src/config/database.json').mariadb.password")"
MYSQL="$(command -v mariadb || command -v mysql)"
sql() { "$MYSQL" -uroot -p"$DB_PASS" "$@"; }

if ! sql -e "SELECT 1" >/dev/null 2>&1; then
  "$MYSQL" -uroot -e "
    ALTER USER 'root'@'localhost' IDENTIFIED BY '$DB_PASS';
    CREATE USER IF NOT EXISTS 'root'@'127.0.0.1' IDENTIFIED BY '$DB_PASS';
    GRANT ALL PRIVILEGES ON *.* TO 'root'@'127.0.0.1' WITH GRANT OPTION;
    FLUSH PRIVILEGES;"
fi

sql -e "CREATE DATABASE IF NOT EXISTS \`$DB_NAME\` CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;"
for f in mariadb/templates/*.sql; do
  sed -E 's/^CREATE TABLE /CREATE TABLE IF NOT EXISTS /' "$f" | sql "$DB_NAME"
done

# ---- permissions -----------------------------------------------------
cd server
chmod +x *
cd ..
chmod +x *
cd ..
chmod +x *