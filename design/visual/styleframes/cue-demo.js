/* 样张 ?view=cue:Agent 键的三种按法和两种光。三台手机同时播放,循环。光由 ../agentcue.js 绘制,这里只排时间和界面的变化。
 *   按住 · 说      主屏幕上说一个新的需求       → 边缘流光(视频 S3)
 *   轻按 · 写      对眼前生成的界面提意见       → 玻璃流光(视频 S4)
 *   连按两下 · 看  用摄像头看,提一个新的需求   → 边缘流光(视频 S5)
 * 手机是 2D 样张里"S1 结尾 · 主屏幕"和"S3 · 按住,说。"的克隆。?view=cue&t=秒数 停在那一刻(截图用,就绪后 <html data-readycue="1">)。 */
(function () {
  if (document.documentElement.dataset.view !== 'cue') return;

  const LOOP = 8, AT = 0.8, END = 3.4, GAP = 0.25;   // 一个循环 8 秒:0.8 秒按下,输入到 3.4 秒交给 Agent
  const SAID = '订明天去上海的票', TYPED = '把价格放到最上面';
  const cells2d = document.querySelectorAll('.sec2d .row > .cell');
  const HOME = cells2d[1], S3A = cells2d[2], BOOK = cells2d[3];
  const PHONES = [
    { type: 'hold', mode: 'ask', src: HOME, name: '按住 · 说', light: '边缘流光', kind: '在主屏幕上,说一个新的需求',
      note: '按住期间是说话:意图入口变成声波线,说的话逐字出现;屏幕四周的光随音量起伏。松开就交给 Agent,光退回键里。视频 S3。' },
    { type: 'tap', mode: 'revise', src: BOOK, name: '轻按 · 写', light: '玻璃流光', kind: '对眼前这个界面,写一条意见',
      note: '底部升起输入栏,写下意见;没有边框,光只在玻璃上流动,打字时轻轻跳。发出后光退回键里,界面按意见重排:价格移到最前、从低到高。视频 S4。' },
    { type: 'double', mode: 'ask', src: HOME, name: '连按两下 · 看', light: '边缘流光', kind: '用摄像头看,提一个新的需求',
      note: '光闪两下,打开取景画面(视频里是实拍的水龙头);取景时屏幕四周的光轻轻呼吸。点中要看的东西就交给 Agent,光退回键里。视频 S5。' },
  ];

  const clamp01 = (x) => Math.max(0, Math.min(1, x));
  const smooth = (a, b, x) => { const u = clamp01((x - a) / (b - a)); return u * u * (3 - 2 * u); };
  const easeOut = (x) => 1 - (1 - clamp01(x)) ** 3;

  const row = document.getElementById('cueRow');
  const phones = PHONES.map((P) => {
    const cell = document.createElement('div');
    cell.className = 'cell';
    const pw = P.src.querySelector('.pw').cloneNode(true);
    pw.querySelectorAll('.glass-canvas, .agent-cue').forEach((c) => c.remove());
    cell.appendChild(pw);
    cell.insertAdjacentHTML('beforeend', `<div class="cap">${P.name}<b class="${P.mode === 'revise' ? 'glass' : 'edge'}">${P.light}</b></div><div class="kind">${P.kind}</div><div class="note">${P.note}</div>`);
    row.appendChild(cell);
    const screen = pw.querySelector('.screen'), body = screen.querySelector('.body');
    const ph = { ...P, screen, body, key: pw.querySelector('.k-agent'), event: { type: P.type, at: AT, until: END, mode: P.mode } };

    if (P.type === 'hold') {          // 主屏幕:说话时意图入口换成说的话和声波线
      ph.idle = [body.querySelector('.chips'), body.querySelector('.ask')];
      body.insertAdjacentHTML('beforeend', `<div class="say" style="position:absolute;left:0;right:0;bottom:0;opacity:0"><div class="spoken"><span class="st"></span><span class="caret"></span></div>${S3A.querySelector('.wave').outerHTML}</div>`);
      ph.say = body.querySelector('.say'); ph.st = ph.say.querySelector('.st'); ph.wave = ph.say.querySelector('.wave');
      ph.wave.style.transformOrigin = '50% 50%';
    }
    if (P.type === 'tap') {           // 订票列表:底部升起输入栏;发出后按意见重排
      body.querySelector('.cta').insertAdjacentHTML('beforebegin', '<div class="ask fb" data-glass="bar" style="display:none"><span class="spark"></span><span class="ft"></span><span class="caret"></span></div>');
      ph.bar = body.querySelector('.ask.fb'); ph.ft = ph.bar.querySelector('.ft');
      ph.list = body.querySelector('.list');
      ph.rows = [...ph.list.querySelectorAll('.rowi')];
      ph.byPrice = [...ph.rows].sort((a, b) => parseFloat(a.querySelector('.price').textContent.replace(/[^\d.]/g, '')) - parseFloat(b.querySelector('.price').textContent.replace(/[^\d.]/g, '')));
      ph.pf = false; ph.barShown = false;
    }
    if (P.type === 'double') {        // 主屏幕 → 取景画面;点中漏水处
      screen.insertAdjacentHTML('beforeend', '<div class="cam"><div class="vf" data-sq><span class="ring"></span></div></div><div class="touch" style="left:242px;top:342px"><i></i></div>');
      ph.cam = screen.querySelector('.cam'); ph.ring = ph.cam.querySelector('.ring');
      ph.touch = screen.querySelector('.touch'); ph.spread = ph.touch.querySelector('i');
    }
    return ph;
  });

  const Q = new URLSearchParams(location.search);
  const FROZEN = Q.has('t') ? +Q.get('t') : null;
  const bar = document.getElementById('cueBar'), dot = bar.querySelector('.track i');
  const LABEL = [['press', AT, AT + 0.35], ['input', AT + 0.35, END], ['done', END, END + 0.8]];

  function frame(t) {
    let glassDirty = false;
    // 完全淡出的玻璃元素要真的拿掉:玻璃库按元素的位置画折射,不管元素的透明度
    const shown = (p, el, o) => {
      el.style.opacity = o.toFixed(3);
      const d = o > 0.001 ? '' : 'none';
      if (el.style.display !== d) { el.style.display = d; glassDirty = true; p.dirty = true; }
    };
    phones.forEach((p) => {
      const st = GenUIAgentCue.stateAt(t, [p.event]);
      p.cue.set(st);
      const pressed = p.type === 'hold' ? t >= AT && t <= END
        : (p.type === 'tap' ? [AT] : [AT, AT + GAP]).some((k) => t >= k && t < k + 0.12);
      p.key.classList.toggle('pressed', pressed);

      if (p.type === 'hold') {
        const hide = smooth(AT + 0.1, AT + 0.3, t) * (1 - smooth(END + 0.5, END + 0.9, t));
        p.idle.forEach((el) => shown(p, el, 1 - hide));
        p.say.style.opacity = (smooth(AT + 0.15, AT + 0.35, t) * (1 - smooth(END + 0.1, END + 0.45, t))).toFixed(3);
        const n = Math.max(1, Math.floor(clamp01((t - AT - 0.35) / 1.7) * SAID.length));
        if (p.st.textContent !== SAID.slice(0, n)) p.st.textContent = SAID.slice(0, n);
        p.wave.style.transform = `scaleY(${(0.2 + 0.95 * st.voice).toFixed(3)})`;
      }

      if (p.type === 'tap') {
        const tin = smooth(AT + 0.2, AT + 0.45, t), tout = smooth(END, END + 0.25, t);
        const show = tin > 0 && tout < 1;
        if (show !== p.barShown) { p.bar.style.display = show ? '' : 'none'; p.barShown = show; glassDirty = true; p.dirty = true; }
        if (show) {
          p.bar.style.transform = `translateY(${((1 - tin) * 36 + tout * 36).toFixed(1)}px)`;
          p.bar.style.opacity = (tin * (1 - tout)).toFixed(3);
          if ((tin > 0 && tin < 1) || (tout > 0 && tout < 1)) { glassDirty = true; p.dirty = true; }
          const n = Math.floor(clamp01((t - AT - 0.5) / 1.5) * TYPED.length);
          if (p.ft.textContent !== TYPED.slice(0, n)) p.ft.textContent = TYPED.slice(0, n);
        }
        // 发出后界面按意见重排;循环结束前换回来
        const swapA = END + 0.35, swapB = LOOP - 0.5, pf = t >= swapA && t < swapB;
        if (pf !== p.pf) { p.list.classList.toggle('pf', pf); (pf ? p.byPrice : p.rows).forEach((r) => p.list.appendChild(r)); p.pf = pf; }
        const o = Math.min(1, Math.abs(t - swapA) / 0.2, Math.abs(t - swapB) / 0.2);
        p.rows.forEach((r) => { r.style.opacity = o.toFixed(3); });
      }

      if (p.type === 'double') {
        const camO = smooth(AT + GAP + 0.15, AT + GAP + 0.4, t) * (1 - smooth(LOOP - 0.7, LOOP - 0.4, t));
        p.cam.style.opacity = camO.toFixed(3);
        shown(p, p.body, 1 - camO);
        const ti = smooth(END - 0.3, END - 0.15, t) * (1 - smooth(END + 0.3, END + 0.5, t));
        p.touch.style.opacity = ti.toFixed(3);
        p.touch.style.transform = `scale(${(t >= END && t < END + 0.25 ? 0.85 : 1)})`;
        const sp = clamp01((t - END) / 0.45);
        p.spread.style.transform = `scale(${(1 + 1.3 * easeOut(sp)).toFixed(3)})`;
        p.spread.style.opacity = (t >= END ? 0.9 * (1 - sp) : 0).toFixed(3);
        const rg = smooth(END, END + 0.2, t) * camO;
        p.ring.style.opacity = rg.toFixed(3);
        p.ring.style.transform = `scale(${(0.6 + 0.4 * easeOut((t - END) / 0.3)).toFixed(3)})`;
      }
    });
    if (glassDirty) {                 // 输入栏出现、移动、收起:玻璃和光的轮廓跟着重新量
      GenUIGlass.refresh();
      phones.forEach((p) => { if (p.dirty) { p.cue.refresh(); p.dirty = false; } });
    }
    bar.querySelectorAll('span').forEach((sp) => sp.classList.toggle('on', LABEL.some(([k, a, b]) => k === sp.dataset.k && t >= a && t < b)));
    dot.style.left = (t / LOOP * 100).toFixed(2) + '%';
  }

  document.fonts.ready
    .then(() => GenUIGlass.apply(row))
    .then(() => {
      GenUISquircle.clipCapsules(row);
      phones.forEach((p) => { p.cue = GenUIAgentCue.attach(p.screen); });
      window.__cueDemo = { frame, LOOP };            // 逐帧录制用:__cueDemo.frame(秒数)
      if (FROZEN !== null) { frame(FROZEN); requestAnimationFrame(() => { document.documentElement.dataset.readycue = '1'; }); return; }
      let paused = false, t0 = performance.now(), tp = 0;
      document.addEventListener('click', () => { paused = !paused; if (!paused) t0 = performance.now() - tp * 1000; });
      const tick = (now) => {
        if (!paused) { tp = ((now - t0) / 1000) % LOOP; frame(tp); }
        requestAnimationFrame(tick);
      };
      requestAnimationFrame(tick);
      document.documentElement.dataset.readycue = '1';
    });
})();
