// 把论文插图截成 PNG。和 design/visual/styleframes/render.mjs 同一个做法(本机 Chrome、只用 Node 自带的功能),
// 区别是只截 #root 这一块,按 2.5 倍分辨率。先在仓库根目录起服务器:python3 design/visual/styleframes/serve.py 8010
//
//   node paper/figures/src/render.mjs <图名> [<图名> ...]        输出 paper/figures/<图名>.png
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const OUT = join(dirname(fileURLToPath(import.meta.url)), '..');
const names = process.argv.slice(2);
const SCALE = +(process.env.SCALE || 2.5);
const CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const port = 9300 + Math.floor(Math.random() * 600);
const profile = mkdtempSync(join(tmpdir(), 'genui-paper-'));
const chrome = spawn(CHROME, ['--headless=new', '--use-angle=metal', '--hide-scrollbars', `--remote-debugging-port=${port}`,
  `--user-data-dir=${profile}`, '--window-size=1400,1000', 'about:blank'], { stdio: 'ignore' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function target() {
  for (let i = 0; i < 100; i++) {
    try {
      const list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
      const page = list.find((t) => t.type === 'page');
      if (page) return page.webSocketDebuggerUrl;
    } catch { /* 还没起来 */ }
    await sleep(100);
  }
  throw new Error('Chrome 没有启动');
}

try {
  const ws = new WebSocket(await target());
  await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
  let id = 0;
  const pending = new Map();
  const logs = [];
  ws.onmessage = (e) => {
    const m = JSON.parse(e.data);
    if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); }
    if (m.method === 'Runtime.exceptionThrown') logs.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text);
    if (m.method === 'Runtime.consoleAPICalled' && (m.params.type === 'error' || m.params.type === 'warning')) logs.push(m.params.args.map((a) => a.value ?? a.description).join(' '));
  };
  const send = (method, params = {}) => new Promise((r) => { const n = ++id; pending.set(n, r); ws.send(JSON.stringify({ id: n, method, params })); });
  const evalv = async (expression) => (await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true })).result?.result?.value;

  await send('Page.enable');
  await send('Runtime.enable');
  for (const name of names) {
    logs.length = 0;
    await send('Emulation.setDeviceMetricsOverride', { width: 1400, height: 1000, deviceScaleFactor: SCALE, mobile: false });
    await send('Page.navigate', { url: name === 'device' ? 'http://localhost:8010/paper/figures/src/device.html' : `http://localhost:8010/paper/figures/src/fig.html?fig=${encodeURIComponent(name)}` });
    await sleep(300);
    let ok = false;
    for (let i = 0; i < 300 && !ok; i++) { await sleep(200); ok = (await evalv("document.documentElement.dataset.ready2d === '1'")) === true; }
    if (!ok) { console.error(`✗ ${name}: 60 秒内没有就绪`, logs.join(' | ')); continue; }
    const bad = await evalv(`[...document.images].filter((i) => i.offsetParent && !(i.complete && i.naturalWidth)).map((i) => i.src.split('/').pop())`);
    if (bad && bad.length) { console.error(`✗ ${name}: 图片没加载出来`, bad.join(', ')); continue; }
    const r = await evalv(`(() => { const b = document.getElementById('root').getBoundingClientRect(); return { x: b.left, y: b.top, w: Math.ceil(b.width), h: Math.ceil(b.height) }; })()`);
    await send('Emulation.setDeviceMetricsOverride', { width: Math.max(1400, r.w + 40), height: Math.max(1000, r.h + 40), deviceScaleFactor: SCALE, mobile: false });
    await sleep(500);
    const shot = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: true, clip: { x: r.x, y: r.y, width: r.w, height: r.h, scale: 1 } });
    writeFileSync(join(OUT, `${name}.png`), Buffer.from(shot.result.data, 'base64'));
    console.log(`✓ ${name} ${r.w}×${r.h}` + (logs.length ? '  提示:' + logs.join(' | ') : ''));
  }
  ws.close();
} catch (e) {
  console.error(e.message);
  process.exitCode = 1;
} finally {
  chrome.kill();
  await sleep(300);
  rmSync(profile, { recursive: true, force: true });
}
