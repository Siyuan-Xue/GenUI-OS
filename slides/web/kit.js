/* 幻灯片里画图用的小工具:缓动、分段进度、字幕式大字、SVG 节点(人、媒介、AI、APP、胶囊)和箭头。
 * 胶囊和圆角矩形的外形取自 design/visual/squircle.js(连续曲率,不是"圆弧接直线")。
 * 每个场景都是"t 的函数":同一个 t 永远画出同一幅画面,翻页时由 deck.js 把 t 平滑地推到下一个整数。 */
export const clamp01 = (x) => Math.max(0, Math.min(1, x));
export const lerp = (a, b, k) => a + (b - a) * k;
export const inOut = (x) => { x = clamp01(x); return x < 0.5 ? 4 * x * x * x : 1 - (-2 * x + 2) ** 3 / 2; };
export const out = (x) => 1 - (1 - clamp01(x)) ** 3;
export const glide = (x) => 1 - (1 - clamp01(x)) ** 4;
/* t 从 a 走到 b 的进度(已缓动) */
export const seg = (t, a, b, f = inOut) => f(clamp01((t - a) / (b - a)));
/* 在 a 出现(用 da 时长),在 b 消失(用 db 时长):返回 0..1 */
export const span = (t, a, b = Infinity, da = 0.6, db = 0.45) => Math.min(seg(t, a, a + da, out), 1 - seg(t, b, b + db, inOut));

const NS = 'http://www.w3.org/2000/svg';
export function svgEl(tag, attrs = {}, parent = null) {
  const e = document.createElementNS(NS, tag);
  for (const k in attrs) e.setAttribute(k, attrs[k]);
  if (parent) parent.appendChild(e);
  return e;
}
export function htmlEl(tag, cls = '', inner = '', parent = null) {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (inner) e.innerHTML = inner;
  if (parent) parent.appendChild(e);
  return e;
}
const SQ = () => window.GenUISquircle;
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

export const INK = '#14181d';
export const LINE = 'rgba(20, 24, 29, 0.62)';
export const css = (name) => getComputedStyle(document.documentElement).getPropertyValue(name).trim();

/* 一个场景的 SVG 画布,带雾蓝的柔光滤镜 */
export function stageSVG(layer) {
  const svg = svgEl('svg', { class: 'dk-svg', viewBox: '0 0 1920 1080' }, layer);
  const defs = svgEl('defs', {}, svg);
  const f = svgEl('filter', { id: 'dk-glow-' + Math.random().toString(36).slice(2, 7), x: '-60%', y: '-60%', width: '220%', height: '220%' }, defs);
  svgEl('feGaussianBlur', { stdDeviation: 16 }, f);
  svg.glowId = f.id;
  return svg;
}

/* 摆放一个 SVG 组:中心 (x, y),缩放 s,不透明度 o */
export function place(g, x, y, s = 1, o = 1) {
  g.setAttribute('transform', `translate(${x.toFixed(2)} ${y.toFixed(2)}) scale(${s.toFixed(4)})`);
  g.setAttribute('opacity', clamp01(o).toFixed(3));
  g.style.display = o <= 0.001 ? 'none' : '';
}

/* ---------- 字幕式的大字:'|' 换行,'[ ]' 是关键词(雾蓝,底下一道底色)。逐字浮现,和开场视频同一做法 ---------- */
export function caption(parent, text, { cls = '', y = 540 } = {}) {
  const el = htmlEl('div', 'dk-cap ' + cls, '', parent);
  const chars = (s) => [...s].map((c) => `<span class="dk-ch">${esc(c)}</span>`).join('');
  el.innerHTML = text.split('|').map((line) => line.split(/(\[.+?\])/).map((p) => (/^\[.+\]$/.test(p) ? `<em>${chars(p.slice(1, -1))}</em>` : chars(p))).join('')).join('<br>');
  el.style.top = y + 'px';
  el.style.transform = 'translateY(-50%)';
  const chs = [...el.querySelectorAll('.dk-ch')], ems = [...el.querySelectorAll('em')];
  /* k:0 → 1 逐字出现,1 → 1.35 关键词底下的底色划过;gone:0 → 1 淡出 */
  el.set = (k, gone = 0) => {
    const n = chs.length, w = 0.42, st = n > 1 ? (1 - w) / (n - 1) : 0;
    chs.forEach((c, i) => {
      const e = out((k - i * st) / w);
      c.style.opacity = e.toFixed(3);
      c.style.filter = e >= 1 ? '' : `blur(${((1 - e) * 10).toFixed(2)}px)`;
      c.style.transform = e >= 1 ? '' : `translateY(${((1 - e) * 18).toFixed(1)}px)`;
    });
    const mk = seg(k, 1, 1.35, out) * 100;
    ems.forEach((m) => m.style.setProperty('--mk', mk.toFixed(1) + '%'));
    el.style.opacity = (1 - clamp01(gone)).toFixed(3);
    el.style.transform = `translateY(calc(-50% - ${(clamp01(gone) * 10).toFixed(1)}px))`;
    el.style.visibility = k <= 0 || gone >= 1 ? 'hidden' : '';
  };
  el.set(0);
  return el;
}

