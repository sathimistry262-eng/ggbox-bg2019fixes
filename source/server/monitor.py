
# Resolve static assets from <project>/static (not source/static).
from pathlib import Path
_PROJECT_ROOT = next(
    (parent for parent in Path(__file__).resolve().parents if (parent / "static").is_dir()),
    Path(__file__).resolve().parent,
)
STATIC_DIR = _PROJECT_ROOT / "static"

# Minimal TCP listener the GameServer connects to for its "monitoraddr" heartbeat.
# Usage: python monitor.py <port>
import socket, sys

port = int(sys.argv[1])
s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", port))
s.listen()

while True:
    try:
        s.accept()
    except Exception:
        pass
