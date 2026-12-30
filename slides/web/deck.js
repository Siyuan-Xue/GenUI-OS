/* 放映引擎:翻页、分步动画、演讲者视图。
 *
 * 按苹果发布会的标准:画面上没有推导链、页码、页脚,页码和讲稿只在演讲者视图里。
 * 一个场景(scene)可以占好几页,每一下点击是一步(beat)。场景是 t 的函数:第 n 步就是 t = n,
 * 翻页时把 t 从当前值平滑推到目标值;进入新场景时 t 从 -1 走到 0(入场动画)。
 *   scene = { id, part, entrance, beats: [{ page, title, notes, dur }], mount: async (layer, ctx) => ({ draw(t), tick?(now), enter?(), leave?() }) }
 *   beat.page   页码(和 PPT 版的页对应;同一页的几步页码相同;封面是 0)
 *   beat.title  这一页的标题(演讲者视图里显示;画面上的标题由场景自己排)
 *   beat.notes  讲稿(演讲者视图和 PPT 备注都从这里取)
 *   beat.dur    走到这一步用多少秒(默认 1.1)
 *
 * 键盘:→ ↓ 空格 PageDown 回车 下一步;← ↑ PageUp 上一步;Home / End;F 全屏;P 打开演讲者视图。
 * 地址里的 #12 是第 12 步(从 1 数),刷新后停在原处。?export 用于导出 PPT:没有动画,window.DECK.goto(i) 直接到位。 */
import { clamp01, inOut, out } from './kit.js';

const W = 1920, H = 1080;

export async function createDeck(stage, scenes, ctx = {}) {
  const exportMode = new URLSearchParams(location.search).has('export');
  const beats = [];
  scenes.forEach((sc, si) => sc.beats.forEach((b, step) => beats.push({ ...b, si, step })));
  let lastTitle = '', lastPage = 0;
  for (const b of beats) {
    if (b.page === undefined) b.page = lastPage;
    if (b.title === undefined) b.title = b.page === lastPage ? lastTitle : '';
    lastPage = b.page; lastTitle = b.title;
  }
  const pageCount = Math.max(...beats.map((b) => (typeof b.page === 'number' ? b.page : 0)));

  // 画布按窗口等比缩放
  const fit = () => {
    const s = Math.min(innerWidth / W, innerHeight / H);
    stage.style.transform = `translate(${((innerWidth - W * s) / 2).toFixed(1)}px, ${((innerHeight - H * s) / 2).toFixed(1)}px) scale(${s})`;
  };
  addEventListener('resize', fit);
  fit();

  // 每个场景一层,全部先挂好(翻页时不用等)
  const layers = scenes.map((sc) => {
    const el = document.createElement('div');
    el.className = 'dk-scene';
    el.dataset.scene = sc.id;
    stage.appendChild(el);
    return el;
  });
  await document.fonts.ready;
  await Promise.all([document.fonts.load('600 40px Inter'), document.fonts.load('400 40px "Songti SC"'), document.fonts.load('600 40px "PingFang SC"')]).catch(() => {});
  const inst = [];
  for (let i = 0; i < scenes.length; i++) inst[i] = await scenes[i].mount(layers[i], { ...ctx, W, H });

  /* ---------- 状态 ---------- */
  let idx = -1, curSi = -1, t = 0;
  let tween = null;                 // { from, to, start, dur }
  const fades = new Map();          // layer → { from, to, start, dur, done }
  const now = () => performance.now() / 1000;
  const listeners = new Set();

  function setFade(si, to, dur, done) {
    const el = layers[si];
    const from = Number(el.style.opacity || 0);
    if (dur <= 0) { el.style.opacity = to; if (to > 0) el.classList.add('on'); else el.classList.remove('on'); done && done(); fades.delete(si); return; }
    el.classList.add('on');
    fades.set(si, { from, to, start: now(), dur, done });
  }

  function goto(i, { instant = false } = {}) {
    i = Math.max(0, Math.min(beats.length - 1, i));
    if (i === idx && !instant) return;
    const b = beats[i], prev = beats[idx];
    const forward = idx < 0 || i > idx;
    instant = instant || exportMode;
    if (b.si !== curSi) {
      // 换场景:旧的淡出,新的淡入;往前走时新场景从 -1 走到 0(入场),往回走时直接停在那一步
      const old = curSi;
      if (old >= 0) setFade(old, 0, instant ? 0 : 0.38, () => inst[old].leave && inst[old].leave());
      curSi = b.si;
      const sc = scenes[b.si];
      const entering = forward && b.step === 0 && sc.entrance !== false && !instant;
      t = entering ? -1 : b.step;
      tween = entering ? { from: -1, to: 0, start: now() + 0.12, dur: b.dur ?? 1.1 } : null;
      if (!entering && forward && !instant && b.step > 0) { t = b.step - 1; tween = { from: t, to: b.step, start: now(), dur: b.dur ?? 1.1 }; }
      inst[b.si].enter && inst[b.si].enter({ instant, forward });
      inst[b.si].draw(t);
      setFade(b.si, 1, instant ? 0 : 0.5);
    } else {
      const to = b.step;
      if (instant) { t = to; tween = null; }
      else tween = { from: t, to, start: now(), dur: forward ? (b.dur ?? 1.1) * Math.max(1, Math.abs(to - t) * 0.7) : 0.55 };
    }
    idx = i;
    if (!exportMode && location.hash !== '#' + (i + 1)) history.replaceState(null, '', '#' + (i + 1));
    if (instant) inst[curSi].draw(t);
    listeners.forEach((f) => f(i));
    if (prev !== undefined || true) channel && channel.postMessage({ type: 'state', idx: i });
  }
  const next = () => goto(idx + 1);
  const prev = () => goto(idx - 1);

  /* ---------- 每一帧 ---------- */
  function frame() {
    const n = now();
    if (tween && n >= tween.start) {
      const k = clamp01((n - tween.start) / tween.dur);
      t = tween.from + (tween.to - tween.from) * inOut(k);
      if (k >= 1) { t = tween.to; tween = null; }
    }
    if (curSi >= 0) { inst[curSi].draw(t); inst[curSi].tick && inst[curSi].tick(n, t); }
    for (const [si, f] of fades) {
      const k = clamp01((n - f.start) / f.dur);
      const o = f.from + (f.to - f.from) * out(k);
      layers[si].style.opacity = o.toFixed(3);
      if (si !== curSi && inst[si].tick) inst[si].tick(n, null);
      if (k >= 1) { fades.delete(si); if (f.to === 0) layers[si].classList.remove('on'); f.done && f.done(); }
    }
    requestAnimationFrame(frame);
  }
  if (!exportMode) requestAnimationFrame(frame);

  /* ---------- 操作 ---------- */
  addEventListener('keydown', (e) => {
    if (e.metaKey || e.ctrlKey || e.altKey) return;
    const k = e.key;
    if (['ArrowRight', 'ArrowDown', 'PageDown', ' ', 'Enter'].includes(k)) { e.preventDefault(); next(); }
    else if (['ArrowLeft', 'ArrowUp', 'PageUp', 'Backspace'].includes(k)) { e.preventDefault(); prev(); }
    else if (k === 'Home') goto(0);
    else if (k === 'End') goto(beats.length - 1);
    else if (k === 'f' || k === 'F') { document.fullscreenElement ? document.exitFullscreen() : document.documentElement.requestFullscreen(); }
    else if (k === 'p' || k === 'P') window.open(location.pathname + '?presenter', 'genui-presenter', 'width=1280,height=760');
  });
  stage.addEventListener('click', (e) => { if (!e.target.closest('video')) next(); });
  let idleT = 0;
  addEventListener('mousemove', () => { document.body.classList.remove('hide-cursor'); clearTimeout(idleT); idleT = setTimeout(() => document.body.classList.add('hide-cursor'), 1800); });

  // 演讲者视图(另一个窗口)和这里互相同步
  const channel = 'BroadcastChannel' in window ? new BroadcastChannel('genui-deck') : null;
  if (channel) channel.onmessage = (m) => {
    if (m.data.type === 'goto') goto(m.data.idx);
    if (m.data.type === 'hello') channel.postMessage({ type: 'state', idx });
  };

  const start = Number((location.hash || '').slice(1)) || 1;
  goto(start - 1, { instant: true });
  addEventListener('hashchange', () => { const n = Number(location.hash.slice(1)); if (n && n - 1 !== idx) goto(n - 1, { instant: true }); });

  const api = { beats, scenes, goto, next, prev, get idx() { return idx; }, onChange: (f) => listeners.add(f), pageCount, ready: Promise.resolve() };
  window.DECK = api;
  return api;
}

