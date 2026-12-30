/* 论文的每一幅插图。fig.html?fig=<名字>。界面的文字和数据来自 assets/data/screens.json,样式来自 design/visual/。
 * 画布宽约 1150 CSS 像素(版心 16 cm);截图脚本 render.sh 按 2.5 倍截取。 */
(async function () {
  const { S, D } = await Kit.load();
  const root = document.getElementById('root');
  const name = new URLSearchParams(location.search).get('fig');
  const { el, flow, vgrid } = Kit;

  /* 把一组节点、连线定义成泳道图:rows = [[lane, row, kind, text, sub, opts]],ids 按顺序 n0, n1… 或 opts.id */
  function lanes(labels, rows, edges, { laneW, rowH = 92, nodeW, nodeH = 66, legend = ['user', 'sys', 'ai', 'fixed', 'svc', 'dec'], extraLegend = [] } = {}) {
    const W = 1150;
    laneW = laneW || W / labels.length;
    nodeW = nodeW || Math.min(laneW - 52, 300);
    const G = vgrid({ laneW, rowH, nodeW, nodeH, labels });
    const maxRow = Math.max(...rows.map((r) => r[1]));
    const laneH = G.y0 + (maxRow + 1) * rowH + 10;
    const nodes = rows.map(([lane, row, kind, text, sub, o = {}], i) => {
      const w = o.w || (kind === 'start' || kind === 'end' ? Math.min(nodeW, 210) : kind === 'dec' ? Math.min(nodeW + 10, 250) : nodeW);
      const h = o.h || (kind === 'start' || kind === 'end' ? 54 : kind === 'dec' ? 86 : nodeH);
      return { id: o.id || 'n' + i, kind, text, sub, ...G.at(lane, row, w, h, o.dx || 0, o.dy || 0) };
    });
    return flow({ w: W, h: laneH + 56, laneH, vlanes: G.lanes, nodes, edges, legend: [...legend, ...extraLegend] });
  }

  /* ---------- 界面:在 screens.js 的基础上组合论文要的状态(文字一律取 screens.json) ---------- */
  const B = D.booking, P = D.paper, H = Kit.esc;
  const still = (html, h) => html.replace(`<div class="vf" data-sq style="height:${h}px">`, `<div class="vf" data-sq style="height:${h}px"><img class="still" src="faucet.jpg" alt="">`);
  const UI = {
    home: () => S.home(),
    homeSay: () => S.home({ say: true, typed: 5 }),
    homeDone: () => S.home().replace(H(D.home.live), H(B.liveAfter)),
    train: () => S.booking('train'),
    flight: () => S.booking('flight'),
    flightKb: () => S.booking('flight') + `<div class="kbov" data-glass-scope="kb">${S.keyboard({ text: B.typed, typed: 5 })}</div>`,
    afternoon: () => S.booking('afternoon'),
    confirm: () => S.booking('afternoon') + S.confirm(),
    confirmOk: () => S.booking('afternoon') + S.confirm({ ok: true }),
    finder: () => still(S.look('finder'), 600),
    finderBare: () => S.look('finder'),
    look: () => still(S.look('result'), 344),
    lookBare: () => S.look('result'),
    repairConfirm: () => still(S.look('result'), 344) + S.confirm({ data: P.repairConfirm }),
    menu: () => S.menu(),
    shareMine: () => S.share('mine'),
    shareFriend: () => S.share('friend'),
    // 异常状态(论文 2.5 节):生成中、理解不确定、断网、服务失败
    generating() {
      const g = P.generating;
      const skel = (w, h, mt = 0) => `<div class="skel" style="width:${w}px;height:${h}px;margin-top:${mt}px"></div>`;
      const row = `<div class="rowi"><div>${skel(150, 20)}${skel(108, 13, 10)}</div>${skel(54, 19)}</div>`;
      return `<div class="status" data-time="${H(g.time)}"></div><div class="body"><div class="chips"><span class="spark"></span>${g.chips.map((c) => `<span class="chip" data-glass="pill">${H(c)}</span>`).join('')}</div>`
        + `<div class="list" data-glass="card" style="margin-top:10px">${row.repeat(g.rows)}</div><div class="grow"></div></div>`;
    },
    uncertain() {
      const u = P.uncertain, st = B.stateTrain;
      return `<div class="status" data-time="${H(u.time)}"></div><div class="body"><div class="chips"><span class="spark"></span>${u.chips.map((c, k) => `<span class="chip${k === u.uncertainIndex ? ' unsure' : ''}" data-glass="pill">${H(c)}</span>`).join('')}</div>`
        + `<div class="opts">${u.options.map((o) => `<span class="chip" data-glass="pill">${H(o)}</span>`).join('')}</div>`
        + `<div class="list faded" data-glass="card">${st.rows.map((r) => `<div class="rowi"><div><div class="time">${H(r.time)}</div><div class="d">${H(r.detail)}</div></div><div class="price">${H(r.price)}</div></div>`).join('')}</div><div class="grow"></div></div>`;
    },
    offline() {
      const o = P.offline;
      return S.booking('flight', { live: o.live }).replace(`<div class="btn pri cta" data-cap>${H(B.stateFlight.cta)}</div>`, `<div class="btn pri cta off" data-cap>${H(o.cta)}</div>`).replace('class="list"', 'class="list faded"').replace('<span class="dot"></span>', '<span class="dot gray"></span>');
    },
    failed() {
      const f = P.failed, st = B.stateFlight;
      const rows = st.rows.map((r) => r.price === f.soldOut
        ? `<div class="rowi sold"><div><div class="time">${H(r.time)}</div><div class="d">${H(r.detail)}</div><div class="tag gone">${H(f.soldTag)}</div></div><div class="price">${H(r.price)}</div></div>`
        : `<div class="rowi"><div><div class="time">${H(r.time)}</div><div class="d">${H(r.detail)}</div></div><div class="price">${H(r.price)}</div></div>`).join('');
      const a = f.alt;
      return `<div class="status" data-time="${H(f.time)}"></div><div class="body"><div class="chips"><span class="spark"></span>${st.chips.map((c) => `<span class="chip" data-glass="pill">${H(c)}</span>`).join('')}</div>`
        + `<div class="list" data-glass="card" style="margin-top:10px">${rows}</div>`
        + `<div class="list" data-glass="card" data-agent><div class="rowi"><div><div class="time">${H(a.time)}</div><div class="d">${H(a.detail)}</div><div class="tag">${H(a.tag)}</div></div><div class="price">${H(a.price)}</div></div></div>`
        + `<div class="grow"></div><div class="btn pri cta" data-cap>${H(f.cta)}</div></div>`;
    },
  };

  /* 一排排界面:items = [[节点, 分图题, 说明]],cols 列 */
  function gallery(items, { cols = 4, gap = 62, rowGap = 34 } = {}) {
    const g = el('div', 'gallery');
    g.style.gridTemplateColumns = `repeat(${cols}, auto)`; g.style.columnGap = gap + 'px'; g.style.rowGap = rowGap + 'px';
    items.forEach(([node, cap, sub], i) => {
      const c = el('div', 'gcell');
      c.appendChild(node);
      if (cap) c.insertAdjacentHTML('beforeend', `<div class="cap-s">${String.fromCharCode(97 + i)}) ${cap}${sub ? `<small>${sub}</small>` : ''}</div>`);
      g.appendChild(c);
    });
    return g;
  }
  /* 在界面上某个元素的位置放一个触摸圆点(nth:第几个匹配) */
  function tapAt(node, sel, nth = 0, dx = 0, dy = 0) {
    Kit.after.push(() => {
      const sc = node.querySelector('.screen'), t = sc.querySelectorAll(sel)[nth];
      if (!t) return;
      const k = sc.getBoundingClientRect().width / sc.offsetWidth, sr = sc.getBoundingClientRect(), r = t.getBoundingClientRect();
      const d = el('div', 'tapdot');
      Object.assign(d.style, { left: ((r.left + r.width / 2 - sr.left) / k + dx) + 'px', top: ((r.top + r.height / 2 - sr.top) / k + dy) + 'px' });
      sc.appendChild(d);
    });
    return node;
  }
  /* Agent 键的光:events 同 agentcue.js */
  function cue(node, t, events) {
    Kit.after.push(() => {
      // 印在纸上是静止的一帧:浅色壁纸上雾蓝的光几乎看不出。论文图里把光的雾蓝整体往深挪两档(同一色阶,白色亮线不变),读得出来
      const R = document.documentElement.style, shift = { 300: 500, 400: 600, 500: 700, 600: 800, 700: 900 };
      const keep = Object.keys(shift).map((k) => [k, R.getPropertyValue('--mist-' + k)]);
      Object.entries(shift).forEach(([k, v]) => R.setProperty('--mist-' + k, getComputedStyle(document.documentElement).getPropertyValue('--mist-' + v)));
      const sc = node.querySelector('.screen'); GenUIAgentCue.attach(sc).set(GenUIAgentCue.stateAt(t, events));
      keep.forEach(([k, v]) => (v ? R.setProperty('--mist-' + k, v) : R.removeProperty('--mist-' + k)));
    });
    return node;
  }
  const HOLD = [{ type: 'hold', at: 0, until: 60, mode: 'ask' }], TAP_REVISE = [{ type: 'tap', at: 0, until: 60, mode: 'revise' }], DOUBLE = [{ type: 'double', at: 0, until: 60, mode: 'ask', gap: 0.18 }];

  /* 标注:在页面上量出每个元素的尺寸、间距、字体、颜色,画红线和引线(数值不是手写的) */
  const FAM = [[/PingFang/, '苹方'], [/Songti/, '宋体'], [/New York|ui-serif/, 'New York'], [/apple-system|SF Pro/, 'SF']];
  const WT = { 400: '常规', 500: '中粗', 600: '半粗', 700: '粗' };
  const hex = (c) => { if (c.startsWith('#')) return c.toUpperCase(); const m = c.match(/[\d.]+/g); if (!m) return c; const h = m.slice(0, 3).map((x) => (+x).toString(16).padStart(2, '0')).join('').toUpperCase(); return '#' + h + (m[3] != null && +m[3] < 1 ? ` ${Math.round(m[3] * 100)}%` : ''); };
  function redline(holder, node, svg, specs, side, k) {
    const sc = node.querySelector('.screen'), hr = holder.getBoundingClientRect();
    const R = (e) => { const r = e.getBoundingClientRect(); return { x: r.left - hr.left, y: r.top - hr.top, w: r.width, h: r.height }; };
    const S0 = R(sc), u = (v) => Math.round(v / k);
    svg.setAttribute('width', hr.width); svg.setAttribute('height', hr.height);
    const out = [], callouts = [];
    const tick = (x, y, vert) => (vert ? `M${x - 4} ${y}H${x + 4}` : `M${x} ${y - 4}V${y + 4}`);
    const tag = (x, y, t) => holder.insertAdjacentHTML('beforeend', `<span class="dimt" style="left:${x}px;top:${y}px">${t}</span>`);
    const dimV = (x, y1, y2, t) => { out.push(`<path class="rl" d="M${x} ${y1}V${y2}${tick(x, y1, 1)}${tick(x, y2, 1)}"/>`); tag(x + 5, (y1 + y2) / 2, t); };
    const dimH = (y, x1, x2, t) => { out.push(`<path class="rl" d="M${x1} ${y}H${x2}${tick(x1, y, 0)}${tick(x2, y, 0)}"/>`); tag((x1 + x2) / 2, y - 3, t, 1); };
    specs.forEach((sp) => {
      const e = sc.querySelectorAll(sp.sel)[sp.nth || 0]; if (!e) return;
      const r = R(e), cs = getComputedStyle(e);
      if (sp.dim === 'h') dimV(r.x + r.w + 7, r.y, r.y + r.h, u(r.h));
      if (sp.dim === 'margin') { dimH(r.y + r.h / 2, S0.x, r.x, u(r.x - S0.x)); dimH(r.y + r.h / 2, r.x + r.w, S0.x + S0.w, u(S0.x + S0.w - r.x - r.w)); }
      if (sp.dim === 'pad') { const t = R(e.firstElementChild); dimH(t.y + t.h / 2, r.x, t.x, u(t.x - r.x)); dimV(t.x + 4, r.y, t.y, u(t.y - r.y)); }
      if (sp.dim === 'gap') { const n = R(sc.querySelectorAll(sp.to[0])[sp.to[1]]); dimV(r.x + r.w * 0.7, r.y + r.h, n.y, u(n.y - r.y - r.h)); }
      if (!sp.label) return;
      let txt = '';
      if (sp.label === 'font') {
        const fam = (FAM.find(([re]) => re.test(cs.fontFamily.split(',')[0])) || [0, cs.fontFamily.split(',')[0].replace(/"/g, '')])[1];
        txt = `${fam} ${WT[cs.fontWeight] || cs.fontWeight} ${parseFloat(cs.fontSize)}<br>${hex(cs.color)}`;
      } else if (sp.label === 'fill') txt = `墨黑 ${hex(cs.backgroundColor)}<br>胶囊，高 ${u(r.h)}`;
      else if (sp.label === 'stroke') txt = `雾蓝描边 1.5<br>${hex(getComputedStyle(document.documentElement).getPropertyValue('--agent').trim())}`;
      callouts.push({ y: r.y + r.h / 2, ex: side === 'left' ? r.x : r.x + r.w, ey: r.y + r.h / 2, html: `<b>${sp.what}</b>${txt}` });
    });
    callouts.sort((a, b) => a.y - b.y);
    for (let i = 1; i < callouts.length; i++) callouts[i].y = Math.max(callouts[i].y, callouts[i - 1].y + 66);
    const lx = side === 'left' ? S0.x - 26 : S0.x + S0.w + 26;
    callouts.forEach((c) => {
      out.push(`<circle class="rd" cx="${c.ex}" cy="${c.ey}" r="3"/><path class="ll" d="M${c.ex} ${c.ey}L${side === 'left' ? S0.x - 8 : S0.x + S0.w + 8} ${c.y}H${lx}"/>`);
      holder.insertAdjacentHTML('beforeend', `<div class="anlab ${side}" style="${side === 'left' ? 'right' : 'left'}:${side === 'left' ? hr.width - lx + 6 : lx + 6}px;top:${c.y}px">${c.html}</div>`);
    });
    svg.innerHTML = out.join('');
  }

  const FIGS = {
    /* 图:核心流程(泳道图) */
    core() {
      return lanes(['用户', '端侧系统', '云端大模型', '服务提供商'], [
        [0, 0, 'start', '想做一件事', null, { id: 'start' }],
        [0, 1, 'user', '按 Agent 键表达意图', '说 · 写 · 拍 · 点改条目', { id: 'express' }],
        [1, 2, 'sys', '判断这一次是什么', '新的需求，还是修改界面', { id: 'judge' }],
        [1, 3, 'dec', '能复用已有的界面？', null, { id: 'reuse' }],
        [2, 3, 'ai', '理解意图、规划任务', '只收到筛选后的必要情境', { id: 'plan' }],
        [2, 4, 'ai', '查询服务目录', null, { id: 'query' }],
        [3, 4, 'svc', '服务声明', '能力 · 价格 · 时段', { id: 'svc' }],
        [2, 5, 'ai', '生成界面结构', '声明式的“图纸”', { id: 'bp' }],
        [1, 6, 'sys', '用组件库渲染界面', '理解条目显示在顶部', { id: 'render' }],
        [0, 7, 'dec', '理解对、界面合用？', null, { id: 'ok' }],
        [1, 8, 'fixed', '固定的确认界面', '金额 · 对象 · 面容确认', { id: 'confirm' }],
        [3, 9, 'svc', '执行订单或交易', null, { id: 'exec' }],
        [1, 10, 'sys', '进行中的事', '屏幕顶部的墨黑胶囊', { id: 'live' }],
        [1, 11, 'sys', '写入个人记忆库', '偏好、常用的事', { id: 'mem' }],
        [0, 11, 'end', '完成', null, { id: 'end' }],
      ], [
        { a: 'start', b: 'express' }, { a: 'express', b: 'judge', route: 'hv' }, { a: 'judge', b: 'reuse' },
        { a: 'reuse', b: 'render', label: '是', seg: 0, lyo: -100 }, { a: 'reuse', b: 'plan', label: '否' },
        { a: 'plan', b: 'query' }, { a: 'query', b: 'svc', both: true }, { a: 'query', b: 'bp' },
        { a: 'bp', b: 'render', route: 'vh', label: '图纸', seg: 0 },
        { a: 'render', b: 'ok', route: 'vh' },
        { a: 'ok', b: 'express', route: 'v', label: '否：点改条目，或再按键', dash: true },
        { a: 'ok', b: 'confirm', route: 'vh', label: '是', seg: 0 },
        { a: 'confirm', b: 'exec', route: 'vh', label: '授权只限这一件事', seg: 1 },
        { a: 'exec', b: 'live', route: 'vh' }, { a: 'live', b: 'mem' }, { a: 'live', b: 'end', route: 'hv' },
      ], { rowH: 90, extraLegend: ['dash'] });
    },

    /* 图:订票的业务流程 */
    booking() {
      return lanes(['用户', '端侧系统', '云端大模型', '航旅服务商'], [
        [0, 0, 'start', '想订明天去上海的票', null, { id: 's' }],
        [0, 1, 'user', '按住 Agent 键说', '“订明天去上海的票”', { id: 'say' }],
        [1, 2, 'sys', '边缘流光；语音转写', '附上情境：当前在北京', { id: 'asr' }],
        [2, 3, 'ai', '理解并规划', '明天 · 北京→上海 · 高铁', { id: 'p1' }],
        [3, 3, 'svc', '查询车次与余票', null, { id: 'q1' }],
        [2, 4, 'ai', '生成列表界面的图纸', null, { id: 'bp' }],
        [1, 5, 'sys', '渲染订票界面', '理解条目在顶部', { id: 'r1' }],
        [0, 6, 'user', '点条目“高铁”', '改成“飞机”', { id: 'chip' }],
        [2, 7, 'ai', '按新条件重新规划', null, { id: 'p2' }],
        [3, 7, 'svc', '查询航班与价格', null, { id: 'q2' }],
        [1, 8, 'sys', '就地更新列表', '标出最便宜的一班', { id: 'r2' }],
        [0, 9, 'user', '轻按 Agent 键写', '“只看下午三点到四点起飞的”', { id: 'type', w: 268 }],
        [2, 10, 'ai', '按新条件重新规划', null, { id: 'p3' }],
        [3, 10, 'svc', '查询这个时段的航班', null, { id: 'q3' }],
        [1, 11, 'sys', '玻璃流光；就地更新', '多出条目“15–16 点起飞”', { id: 'r3' }],
        [0, 12, 'user', '点“订 15:30 这一班”', null, { id: 'pick' }],
        [1, 13, 'fixed', '确认付款 ¥640', '看一眼，面容确认', { id: 'cf' }],
        [3, 14, 'svc', '出票', null, { id: 'tk' }],
        [1, 15, 'sys', '顶部胶囊', '“明天 15:30 已订”', { id: 'live' }],
        [0, 15, 'end', '完成', null, { id: 'e' }],
      ], [
        { a: 's', b: 'say' }, { a: 'say', b: 'asr' }, { a: 'asr', b: 'p1' }, { a: 'p1', b: 'q1', both: true }, { a: 'p1', b: 'bp' },
        { a: 'bp', b: 'r1', route: 'vh' }, { a: 'r1', b: 'chip', route: 'vh' }, { a: 'chip', b: 'p2', route: 'vh' },
        { a: 'p2', b: 'q2', both: true }, { a: 'p2', b: 'r2', route: 'vh' }, { a: 'r2', b: 'type', route: 'vh' },
        { a: 'type', b: 'p3', route: 'vh' }, { a: 'p3', b: 'q3', both: true }, { a: 'p3', b: 'r3', route: 'vh' }, { a: 'r3', b: 'pick', route: 'vh' }, { a: 'pick', b: 'cf', route: 'vh' },
        { a: 'cf', b: 'tk', route: 'vh' }, { a: 'tk', b: 'live', route: 'vh' }, { a: 'live', b: 'e', route: 'h' },
      ], { rowH: 84, legend: ['start', 'user', 'sys', 'ai', 'fixed', 'svc'] });
    },

    /* 图:碰一下点餐的业务流程 */
    dine() {
      return lanes(['用户', '端侧系统', '餐馆（服务提供商）'], [
        [0, 0, 'start', '坐下，想点菜', null, { id: 's' }],
        [0, 1, 'user', '拿手机碰一下桌上的标签', null, { id: 'tap' }],
        [1, 2, 'sys', '读到标签', '山野小馆 · 6 号桌', { id: 'tag' }],
        [2, 3, 'svc', '发来菜单', '菜品和价格', { id: 'menu' }],
        [1, 4, 'sys', '对照个人记忆库', '口味偏好只在这部手机里用', { id: 'rank' }],
        [1, 5, 'sys', '生成菜单界面', '每道菜一句为你写的提示', { id: 'ui' }],
        [0, 6, 'user', '选 2 道菜，点“下单”', null, { id: 'pick' }],
        [1, 7, 'fixed', '确认付款 ¥126', '看一眼，面容确认', { id: 'cf' }],
        [2, 8, 'svc', '接单，送到 6 号桌', null, { id: 'ok' }],
        [1, 9, 'sys', '顶部胶囊', '“已下单 2 道菜”', { id: 'live' }],
        [0, 9, 'end', '等菜', null, { id: 'e' }],
      ], [
        { a: 's', b: 'tap' }, { a: 'tap', b: 'tag' }, { a: 'tag', b: 'menu', label: '只发出店名和桌号', seg: 0 },
        { a: 'menu', b: 'rank', route: 'vh' }, { a: 'rank', b: 'ui' }, { a: 'ui', b: 'pick', route: 'vh' },
        { a: 'pick', b: 'cf' }, { a: 'cf', b: 'ok' }, { a: 'ok', b: 'live', route: 'vh' }, { a: 'live', b: 'e', route: 'h' },
      ], { rowH: 90, nodeW: 300, legend: ['start', 'user', 'sys', 'fixed', 'svc'] });
    },

    /* 图:分享功能的业务流程 */
    share() {
      return lanes(['我', '我的手机', '朋友的手机', '朋友'], [
        [0, 0, 'start', '觉得“旅行分账”好用', null, { id: 's', w: 236 }],
        [0, 1, 'user', '两部手机碰一下', null, { id: 'bump' }],
        [1, 2, 'sys', '打包这个功能的做法', '界面图纸和所需服务', { id: 'pack' }],
        [1, 5, 'note', '杭州三日 4 个人的账目<br>留在我的手机里', null, { id: 'keep' }],
        [2, 3, 'sys', '收到功能', '询问朋友是否加入', { id: 'recv' }],
        [3, 4, 'user', '接受', null, { id: 'acc' }],
        [2, 5, 'sys', '重新生成界面', '朋友自己的行程和人', { id: 'regen' }],
        [3, 6, 'end', '直接使用', null, { id: 'e' }],
      ], [
        { a: 's', b: 'bump' }, { a: 'bump', b: 'pack' }, { a: 'pack', b: 'recv', agent: true, label: '只传做法，不传数据', seg: 0 },
        { a: 'recv', b: 'acc' }, { a: 'acc', b: 'regen', route: 'vh' }, { a: 'regen', b: 'e', route: 'vh' },
      ], { rowH: 92, legend: ['start', 'user', 'sys'], extraLegend: ['agentedge'] });
    },

    /* 图:人与人之间的事务沟通(租房):中间的房源描述由双方的 Agent 代替 */
    rent() {
      return lanes(['房东', '房东的 Agent', '租客的 Agent', '租客'], [
        [0, 0, 'start', '有一套房要出租', null, { id: 's1' }],
        [3, 0, 'start', '想在望京附近租房', null, { id: 's2' }],
        [0, 1, 'user', '拍照，说出实际情况', '采光、噪音、押金', { id: 'tell' }],
        [3, 1, 'user', '说出自己的条件', '通勤、预算、采光', { id: 'need' }],
        [1, 2, 'sys', '如实记下事实', '采光、噪音、地铁、押金', { id: 'rec' }],
        [2, 2, 'sys', '筛选可能合适的房源', null, { id: 'find' }],
        [2, 3, 'sys', '向房东的 Agent 询问', '只问和条件有关的事', { id: 'ask' }],
        [1, 3, 'sys', '按记录如实回答', null, { id: 'ans' }],
        [2, 4, 'sys', '按租客的条件生成界面', '通勤 32 分钟 · 采光 · 车声', { id: 'ui' }],
        [3, 5, 'user', '点“约周六看房”', null, { id: 'book' }],
        [2, 6, 'sys', '发出预约', null, { id: 'req' }],
        [1, 6, 'sys', '对照房东的日程', null, { id: 'cal' }],
        [0, 7, 'user', '确认时间', null, { id: 'ok' }],
        [3, 8, 'end', '周六看房', null, { id: 'e' }],
      ], [
        { a: 's1', b: 'tell' }, { a: 's2', b: 'need' }, { a: 'tell', b: 'rec' }, { a: 'need', b: 'find', route: 'vh' },
        { a: 'find', b: 'ask' }, { a: 'ask', b: 'ans', agent: true, both: true },
        { a: 'ask', b: 'ui' }, { a: 'ui', b: 'book', route: 'vh' }, { a: 'book', b: 'req', route: 'vh' },
        { a: 'req', b: 'cal', agent: true }, { a: 'cal', b: 'ok', route: 'vh' }, { a: 'ok', b: 'e', route: 'vh' },
        { a: 'rec', b: 'ans', dash: true },
      ], { rowH: 90, legend: ['start', 'user', 'sys'], extraLegend: ['agentedge'] });
    },

    /* 图:页面流程(四列,每列一个任务,自上而下) */
    pages() {
      const cols = [
        ['订票', [['主屏幕', '进行中的事、预测、常用的事'], ['订票列表', '理解条目 + 三个车次'], ['订票列表', '改成飞机，就地更新'], ['订票列表', '只留下午三点到四点的航班'], ['确认界面', '¥640 · 面容确认', 1], ['主屏幕', '顶部胶囊：已订']],
          ['按住 Agent 键', '点改条目', '轻按 Agent 键', '点“订这一班”', '看一眼，确认']],
        ['上门维修', [['主屏幕', ''], ['取景画面', '摄像头画面占满上方'], ['维修界面', '照片、理解条目、师傅'], ['确认界面', '¥80 起 · 面容确认', 1], ['主屏幕', '顶部胶囊：师傅在路上']],
          ['连按两下', '点中出水口', '点“王师傅”', '看一眼，确认']],
        ['点餐', [['任意界面', ''], ['菜单', '每道菜一句为你写的提示'], ['确认界面', '¥126 · 面容确认', 1], ['菜单', '顶部胶囊：已下单']],
          ['碰一下标签', '点“下单”', '看一眼，确认']],
        ['分享功能', [['旅行分账（我）', '环形图 + 四个人的结算'], ['收到的功能（朋友）', '是否加入'], ['旅行分账（朋友）', '朋友自己的行程和人']],
          ['两部手机相碰', '接受']],
      ];
      const W = 1150, colW = W / 4, bw = 236, bh = 80, gap = 66, top = 70;
      const nodes = [], edges = [];
      cols.forEach(([title, pages, triggers], c) => {
        pages.forEach(([t, sub, fixed], i) => nodes.push({ id: `c${c}p${i}`, kind: fixed ? 'pagefixed' : 'page', text: t, sub: sub || null, x: c * colW + (colW - bw) / 2, y: top + i * (bh + gap), w: bw, h: bh }));
        triggers.forEach((tr, i) => edges.push({ a: `c${c}p${i}`, b: `c${c}p${i + 1}`, label: tr, side: true }));
      });
      const H = top + 6 * (bh + gap);
      const f = flow({ w: W, h: H, laneH: H, vlanes: cols.map(([t], c) => ({ label: t, x: c * colW, w: colW })), nodes, edges });
      f.querySelectorAll('.elabel.side').forEach((l) => { l.style.width = '118px'; });
      return f;
    },

    /* 图:信息架构 */
    ia() {
      const T = {
        text: 'GenUI 手机', children: [
          { text: '主屏幕', children: [
            { text: '进行中的事', sub: '屏幕顶部的墨黑胶囊', kind: 'fixed' },
            { text: '预测卡片', sub: '系统预测的下一件事，可直接操作', kind: 'gen' },
            { text: '常用的事', sub: '用户自己固定的条目' },
            { text: '意图入口', sub: '“想做什么？”输入栏', kind: 'gen' }] },
          { text: '生成的界面', children: [
            { text: '理解条目', sub: '系统的理解，每个都可点改', kind: 'gen' },
            { text: '内容区', sub: '列表、卡片、照片、图表', kind: 'gen' },
            { text: '主要操作', sub: '底部一个墨黑按钮' }] },
          { text: '最近的事', children: [
            { text: '复用的界面', sub: '同类的事再来时直接取出' },
            { text: '固定的界面', sub: '用户固定到主屏幕的' }] },
          { text: '系统固定层', children: [
            { text: '确认界面', sub: '付款、发送、删除 · 面容确认', kind: 'fixed' },
            { text: '电话与紧急呼叫', kind: 'fixed' },
            { text: '相机', sub: '连按两下 Agent 键', kind: 'fixed' },
            { text: '系统键盘', kind: 'fixed' }] },
          { text: '设置', children: [
            { text: '个人记忆库', sub: '查看、修改、删除偏好' },
            { text: '授权记录', sub: '按事授权，办完即止' },
            { text: '通知', sub: '只来自自己的事和真实的人' },
            { text: '服务目录', sub: '已接入的服务提供商' }] },
        ],
      };
      const t = Kit.tree(T, { colX: [0, 250, 520], widths: [200, 210, 470], nodeH: 54, gap: 10, w: 1000 });
      const wrap = el('div');
      wrap.appendChild(t);
      wrap.insertAdjacentHTML('beforeend', '<div class="legend" style="position:relative;margin-top:26px;justify-content:flex-start;padding-left:250px"><span><i class="sw fixed" data-sq></i>系统固定层（不生成）</span><span><i class="sw" style="box-shadow:inset 0 0 0 1.8px var(--mist-500)" data-sq></i>由 AI 生成</span><span><i class="sw" style="box-shadow:inset 0 0 0 1.6px #b5bdc6" data-sq></i>系统组织，用户可调整</span></div>');
      return wrap;
    },

    /* 图:系统架构(端云协同) */
    arch() {
      const N = [];
      const g = (id, x, y, w, h, text, cls) => N.push({ id, kind: 'group', x, y, w, h, text, cls });
      const n = (id, kind, x, y, w, h, text, sub) => N.push({ id, kind, x, y, w, h, text, sub });
      // 交互层
      g('gin', 0, 0, 1150, 150, '交互层');
      n('key', 'user', 30, 56, 255, 74, 'Agent 键', '按住 · 轻按 · 连按两下');
      n('touch', 'user', 310, 56, 255, 74, '触屏', '点内容、点改理解条目');
      n('cam', 'user', 590, 56, 255, 74, '摄像头与麦克风', '说和拍');
      n('nfc', 'user', 870, 56, 250, 74, '碰一下', '标签、另一部手机');
      // 端侧
      g('gdev', 0, 200, 640, 470, '端侧：GenUI 手机');
      n('dm', 'sys', 30, 256, 280, 80, '端侧模型', '语音识别、简单意图');
      n('pf', 'sys', 330, 256, 280, 80, '隐私筛选', '只送出这件事需要的情境');
      n('re', 'sys', 30, 356, 280, 80, '界面渲染引擎', '按图纸用组件库渲染');
      n('ru', 'sys', 330, 356, 280, 80, '界面复用', '固定 · 复用 · 即时三层');
      n('mem', 'sys', 30, 456, 580, 80, '个人记忆库', '偏好、常用的事、联系人与授权记录，只在手机里');
      n('fx', 'fixed', 30, 556, 580, 84, '系统固定层', '确认界面 · 面容识别 · 安全芯片');
      // 云端
      g('gcloud', 700, 200, 450, 470, '云端', 'mist');
      n('llm', 'ai', 730, 256, 390, 84, '大模型：理解与规划', '意图理解、任务拆解、追问');
      n('gen', 'ai', 730, 364, 390, 84, '界面结构生成', '输出声明式的“图纸”，不输出代码');
      n('tool', 'ai', 730, 472, 390, 84, '工具调用', '查询服务、比较报价、提交订单');
      n('cn', 'note', 730, 570, 390, 80, '不保存个人记忆；每次只拿到<br>端侧筛选后的必要情境');
      // 服务层
      g('gsvc', 0, 720, 1150, 160, '服务层');
      n('dir', 'svc', 30, 776, 340, 80, '服务声明处', '能力、价格、时段，写给 AI 读');
      n('api', 'svc', 405, 776, 340, 80, '服务提供商的接口', '出行、外卖、维修、支付……');
      n('oa', 'svc', 780, 776, 340, 80, '其他人的 Agent', '人与人之间的事务沟通');
      const E = [
        { a: 'gin', b: 'gdev', route: 'pts', pts: [[320, 150], [320, 200]] },
        { a: 'gdev', b: 'gcloud', route: 'pts', pts: [[640, 320], [700, 320]], agent: true },
        { a: 'gcloud', b: 'gdev', route: 'pts', pts: [[700, 404], [640, 404]], agent: true },
        { a: 'gcloud', b: 'gsvc', route: 'pts', pts: [[925, 670], [925, 720]], both: true },
        { a: 'gdev', b: 'gsvc', route: 'pts', pts: [[320, 670], [320, 720]], both: true },
      ];
      const f = flow({ w: 1150, h: 880, nodes: N, edges: E });
      N.filter((x) => x.cls).forEach((x) => { const i = N.indexOf(x); f.querySelectorAll('.node')[i].classList.add(x.cls); });
      const lab = (x, y, t) => { const d = el('div', 'elabel', t); Object.assign(d.style, { left: x + 'px', top: y + 'px' }); f.appendChild(d); };
      lab(670, 296, '必要情境'); lab(670, 428, '界面图纸');
      lab(1000, 695, '查询 · 调用'); lab(440, 695, '碰一下取菜单 · 确认后执行');
      return f;
    },

    /* 图:低保真原型(线框) */
    lofi() {
      const k = 0.6, b = (h) => Kit.bare(h, { lofi: true, scale: k });
      return gallery([
        [b(UI.home()), '主屏幕'], [b(UI.train()), '订票界面'], [b(UI.flight()), '点改条目之后'], [b(UI.flightKb()), '写一条意见'],
        [b(UI.confirm()), '确认界面'], [b(UI.finderBare()), '取景画面'], [b(UI.lookBare()), '维修界面'], [b(UI.menu()), '菜单'],
      ]);
    },

    /* 图:高保真原型(订票一件事的全过程) */
    hifi() {
      const k = 0.6, b = (h) => Kit.bare(h, { scale: k });
      const a = cue(b(UI.homeSay()), 1.4, HOLD);
      const t = tapAt(b(UI.train()), '.chip', 2);
      const kb = cue(b(UI.flightKb()), 1.0, TAP_REVISE);
      const pm = tapAt(b(UI.afternoon()), '.cta');
      return gallery([
        [a, '按住 Agent 键说', '边缘流光；说的话逐字出现'], [t, '生成的订票界面', '点条目“高铁”'], [b(UI.flight()), '条目改成“飞机”', '列表就地更新，改过的条目描边'], [kb, '轻按 Agent 键写', '玻璃流光：对这个界面提意见'],
        [pm, '按意见更新', '多出条目，点“订这一班”'], [b(UI.confirm()), '固定的确认界面', '从底部升起，看一眼确认'], [b(UI.confirmOk()), '面容确认通过', '圆环里换成对勾'], [b(UI.homeDone()), '回到主屏幕', '顶部胶囊显示进行中的事'],
      ]);
    },

    /* 图:异常状态 */
    states() {
      const k = 0.6, b = (h) => Kit.bare(h, { scale: k });
      return gallery([
        [b(UI.generating()), '生成中', '先出理解条目，内容区占位'], [b(UI.uncertain()), '理解不确定', '给出候选，点一下即可'],
        [b(UI.offline()), '断网', '显示上一次的结果，不能下单'], [b(UI.failed()), '服务失败', '售完的标出，给出替代'],
      ]);
    },

    /* 图:Agent 键的三种按法和两种光 */
    cues() {
      const k = 0.66, p = (h) => Kit.phone(h, { scale: k });
      return gallery([
        [cue(p(UI.homeSay()), 1.4, HOLD), '按住 · 说', '边缘流光：提一个新的需求'],
        [cue(p(UI.flightKb()), 1.0, TAP_REVISE), '轻按 · 写', '玻璃流光：修改眼前的界面'],
        [cue(p(UI.finder()), 1.2, DOUBLE), '连按两下 · 看', '边缘流光：提一个新的需求'],
      ], { cols: 3, gap: 100 });
    },

    /* 图:视觉概念稿(深色、浅色两套) */
    concept() {
      const k = 0.58, p = (h, theme) => Kit.phone(h, { scale: k, theme });
      const g = gallery([
        [p(UI.home(), 'dark'), '深色方案 · 主屏幕'], [p(UI.flight(), 'dark'), '深色方案 · 订票'],
        [p(UI.home(), 'light'), '浅色方案 · 主屏幕'], [p(UI.flight(), 'light'), '浅色方案 · 订票'],
      ], { cols: 4, gap: 44 });
      return g;
    },

    /* 图:关键界面视觉设计图 */
    visual() {
      const k = 0.58, p = (h, theme = 'light') => Kit.phone(h, { scale: k, theme });
      return gallery([
        [p(UI.home()), '主屏幕'], [p(UI.flight()), '订票'], [p(UI.confirm()), '确认付款'], [p(UI.finder()), '取景'],
        [p(UI.look()), '上门维修'], [p(UI.menu()), '菜单'], [p(UI.shareMine()), '旅行分账（我）'], [p(UI.shareFriend(), 'dark'), '旅行分账（朋友）'],
      ], { cols: 4, gap: 44 });
    },

    /* 图:视觉规范(颜色、字体、圆角、材质、间距、动效)。数值一律从 tokens.css 读 */
    spec() {
      const cs = getComputedStyle(document.documentElement), v = (n) => cs.getPropertyValue(n).trim();
      const wrap = el('div', 'spec');
      const panel = (title, body, cls = '') => { const p = el('div', 'sp ' + cls, `<div class="sph">${title}</div>`); p.appendChild(typeof body === 'string' ? el('div', 'spb', body) : body); wrap.appendChild(p); return p; };
      // 颜色
      const main = [['雾白', '--mist-50', '画布与界面的底'], ['墨黑', '--ink', '文字、主要按钮、系统固定层'], ['雾蓝', '--agent', '主题色，只属于 Agent'], ['雾蓝 · 深', '--agent-ink', '雾蓝的小字']];
      const steps = [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950];
      panel('色彩', `<div class="sw-main">${main.map(([n, t, d]) => `<div class="swm"><i style="background:${v(t)}" data-sq></i><b>${n}</b><span>${v(t).toUpperCase()}</span><small>${d}</small></div>`).join('')}</div>`
        + `<div class="sw-scale">${steps.map((k) => `<div><i style="background:${v('--mist-' + k)}"></i><span>${k}</span></div>`).join('')}</div><div class="spn">雾蓝色阶 50—950（500 即主题色），壁纸与机身颜色均取自此色阶</div>`);
      // 字体
      const H0 = D.home, c0 = H0.cards[0];
      const type = [['--t-display', H0.greeting, '大标题', '宋体 40/1.12'], ['--t-number', '¥' + B.confirm.amount, '主数字', 'New York 58'], ['--t-title', c0.title, '标题', '苹方 中粗 18'],
        ['--t-body', c0.detail, '正文', '苹方 常规 15'], ['--t-label', c0.buttons[0] + ' · ' + c0.buttons[1], '标签', '苹方 中粗 14'], ['--t-caption', B.stateFlight.rows[2].tag, '说明', '苹方 中粗 12']];
      panel('字体', `<div class="ty">${type.map(([t, s, n, d]) => `<div class="tyr"><span class="tys" style="font:var(${t})">${H(s)}</span><span class="tyn"><b>${n}</b>${d}</span></div>`).join('')}</div>`);
      // 圆角
      const P1 = GenUISquircle.path(20, 20, 250, 150, 40, 24), P2 = GenUISquircle.capsulePath(310, 65, 220, 60, 32);
      const arc = 'M60 20H230A40 40 0 0 1 270 60V130A40 40 0 0 1 230 170H60A40 40 0 0 1 20 130V60A40 40 0 0 1 60 20Z';
      panel('圆角', `<svg class="rad" viewBox="0 0 560 200"><path d="${P1}" class="sq"/><path d="${arc}" class="arc"/><path d="${P2}" class="sq"/>`
        + `<text x="145" y="102" text-anchor="middle">圆角矩形</text><text x="420" y="102" text-anchor="middle">胶囊</text></svg>`
        + `<div class="spn"><b>圆角矩形</b>：屏幕、卡片、图标、确认界面；圆角约为短边的 37%，不超过 38%（卡片 ${parseInt(v('--r-card'))}、图标 ${parseInt(v('--r-icon'))}、程序坞 ${parseInt(v('--r-dock'))}）。<br><b>胶囊</b>：按钮、理解条目、输入栏、顶部胶囊。<br>两类都是连续曲率，虚线为普通圆角（圆弧接直线）作对照。</div>`);
      // 材质
      const mat = Kit.screen(`<div class="mat"><div class="card" data-glass="card"><div class="t">玻璃</div><div class="d">生成的界面</div></div>`
        + `<div class="matc"><span class="btn pri" data-cap>墨黑实体 · 系统固定层</span><span class="chip" data-glass="pill" data-agent><span class="spark" style="display:inline-block;margin-right:8px;vertical-align:1px"></span>雾蓝 · Agent</span></div></div>`, { cls: 'panelsc' });
      const mp = panel('材质', el('div', 'spb'));
      mp.querySelector('.spb').appendChild(mat);
      mp.querySelector('.spb').insertAdjacentHTML('beforeend', '<div class="spn">三种材质对应三种来源：大模型生成的内容用折射玻璃，系统本身用墨黑实体，Agent 的理解与经手的内容用雾蓝</div>');
      // 间距
      const sp = [['页边距', '--margin'], ['卡片内边距', '--s-5'], ['块间距', null, 14], ['间距阶', null]];
      const ladder = [8, 12, 16, 20, 28, 40];
      panel('间距', `<div class="spc">${[['页边距', parseInt(v('--margin'))], ['卡片内边距', parseInt(v('--s-5'))], ['块之间', 14]].map(([n, x]) => `<div class="spr"><span>${n}</span><i style="width:${x * 4}px"></i><b>${x}</b></div>`).join('')}`
        + `<div class="spr"><span>间距阶</span>${ladder.map((x) => `<i class="lad" style="width:${x * 1.4}px;height:${x * 1.4}px"></i>`).join('')}<b>${ladder.join(' / ')}</b></div></div><div class="spn">单位为手机逻辑像素（屏幕宽 ${parseInt(v('--phone-w'))}）</div>`);
      // 动效
      const bez = (s) => s.match(/[\d.]+/g).map(Number);
      const curve = ([x1, y1, x2, y2]) => `M0 160C${x1 * 200} ${160 - y1 * 160} ${x2 * 200} ${160 - y2 * 160} 200 0`;
      const g1 = bez(v('--ease-glide')), g2 = bez(v('--ease-in-out'));
      const durs = [['--dur-micro', '轻点反馈'], ['--dur-ui', '界面变化'], ['--dur-scene', '场景切换']];
      panel('动效', `<div class="mo"><svg viewBox="-10 -10 220 180"><rect x="0" y="0" width="200" height="160" class="ax"/><path d="${curve(g2)}" class="c2"/><path d="${curve(g1)}" class="c1"/></svg>`
        + `<div class="mol"><div><i class="l1"></i>滑行 (${g1.join(', ')})<small>界面出现、更新</small></div><div><i class="l2"></i>缓入缓出 (${g2.join(', ')})<small>机位移动</small></div>`
        + durs.map(([t, n]) => `<div class="dur"><span>${n}</span><i style="width:${parseInt(v(t)) / 4}px"></i><b>${parseInt(v(t))} ms</b></div>`).join('') + '</div></div>');
      return wrap;
    },

    /* 图:标准控件库 */
    components() {
      const g = el('div', 'comp');
      const cell = (title, sub, inner, { w = 360, h = 190, k = 1, iw, ih } = {}) => {
        const c = el('div', 'cc');
        const box = el('div', 'ccb'); box.style.width = w + 'px'; box.style.height = h + 'px';
        const sc = Kit.screen(`<div class="cin">${inner}</div>`, { cls: 'panelsc' });
        sc.style.width = (iw || w / k) + 'px'; sc.style.height = (ih || h / k) + 'px';
        if (k !== 1) { sc.style.transform = `scale(${k})`; sc.style.transformOrigin = '0 0'; }
        box.appendChild(sc); c.appendChild(box);
        c.insertAdjacentHTML('beforeend', `<div class="cap-s">${title}<small>${sub}</small></div>`);
        g.appendChild(c);
      };
      const st = B.stateFlight, c0 = D.home.cards[0], c1 = D.home.cards[1], r = st.rows[2], r0 = st.rows[0];
      const sp = '<span class="spark"></span>';
      cell('理解条目', '雾蓝圆点 + 玻璃胶囊；被改过的条目描边', `<div class="chips">${sp}${st.chips.map((x, i) => `<span class="chip" data-glass="pill"${i === st.changedChipIndex ? ' data-agent' : ''}>${H(x)}</span>`).join('')}</div>`);
      cell('按钮', '主要操作墨黑实心，次要操作玻璃', `<div class="btns" style="margin:0 0 16px">${c0.buttons.map((b, j) => (j === 0 ? `<span class="btn pri" data-cap>${H(b)}</span>` : `<span class="btn" data-glass="pill">${H(b)}</span>`)).join('')}</div><div class="btn pri cta" data-cap>${H(st.cta)}</div>`);
      cell('顶部胶囊', '进行中的事，系统固定层', `<div class="live solid" data-cap style="position:relative;top:auto;left:auto;transform:none;display:inline-flex"><span class="dot"></span>${H(D.home.live)}</div><div style="height:14px"></div><div class="live solid" data-cap style="position:relative;top:auto;left:auto;transform:none;display:inline-flex"><span class="dot"></span>${H(B.liveAfter)}</div>`);
      cell('卡片', '玻璃圆角矩形；Agent 经手的加描边', `<div class="card" data-glass="card" data-agent><div class="t">${H(c0.title)}</div><div class="d">${H(c0.detail)}</div></div>`);
      cell('列表与条目', '时间、说明、价格、标签', `<div class="list" data-glass="card"><div class="rowi"><div><div class="time">${H(r0.time)}</div><div class="d">${H(r0.detail)}</div></div><div class="price">${H(r0.price)}</div></div><div class="rowi"><div><div class="time">${H(r.time)}</div><div class="d">${H(r.detail)}</div><div class="tag">${H(r.tag)}</div></div><div class="price">${H(r.price)}</div></div></div>`, { h: 190 });
      cell('意图入口', '常用的事 + 输入栏，按 Agent 键也可', `<div class="chips" style="margin-bottom:14px">${D.home.pinned.map((p) => `<span class="chip" data-glass="pill">${H(p)}</span>`).join('')}</div><div class="ask" data-glass="bar">${sp}${H(D.home.askPlaceholder)}</div>`);
      cell('系统键盘', '轻按 Agent 键弹出，液态玻璃', `<div class="kbov" data-glass-scope="kb" style="position:absolute;left:0;right:0;bottom:0">${S.keyboard({ text: B.typed, typed: 5 })}</div>`, { w: 360, h: 300, k: 360 / 402 });
      cell('确认界面', '付款、发送、删除前出现，不由 AI 生成', S.confirm().replace('<div class="dim"></div>', ''), { w: 360, h: 300, k: 0.7 });
      cell('提示与反馈', '偏好已记住；轻点处的圆点', `${S.memo(B.memory)}<div class="tapdot" style="left:300px;top:90px"></div>`, { w: 360, h: 300, k: 360 / 402 });
      return g;
    },

    /* 图:标注(主屏幕、订票界面):尺寸、间距、字体、颜色。数值在页面上量出来,不是手写的 */
    annot() {
      const k = 0.74, g = el('div', 'annot');
      const one = (html, specs, side) => {
        const holder = el('div', 'anh ' + side);
        const node = Kit.bare(html, { scale: k });
        holder.appendChild(node);
        const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg'); svg.classList.add('anl');
        holder.appendChild(svg);
        Kit.after.push(() => redline(holder, node, svg, specs, side, k));
        g.appendChild(holder);
      };
      one(UI.home(), [
        { sel: '.live', label: 'font', what: '顶部胶囊' , dim: 'h' },
        { sel: '.hello', label: 'font', what: '问候' },
        { sel: '.card', nth: 0, dim: 'pad', what: '卡片' },
        { sel: '.card', nth: 0, dim: 'gap', to: ['.card', 1] },
        { sel: '.card .t', nth: 0, label: 'font', what: '卡片标题' },
        { sel: '.card .d', nth: 0, label: 'font', what: '卡片说明' },
        { sel: '.btn.pri', nth: 0, dim: 'h', label: 'fill', what: '主要按钮' },
        { sel: '.ask', dim: 'h', what: '输入栏' },
        { sel: '.ask', dim: 'margin' },
      ], 'left');
      one(UI.flight(), [
        { sel: '.chip', nth: 2, dim: 'h', what: '理解条目', label: 'stroke' },
        { sel: '.list', dim: 'margin' },
        { sel: '.rowi .time', nth: 0, label: 'font', what: '时间' },
        { sel: '.rowi .d', nth: 0, label: 'font', what: '说明' },
        { sel: '.rowi .price', nth: 0, label: 'font', what: '价格' },
        { sel: '.rowi', nth: 0, dim: 'h', what: '列表行' },
        { sel: '.tag', nth: 0, label: 'font', what: '标签' },
        { sel: '.cta', dim: 'h', label: 'fill', what: '主要按钮' },
      ], 'right');
      return g;
    },

    /* 图:用户画像 */
    persona() {
      const P = [
        { n: '林岚', a: '32 岁 · 产品经理', q: '“我只想把事办完，不想在五个应用之间来回切。”', goal: '通勤、出差、开会之间的空隙里快速办事', pain: '订一张票要在几个应用里比价；常用的操作藏在很深的菜单里', gain: '说一句话得到一个界面，理解错了点一下就改' },
        { n: '王建国', a: '67 岁 · 退休教师', q: '“图标太多，我怕点错，付钱更怕。”', goal: '叫车、挂号、和家人视频，不用每次请子女帮忙', pain: '字小、图标多，找不到入口；不清楚自己在付什么钱', gain: '直接说要做的事；付款前固定的确认界面写清金额' },
        { n: '陈默', a: '22 岁 · 大学生', q: '“好用的东西，想让朋友马上也能用。”', goal: '和同学出游、聚餐、合租，常常要一起记账', pain: '为一次旅行就要大家都装同一个应用、注册账号', gain: '两部手机碰一下，把功能分享给朋友，各用各的数据' },
      ];
      const g = el('div', 'persona');
      P.forEach((p) => g.insertAdjacentHTML('beforeend', `<div class="pc"><div class="ph"><i data-sq>${p.n[0]}</i><div><b>${p.n}</b><span>${p.a}</span></div></div><div class="pq">${p.q}</div>`
        + `<dl><dt>目标</dt><dd>${p.goal}</dd><dt>痛点</dt><dd>${p.pain}</dd><dt>GenUI 带来的改变</dt><dd>${p.gain}</dd></dl></div>`));
      return g;
    },

    /* 图:故事板(家里的水龙头漏水) */
    story() {
      const k = 0.36, b = (h, o = {}) => Kit.bare(h, { scale: k, ...o });
      const photo = el('div', 'sbph', '<img class="still" src="faucet.jpg" alt="">');
      const icon = (svg) => el('div', 'sbic', svg);
      const I = {
        search: '<svg viewBox="0 0 48 48"><circle cx="21" cy="21" r="12"/><path d="M30 30l10 10"/></svg>',
        list: '<svg viewBox="0 0 48 48"><path d="M10 13h28M10 24h28M10 35h20"/></svg>',
        call: '<svg viewBox="0 0 48 48"><path d="M15 8l6 9-4 4c2 5 6 9 11 11l4-4 9 6-3 6c-14 1-29-14-28-28z"/></svg>',
        pay: '<svg viewBox="0 0 48 48"><rect x="7" y="13" width="34" height="23" rx="5"/><path d="M7 20h34"/></svg>',
      };
      const row = (title, cells, cls) => {
        const r = el('div', 'sbr ' + cls, `<div class="sbt">${title}</div>`);
        const strip = el('div', 'sbs');
        cells.forEach(([node, t, d], i) => {
          const c = el('div', 'sbc');
          c.appendChild(node);
          c.insertAdjacentHTML('beforeend', `<div class="sbx"><b>${i + 1}. ${t}</b><span>${d}</span></div>`);
          strip.appendChild(c);
          if (i < cells.length - 1) strip.insertAdjacentHTML('beforeend', '<div class="sba">→</div>');
        });
        r.appendChild(strip);
        return r;
      };
      const g = el('div', 'story');
      g.appendChild(row('现在：在几个应用之间来回', [
        [photo.cloneNode(true), '发现漏水', '先想该找谁修'],
        [b(S.oldHome(), { old: true }), '找应用', '在几十个图标里找能叫维修的'],
        [icon(I.search + I.list), '搜索、比较', '看评价、比价格、看多久能来'],
        [icon(I.call), '打电话约时间', '说清楚哪里漏、家在哪'],
        [icon(I.pay), '另外付款', '上门后再打开付款应用'],
      ], 'now'));
      g.appendChild(row('使用 GenUI：说清楚一次，其余交给系统', [
        [photo, '发现漏水', '拿起手机'],
        [b(UI.finder()), '连按两下 Agent 键', '对准水龙头'],
        [b(UI.look()), '认出问题', '列出附近能上门的师傅'],
        [b(UI.repairConfirm()), '看一眼确认', '固定的确认界面'],
        [b(S.home().replace(H(D.home.live), H(D.look.liveAfter))), '等师傅上门', '顶部胶囊跟进进度'],
      ], 'gen'));
      return g;
    },

    /* 附录图:开场视频逐段截图(字幕取 screens.json 的 captions,时间取 timeline.synced.json) */
    async video() {
      const T = await fetch('../../../demo/opening-video/timeline.synced.json').then((r) => r.json());
      const shots = (T.shots || T.segments || []);
      const C = D.captions, g = el('div', 'vgrid');
      const ids = ['S1', 'S2', 'S3', 'S4', 'S5', 'S6', 'S7', 'S8', 'S9', 'S10', 'S11', 'S12'];
      ids.forEach((id, i) => {
        const sh = shots.find((x) => x.id === id) || {};
        const a = sh.start ?? sh.from ?? sh.t0, b = sh.end ?? sh.to ?? sh.t1;
        const cap = id === 'S12' ? `${C.S8_wordmark} ${C.S8_tagline}` : C[id].replace(/\|/g, '').replace(/[\[\]]/g, '');
        const tm = a != null ? `${(+a).toFixed(1)}—${(+b).toFixed(1)} 秒` : '';
        g.insertAdjacentHTML('beforeend', `<div class="vc"><img src="video/s${String(i + 1).padStart(2, '0')}.jpg" alt=""><div class="vt"><b>${id}</b><span>${tm}</span></div><div class="vcap">${H(cap)}</div></div>`);
      });
      return g;
    },
  };

  const make = FIGS[name];
  if (!make) { root.textContent = '没有这幅图：' + name; return; }
  const out = await make();
  root.appendChild(out);
  await Kit.finish(root, { glass: !!root.querySelector('.screen:not(.lofi)') });
})();
