/* GenUI · 按下 Agent 键时的系统提示(唯一来源)。两版视频和样张都从这里取,不要各写一套。
 *
 * 它属于系统本身(和墨黑实体一样,生成的界面画不出它),所以无论屏幕上是什么,都能一眼认出"Agent 在听"。
 * 只用雾蓝和白色,不用炫彩:全片只有雾蓝一种彩色,而雾蓝本来就只属于 Agent。光都从右侧 Agent 键的位置出来。
 *
 * 两种光,按"这一次按键是为了什么"二选一,永远不叠加(2026-11-17 用户定的规则):
 *   'edge'  边缘流光 = 提一个新的需求(mode: 'ask')。屏幕四周一圈光,从 Agent 键的位置亮起,0.3 秒内沿屏幕的连续曲率边缘
 *           向上下两头铺满一圈;输入期间光沿边缘一波波向外流,随输入起伏;输入结束时退回键里。
 *   'glass' 玻璃流光 = 对眼前这个生成的界面提意见(mode: 'revise')。不画边框:一圈光从键的位置扫过屏幕,只亮在玻璃上;
 *           输入期间每块玻璃的轮廓上有光点在流,一道柔光不停地从右往左流过所有玻璃,玻璃自己的高光跟着转。意思是"这个界面要改了"。
 *   系统怎么知道是哪一种:看按下时屏幕上是什么。主屏幕、取景画面这类系统画面上按 → 新的需求;
 *   一个生成的界面(订票列表、菜单……)在最前面时按 → 默认是对它的意见。(视频里每次按键直接写明 mode。)
 *
 * 三种按法决定"怎么输入",和上面的两种光是两回事;光从按下一直亮到这次输入结束:
 *   hold   按住 = 说:按住期间是说话,光随音量起伏;松开即结束。              { type: 'hold', at, until(松开) }
 *   tap    轻按 = 写:底部升起输入栏,光在打字期间随按键轻轻跳;发出即结束。 { type: 'tap', at, until(发出) }
 *   double 连按两下 = 看:打开摄像头,光闪两下后在取景期间轻轻呼吸;点中要看的东西即结束。{ type: 'double', at, until(点中), gap }
 *   tap、double 不写 until 时只闪一下(两下)。
 *
 * 用法:<script src="squircle.js">、<script src="glass.js">(已对这块屏幕 apply 过)之后加载本文件。
 *   const cue = GenUIAgentCue.attach(screenEl);                       // screenEl 是 .screen(402×874)
 *   cue.set(GenUIAgentCue.stateAt(t, events));                         // 每一帧调用;同一个 t 永远得到同一帧
 *   events 例:[{ type: 'hold', at: 8.0, until: 9.3, mode: 'ask' }, { type: 'tap', at: 16.0, until: 17.4, mode: 'revise' }]
 *   屏幕上的玻璃变了(出现了输入栏、列表重排)之后调用 cue.refresh(),重新量玻璃的轮廓。
 *   也可以直接给状态:cue.set({ style, level, reveal, voice, wave, phase })(含义见 stateAt)。
 * 3D 机身上也一样用:提示画在屏幕元素里面,跟着屏幕一起被 CSS3DRenderer 贴到机身上。
 */
