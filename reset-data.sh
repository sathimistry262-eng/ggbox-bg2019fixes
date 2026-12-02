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
# Wipes ALL player data so the server starts completely fresh:
#   - every row of every table in the MariaDB database (accounts, profiles, wealth, friends,
#     clans, mail, dressing, ...) - the tables themselves are kept
#   - the whole Redis cache (login tokens, game tokens)
#   - game backend data (server/db.json, server/game.db)
#   - files uploaded by players (database/files/<timestamp>-<timestamp>.<ext>)
# Usage: bash reset-data.sh          (asks for confirmation)
#        bash reset-data.sh --yes    (no question)
cd "$(dirname "$(readlink -f "$0")")/source"

if [ "$1" != "--yes" ]; then
  printf "This deletes ALL accounts and player data. Type YES to continue: "
  read -r ANSWER
  [ "$ANSWER" = "YES" ] || { echo "Cancelled."; exit 1; }
fi

cfg() { node -p "require('./src/config/database.json').$1"; }
DB_NAME="$(cfg mariadb.database)"
DB_PASS="$(cfg mariadb.password)"
MYSQL="$(command -v mariadb || command -v mysql)"

# make sure MariaDB / Redis are up
./start.sh --services-only 2>/dev/null || bash ../run.sh --services-only

# 1) MariaDB: truncate every table
TABLES="$("$MYSQL" -uroot -p"$DB_PASS" -N -B -e "SHOW TABLES" "$DB_NAME")"
SQL="SET FOREIGN_KEY_CHECKS=0;"
for t in $TABLES; do SQL="$SQL TRUNCATE TABLE \`$t\`;"; done
SQL="$SQL SET FOREIGN_KEY_CHECKS=1;"
"$MYSQL" -uroot -p"$DB_PASS" "$DB_NAME" -e "$SQL" && echo "[*] MariaDB: all tables emptied"

# 2) Redis
redis-cli -h 127.0.0.1 -p 6379 FLUSHALL >/dev/null && echo "[*] Redis: flushed"

# 3) Game backend data
printf '{\n  "users": {},\n  "mails": {},\n  "reports": {},\n  "games": {}\n}\n' > server/db.json
rm -f server/game.db
echo "[*] Game backend data cleared"

# 4) Player uploads
find database/files -maxdepth 1 -type f -name '[0-9]*-[0-9]*.*' -delete
echo "[*] Uploaded files removed"
echo "Done. Restart the servers to apply."