/* ---------- 胶囊节点:一行字,外形是连续曲率胶囊。labels 可以给两个,mix(k) 在两者之间过渡(宽度和文字) ---------- */
export function pill(svg, labels, { size = 34, h = 80, padX = 36, kind = 'plain', weight = 600, family = 'var(--font-cn)' } = {}) {
  const g = svgEl('g', {}, svg);
  const glow = kind === 'ai' ? svgEl('path', { fill: css('--agent'), opacity: 0.45, filter: `url(#${svg.glowId})` }, g) : null;
  const bg = svgEl('path', {
    fill: '#fff',
    stroke: kind === 'ai' ? css('--agent') : kind === 'ink' ? INK : 'rgba(20, 24, 29, 0.16)',
    'stroke-width': kind === 'ai' ? 2.5 : kind === 'ink' ? 2.5 : 1.5,
  }, g);
  if (kind === 'solid') { bg.setAttribute('fill', INK); bg.setAttribute('stroke', 'none'); }
  const color = kind === 'ai' ? css('--mist-800') : kind === 'solid' ? '#fff' : INK;
  const texts = [].concat(labels).map((s) => svgEl('text', {
    'text-anchor': 'middle', 'dominant-baseline': 'central', fill: color,
    style: `font: ${weight} ${size}px/1 ${family}; letter-spacing: 0.01em;`,
  }, g));
  [].concat(labels).forEach((s, i) => { texts[i].textContent = s; });
  const widths = texts.map((t) => t.getComputedTextLength() + 2 * padX);
  const node = { g, h, w: widths[0], kind };
  node.mix = (k = 0) => {
    const w = texts.length > 1 ? lerp(widths[0], widths[1], inOut(k)) : widths[0];
    node.w = w;
    const d = SQ().capsulePath(-w / 2, -h / 2, w, h);
    bg.setAttribute('d', d);
    if (glow) glow.setAttribute('d', d);
    if (texts.length > 1) { texts[0].setAttribute('opacity', (1 - clamp01(k * 1.6)).toFixed(3)); texts[1].setAttribute('opacity', clamp01(k * 1.6 - 0.6).toFixed(3)); }
  };
  node.mix(0);
  node.at = (x, y, s = 1, o = 1) => { node.x = x; node.y = y; node.s = s; place(g, x, y, s, o); return node; };
  node.half = () => [node.w / 2 * (node.s ?? 1), h / 2 * (node.s ?? 1)];
  return node;
}

/* ---------- 人:圆头加肩膀,墨黑描边。half 给箭头用 ---------- */
export function person(svg, label = '', { labelSize = 34 } = {}) {
  const g = svgEl('g', {}, svg);
  const a = { fill: '#fff', stroke: INK, 'stroke-width': 3, 'stroke-linejoin': 'round', 'stroke-linecap': 'round' };
  svgEl('path', { ...a, d: 'M -38 44 C -38 12 -21 2 0 2 C 21 2 38 12 38 44 Z' }, g);
  svgEl('circle', { ...a, cx: 0, cy: -28, r: 22 }, g);
  const txt = svgEl('text', { 'text-anchor': 'middle', y: 94, fill: INK, style: `font: 600 ${labelSize}px/1 var(--font-cn); letter-spacing: .02em;` }, g);
  const node = { g, txt };
  node.label = (s) => { txt.textContent = s; return node; };
  node.label(label);
  node.at = (x, y, s = 1, o = 1) => { node.x = x; node.y = y; node.s = s; place(g, x, y, s, o); return node; };
  node.half = () => [44 * (node.s ?? 1), 54 * (node.s ?? 1)];
  return node;
}

/* ---------- 媒介:一页纸(圆角矩形 + 三行字的线) ---------- */
export function doc(svg, label = '', { labelSize = 34 } = {}) {
  const g = svgEl('g', {}, svg);
  svgEl('path', { d: SQ().path(-50, -64, 100, 128, 30), fill: '#fff', stroke: INK, 'stroke-width': 3 }, g);
  const lines = svgEl('g', { stroke: INK, 'stroke-width': 3, 'stroke-linecap': 'round', opacity: 0.55 }, g);
  [[-30, 26], [-8, 26], [14, 12]].forEach(([y, hw]) => svgEl('path', { d: `M ${-26} ${y} H ${hw}` }, lines));
  const txt = svgEl('text', { 'text-anchor': 'middle', y: 114, fill: INK, style: `font: 600 ${labelSize}px/1 var(--font-cn); letter-spacing: .02em;` }, g);
  txt.textContent = label;
  const node = { g, txt };
  node.at = (x, y, s = 1, o = 1) => { node.x = x; node.y = y; node.s = s; place(g, x, y, s, o); return node; };
  node.half = () => [52 * (node.s ?? 1), 66 * (node.s ?? 1)];
  return node;
}

/* ---------- "?":换一种更适合 AI 的形式。雾蓝虚线的圆角矩形 ---------- */
export function unknown(svg) {
  const g = svgEl('g', {}, svg);
  svgEl('path', { d: SQ().path(-50, -64, 100, 128, 30), fill: 'rgba(149, 174, 197, 0.10)', stroke: css('--agent'), 'stroke-width': 2.5, 'stroke-dasharray': '7 8', 'stroke-linecap': 'round' }, g);
  const q = svgEl('text', { 'text-anchor': 'middle', 'dominant-baseline': 'central', fill: css('--mist-800'), style: 'font: 600 60px/1 "Inter", var(--font-num);' }, g);
  q.textContent = '?';
  const node = { g };
  node.at = (x, y, s = 1, o = 1) => { node.x = x; node.y = y; node.s = s; place(g, x, y, s, o); return node; };
  node.half = () => [52 * (node.s ?? 1), 66 * (node.s ?? 1)];
  return node;
}

/* AI 的标志:一颗四角星(原来是别家的标志,公开时换掉了) */
const OPENAI_PATH = 'M160 30 L192 128 L290 160 L192 192 L160 290 L128 192 L30 160 L128 128 Z';

/* ---------- AI:白底雾蓝描边圆章 + 柔光,里面放 ChatGPT 标志(与第 4 页 openai.svg 一致),让听众一眼认出 AI 技术。
 * 名字写在下面(和人、图标节点一样),sub 是它在这一步做的事(雾蓝小字,再下一行)。side(k) 把两行字从下面挪到右边 ---------- */
export function ai(svg, label = 'AI', { r = 56, sub = '' } = {}) {
  const g = svgEl('g', {}, svg);
  svgEl('circle', { r: r + 6, fill: css('--agent'), opacity: 0.36, filter: `url(#${svg.glowId})` }, g);
  svgEl('circle', { r, fill: '#ffffff', stroke: css('--agent'), 'stroke-width': r < 40 ? 2.4 : 3 }, g);
  const sc = (r * 1.32) / 320;
  svgEl('path', { d: OPENAI_PATH, fill: INK, transform: `translate(${(-160 * sc).toFixed(2)} ${(-160 * sc).toFixed(2)}) scale(${sc.toFixed(5)})` }, g);
  const t = svgEl('text', { 'text-anchor': 'middle', y: r + 50, fill: INK, style: 'font: 600 34px/1 "Inter", var(--font-cn); letter-spacing: .02em;' }, g);
  t.textContent = label;
  const subT = svgEl('text', { 'text-anchor': 'middle', y: r + 92, fill: css('--agent-ink'), style: 'font: 600 30px/1 var(--font-cn); letter-spacing: .02em;' }, g);
  subT.textContent = sub;
  const node = { g, subT, round: true };
  node.sub = (s, o = 1) => { subT.textContent = s; subT.setAttribute('opacity', clamp01(o).toFixed(3)); return node; };
  node.side = (k) => {
    const x = lerp(0, r + 30, k), a = k > 0.5 ? 'start' : 'middle';
    [[t, lerp(r + 50, 12, k)], [subT, lerp(r + 92, 48, k)]].forEach(([el, y]) => { el.setAttribute('x', x.toFixed(1)); el.setAttribute('y', y.toFixed(1)); el.setAttribute('text-anchor', a); });
    return node;
  };
  node.at = (x, y, s = 1, o = 1) => { node.x = x; node.y = y; node.s = s; place(g, x, y, s, o); return node; };
  node.half = () => [(r + 2) * (node.s ?? 1), (r + 2) * (node.s ?? 1)];
  return node;
}

