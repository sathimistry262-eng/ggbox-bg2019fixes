#!/data/data/com.termux/files/usr/bin/bash
set -e

echo "===== GGBOX INSTALLER ====="

mkdir -p api public

cat > package.json <<'JSON'
{
  "name": "ggbox",
  "version": "1.0.0",
  "private": true,
  "scripts": {
    "dev": "vite --host 0.0.0.0",
    "build": "vite build"
  },
  "dependencies": {
    "vite": "latest"
  },
  "devDependencies": {}
}
JSON

cat > index.html <<'HTML'
<div id="app"></div>
<script type="module" src="/src.js"></script>
HTML

cat > src.js <<'JS'
import './style.css'

document.querySelector('#app').innerHTML = `
<div class="container">
  <header><h1>GGBOX</h1><span>GAMING CLOUD</span></header>
  <h2>Server Dashboard</h2>
  <section class="card">
    <h3>F22 Backend</h3>
    <p id="api">Checking backend...</p>
    <button onclick="checkAPI()">Refresh status</button>
  </section>
  <section class="card">
    <h3>Game Services</h3>
    <p>Game API: 8079</p>
    <p>Game servers: 19130–19133</p>
  </section>
  <footer>GGBox Cloud • Powered by Vercel</footer>
</div>`

window.checkAPI = async () => {
  const el = document.querySelector('#api')
  el.textContent = 'Checking...'
  try {
    const r = await fetch('/api/health')
    el.textContent = r.ok ? 'Backend connected' : 'Backend unavailable'
  } catch {
    el.textContent = 'Backend unavailable'
  }
}
JS

cat > style.css <<'CSS'
*{box-sizing:border-box}
body{margin:0;background:#080d1b;color:white;font-family:Arial}
.container{max-width:850px;margin:auto;padding:30px 20px}
header{display:flex;align-items:center;justify-content:space-between}
h1{color:#60a5fa;font-size:35px}
header span,footer{color:#94a3b8}
h2{margin-top:45px}
.card{background:#151f33;padding:24px;border:1px solid #263a5c;border-radius:15px;margin:18px 0}
button{background:#2563eb;color:white;border:0;border-radius:8px;padding:12px 18px}
footer{text-align:center;margin-top:45px}
CSS

cat > vercel.json <<'JSON'
{
  "rewrites": [
    {"source": "/api/health", "destination": "/api/health.js"}
  ]
}
JSON

mkdir -p api
cat > api/health.js <<'JS'
export default function handler(req, res) {
  res.status(200).json({
    project: "GGBox",
    status: "Vercel online",
    backend: "Not connected yet"
  })
}
JS

cat > .gitignore <<'EOF'
node_modules
dist
.env
