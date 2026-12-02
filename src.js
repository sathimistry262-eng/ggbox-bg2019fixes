
import './style.css';

document.querySelector('#app').innerHTML = `
<h1>GGBOX</h1>
<h2>Gaming Cloud Dashboard</h2>
<div class="card">
<h3>Vercel Website</h3><p>Online</p>
</div>
<div class="card">
<h3>F22 Backend</h3><p id="status">Checking...</p>
</div>`;

fetch('/ggbox-api/health').then(r=>r.json()).then(d=>{
document.querySelector('#status').textContent=d.status;
}).catch(()=>{
document.querySelector('#status').textContent='Unavailable';
});