/* ---------- APP:一个应用图标的轮廓 ---------- */
export function appTile(svg, { label = 'APP' } = {}) {
  const g = svgEl('g', {}, svg);
  svgEl('path', { d: SQ().path(-62, -62, 124, 124, 40), fill: '#fff', stroke: INK, 'stroke-width': 3 }, g);
  const t = svgEl('text', { 'text-anchor': 'middle', 'dominant-baseline': 'central', fill: INK, style: 'font: 600 32px/1 "Inter", var(--font-num); letter-spacing: 0.02em;' }, g);
  t.textContent = label;
  const node = { g };
  node.at = (x, y, s = 1, o = 1) => { node.x = x; node.y = y; node.s = s; place(g, x, y, s, o); return node; };
  node.half = () => [64 * (node.s ?? 1), 64 * (node.s ?? 1)];
  return node;
}

/* ---------- 箭头:从 a 指向 b,两端各让出节点的大小再留一点空。k 是画出来的进度 ---------- */
export function arrow(svg, { color = LINE, width = 3.6, gap = 20, head = 17, dash = false } = {}) {
  const attrs = { fill: 'none', stroke: color, 'stroke-width': width, 'stroke-linecap': 'round', 'stroke-linejoin': 'round' };
  const p = svgEl('path', attrs, svg);
  const hd = dash ? svgEl('path', attrs, svg) : null;
  if (dash) p.setAttribute('stroke-dasharray', '10 11');
  let pts = [], vis = 0;                                   // 画出来的路径(折线点)和不透明度,给 flow() 用
  const dots = [];
  const cut = (n, dx, dy) => {
    const [hw, hh] = n.half();
    if (n.round) return hw;
    const ax = Math.abs(dx), ay = Math.abs(dy);
    return Math.min(ax > 1e-6 ? hw / ax : Infinity, ay > 1e-6 ? hh / ay : Infinity);
  };
  return {
    el: p,
    between(a, b, k = 1, o = 1) {
      const dx = b.x - a.x, dy = b.y - a.y, L = Math.hypot(dx, dy) || 1, ux = dx / L, uy = dy / L;
      const ta = cut(a, ux, uy) + gap, tb = cut(b, ux, uy) + gap;
      this.line(a.x + ux * ta, a.y + uy * ta, b.x - ux * tb, b.y - uy * tb, k, o);
    },
    line(x1, y1, x2, y2, k = 1, o = 1) {
      k = clamp01(k);
      const ex = lerp(x1, x2, k), ey = lerp(y1, y2, k);
      const L = Math.hypot(x2 - x1, y2 - y1) || 1, ux = (x2 - x1) / L, uy = (y2 - y1) / L;
      pts = [[x1, y1], [ex, ey]]; vis = k <= 0 ? 0 : clamp01(o) * (k >= 1 ? 1 : 0);
      let d = `M ${x1.toFixed(1)} ${y1.toFixed(1)} L ${ex.toFixed(1)} ${ey.toFixed(1)}`;
      let headD = '';
      if (k > 0.05 && L * k > head) {
        const c = Math.cos(0.5), s = Math.sin(0.5);
        const bx = -ux, by = -uy;
        headD = `M ${(ex + head * (bx * c - by * s)).toFixed(1)} ${(ey + head * (bx * s + by * c)).toFixed(1)} L ${ex.toFixed(1)} ${ey.toFixed(1)} L ${(ex + head * (bx * c + by * s)).toFixed(1)} ${(ey + head * (-bx * s + by * c)).toFixed(1)}`;
      }
      const op = (k <= 0 ? 0 : clamp01(o)).toFixed(3);
      if (hd) {
        p.setAttribute('d', d); p.setAttribute('opacity', op);
        hd.setAttribute('d', headD); hd.setAttribute('opacity', headD ? op : '0');
      } else {
        p.setAttribute('d', headD ? `${d} ${headD}` : d);
        p.setAttribute('opacity', op);
      }
    },
    /* 弯的箭头:从 a 的中心到 b 的中心画一段三次曲线,bend 是向左鼓出的量(0 是直线;半圆用 ±距离的一半)。
     * 两端各在离开节点的地方截断,k 是画出来的进度 */
    curve(a, b, bend = 0, k = 1, o = 1) {
      const dx = b.x - a.x, dy = b.y - a.y, L = Math.hypot(dx, dy) || 1;
      const nx = dy / L, ny = -dx / L, m = (4 / 3) * bend;          // 左侧法线(屏幕坐标 y 向下)
      const c1 = [a.x + nx * m, a.y + ny * m], c2 = [b.x + nx * m, b.y + ny * m];
      const P = (u) => { const v = 1 - u; return [v * v * v * a.x + 3 * v * v * u * c1[0] + 3 * v * u * u * c2[0] + u * u * u * b.x, v * v * v * a.y + 3 * v * v * u * c1[1] + 3 * v * u * u * c2[1] + u * u * u * b.y]; };
      const ra = Math.max(...a.half()) * (a.round ? 1 : 0.92) + gap, rb = Math.max(...b.half()) * (b.round ? 1 : 0.92) + gap;
      const N = 64;
      pts = [];
      for (let i = 0; i <= N; i++) { const q = P(i / N); if (Math.hypot(q[0] - a.x, q[1] - a.y) > ra && Math.hypot(q[0] - b.x, q[1] - b.y) > rb) pts.push(q); }
      if (pts.length < 2) { p.setAttribute('opacity', 0); vis = 0; return; }
      const n = Math.max(2, Math.round(pts.length * clamp01(k)));
      const use = pts.slice(0, n);
      pts = use; vis = k <= 0 ? 0 : clamp01(o) * (k >= 1 ? 1 : 0);
      let d = 'M ' + use.map((q) => q[0].toFixed(1) + ' ' + q[1].toFixed(1)).join(' L ');
      const [ex, ey] = use[use.length - 1], [px, py] = use[Math.max(0, use.length - 3)];
      const l2 = Math.hypot(ex - px, ey - py) || 1, bx = (px - ex) / l2, by = (py - ey) / l2;
      if (k > 0.05) {
        const c = Math.cos(0.5), s = Math.sin(0.5);
        d += ` M ${(ex + head * (bx * c - by * s)).toFixed(1)} ${(ey + head * (bx * s + by * c)).toFixed(1)} L ${ex.toFixed(1)} ${ey.toFixed(1)} L ${(ex + head * (bx * c + by * s)).toFixed(1)} ${(ey + head * (-bx * s + by * c)).toFixed(1)}`;
      }
      p.setAttribute('d', d);
      p.setAttribute('opacity', (k <= 0 ? 0 : clamp01(o)).toFixed(3));
    },
    /* 圆上的一段弧,顺时针从角 a0 到 a1(弧度,屏幕坐标) */
    arc(cx, cy, r, a0, a1, k = 1, o = 1) {
      const N = 48, e = lerp(a0, a1, clamp01(k));
      pts = [];
      for (let i = 0; i <= N; i++) { const a = lerp(a0, e, i / N); pts.push([cx + r * Math.cos(a), cy + r * Math.sin(a)]); }
      vis = k <= 0 ? 0 : clamp01(o) * (k >= 1 ? 1 : 0);
      let d = 'M ' + pts.map((q) => q[0].toFixed(1) + ' ' + q[1].toFixed(1)).join(' L ');
      if (k > 0.05) {
        const [ex, ey] = pts[N], tx = -Math.sin(e), ty = Math.cos(e), bx = -tx, by = -ty, c = Math.cos(0.5), s = Math.sin(0.5);
        d += ` M ${(ex + head * (bx * c - by * s)).toFixed(1)} ${(ey + head * (bx * s + by * c)).toFixed(1)} L ${ex.toFixed(1)} ${ey.toFixed(1)} L ${(ex + head * (bx * c + by * s)).toFixed(1)} ${(ey + head * (-bx * s + by * c)).toFixed(1)}`;
      }
      p.setAttribute('d', d);
      p.setAttribute('opacity', (k <= 0 ? 0 : clamp01(o)).toFixed(3));
    },
    hide() { p.setAttribute('opacity', 0); if (hd) hd.setAttribute('opacity', 0); vis = 0; },
    /* 沿箭头流动的小点:表示信息在流。now 是秒;n 个点,speed 是每秒走过全长的几分之一。箭头没画完时不显示 */
    flow(now, { n = 2, speed = 0.45, color = INK, r = 6.5, o = 1 } = {}) {
      while (dots.length < n) dots.push(svgEl('circle', { r, fill: color }, svg));
      const L = [];
      let tot = 0;
      for (let i = 1; i < pts.length; i++) { const l = Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]); L.push(l); tot += l; }
      dots.forEach((c, j) => {
        if (j >= n || vis <= 0 || tot < 40) { c.setAttribute('opacity', 0); return; }
        const f = ((now * speed + j / n) % 1 + 1) % 1;
        let d = f * tot, i = 0;
        while (i < L.length - 1 && d > L[i]) { d -= L[i]; i++; }
        const u = L[i] ? d / L[i] : 0;
        c.setAttribute('cx', lerp(pts[i][0], pts[i + 1][0], u).toFixed(1));
        c.setAttribute('cy', lerp(pts[i][1], pts[i + 1][1], u).toFixed(1));
        c.setAttribute('fill', color);
        c.setAttribute('opacity', (vis * o * Math.min(1, f * 6, (1 - f) * 6)).toFixed(3));
      });
    },
    /* 路径上某一处(0..1)的坐标,给"沿箭头飞过去的东西"用 */
    at(f) {
      if (pts.length < 2) return [0, 0];
      const L = []; let tot = 0;
      for (let i = 1; i < pts.length; i++) { const l = Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]); L.push(l); tot += l; }
      let d = clamp01(f) * tot, i = 0;
      while (i < L.length - 1 && d > L[i]) { d -= L[i]; i++; }
      const u = L[i] ? d / L[i] : 0;
      return [lerp(pts[i][0], pts[i + 1][0], u), lerp(pts[i][1], pts[i + 1][1], u)];
    },
  };
}