/* ---------- 演讲者视图:讲稿、下一步、计时(用 P 键从放映窗口打开) ---------- */
export function presenterView(root, beats, pageCount) {
  document.body.classList.add('presenter');
  root.innerHTML = `<div class="pv"><div class="bar"><b class="clock">0:00</b><span class="where"></span><span>目标 5:00</span><button class="reset">计时归零</button></div>
    <div class="notes"></div><div class="side"><div class="nx"><b>下一步</b><span class="nxt"></span></div><div class="nx"><b>操作</b>← → 翻页,点这个窗口也能翻;计时从第一次翻页开始</div></div></div>`;
  const ch = new BroadcastChannel('genui-deck');
  let idx = 0, t0 = null;
  const $ = (s) => root.querySelector(s);
  const show = () => {
    const b = beats[idx], n = beats[idx + 1];
    $('.where').textContent = `${b.page === 0 ? '封面' : typeof b.page === 'number' ? `第 ${b.page} 页 / 共 ${pageCount} 页` : b.page} · 第 ${idx + 1} 步`;
    $('.notes').innerHTML = `<div class="pg">${b.title || ''}</div>` + (b.notes || '(这一步不用说话)').split('\n').map((p) => `<p>${p}</p>`).join('');
    $('.nxt').textContent = n ? (n.notes || '').split('\n')[0].slice(0, 60) + (n.page !== b.page ? `(翻到第 ${n.page} 页)` : '') : '结束';
  };
  ch.onmessage = (m) => { if (m.data.type === 'state') { idx = m.data.idx; if (t0 === null && idx > 0) t0 = Date.now(); show(); } };
  ch.postMessage({ type: 'hello' });
  addEventListener('keydown', (e) => {
    if (['ArrowRight', 'ArrowDown', 'PageDown', ' ', 'Enter'].includes(e.key)) { e.preventDefault(); ch.postMessage({ type: 'goto', idx: idx + 1 }); }
    if (['ArrowLeft', 'ArrowUp', 'PageUp'].includes(e.key)) { e.preventDefault(); ch.postMessage({ type: 'goto', idx: idx - 1 }); }
  });
  $('.reset').onclick = (e) => { e.stopPropagation(); t0 = Date.now(); };
  setInterval(() => {
    const s = t0 === null ? 0 : Math.floor((Date.now() - t0) / 1000);
    const c = $('.clock');
    c.textContent = `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
    c.classList.toggle('over', s > 300);
  }, 250);
  show();
}
