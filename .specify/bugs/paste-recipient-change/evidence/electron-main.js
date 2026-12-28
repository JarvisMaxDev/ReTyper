const { app, BrowserWindow, clipboard } = require('electron');
const { execFileSync } = require('child_process'); const fs = require('fs');
const sleep = ms => new Promise(r => setTimeout(r, ms));
const html = `<meta charset=utf-8><textarea id=ta rows=2 cols=40></textarea><br><input id=inp size=40><div id=ce contenteditable style="border:1px solid;min-height:30px"></div>
<div id=re contenteditable style="border:1px solid;min-height:30px"></div><div id=bar></div><input id=other value=other><script>
document.addEventListener('selectionchange',()=>{ if(document.activeElement.id==='re'){ document.getElementById('bar').innerHTML='<button>b'+Date.now()+'</button>'; const r=document.getElementById('re'); r.setAttribute('aria-label','l'+Date.now()); r.className='c'+(Date.now()%7);} });
window.jump=false; document.addEventListener('copy',()=>{ if(window.jump) setTimeout(()=>document.getElementById('other').focus(),20); });
</script>`;
const set = (id, text, a, b) => `(()=>{window.jump=false;const e=document.getElementById('${id}');document.getElementById('other').value='other';
 if('value' in e){e.value=${JSON.stringify(text)};e.focus();e.setSelectionRange(${a},${b});}else{e.textContent=${JSON.stringify(text)};e.focus();const n=e.firstChild,r=document.createRange();r.setStart(n,${a});r.setEnd(n,${b});const s=getSelection();s.removeAllRanges();s.addRange(r);}})()`;
app.whenReady().then(async () => {
  const w = new BrowserWindow({ width: 700, height: 400 }); await w.loadURL('data:text/html;charset=utf-8,' + encodeURIComponent(html));
  app.focus({ steal: true }); w.focus(); await sleep(1500); const js = c => w.webContents.executeJavaScript(c); const out = [];
  const cases = [['ta','ghbdtn',6,6,'привет'],['ta','abc ghbdtn xyz',4,10,'abc привет xyz'],['inp','ghbdtn',6,6,'привет'],['ce','ghbdtn',6,6,'привет'],['ce','abc ghbdtn xyz',4,10,'abc привет xyz'],['re','ghbdtn',6,6,'привет'],['re','abc ghbdtn xyz',4,10,'abc привет xyz'],['jump','ghbdtn',0,6,'ghbdtn']];
  for (let round = 0; round < 3; round++) for (const [k, t, a, b, want] of cases) {
    const id = k === 'jump' ? 'ta' : k; await js(set(id, t, a, b)); if (k === 'jump') await js('window.jump=true;0');
    await clipboard.writeText('sentinel'); await sleep(150); if (!w.isFocused()) { out.push('SETUP not focused'); break; }
    fs.writeFileSync(process.env.GO,'1'); while(fs.existsSync(process.env.GO)) await sleep(20); await sleep(round === 0 && out.length === 0 ? 3000 : 1800);
    const got = await js(`(()=>{const e=document.getElementById('${id}');return ('value' in e)?e.value:e.textContent})()`), other = await js(`document.getElementById('other').value`), clip = await clipboard.readText();
    out.push(`${got === want && other === 'other' && clip === 'sentinel' ? 'PASS' : 'FAIL'} ${round} ${k} "${t}"[${a},${b}] -> "${got}" other=${other} clip=${clip}`);
  }
  fs.writeFileSync(process.env.OUT, out.join('\n') + '\n'); app.quit();
});
