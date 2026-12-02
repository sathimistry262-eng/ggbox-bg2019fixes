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
# =====================================================================
#  Game servers helper for Termux
#  Run it from anywhere:
#    bash games.sh setup            install tmux/python/flask, fix permissions
#    bash games.sh list             show all games and their numbers
#    bash games.sh start 0 3        start games number 0 and 3 (+ backends)
#    bash games.sh start all        start every game
#    bash games.sh status           show running sessions
#    bash games.sh stop 3           stop game 3  (stop all = stop everything)
# =====================================================================
if [ -d "$PWD/server" ]; then ROOT="$PWD"; else ROOT="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"; fi
SRV="$ROOT/server"

# number  port  gameId  name
GAMES=(
"0 19130 g1014 JailBreak"
"1 19131 g1008_4 BedWars(4)"
"2 19132 g1008 BedWars"
"3 19133 g1001 SurvivalGame"
)
LAST=$(( ${#GAMES[@]} - 1 ))

say() { echo -e "\033[1;32m[*] $*\033[0m"; }
die() { echo -e "\033[1;31m[!] $*\033[0m"; exit 1; }
[ -d "$SRV" ] || die "Folder 'server' not found next to games.sh."

resolve() {  # "all" or numbers -> list of numbers
  if [ "$1" = "all" ]; then seq 0 "$LAST"; else echo "$@"; fi
}

case "$1" in
setup)
  say "Installing tmux, python, flask..."
  pkg install -y tmux python
  pip install flask
  chmod +x "$SRV/GameServer" "$SRV"/*.sh
  say "Setup done. Try: bash games.sh list"
  ;;
list)
  printf "%-4s %-6s %-8s %s\n" "NUM" "PORT" "ID" "GAME"
  for g in "${GAMES[@]}"; do set -- $g; printf "%-4s %-6s %-8s %s\n" "$1" "$2" "$3" "$4"; done
  ;;
start)
  shift; [ $# -ge 1 ] || die "Usage: bash games.sh start <numbers...|all>"
  cd "$SRV"
  command -v termux-wake-lock >/dev/null 2>&1 && termux-wake-lock
  # backends the GameServer talks to: inner.py (7980, rewards/users) and localdb.py (8079, game data/ranks)
  tmux has-session -t inner   2>/dev/null || { tmux new-session -d -s inner   "python inner.py";   say "started inner.py (7980)"; }
  tmux has-session -t localdb 2>/dev/null || { tmux new-session -d -s localdb "python localdb.py"; say "started localdb.py (8079)"; }
  for n in $(resolve "$@"); do
    [ -f "runserver$n.sh" ] || { echo "skip $n (no runserver$n.sh)"; continue; }
    tmux has-session -t "py_$n" 2>/dev/null || tmux new-session -d -s "py_$n" "python monitor.py $((9900 + n))"
    tmux has-session -t "sh_$n" 2>/dev/null || tmux new-session -d -s "sh_$n" "bash runserver$n.sh"
    say "started game $n (${GAMES[$n]})"
  done
  ;;
stop)
  shift; [ $# -ge 1 ] || die "Usage: bash games.sh stop <numbers...|all>"
  for n in $(resolve "$@"); do
    tmux kill-session -t "sh_$n" 2>/dev/null
    tmux kill-session -t "py_$n" 2>/dev/null
    pkill -f "GameServer.*\"port\":$((19130 + n))," 2>/dev/null
  done
  if [ "$1" = "all" ]; then tmux kill-session -t inner 2>/dev/null; tmux kill-session -t localdb 2>/dev/null; fi
  say "stopped"
  ;;
status)
  tmux ls 2>/dev/null || echo "nothing is running"
  ;;
*)
  sed -n '2,12p' "$0"
  ;;
esac
