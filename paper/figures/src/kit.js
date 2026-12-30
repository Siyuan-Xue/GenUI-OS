/* 论文插图的小工具。界面一律用 design/visual/ 的唯一来源(screens.js、tokens.css、device.css、screens.css、glass.js、squircle.js),
 * 文字和数据来自 assets/data/screens.json。这里只负责:把界面放进手机或裸屏、画流程图和泳道图、画树、等一切就绪后通知截图脚本。
 * 画布宽 1200 CSS 像素 = 论文版心 16 cm,所以 24 px ≈ 小五号(9 pt)。截图时放大 2.5 倍。 */
(function (g) {
  const NS = 'http://www.w3.org/2000/svg';
  const el = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

  let S = null, DATA = null;
  async function load() {
    const [screens, apps] = await Promise.all([
      fetch('../../../assets/data/screens.json').then((r) => r.json()),
      fetch('../../../assets/data/app-icons.json').then((r) => r.json()),
    ]);
    DATA = screens;
    S = GenUIScreens.create({ screens, apps, iconDir: '../../../assets/icons/ios/' });
    return { S, D: screens };
  }

  /* 一块屏幕(402×874)。theme: 'light' | 'dark';lofi: 线框样式(不建玻璃) */
  function screen(html, { theme = 'light', lofi = false, old = false, cls = '' } = {}) {
    const sc = el('div', 'screen' + (theme === 'light' ? ' light' : '') + (old ? ' old' : '') + (lofi ? ' lofi' : '') + (cls ? ' ' + cls : ''), html);
    sc.setAttribute('data-sq', '');
    return sc;
  }
  /* 手机(正面的平面画法,device.css)。scale 缩放整台手机 */
  function phone(html, { theme = 'light', old = false, scale = 0.6, lofi = false, cls = '' } = {}) {
    const pw = el('div', 'pw' + (old ? ' old' : ''));
    pw.innerHTML = '<div class="pshadow"></div>' + (old
      ? '<span class="key k-action" data-cap></span><span class="key k-volup" data-cap></span><span class="key k-voldown" data-cap></span><span class="key k-side" data-cap></span>'
      : '<span class="key k-power" data-cap></span><span class="key k-volup" data-cap></span><span class="key k-voldown" data-cap></span><span class="key k-agent" data-cap></span>');
    const ph = el('div', 'phone'); ph.setAttribute('data-sq', '');
    const gf = el('div', 'glassface'); gf.setAttribute('data-sq', '');
    gf.appendChild(screen(html, { theme, old, lofi, cls })); ph.appendChild(gf); pw.appendChild(ph);
    return wrapScale(pw, 428, 900, scale);
  }
  /* 裸屏(不带机身,只有屏幕的圆角) */
  function bare(html, opt = {}) {
    const sc = screen(html, opt);
    return wrapScale(sc, 402, 874, opt.scale || 0.6, 'bare');
  }
  function wrapScale(inner, w, h, k, extra = '') {
    const box = el('div', 'scaled ' + extra);
    box.style.width = w * k + 'px'; box.style.height = h * k + 'px';
    inner.style.transform = `scale(${k})`; inner.style.transformOrigin = '0 0';
    box.appendChild(inner);
    return box;
  }

  /* 建好之后:状态栏、玻璃、胶囊外形,然后通知截图脚本 */
  const after = [];          // 玻璃建好之后要做的事(Agent 键的光、标注要量的位置)
  async function finish(root = document.body, { glass = true } = {}) {
    GenUIStatus.fill(root);
    await document.fonts.ready;
    await Promise.all([...document.images].map((i) => i.decode().catch(() => {})));
    if (glass) await GenUIGlass.apply(root);      // 每块屏幕(和屏幕里套的一层、样板上的面板)各一张画布
    GenUISquircle.clipCapsules(root);
    for (const f of after) await f();
    await new Promise((r) => setTimeout(r, 500));
    document.documentElement.dataset.ready2d = '1';
  }

  /* ---------------- 流程图 / 泳道图 ----------------
   * spec = { w, h, lanes: [{ label, y, h }], nodes: [{ id, x, y, w, h, text, sub, kind }], edges: [{ a, b, route, label, mx, my, ly, dash, lx, ly2 }], legend }
   * kind: user(用户的动作) sys(端侧系统) ai(云端大模型) fixed(系统固定层) svc(服务提供商) start / end(胶囊) dec(判断) note(无框小字) group(分组框) */
  function flow(spec) {
    const box = el('div', 'flow');
    box.style.width = spec.w + 'px'; box.style.height = spec.h + 'px';
    (spec.lanes || []).forEach((L, i) => {
      const lane = el('div', 'lane' + (i % 2 ? ' alt' : ''));
      Object.assign(lane.style, { top: L.y + 'px', height: L.h + 'px' });
      lane.innerHTML = `<div class="ln"><span>${esc(L.label)}</span></div>`;
      box.appendChild(lane);
    });
    // 竖排的泳道:每条泳道是一列,标题在顶上,流程自上而下
    (spec.vlanes || []).forEach((L, i, all) => {
      const lane = el('div', 'vlane' + (i % 2 ? ' alt' : '') + (i === all.length - 1 ? ' last' : ''));
      Object.assign(lane.style, { left: L.x + 'px', width: L.w + 'px', height: (spec.laneH || spec.h) + 'px' });
      lane.innerHTML = `<div class="lh">${esc(L.label)}</div>`;
      box.appendChild(lane);
    });
    const svg = document.createElementNS(NS, 'svg');
    svg.setAttribute('class', 'edges'); svg.setAttribute('width', spec.w); svg.setAttribute('height', spec.h);
    svg.innerHTML = `<defs><marker id="ah" viewBox="0 0 10 10" refX="8.6" refY="5" markerWidth="7.5" markerHeight="7.5" orient="auto-start-reverse"><path d="M0.6 0.9 L9.4 5 L0.6 9.1 Z" fill="#3b434d"/></marker>
      <marker id="ahm" viewBox="0 0 10 10" refX="8.6" refY="5" markerWidth="7.5" markerHeight="7.5" orient="auto-start-reverse"><path d="M0.6 0.9 L9.4 5 L0.6 9.1 Z" fill="#5e7f9f"/></marker></defs>`;
    const R = {};
    (spec.nodes || []).forEach((n) => {
      R[n.id] = n;
      const d = el('div', 'node ' + (n.kind || 'sys'));
      Object.assign(d.style, { left: n.x + 'px', top: n.y + 'px', width: n.w + 'px', height: n.h + 'px' });
      if (n.kind === 'dec') {
        d.innerHTML = `<svg class="dia" viewBox="0 0 ${n.w} ${n.h}" preserveAspectRatio="none"><polygon points="${n.w / 2},1.5 ${n.w - 1.5},${n.h / 2} ${n.w / 2},${n.h - 1.5} 1.5,${n.h / 2}"/></svg><div class="tx">${n.text}</div>`;
      } else if (n.kind === 'group') {
        d.innerHTML = `<div class="gt">${n.text}</div>`;
      } else {
        d.innerHTML = `<div class="tx">${n.text}${n.sub ? `<small>${n.sub}</small>` : ''}</div>`;
      }
      if (n.sq !== false && n.kind !== 'dec' && n.kind !== 'note' && n.kind !== 'start' && n.kind !== 'end') d.setAttribute('data-sq', '');
      if (n.num) d.insertAdjacentHTML('beforeend', `<b class="num">${n.num}</b>`);
      box.appendChild(d);
    });
    box.appendChild(svg);
    (spec.edges || []).forEach((e) => drawEdge(svg, box, R[e.a], R[e.b], e));
    if (spec.legend) box.appendChild(legend(spec.legend, spec));
    return box;
  }

  function drawEdge(svg, box, a, b, o) {
    if (!a || !b) { console.warn('缺节点', o); return; }
    const cx = (n) => n.x + n.w / 2, cy = (n) => n.y + n.h / 2;
    const overlapX = Math.abs(cx(a) - cx(b)) < 4, sameRow = Math.abs(cy(a) - cy(b)) < 4;
    const mode = o.route || (overlapX ? 'v' : sameRow ? 'h' : cy(b) > cy(a) ? 'vh' : 'h');
    let pts;
    const sideY = (n, down) => (down ? n.y + n.h : n.y);
    if (mode === 'h') {
      const back = b.x + b.w <= a.x;
      const p1 = [back ? a.x : a.x + a.w, cy(a) + (o.ay || 0)], p2 = [back ? b.x + b.w : b.x, cy(b) + (o.by || 0)];
      if (Math.abs(p1[1] - p2[1]) < 1) pts = [p1, p2];
      else { const mx = o.mx ?? (p1[0] + p2[0]) / 2; pts = [p1, [mx, p1[1]], [mx, p2[1]], p2]; }
    } else if (mode === 'v') {
      const down = cy(b) > cy(a);
      const p1 = [cx(a) + (o.ax || 0), sideY(a, down)], p2 = [cx(b) + (o.bx || 0), sideY(b, !down)];
      if (Math.abs(p1[0] - p2[0]) < 1) pts = [p1, p2];
      else { const my = o.my ?? (p1[1] + p2[1]) / 2; pts = [p1, [p1[0], my], [p2[0], my], p2]; }
    } else if (mode === 'hv') {          // 从 a 的右(左)边出,竖直进 b 的上(下)边
      const right = cx(b) > cx(a), down = cy(b) > cy(a);
      const p1 = [right ? a.x + a.w : a.x, cy(a) + (o.ay || 0)], p2 = [cx(b) + (o.bx || 0), sideY(b, !down)];
      pts = [p1, [p2[0], p1[1]], p2];
    } else if (mode === 'vh') {          // 从 a 的下(上)边出,水平进 b 的左(右)边
      const right = cx(b) > cx(a), down = cy(b) > cy(a);
      const p1 = [cx(a) + (o.ax || 0), sideY(a, down)], p2 = [right ? b.x : b.x + b.w, cy(b) + (o.by || 0)];
      pts = [p1, [p1[0], p2[1]], p2];
    } else if (mode === 'under' || mode === 'over') {   // 绕到下方(上方)再回来,用于返回、循环
      const under = mode === 'under';
      const p1 = [cx(a) + (o.ax || 0), under ? a.y + a.h : a.y], p2 = [cx(b) + (o.bx || 0), under ? b.y + b.h : b.y];
      const ly = o.ly ?? (under ? Math.max(p1[1], p2[1]) + 30 : Math.min(p1[1], p2[1]) - 30);
      pts = [p1, [p1[0], ly], [p2[0], ly], p2];
    } else if (mode === 'pts') {
      pts = o.pts;
    }
    const p = document.createElementNS(NS, 'path');
    p.setAttribute('d', rounded(pts, 10));
    p.setAttribute('class', 'edge' + (o.dash ? ' dash' : '') + (o.agent ? ' agent' : ''));
    p.setAttribute('marker-end', o.agent ? 'url(#ahm)' : 'url(#ah)');
    if (o.both) p.setAttribute('marker-start', o.agent ? 'url(#ahm)' : 'url(#ah)');
    svg.appendChild(p);
    if (o.label) {
      // 标签放在最长的一段中点,或者指定的位置
      let best = 0, bi = 0;
      for (let i = 0; i < pts.length - 1; i++) { const L = Math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]); if (L > best) { best = L; bi = i; } }
      const si = o.seg ?? bi;
      let x = (pts[si][0] + pts[si + 1][0]) / 2 + (o.lx || 0), y = (pts[si][1] + pts[si + 1][1]) / 2 + (o.lyo || 0);
      const t = el('div', 'elabel' + (o.agent ? ' agent' : '') + (o.side ? ' side' : ''), o.label);
      Object.assign(t.style, { left: (o.side ? x + 12 : x) + 'px', top: y + 'px' });
      box.appendChild(t);
    }
  }
  function rounded(pts, r) {
    let d = `M${pts[0][0]} ${pts[0][1]}`;
    for (let i = 1; i < pts.length - 1; i++) {
      const [x0, y0] = pts[i - 1], [x1, y1] = pts[i], [x2, y2] = pts[i + 1];
      const l1 = Math.hypot(x1 - x0, y1 - y0), l2 = Math.hypot(x2 - x1, y2 - y1), k = Math.min(r, l1 / 2, l2 / 2);
      const ax = x1 - ((x1 - x0) / l1) * k, ay = y1 - ((y1 - y0) / l1) * k, bx = x1 + ((x2 - x1) / l2) * k, by = y1 + ((y2 - y1) / l2) * k;
      d += ` L${ax} ${ay} Q${x1} ${y1} ${bx} ${by}`;
    }
    const z = pts[pts.length - 1];
    return d + ` L${z[0]} ${z[1]}`;
  }
  const LEG = { user: '用户的动作', sys: '端侧系统', ai: '云端大模型', fixed: '系统固定层（不生成）', svc: '服务提供商', dec: '判断', start: '开始/结束' };
  function legend(kinds, spec) {
    const lg = el('div', 'legend');
    lg.innerHTML = kinds.map((k) => (k === 'agentedge'
      ? '<span><i class="sw edge-agent"></i>Agent 之间的交换</span>'
      : k === 'dash' ? '<span><i class="sw edge-dash"></i>可选 / 异常分支</span>'
        : `<span><i class="sw ${k}"${k === 'dec' ? '' : ' data-sq'}></i>${LEG[k]}</span>`)).join('');
    if (spec.legendY != null) { lg.style.top = spec.legendY + 'px'; }
    return lg;
  }

  /* 泳道图的网格:lanes = [标签...],cols = 列数。返回 { lanes, at(lane, col, w?, h?) } */
  function grid({ x0 = 150, y0 = 0, laneH = 150, colW = 200, nodeW = 170, nodeH = 78, labels }) {
    const lanes = labels.map((label, i) => ({ label, y: y0 + i * laneH, h: laneH }));
    const at = (lane, col, w = nodeW, h = nodeH, dx = 0, dy = 0) => ({ x: x0 + col * colW + (colW - w) / 2 + dx, y: y0 + lane * laneH + (laneH - h) / 2 + dy, w, h });
    return { lanes, at, laneH, colW, x0, y0 };
  }

  /* 竖排泳道的网格:labels = 泳道标题,行自上而下。at(lane, row, w?, h?, dx?, dy?) */
  function vgrid({ x0 = 0, y0 = 66, laneW = 287, rowH = 96, nodeW = 236, nodeH = 70, labels }) {
    const lanes = labels.map((label, i) => ({ label, x: x0 + i * laneW, w: laneW }));
    const at = (lane, row, w = nodeW, h = nodeH, dx = 0, dy = 0) => ({ x: x0 + lane * laneW + (laneW - w) / 2 + dx, y: y0 + row * rowH + (rowH - h) / 2 + dy, w, h });
    return { lanes, at, laneW, rowH, x0, y0 };
  }

  /* ---------------- 树(信息架构):从左到右展开,肘形连线 ---------------- */
  function tree(root, { colX = [0, 230, 500, 790], nodeH = 46, gap = 12, w = 1200, widths = [190, 210, 240, 380] } = {}) {
    const box = el('div', 'tree');
    let y = 0;
    const place = (n, depth) => {
      n.depth = depth;
      if (!n.children || !n.children.length) { n.y = y; y += nodeH + gap; }
      else { n.children.forEach((c) => place(c, depth + 1)); n.y = (n.children[0].y + n.children[n.children.length - 1].y) / 2; }
    };
    place(root, 0);
    const H = y - gap;
    box.style.width = w + 'px'; box.style.height = H + 'px';
    const svg = document.createElementNS(NS, 'svg');
    svg.setAttribute('class', 'edges'); svg.setAttribute('width', w); svg.setAttribute('height', H);
    box.appendChild(svg);
    const draw = (n) => {
      const d = el('div', 'tnode d' + n.depth + (n.kind ? ' ' + n.kind : ''), `${n.text}${n.sub ? `<small>${n.sub}</small>` : ''}`);
      d.setAttribute('data-sq', '');
      Object.assign(d.style, { left: colX[n.depth] + 'px', top: n.y + 'px', width: widths[n.depth] + 'px', height: nodeH + 'px' });
      box.appendChild(d);
      (n.children || []).forEach((c) => {
        const x1 = colX[n.depth] + widths[n.depth], y1 = n.y + nodeH / 2, x2 = colX[c.depth], y2 = c.y + nodeH / 2, mx = x1 + (x2 - x1) / 2;
        const p = document.createElementNS(NS, 'path');
        p.setAttribute('d', rounded([[x1, y1], [mx, y1], [mx, y2], [x2, y2]], 8));
        p.setAttribute('class', 'edge plain');
        svg.appendChild(p);
        draw(c);
      });
    };
    draw(root);
    return box;
  }

  g.Kit = { load, screen, phone, bare, finish, after, flow, grid, vgrid, tree, el, esc, get S() { return S; }, get D() { return DATA; } };
})(window);