/* 节点在圆上角 a 处时,沿切线方向要让出的角度(给弧形箭头截断用) */
export function arcGap(node, r, a, gap = 20) {
  const [hw, hh] = node.half();
  return ((node.round ? hw : Math.abs(Math.sin(a)) * hw + Math.abs(Math.cos(a)) * hh) + gap) / r;
}

/* ================= 发布会式的版式(样式在 deck.css 的 kn-*) ================= */

/* HTML 元素的出现:k 从 0 到 1,淡入并从下方升起 dy;k 回到 0 就隐去 */
export function rise(el, k, dy = 28) {
  const e = out(k);
  el.style.opacity = e.toFixed(3);
  el.style.transform = e >= 1 ? '' : `translateY(${((1 - e) * dy).toFixed(1)}px)`;
  el.style.visibility = e <= 0.001 ? 'hidden' : '';
}

/* 每页只有一行标题(醒目,左上)。一个场景跨几页时,标题随页切换:list = [[从第几步开始, 标题], …]。
 * 用法:const T = titles(layer, [[0, 'APP 的构成'], [1, 'BaaS']]); 在 draw(t) 里 T.draw(t) */
export function titles(parent, list) {
  const els = list.map(([, text]) => htmlEl('div', 'kn-title solo', text, parent));
  return {
    els,
    draw(t) {
      els.forEach((el, i) => {
        const s0 = list[i][0], s1 = list[i + 1] ? list[i + 1][0] : Infinity;
        const inK = i === 0 ? clamp01((t - s0 + 1) / 0.6) : seg(t, s0 - 0.55, s0 - 0.1, (x) => x);
        const outK = s1 === Infinity ? 0 : seg(t, s1 - 0.95, s1 - 0.65, (x) => x);
        rise(el, Math.min(inK, 1 - outK), i === 0 ? 28 : 18);
      });
    },
  };
}