(function (global) {
  const SQ = global.GenUISquircle;
  const KEY_FROM_BODY_TOP = 306;      // Agent 键中心到机身顶的距离:键从 250 开始、长 112(device.css 的 .k-agent、phone3d.js 的 addKey)

  const css = (n, f) => (getComputedStyle(document.documentElement).getPropertyValue(n).trim() || f);
  const num = (n, f) => { const v = parseFloat(css(n, '')); return Number.isFinite(v) ? v : f; };
  const rgb = (hex) => { const h = hex.replace('#', ''); return [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16)); };
  const rgba = (c, a) => `rgba(${c[0]},${c[1]},${c[2]},${Math.max(0, Math.min(1, a)).toFixed(3)})`;
  const clamp01 = (x) => Math.max(0, Math.min(1, x));
  const easeOut = (x) => 1 - (1 - clamp01(x)) ** 3;
  const easeIn = (x) => clamp01(x) ** 2;
  const smooth = (a, b, x) => { const t = clamp01((x - a) / (b - a)); return t * t * (3 - 2 * t); };

  /* 一条闭合轮廓按弧长等距重采样(n 个点) */
  function resample(raw, n) {
    raw = [...raw, raw[0]];
    const acc = [0];
    for (let i = 1; i < raw.length; i++) acc.push(acc[i - 1] + Math.hypot(raw[i][0] - raw[i - 1][0], raw[i][1] - raw[i - 1][1]));
    const L = acc[acc.length - 1], pts = [];
    for (let k = 0, j = 1; k < n; k++) {
      const s = (k / n) * L;
      while (acc[j] < s) j++;
      const f = (s - acc[j - 1]) / (acc[j] - acc[j - 1] || 1);
      pts.push([raw[j - 1][0] + (raw[j][0] - raw[j - 1][0]) * f, raw[j - 1][1] + (raw[j][1] - raw[j - 1][1]) * f]);
    }
    return { pts, len: L };
  }
  const wrap = (x) => { x %= 1; if (x < 0) x += 1; return Math.min(x, 1 - x); };   // 环上两点的距离(0..0.5)

  /* 屏幕边缘:同一条连续曲率曲线(squircle.js),按弧长等距重采样;u = 离 Agent 键的弧长距离(0 在键处,1 在正对面) */
  function edgeSamples(W, H, R, keyY, n = 640) {
    const { pts } = resample(SQ.points(W, H, R, 72).map(([x, y]) => [x + W / 2, H / 2 - y]), n);
    let k0 = 0, best = Infinity;                     // 右边上离键最近的点
    pts.forEach(([x, y], k) => { const d = Math.abs(x - W) * 4 + Math.abs(y - keyY); if (d < best) { best = d; k0 = k; } });
    const u = pts.map((_, k) => { const d = Math.abs(k - k0); return Math.min(d, n - d) / (n / 2); });
    return { pts, u };
  }

  function attach(screen, { style = 'edge', dpr = 2 } = {}) {
    const W = screen.offsetWidth, H = screen.offsetHeight;
    const R = num('--phone-r-screen', 104);
    const keyY = KEY_FROM_BODY_TOP - num('--phone-frame', 6) - num('--phone-bezel', 7);
    const keyX = W;
    const C = { m300: rgb(css('--mist-300', '#bccfe0')), m400: rgb(css('--mist-400', '#a7bed2')), m500: rgb(css('--mist-500', '#95aec5')),
      m600: rgb(css('--mist-600', '#7997b4')), m700: rgb(css('--mist-700', '#5e7f9f')), white: [255, 255, 255] };

    /* 一张画布盖在界面上,画所有的光;光线就压在屏幕边缘和玻璃边缘上。
     * 层级 4:在界面、玻璃、墨黑确认界面(2、3)之上,在状态栏(5)和顶部的墨黑胶囊(6)之下,时间和进行中的事不被光盖住 */
    const canvas = document.createElement('canvas');
    canvas.className = 'agent-cue';
    canvas.width = W * dpr; canvas.height = H * dpr;
    canvas.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;pointer-events:none;z-index:4;';
    screen.appendChild(canvas);
    const ctx = canvas.getContext('2d');
    const off = document.createElement('canvas'); off.width = canvas.width; off.height = canvas.height;
    const octx = off.getContext('2d');

    /* 画一组闭合的光线:每个点有自己的亮度 I;分几层(宽的雾蓝光晕 → 窄的亮层 → 白色细线),每层画完整体模糊一次 */
    function paint(lines, passes) {
      passes.forEach((p) => {
        octx.setTransform(1, 0, 0, 1, 0, 0);
        octx.clearRect(0, 0, off.width, off.height);
        octx.setTransform(dpr, 0, 0, dpr, 0, 0);
        octx.lineWidth = p.w; octx.lineCap = 'butt'; octx.strokeStyle = rgba(p.c, 1);
        lines.forEach(({ pts, I }) => {
          const n = pts.length;
          for (let k = 0; k < n; k++) {
            const a = ((I[k] + I[(k + 1) % n]) / 2) * p.a;
            if (a < 0.004) continue;
            octx.globalAlpha = Math.min(1, a);
            octx.beginPath();
            octx.moveTo(pts[k][0], pts[k][1]);
            const q = pts[(k + 1) % n];
            octx.lineTo(q[0], q[1]);
            octx.stroke();
          }
        });
        octx.globalAlpha = 1;
        ctx.filter = `blur(${p.blur * dpr}px)`;
        ctx.drawImage(off, 0, 0);
      });
      ctx.filter = 'none';
    }

    /* ---- 屏幕边缘:u = 离 Agent 键的弧长距离(0 在键处,1 在正对面) ---- */
    const E = edgeSamples(W, H, R, keyY);
    function edgeLine(st) {
      const v = st.voice, rv = st.reveal * 1.12;
      const I = E.u.map((u) => {
        const mask = rv >= 1.1 ? 1 : 1 - smooth(rv - 0.07, rv, u);
        const head = rv < 1.08 ? Math.exp(-(((u - rv) / 0.05) ** 2)) * 0.9 * (1 - smooth(0.9, 1.08, rv)) : 0;
        const key = Math.exp(-u / 0.09);
        const flow = 0.5 + 0.5 * Math.cos(2 * Math.PI * (u * 2.6 - st.phase * 0.85));      // 一波波从键往外流
        return Math.min(1.5, mask * (0.42 + 0.22 * v + flow * (0.18 + 0.2 * v) + 0.85 * key) + head) * st.level;
      });
      return { pts: E.pts, I };
    }
    // 屏幕边缘:宽的雾蓝光晕(深一级,浅色壁纸上也看得见)→ 主题色 → 白色亮线。路径就在屏幕边上,外侧一半被屏幕裁掉
    const edgePasses = (v) => [
      { w: 64 + 40 * v, blur: 16, c: C.m600, a: 1.5 },
      { w: 20 + 12 * v, blur: 4, c: C.m500, a: 1.4 },
      { w: 4.5 + 1.8 * v, blur: 0.6, c: C.white, a: 1.4 },
    ];

    /* ---- 玻璃:每块玻璃的轮廓(和玻璃库、CSS 是同一条曲线)上有光在流 ---- */
    let glass = null;                                    // 第一次用到玻璃流光时才量;refresh() 重新量
    const measureGlass = () => [...screen.querySelectorAll('[data-glass]')].filter((el) => el.offsetParent !== null).map((el) => {
      let ox = 0, oy = 0;                                // 玻璃在屏幕里的位置(只走 offsetParent,不受 3D 变换影响)
      for (let a = el; a && a !== screen; a = a.offsetParent) { ox += a.offsetLeft; oy += a.offsetTop; }
      const w = el.offsetWidth, h = el.offsetHeight;
      const r = parseFloat(getComputedStyle(el).borderTopLeftRadius) || 0;
      const raw = (r >= Math.min(w, h) / 2 - 0.5 ? SQ.capsulePoints(w, h, 28) : SQ.points(w, h, r, 20))
        .map(([x, y]) => [ox + w / 2 + x, oy + h / 2 - y]);
      const { pts, len } = resample(raw, Math.max(48, Math.round((2 * (w + h)) / 3)));
      const dKey = pts.map(([x, y]) => Math.hypot(x - keyX, y - keyY));
      const lead = Math.hypot(ox + w / 2 - keyX, oy + h / 2 - keyY) / 900;   // 离键越远,光流到得越晚
      // 光层:在玻璃的淡色之上、文字之下(玻璃元素自成一层,光层 z-index −1)
      const s = document.createElement('i');
      s.className = 'agent-cue-sheen';
      s.style.cssText = 'position:absolute;inset:0;border-radius:inherit;corner-shape:inherit;pointer-events:none;z-index:-1;';
      el.style.isolation = 'isolate';
      el.appendChild(s);
      return { el, s, ox, oy, pts, len, dKey, lead };
    });
    const dropGlass = () => { (glass || []).forEach(({ el, s }) => { s.remove(); el.style.isolation = ''; }); glass = null; };
    const glassLevel = (st) => st.level * smooth(0, 0.35, st.reveal);
    function glassLines(st) {
      const L = glassLevel(st), waving = st.wave > 0 && st.wave < 1;
      const wr = easeOut(st.wave) * 1050, wk = (1 - st.wave) ** 0.5;
      return glass.map((g) => {
        const n = g.pts.length;
        const c = st.phase * 0.55 - g.lead;              // 两颗光点沿轮廓顺时针跑,一大一小
        const I = g.pts.map((_, k) => {
          const u = k / n;
          const comet = Math.exp(-((wrap(u - c) / 0.075) ** 2)) + 0.55 * Math.exp(-((wrap(u - c - 0.5) / 0.05) ** 2));
          const sweep = waving ? Math.exp(-(((g.dKey[k] - wr) / 34) ** 2)) * wk * 1.3 : 0;   // 按下时那圈光扫过玻璃边缘
          return L * (0.45 + 0.25 * st.voice + 1.0 * comet) + sweep;
        });
        return { pts: g.pts, I };
      });
    }
    // 玻璃轮廓:深一级雾蓝的光晕(浅色壁纸上也看得见)→ 主题色 → 白色亮线。单独出现时要和边缘流光一样一眼看得出
    const glassPasses = (v) => [
      { w: 26 + 10 * v, blur: 10, c: C.m600, a: 1.1 },
      { w: 8 + 4 * v, blur: 2.5, c: C.m500, a: 1.3 },
      { w: 2.8 + 0.8 * v, blur: 0.5, c: C.white, a: 1.5 },
    ];

    function glassFill(st) {
      const L = glassLevel(st), waving = st.wave > 0 && st.wave < 1;
      glass.forEach(({ s, ox, oy }) => {
        if (L <= 0.002 && !waving) { s.style.background = 'none'; return; }
        const layers = [];
        // 一圈光从键的位置扫过整块屏幕(每次按下一次)
        if (waving) {
          const r = easeOut(st.wave) * 1050, k = (1 - st.wave) ** 0.6;
          const cx = keyX - ox, cy = keyY - oy;
          layers.push(`radial-gradient(circle at ${cx}px ${cy}px, transparent ${Math.max(0, r - 120)}px, ${rgba(C.m500, 0.3 * k)} ${Math.max(0, r - 50)}px, ${rgba(C.white, 0.85 * k)} ${Math.max(0, r - 8)}px, ${rgba(C.white, 0.95 * k)} ${r}px, ${rgba(C.m600, 0.45 * k)} ${r + 12}px, transparent ${r + 46}px)`);
        }
        // 按住时:一道斜的柔光不停地从右(键)往左流过所有玻璃。坐标取整块屏幕,所以几块玻璃上的光是连起来的一道
        if (L > 0.002) {
          const p = ((st.phase * 0.5 + 0.35) % 1.5) - 0.25;   // 0 在右边(键),1 在左边;3 秒一趟
          const at = (x) => `${(x * 100).toFixed(2)}%`;
          const a = L * (0.85 + 0.3 * st.voice);
          layers.push(`linear-gradient(250deg, transparent ${at(p - 0.22)}, ${rgba(C.m500, 0.4 * a)} ${at(p - 0.1)}, ${rgba(C.white, 0.95 * a)} ${at(p)}, ${rgba(C.m500, 0.4 * a)} ${at(p + 0.1)}, transparent ${at(p + 0.22)}) ${-ox}px ${-oy}px / ${W}px ${H}px no-repeat`);
          layers.push(`linear-gradient(${rgba(C.m500, 0.2 * L)}, ${rgba(C.m500, 0.2 * L)})`);   // 整块玻璃带一点雾蓝
        }
        s.style.background = layers.join(', ') || 'none';
      });
      // 玻璃自己的高光(玻璃库):光源方向跟着转,边缘更亮、折射略起伏
      if (!global.GenUIGlass) return;
      if (L <= 0.002) { if (glassFill.tweaked) { global.GenUIGlass.tweak(screen, null); glassFill.tweaked = false; } return; }
      const ang = -0.6 + st.phase * 2.2;
      global.GenUIGlass.tweak(screen, {
        lightX: Math.cos(ang) * 0.2, lightY: Math.sin(ang) * 0.2,
        specular: 0.55 + 0.75 * L, edgeLine: 0.42 + 0.55 * L,
        refractScale: 1.7 + L * (0.35 + 0.35 * Math.sin(st.phase * 5.0)),
        tintColor: [0.82, 0.9, 0.98], tintAmount: 0.05 + 0.08 * L,
      });
      glassFill.tweaked = true;
    }

    let shown = null;                                   // 上一帧画的是哪一种光
    function set(st) {
      const s = { style, level: 0, reveal: 0, voice: 0, wave: 0, phase: 0, ...st };
      ctx.clearRect(0, 0, canvas.width, canvas.height);
      const on = s.level > 0.002 || (s.wave > 0 && s.wave < 1);
      if (s.style === 'glass') {
        if (!glass) glass = measureGlass();
        glassFill(s);
        if (on) paint(glassLines(s), glassPasses(s.voice));
      } else if (shown === 'glass' && glass) {
        glassFill({ level: 0, reveal: 0, wave: 0 });     // 从玻璃流光换到边缘流光:先把玻璃上的光收干净
      }
      if (s.style === 'edge' && s.level > 0.002) paint([edgeLine(s)], edgePasses(s.voice));
      shown = s.style;
    }

    /* 屏幕上的玻璃变了之后调用:重新量玻璃的轮廓 */
    function refresh() {
      if (!glass) return;
      dropGlass();
      glass = measureGlass();
    }

    function destroy() {
      canvas.remove();
      dropGlass();
      if (global.GenUIGlass) global.GenUIGlass.tweak(screen, null);
    }
    set({});
    return { set, refresh, destroy };
  }

  /* ---- 时间 → 状态(同一个 t 永远得到同一个状态,可以逐帧渲染) ----
   * events:{ type: 'hold' | 'tap' | 'double', at, until, gap, mode: 'ask' | 'revise' },含义见文件开头。
   * 返回:style 这一刻画哪一种光('edge' 新的需求 / 'glass' 对界面的意见,取最近一次按下的那个事件);
   *       level 整体亮度 0..1;reveal 光铺开的程度(0 只在键处,1 满一圈);voice 输入的起伏 0..1(说话的音量、打字、取景时的呼吸);
   *       wave 按下时扫过玻璃的那圈光的进度(0..1,不在扫时为 0);phase 流动的相位(秒)。 */
  function stateAt(t, events = []) {
    let level = 0, reveal = 0, voice = 0, wave = 0, lastPress = -Infinity, active = events[0];
    const flash = (at) => {                     // 闪一下:0.15 秒铺满,再 0.35 秒淡出
      const d = t - at;
      if (d < 0 || d > 0.5) return;
      const r = easeOut(d / 0.15), l = d < 0.15 ? 1 : 1 - easeIn((d - 0.15) / 0.35);
      level = Math.max(level, l); reveal = Math.max(reveal, r);
    };
    // 输入期间的起伏(确定的函数,不是随机数)。s = 开始输入后的秒数
    const activity = (type, s) => {
      if (type === 'hold') return clamp01((0.35 + 0.65 * Math.abs(Math.sin(s * 9.3)) * (0.55 + 0.45 * Math.sin(s * 2.7 + 1))));   // 说话:几个音节
      if (type === 'tap') return 0.25 + 0.5 * Math.max(0, Math.sin(s * Math.PI * 2 * 5.5)) ** 6;                                 // 打字:每个字跳一下
      return 0.2 + 0.2 * (0.5 + 0.5 * Math.sin(s * 2.4));                                                                         // 取景:轻轻呼吸
    };
    events.forEach((e) => {
      const presses = e.type === 'double' ? [e.at, e.at + (e.gap ?? 0.25)] : [e.at];
      presses.forEach((p) => { if (t >= p) lastPress = Math.max(lastPress, p); });
      if (t >= e.at && (!active || e.at >= active.at || t < active.at)) active = e;
      const until = e.until;
      if (until == null) { presses.forEach(flash); return; }        // 只按一下、没有后续输入:闪一下
      if (t < e.at) return;
      const last = presses[presses.length - 1];
      if (t <= until) {
        // 按下:hold 0.3 秒铺满一圈;tap 0.15 秒;double 第一下铺满后暗下去,第二下再亮一次,之后留着
        const rise = e.type === 'hold' ? 0.3 : 0.15;
        if (e.type === 'double') {
          reveal = Math.max(reveal, easeOut((t - e.at) / rise));
          level = t < last ? 1 - 0.65 * smooth(e.at + 0.1, last, t) : 1;
          presses.forEach((p) => { if (t >= p) voice = Math.max(voice, Math.exp(-(t - p) / 0.12)); });
          if (t < last) return;
        } else { level = 1; reveal = Math.max(reveal, easeOut((t - last) / rise)); }
        const s = t - last - 0.25, span = until - last;
        if (s > 0) voice = Math.max(voice, activity(e.type, s) * smooth(0, 0.2, s) * (1 - smooth(span - 0.45, span - 0.25, t - last)));
      } else {
        const r = (t - until) / 0.35;            // 输入结束:光退回键里
        if (r < 1) { level = Math.max(level, 1 - easeIn(r) * 0.5); reveal = Math.max(reveal, 1 - easeOut(r)); }
      }
    });
    const dw = t - lastPress;
    if (dw >= 0 && dw < 0.9) wave = dw / 0.9;
    if (reveal <= 0.002) level = 0;
    const style = active && active.mode === 'revise' ? 'glass' : 'edge';
    return { style, level, reveal, voice, wave, phase: t };
  }

  global.GenUIAgentCue = { attach, stateAt };
})(typeof window !== 'undefined' ? window : globalThis);
