#!/data/data/com.termux/files/usr/bin/bash
set -e

ROOT="$HOME/ggbox-bg2019fixes"
OLD="$HOME/bg2019fixes"

echo "========== GGBOX INSTALLER =========="

cd "$ROOT"

echo "[1/6] Building GGBox..."
npm install
npm run build

echo "[2/6] Finding existing Express app..."
APP="$OLD/source/src/app.js"

if [ ! -f "$APP" ]; then
  APP="$(find "$OLD" -maxdepth 6 -type f -name app.js -not -path '*/node_modules/*' | head -1)"
fi

if [ -z "$APP" ] || [ ! -f "$APP" ]; then
  echo "ERROR: Express app.js not found. Nothing changed."
  exit 1
fi

echo "Found: $APP"

echo "[3/6] Checking Express app..."
if ! grep -Eq 'express\(\)' "$APP"; then
  echo "Cannot safely identify Express app. Nothing changed."
  exit 1
fi

if grep -q 'GGBOX_DASHBOARD_INTEGRATION' "$APP"; then
  echo "GGBox integration already exists."
  exit 0
fi

echo "[4/6] Backing up app..."
cp "$APP" "$APP.ggbox-backup"

echo "[5/6] Adding dashboard route..."
cat > "$ROOT/ggbox-middleware.js" <<'JS'
const express = require('express');
const path = require('path');

module.exports = function(app) {
  const dist = path.join(process.env.HOME, 'ggbox-bg2019fixes', 'dist');

  app.use('/ggbox-assets', express.static(dist));

  app.get(['/ggbox', '/ggbox/'], (req, res) => {
    res.sendFile(path.join(dist, 'index.html'));
  });
};
JS

python - "$APP" "$ROOT/ggbox-middleware.js" <<'PY'
import sys
from pathlib import Path

app = Path(sys.argv[1])
middleware = sys.argv[2]
source = app.read_text()

lines = source.splitlines(True)

for i, line in enumerate(lines):
    if 'express()' in line and ('app =' in line or 'app=' in line):
        lines.insert(i + 1,
            "\n// GGBOX_DASHBOARD_INTEGRATION\n"
            "require(" + repr(middleware) + ")(app);\n")
        app.write_text(''.join(lines))
        print("GGBox route inserted.")
        break
else:
    print("Could not safely find app initialization.")
    raise SystemExit(1)
PY

echo "[6/6] Checking dashboard files..."
test -f "$ROOT/dist/index.html"
test -f "$ROOT/ggbox-middleware.js"

echo
echo "========== READY =========="
echo "Dashboard: http://127.0.0.1:7999/ggbox"
echo "Backup: $APP.ggbox-backup"
echo
echo "Your existing Express process was NOT stopped."
echo "Restart the existing server with its original startup script"
echo "to activate the new dashboard route."