/* 图上的关键词:名字墨黑(或雾蓝),下面一行灰色小字。anchor:'c' 以 (x, y) 为中心,'l' 左边对齐,'r' 右边对齐 */
export function kw(parent, name, sub = '', cls = '') {
  const el = htmlEl('div', 'kn-kw ' + cls, `<b>${name}</b>${sub ? `<small>${sub}</small>` : ''}`, parent);
  el.put = (x, y, k = 1, anchor = 'c', dy = 12) => {
    const e = out(k);
    const tx = anchor === 'c' ? '-50%' : anchor === 'r' ? '-100%' : '0';
    el.style.transform = `translate(${x.toFixed(1)}px, ${y.toFixed(1)}px) translate(${tx}, -50%) translateY(${((1 - e) * dy).toFixed(1)}px)`;
    el.style.opacity = e.toFixed(3);
    el.style.visibility = e <= 0.001 ? 'hidden' : '';
    return el;
  };
  return el;
}

/* 胶囊形的关键词(连续曲率胶囊,data-cap;布局后要 GenUISquircle.clipCapsules(layer))。ai = 雾蓝 */
export function chip(parent, text, cls = '') {
  const el = htmlEl('div', 'kn-chip ' + cls, text, parent);
  el.setAttribute('data-cap', '');
  el.put = (x, y, k = 1, anchor = 'c', dy = 10) => {
    const e = out(k);
    const tx = anchor === 'c' ? '-50%' : anchor === 'r' ? '-100%' : '0';
    el.style.transform = `translate(${x.toFixed(1)}px, ${y.toFixed(1)}px) translate(${tx}, -50%) translateY(${((1 - e) * dy).toFixed(1)}px)`;
    el.style.opacity = e.toFixed(3);
    el.style.visibility = e <= 0.001 ? 'hidden' : '';
    return el;
  };
  return el;
}

/* 团队:n 个小人(按传统开发团队的人数比例) */
export const TEAM_ICON = '<svg viewBox="0 0 34 34" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round"><circle cx="17" cy="10.5" r="6.5"/><path d="M5 32c0-7.5 5.4-11.5 12-11.5S29 24.5 29 32"/></svg>';

/* 线条图标(墨黑描边,随文字颜色):cloud bolt lock reuse offline phone */
const ICONS = {
  cloud: '<path d="M20 50h31a13 13 0 0 0 1-26 19 19 0 0 0-36 6A10 10 0 0 0 20 50Z"/>',
  bolt: '<path d="M38 6 16 38h17l-5 22 22-32H33l5-22Z"/>',
  lock: '<rect x="14" y="28" width="36" height="28" rx="9"/><path d="M22 28v-7a10 10 0 0 1 20 0v7"/><path d="M32 39v7"/>',
  reuse: '<rect x="10" y="10" width="30" height="30" rx="9"/><path d="M24 54h21a9 9 0 0 0 9-9V24"/>',
  offline: '<path d="M8 25a35 35 0 0 1 48 0M16 34a24 24 0 0 1 32 0M24 43a13 13 0 0 1 16 0"/><circle cx="32" cy="52" r="2.6" fill="currentColor"/><path d="M12 10l40 44"/>',
  phone: '<rect x="18" y="6" width="28" height="52" rx="9"/><path d="M28 13h8"/>',
  building: '<path d="M12 56V14l22-6v48M34 22l18 6v28M8 56h48"/><path d="M20 22h6M20 32h6M20 42h6M42 34h4M42 44h4"/>',
  store: '<path d="M12 22h40l-3 34H15L12 22Z"/><path d="M23 22v-5a9 9 0 0 1 18 0v5"/>',
  app: '<rect x="10" y="10" width="44" height="44" rx="13"/><path d="M24 40l8-17 8 17M27 34h10"/>',
  doc: '<path d="M16 6h22l12 12v40H16Z"/><path d="M38 6v12h12M23 30h18M23 39h18M23 48h11"/>',
  blocks: '<rect x="8" y="8" width="21" height="21" rx="6"/><rect x="35" y="8" width="21" height="21" rx="6"/><rect x="8" y="35" width="21" height="21" rx="6"/><rect x="35" y="35" width="21" height="21" rx="6"/>',
  mic: '<rect x="23" y="6" width="18" height="32" rx="9"/><path d="M14 30a18 18 0 0 0 36 0M32 48v10"/>',
  keyboard: '<rect x="6" y="16" width="52" height="34" rx="9"/><path d="M15 26h2M25 26h2M35 26h2M45 26h2M15 34h2M25 34h2M35 34h2M45 34h2M22 42h20"/>',
  camera: '<path d="M8 22a6 6 0 0 1 6-6h7l4-6h14l4 6h7a6 6 0 0 1 6 6v26a6 6 0 0 1-6 6H14a6 6 0 0 1-6-6Z"/><circle cx="32" cy="34" r="10"/>',
  spark: '<path d="M32 6c2 14 6 18 20 20-14 2-18 6-20 20-2-14-6-18-20-20 14-2 18-6 20-20Z"/><path d="M50 42c1 6 3 8 8 9-5 1-7 3-8 9-1-6-3-8-8-9 5-1 7-3 8-9Z"/>',
  pin: '<path d="M32 58s18-17 18-31a18 18 0 0 0-36 0c0 14 18 31 18 31Z"/><circle cx="32" cy="27" r="6.5"/>',
  calendar: '<rect x="8" y="12" width="48" height="44" rx="10"/><path d="M8 26h48M20 6v12M44 6v12"/>',
  chat: '<path d="M10 14h44v30H28l-12 10V44h-6Z"/>',
  heart: '<path d="M32 54S8 40 8 23a12 12 0 0 1 24-4 12 12 0 0 1 24 4c0 17-24 31-24 31Z"/>',
  clock: '<circle cx="32" cy="32" r="24"/><path d="M32 18v15l10 6"/>',
  eye: '<path d="M4 32s10-18 28-18 28 18 28 18-10 18-28 18S4 32 4 32Z"/><circle cx="32" cy="32" r="8"/>',
  wave: '<path d="M8 32h4M18 22v20M28 14v36M38 24v16M48 18v28M56 32h0"/>',
  slide: '<rect x="6" y="10" width="52" height="34" rx="6"/><path d="M32 44v10M22 56h20M16 34l10-10 8 7 12-12"/>',
  image: '<rect x="8" y="10" width="48" height="44" rx="9"/><circle cx="24" cy="25" r="5"/><path d="M8 46l15-13 11 9 8-6 14 11"/>',
  video: '<rect x="8" y="12" width="48" height="40" rx="10"/><path d="M27 23v18l15-9Z"/>',
  text: '<path d="M12 14h40M12 26h40M12 38h40M12 50h24"/>',
  grid: '<rect x="8" y="8" width="48" height="48" rx="10"/><path d="M8 24h48M8 40h48M28 8v48"/>',
  share: '<path d="M44 22a8 8 0 1 0-8-8M20 40a8 8 0 1 0 0-.1M44 58a8 8 0 1 0 0-16M27 36l10-16M27 44l10 8"/>',
  ui: '<rect x="12" y="6" width="40" height="52" rx="10"/><rect x="18" y="16" width="28" height="12" rx="4"/><rect x="18" y="32" width="28" height="12" rx="4"/><path d="M24 50h16"/>',
  lightbulb: '<path d="M24 44c0-6-8-10-8-20a16 16 0 0 1 32 0c0 10-8 14-8 20Z"/><path d="M25 51h14M28 58h8"/>',
};
export function icon(name, cls = 'ic') {
  return `<svg class="${cls}" viewBox="0 0 64 64" fill="none" stroke="currentColor" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round">${ICONS[name] || ''}</svg>`;
}

