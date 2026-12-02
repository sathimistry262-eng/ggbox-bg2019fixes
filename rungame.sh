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
# Starts the game backends (inner.py on 7980, localdb.py on 8079) and all game servers.
cd "$(dirname "$(readlink -f "$0")")/source/server"
chmod +x GameServer ./*.sh
python inner.py &
sleep 5
python localdb.py &
sleep 5
./runall.sh
