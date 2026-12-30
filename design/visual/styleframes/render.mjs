// 给样张截图:等页面报告"就绪"(字体、图片、玻璃都建好)之后再截,避免截到半成品。
// 只用 Node 自带的功能和本机的 Chrome,不需要装别的包。先在仓库根目录起本地服务器(端口按实际改)。
//
//   node design/visual/styleframes/render.mjs <网址> <输出.png> <宽> <高> [缩放=1] [就绪标志=ready2d]
//   node design/visual/styleframes/render.mjs "http://localhost:8010/design/visual/styleframes/index.html?view=2d" design/visual/styleframes/styleframes.png 3560 1250 1 ready2d
//   node design/visual/styleframes/render.mjs "http://localhost:8010/design/visual/styleframes/index.html?view=3d" design/visual/styleframes/phone3d.png 3120 1560 1 ready3d
//
// 就绪标志是页面在 <html> 上设的 data-ready2d / data-ready3d;多个用逗号分隔。每次用全新的浏览器配置,不读缓存。
// 有图片没加载出来时报错、不保存。服务器用同目录的 serve.py(python3 -m http.server 会丢请求)。
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const [url, out, w = '3120', h = '1250', scale = '1', flags = 'ready2d'] = process.argv.slice(2);
if (!url || !out) { console.error('用法见文件开头'); process.exit(2); }
const CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const port = 9300 + Math.floor(Math.random() * 600);
const profile = mkdtempSync(join(tmpdir(), 'genui-render-'));
const chrome = spawn(CHROME, ['--headless=new', '--use-angle=metal', '--hide-scrollbars', `--remote-debugging-port=${port}`,
  `--user-data-dir=${profile}`, `--window-size=${w},${h}`, `--force-device-scale-factor=${scale}`, 'about:blank'], { stdio: 'ignore' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function target() {
  for (let i = 0; i < 100; i++) {
    try {
      const list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
      const page = list.find((t) => t.type === 'page');
      if (page) return page.webSocketDebuggerUrl;
    } catch { /* 浏览器还没起来 */ }
    await sleep(100);
  }
  throw new Error('Chrome 没有启动');
}

try {
  const ws = new WebSocket(await target());
  await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
  let id = 0;
  const pending = new Map();
  ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); } };
  const send = (method, params = {}) => new Promise((r) => { const n = ++id; pending.set(n, r); ws.send(JSON.stringify({ id: n, method, params })); });

  await send('Page.enable');
  await send('Emulation.setDeviceMetricsOverride', { width: +w, height: +h, deviceScaleFactor: +scale, mobile: false });
  await send('Page.navigate', { url });
  const want = flags.split(',').map((f) => `document.documentElement.dataset.${f.trim()} === '1'`).join(' && ');
  let ok = false;
  for (let i = 0; i < 300 && !ok; i++) {            // 最多等 60 秒
    await sleep(200);
    const r = await send('Runtime.evaluate', { expression: want, returnByValue: true });
    ok = r.result && r.result.result && r.result.result.value === true;
  }
  if (!ok) throw new Error(`等了 60 秒,页面没有报告就绪(${flags})`);
  // 有图片没加载出来(缺图标)就不保存
  const broken = await send('Runtime.evaluate', { returnByValue: true,
    expression: `[...document.images].filter((i) => i.offsetParent && !(i.complete && i.naturalWidth)).map((i) => i.src.split('/').pop())` });
  const bad = broken.result.result.value || [];
  if (bad.length) throw new Error('这些图片没有加载出来,没有保存:' + bad.join(', '));
  await sleep(600);                                  // 再等几帧,让玻璃和 3D 画完
  const shot = await send('Page.captureScreenshot', { format: 'png' });
  writeFileSync(out, Buffer.from(shot.result.data, 'base64'));
  console.log('已保存', out);
  ws.close();
} catch (e) {
  console.error(e.message);
  process.exitCode = 1;
} finally {
  chrome.kill();
  await sleep(300);
  rmSync(profile, { recursive: true, force: true });
}