/* ---------- 图标节点:白底连续曲率圆角块,里面一个线条图标,下面可以带名字。kind = 'plain' | 'ai' ---------- */
export function iconNode(svg, name, label = '', { size = 120, kind = 'plain', labelSize = 34 } = {}) {
  const g = svgEl('g', {}, svg);
  const R = Math.min(40, size * 0.3);
  const glow = svgEl('path', { d: SQ().path(-size / 2, -size / 2, size, size, R), fill: css('--agent'), opacity: kind === 'ai' ? 0.45 : 0, filter: `url(#${svg.glowId})` }, g);
  const box = svgEl('path', { d: SQ().path(-size / 2, -size / 2, size, size, R), fill: '#fff', stroke: kind === 'ai' ? css('--agent') : INK, 'stroke-width': kind === 'ai' ? 3 : 3 }, g);
  const ic = svgEl('g', { transform: `translate(${-size * 0.32} ${-size * 0.32}) scale(${(size * 0.64 / 64).toFixed(4)})`, fill: 'none', stroke: kind === 'ai' ? css('--agent-ink') : INK, 'stroke-width': 3.2, 'stroke-linecap': 'round', 'stroke-linejoin': 'round' }, g);
  const setIcon = (n) => { ic.innerHTML = ICONS[n] || ''; };
  setIcon(name);
  const txt = svgEl('text', { 'text-anchor': 'middle', y: size / 2 + labelSize + 16, fill: INK, style: `font: 600 ${labelSize}px/1 var(--font-cn); letter-spacing: .02em;` }, g);
  txt.textContent = label;
  const node = { g, txt, box, glow, ic, setIcon };
  node.label = (s) => { txt.textContent = s; return node; };
  node.at = (x, y, s = 1, o = 1) => { node.x = x; node.y = y; node.s = s; place(g, x, y, s, o); return node; };
  node.half = () => [size / 2 * (node.s ?? 1), size / 2 * (node.s ?? 1)];
  return node;
}

/* ---------- 等轴测的一层(分层爆炸图用):连续曲率圆角矩形投影成菱形,下面一圈侧面。glyph 画在顶面上(同一投影) ---------- */
export const ISO = 'matrix(0.8660 0.5 -0.8660 0.5 0 0)';
export function slab(svg, { S = 330, R = 96, cx = 960 } = {}) {
  const d = SQ().path(-S / 2, -S / 2, S, S, R);
  const g = svgEl('g', {}, svg);
  const glow = svgEl('path', { d, transform: ISO, fill: css('--agent'), opacity: 0, filter: `url(#${svg.glowId})` }, g);
  const sideG = svgEl('g', {}, g);
  const side = svgEl('path', { d, transform: ISO }, sideG);
  const top = svgEl('path', { d, transform: ISO }, g);
  const face = svgEl('g', { transform: ISO, fill: 'none', 'stroke-linecap': 'round', 'stroke-linejoin': 'round' }, g);
  const node = {
    g, face, S, HW: S * 0.866,
    /* y:中心;o:不透明度;thick:厚度;ai:0..1 变成雾蓝;base:侧面的底色;x:横向位置 */
    at(y, o = 1, thick = 22, ai = 0, base = '#d5dce4', x = cx, sc = 1) {
      node.y = y; node.x = x;
      g.setAttribute('transform', `translate(${x.toFixed(1)} ${y.toFixed(1)}) scale(${sc.toFixed(4)})`);
      g.setAttribute('opacity', clamp01(o).toFixed(3));
      g.style.display = o <= 0.001 ? 'none' : '';
      sideG.setAttribute('transform', `translate(0 ${thick.toFixed(1)})`);
      const p = (ai * 100).toFixed(0);
      side.style.fill = `color-mix(in srgb, var(--mist-300) ${p}%, ${base})`;
      top.style.fill = `color-mix(in srgb, var(--mist-100) ${p}%, #ffffff)`;
      top.style.stroke = `color-mix(in srgb, var(--agent) ${p}%, rgba(20, 24, 29, .12))`;
      top.style.strokeWidth = ((1.4 + 1.6 * ai) / 1).toFixed(2);
      top.setAttribute('vector-effect', 'non-scaling-stroke');
      face.style.stroke = `color-mix(in srgb, var(--agent-ink) ${p}%, rgba(20, 24, 29, .42))`;
      glow.setAttribute('opacity', (0.55 * ai).toFixed(3));
      return node;
    },
  };
  return node;
}

/* ---------- 平面画法的 GenUI 手机(device.css):html 是屏幕内容。缩放放在外层,中心在 (x, y) ---------- */
export const PHONE_W = 428, PHONE_H = 900;
/* old = true:原样的 iPhone 机身(左边操作键和音量键,右边侧键),配 SC.oldHome() 和 cls 'light old'。
 * 视频之前的页只用旧手机的主屏幕,不提前露出 GenUI 的界面(用户 2026-12-18) */
