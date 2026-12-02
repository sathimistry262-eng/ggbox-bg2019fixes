#!/bin/bash
# Resolve the project-level static directory (<project>/static),
# even when this script lives under <project>/source/ or source/server/.
_SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
PROJECT_ROOT="$_SCRIPT_DIR"
while [ ! -d "$PROJECT_ROOT/static" ] && [ "$PROJECT_ROOT" != "/" ]; do
  PROJECT_ROOT="$(dirname "$PROJECT_ROOT")"
done
STATIC_DIR="$PROJECT_ROOT/static"
export PROJECT_ROOT STATIC_DIR
# Starts every game server (and its monitor listener) in its own tmux session.
cd "$(dirname "$0")"
LAST=3

for i in $(seq 0 $LAST); do
    tmux new-session -d -s "py_$i" "python monitor.py $((9900 + i))"
    tmux new-session -d -s "sh_$i" "bash runserver${i}.sh"
    echo "Started sessions py_$i / sh_$i (runserver${i}.sh)"
done

echo "All game servers started in the background."