export function flatPhone(layer, html, { cls = 'light', old = false } = {}) {
  const keys = old
    ? '<span class="key k-action" data-cap></span><span class="key k-volup" data-cap></span><span class="key k-voldown" data-cap></span><span class="key k-side" data-cap></span>'
    : '<span class="key k-power" data-cap></span><span class="key k-volup" data-cap></span><span class="key k-voldown" data-cap></span><span class="key k-agent" data-cap></span>';
  const el = htmlEl('div', 'dk-phone', `<div class="pw${old ? ' old' : ''}"><div class="pshadow"></div>
    ${keys}
    <div class="phone" data-sq><div class="glassface" data-sq><div class="screen ${cls}" data-sq>${html}</div></div></div></div>`, layer);
  el.style.width = PHONE_W + 'px'; el.style.height = PHONE_H + 'px';
  const node = { el, screen: el.querySelector('.screen'), key: el.querySelector('.k-agent') };
  node.at = (x, y, s = 1, o = 1) => {
    node.x = x; node.y = y; node.s = s;
    el.style.transform = `translate(${(x - PHONE_W / 2).toFixed(1)}px, ${(y - PHONE_H / 2).toFixed(1)}px) scale(${s.toFixed(4)})`;
    el.style.opacity = clamp01(o).toFixed(3);
    el.style.visibility = o <= 0.001 ? 'hidden' : '';
    return node;
  };
  node.half = () => [PHONE_W / 2 * (node.s ?? 1), PHONE_H / 2 * (node.s ?? 1)];
  /* Agent 键在画布上的位置(给指示线用) */
  node.keyAt = () => [node.x + (PHONE_W / 2 + 2) * node.s, node.y + (306 - PHONE_H / 2) * node.s];
  return node;
}

/* ---------- One More Thing 的全家桶(2026-12-19):电脑、平板、手表、眼镜,和 GenUI 手机同一个家族 ----------
 * 电脑、平板、手表的样式在 device.css 的"同一家族的其他设备",界面(html)放进各自的 .screen,由 screens.js 的 exampleOn() 生成。
 * at(x, y, s, o):(x, y) 是设备底边的中点,即它落在地面上的位置;前后叠放时,越靠前的落点越低。 */
function devNode(el) {
  const node = { el, screen: el.querySelector('.screen') };
  node.at = (x, y, s = 1, o = 1) => {
    const w = el.offsetWidth, h = el.offsetHeight;
    node.x = x; node.y = y; node.s = s;
    el.style.transform = `translate(${(x - w / 2).toFixed(1)}px, ${(y - h).toFixed(1)}px) scale(${s.toFixed(4)})`;
    el.style.opacity = clamp01(o).toFixed(3);
    el.style.visibility = o <= 0.001 ? 'hidden' : '';
    return node;
  };
  return node;
}

/* 电脑的键盘:六排键(最上面一排功能键矮一些),数字是每个键的宽度(普通键为 1);俯视画好,放倒后由透视压扁 */
const MAC_KEYS = [
  [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
  [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1.5],
  [1.5, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
  [1.8, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1.8],
  [2.35, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2.35],
  [1, 1, 1, 1.3, 5.6, 1.3, 1, 3],
].map((row, i) => `<div class="r${i ? '' : ' fn'}">${row.map((w) => `<b style="flex:${w}"></b>`).join('')}</div>`).join('');

export function flatDevice(layer, kind, html) {
  const scr = (k) => `<div class="screen light ${k}" data-sq>${html}</div>`;
  const inner = {
    mac: `<div class="dshadow"></div><div class="floor"></div>
      <div class="deck" data-sq><div class="kbd">${MAC_KEYS}</div><div class="pad" data-sq></div></div><div class="lip"><i class="scoop"></i></div>
      <div class="lid metal" data-sq><div class="bz" data-sq>${scr('mac')}</div></div><div class="sheen" data-sq></div>`,
    tab: `<div class="dshadow"></div><div class="floor"></div>
      <span class="key k-top" data-cap></span><span class="key k-vu" data-cap></span><span class="key k-vd" data-cap></span>
      <div class="shell metal" data-sq><div class="bz" data-sq>${scr('tab')}</div></div><div class="sheen" data-sq></div>`,
    watch: `<div class="dshadow"></div><div class="floor"></div>
      <div class="band top" data-sq></div><div class="band bot" data-sq><i></i></div>
      <span class="crown"></span><span class="key k-side" data-cap></span>
      <div class="case metal" data-sq><div class="bz" data-sq>${scr('watch')}</div></div><div class="sheen" data-sq></div>`,
  }[kind];
  return devNode(htmlEl('div', 'dk-dev dv ' + kind, inner, layer));
}

/* AI 眼镜:正面,墨黑的亮面板材镜框(上沿略厚的方框镜),镜片微微带一点冷色;观众左手边的镜片里是 GenUI 的一条提示(hud,同样来自 exampleOn)。
 * 镜框外侧上角一颗摄像头(左)和一盏指示灯(右),表示这是一副能看、能听的 AI 眼镜;不放任何标志。
 * 镜片轮廓是一条光滑的闭合曲线(LENS,观众左边那片;右边那片左右镜像);镜框 = 沿镜片轮廓向外的一圈(描边的外半边)+ 鼻梁 + 两端的铰链,
 * 合成一张遮罩再铺渐变,镜片处挖空,透出后面的东西。 */
const GW = 480, GH = 172;
const LENS = [[216, 32], [170, 26.5], [88, 24], [52, 29], [32, 32], [27, 46], [28, 66], [29, 102], [42, 142], [90, 148], [138, 153], [186, 146],
  [204, 126], [215, 113], [220, 84], [220, 60], [220, 44], [221.5, 32.9], [216, 32]];
const lensD = (mirror = false, dx = 0, dy = 0) => {
  const p = LENS.map(([x, y]) => [+((mirror ? GW - x : x) + dx).toFixed(2), +(y + dy).toFixed(2)]);
  let d = `M${p[0]}`;
  for (let i = 1; i < p.length; i += 3) d += ` C${p[i]} ${p[i + 1]} ${p[i + 2]}`;
  return d + ' Z';
};
export function flatGlasses(layer, hud) {
  const P = (x, y, w, h, r) => SQ().path(x, y, w, h, r, 32);
  const id = 'gl' + Math.random().toString(36).slice(2, 7);
  const lenses = `${lensD()} ${lensD(true)}`;
  const brow = `${lensD(false, 0, -4)} ${lensD(true, 0, -4)}`;          // 上沿多出 4,镜框上厚下薄
  const bridge = 'M212 20 C230 15 250 15 268 20 L268 46 C255 37 225 37 212 46 Z';
  const ends = `${P(7, 22, 26, 40, 10)} ${P(GW - 33, 22, 26, 40, 10)}`;
  const svg = `<svg class="gl" viewBox="0 0 ${GW} ${GH}" width="${GW}" height="${GH}">
    <defs>
      <mask id="${id}m" maskUnits="userSpaceOnUse" x="0" y="0" width="${GW}" height="${GH}">
        <path d="${lenses} ${brow}" fill="#fff" stroke="#fff" stroke-width="22" stroke-linejoin="round"/>
        <path d="${bridge} ${ends}" fill="#fff"/>
        <path d="${lenses}" fill="#000"/>
      </mask>
      <linearGradient id="${id}f" gradientUnits="userSpaceOnUse" x1="0" y1="6" x2="0" y2="${GH - 6}">
        <stop offset="0" stop-color="#3f4955"/><stop offset=".16" stop-color="#1d232a"/><stop offset=".7" stop-color="#101419"/><stop offset="1" stop-color="#252c35"/>
      </linearGradient>
      <linearGradient id="${id}g" gradientUnits="userSpaceOnUse" x1="0" y1="6" x2="0" y2="${GH - 6}">
        <stop offset="0" stop-color="#fff" stop-opacity=".46"/><stop offset=".1" stop-color="#fff" stop-opacity=".1"/><stop offset=".22" stop-color="#fff" stop-opacity="0"/>
        <stop offset=".84" stop-color="#95aec5" stop-opacity="0"/><stop offset="1" stop-color="#95aec5" stop-opacity=".38"/>
      </linearGradient>
      <linearGradient id="${id}x" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="${GW}" y2="0">
        <stop offset="0" stop-color="#fff" stop-opacity=".18"/><stop offset=".07" stop-color="#fff" stop-opacity="0"/>
        <stop offset=".46" stop-color="#fff" stop-opacity="0"/><stop offset=".5" stop-color="#fff" stop-opacity=".1"/><stop offset=".54" stop-color="#fff" stop-opacity="0"/>
        <stop offset=".93" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#fff" stop-opacity=".18"/>
      </linearGradient>
      <linearGradient id="${id}l" gradientUnits="userSpaceOnUse" x1="0" y1="24" x2="0" y2="154">
        <stop offset="0" stop-color="#466888" stop-opacity=".26"/><stop offset=".55" stop-color="#95aec5" stop-opacity=".12"/><stop offset="1" stop-color="#95aec5" stop-opacity=".07"/>
      </linearGradient>
      <linearGradient id="${id}s" x1="0" y1="0" x2="1" y2="1">
        <stop offset="0" stop-color="#fff" stop-opacity="0"/><stop offset=".4" stop-color="#fff" stop-opacity=".5"/><stop offset=".62" stop-color="#fff" stop-opacity="0"/>
      </linearGradient>
      <clipPath id="${id}c"><path d="${lenses}"/></clipPath>
      <radialGradient id="${id}cam" cx=".38" cy=".35" r=".7"><stop offset="0" stop-color="#5a6f86"/><stop offset=".45" stop-color="#0b0f15"/><stop offset="1" stop-color="#000"/></radialGradient>
    </defs>
    <path d="${lenses}" fill="url(#${id}l)"/>
    <g clip-path="url(#${id}c)" opacity=".85">
      <path d="M150 156 L214 22 L232 22 L168 156 Z" fill="url(#${id}s)"/>
      <path d="M374 156 L438 22 L448 22 L384 156 Z" fill="url(#${id}s)"/>
    </g>
    <g mask="url(#${id}m)">
      <rect width="${GW}" height="${GH}" fill="url(#${id}f)"/>
      <rect width="${GW}" height="${GH}" fill="url(#${id}g)"/>
      <rect width="${GW}" height="${GH}" fill="url(#${id}x)"/>
    </g>
    <path d="${lenses}" fill="none" stroke="rgba(0,0,0,.4)" stroke-width="1.2"/>
    <circle cx="19" cy="38" r="6" fill="#05070a" stroke="rgba(149,174,197,.6)" stroke-width="1.1"/>
    <circle cx="19" cy="38" r="3.9" fill="url(#${id}cam)"/><circle cx="17.7" cy="36.7" r="1" fill="#fff" opacity=".75"/>
    <circle cx="${GW - 19}" cy="38" r="2.3" fill="#95aec5" opacity=".9"/>
  </svg>`;
  const HX = 26, HY = 22;   // 提示层的左上角:盖住观众左边那片镜片,按镜片轮廓裁切
  const el = htmlEl('div', 'dk-dev dv glasses', `<div class="dshadow"></div><div class="floor"></div>${svg}
    <div class="hudwrap" style="left:${HX}px;top:${HY}px;width:${222 - HX}px;height:${156 - HY}px;clip-path:path('${lensD(false, -HX, -HY)}')">${hud}</div>`, layer);
  el.style.width = GW + 'px'; el.style.height = GH + 'px';
  return devNode(el);
}

/* 屏幕上玻璃卡片的淡入:玻璃画在屏幕底下的一张画布上,元素的透明度管不到它。
 * 所以卡片(连同里面的玻璃按钮)隐藏时从玻璃层里拿掉,出现时放回去,只在有变化时重量一次 */
export function glassFade(els, ks) {
  let changed = false;
  els.forEach((el, i) => {
    const k = ks[i];
    el.style.opacity = k.toFixed(3);
    const want = k > 0.02;
    [el, ...el.querySelectorAll('[data-glass], [data-glass-kind]')].forEach((g) => {
      if (!g.dataset.glassKind) g.dataset.glassKind = g.getAttribute('data-glass') || 'card';
      if (want !== g.hasAttribute('data-glass')) { changed = true; if (want) g.setAttribute('data-glass', g.dataset.glassKind); else g.removeAttribute('data-glass'); }
    });
  });
  if (changed && window.GenUIGlass) window.GenUIGlass.refresh();
}
