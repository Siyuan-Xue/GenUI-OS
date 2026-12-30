/* 第 2–4 页:APP 的三层,以及 AI 时代每一层受到的冲击。一个连续的分层爆炸图,标题随页切换。
 *   入场            三层叠在一起(像一个图标),再上下分开
 *   t = 0  第 2 页  APP 的构成:前端(界面)/ 后端(逻辑、服务)/ 数据库(表),顶面画出各自的模块;旁边是功能和团队人数
 *   t = 1  第 3 页  BaaS:后端那层落进数据库,合成一层;后端团队消失
 *   t = 2  第 3 页  BaaS 的能力一项项出现;前端和它直连
 *   t = 3  第 4 页  AI 接管前端:前端的五个小人收成两个 AI 的标志(Claude、ChatGPT 各一个);两个标志随即飞到前端那一层上,
 *                   放大成两枚白底雾蓝描边、带光晕的徽章,"站"在那一层的正中,那层同时变成雾蓝
 *                   (2026-12-19 用户:这里要让观众一眼注意到,原来标注旁 40px 的小标志不够醒目)
 * BaaS 一步到位(用户 2026-12-19):第 3 页只点一下,t = 1 和 t = 2 连着放完(中间停一下)。页内只有三步,
 *   deck 的 t 是 -1..2:第二步(0..1)要走完上面的 0..2,先把缓动过的 t 换回真实秒数再按 KEYS 映射;第三步(1..2)对应 2..3。
 * 团队人数按传统开发团队的比例(前端 5 : 后端 4 : 数据库 1)。
 * 换上去的标志是 assets/brand/third-party/ 里的 claude.svg、openai.svg(2026-12-18 经用户同意取自维基共享资源)。 */
import { stageSVG, svgEl, htmlEl, titles, chip, kw, arrow, slab, TEAM_ICON, ISO, seg, out, inOut, lerp, clamp01 } from '../kit.js';

const CX = 720, CY = 610, G = 180, S = 330;
const BADGE = 132, BADGE_DX = 88, BADGE_DY = -10;   // 徽章的直径;落点相对前端那层顶面中心的偏移(两枚左右对称)
// BaaS 这一步里 [点下去后第几秒, 画到 0..2 的哪里]:1.0 到 1.1 的平台是停顿(那段里本来就没有动画)
const KEYS = [[0, 0], [1.5, 1.0], [2.1, 1.1], [3.3, 2.0]];
const DUR = KEYS[KEYS.length - 1][0];
const unInOut = (y) => (y < 0.5 ? Math.cbrt(y / 4) : 1 - Math.cbrt(2 * (1 - y)) / 2);   // kit.js inOut 的反函数
function phase(t) {
  if (t <= 0) return t;
  if (t >= 1) return t + 1;
  const s = unInOut(t) * DUR;
  for (let i = 1; i < KEYS.length; i++) {
    const [s1, u1] = KEYS[i], [s0, u0] = KEYS[i - 1];
    if (s <= s1) return lerp(u0, u1, (s - s0) / (s1 - s0));
  }
  return 2;
}
/* 回弹:先略冲过头再落定 */
const backOut = (x) => { const c = 1.9; x = clamp01(x); return 1 + (c + 1) * (x - 1) ** 3 + c * (x - 1) ** 2; };

function glyph(face, kind) {
  const r = (x, y, w, h, rr) => svgEl('rect', { x, y, width: w, height: h, rx: rr, 'vector-effect': 'non-scaling-stroke', 'stroke-width': 3.2 }, face);
  const l = (d) => svgEl('path', { d, 'vector-effect': 'non-scaling-stroke', 'stroke-width': 3.2 }, face);
  if (kind === 'ui') { r(-100, -112, 130, 26, 13); r(-100, -62, 200, 64, 20); r(-100, 16, 200, 64, 20); r(-100, 96, 116, 26, 13); }
  if (kind === 'logic') {
    [[-82, -82], [82, -82], [-82, 82], [82, 82]].forEach(([x, y]) => { r(x - 26, y - 26, 52, 52, 15); l(`M ${x * 0.62} ${y * 0.62} L ${x * 0.3} ${y * 0.3}`); });
    svgEl('circle', { cx: 0, cy: 0, r: 30, 'vector-effect': 'non-scaling-stroke', 'stroke-width': 3.2 }, face);
  }
  if (kind === 'table') { r(-112, -112, 224, 224, 32); l('M -112 -42 H 112 M -112 28 H 112 M -30 -112 V 112'); }
}

/* logos[i]:第 i 个小人翻过来是哪个标志;没有的那几个在交接时收起 */
function teamHTML(n, logos = []) {
  return `<div class="kn-team">${Array.from({ length: n }, (_, i) => `<span class="m"><span class="p">${TEAM_ICON}</span>${logos[i] ? `<img alt="" src="../../assets/brand/third-party/${logos[i]}.svg">` : ''}</span>`).join('')}</div>`;
}

export function layersScene(beats) {
  if (beats[1]) beats[1].dur = DUR;
  return {
    id: 'layers', part: 'base', beats,
    async mount(layer) {
      const T = titles(layer, [[0, 'APP 的构成'], [1, 'BaaS'], [3, 'AI 接管前端']]);
      const svg = stageSVG(layer);
      const shadow = svgEl('path', { d: window.GenUISquircle.path(-S / 2, -S / 2, S, S, 96), fill: 'rgba(20, 24, 29, .16)', filter: `url(#${svg.glowId})` }, svg);
      const db = slab(svg, { S, cx: CX }), back = slab(svg, { S, cx: CX }), front = slab(svg, { S, cx: CX });
      glyph(db.face, 'table'); glyph(back.face, 'logic'); glyph(front.face, 'ui');
      const HW = front.HW, LX = CX + HW + 104;
      const leads = [0, 1, 2].map(() => svgEl('path', { stroke: 'rgba(20, 24, 29, .34)', 'stroke-width': 2.4, 'stroke-linecap': 'round' }, svg));
      const down = arrow(svg), up = arrow(svg);

      const lab = (name, fn, team, logos) => htmlEl('div', 'kn-layer', `<div class="hd"><b>${name}</b>${teamHTML(team, logos)}</div><div class="fn">${fn}</div>`, layer);
      const lF = lab('前端', '界面 · 交互', 5, ['claude', 'openai']);
      const lB = lab('后端', '业务逻辑 · 接口 · 鉴权', 4);
      const lD = lab('数据库', '存储 · 查询', 1);
      const lS = lab('BaaS', 'Backend as a Service · 如 Supabase', 1);
      const people = [...lF.querySelectorAll('.m')];
      const badges = ['claude', 'openai'].map((n) => htmlEl('div', 'kn-aibadge', `<i class="sh"></i><span class="disc"><img alt="" src="../../assets/brand/third-party/${n}.svg"></span>`, layer));
      const stage = layer.parentElement;
      const caps = ['自动生成接口', '鉴权', '行级权限', '实时订阅', '文件存储'].map((s) => chip(layer, s));
      const direct = kw(layer, '直连', '', 'r');
      window.GenUISquircle.clipCapsules(layer);
      const capW = caps.map((c) => c.offsetWidth);

      const put = (el, y, k) => {
        const e = out(k);
        el.style.transform = `translate(${LX}px, ${(y - 42 + (1 - e) * 14).toFixed(1)}px)`;
        el.style.opacity = e.toFixed(3);
        el.style.visibility = e <= 0.001 ? 'hidden' : '';
      };
      const ln = (p, y, o) => { p.setAttribute('d', `M ${CX + HW - 6} ${y.toFixed(1)} H ${LX - 30}`); p.setAttribute('opacity', clamp01(o).toFixed(3)); };

      function draw(t0) {
        const t = phase(t0);
        T.draw(t);
        const show = clamp01((t + 1) / 0.35);
        const spread = seg(t, -0.75, -0.1, out);
        const m = seg(t, 0.1, 0.75);                       // 后端落进数据库
        const re = seg(t, 0.45, 1);                        // 两层重新居中
        const capK = (i) => seg(t, 1.15 + i * 0.12, 1.55 + i * 0.12, (x) => x);
        const ai = seg(t, 2.55, 2.95);                     // 前端交给 AI:徽章落下时那层变成雾蓝

        const yF = CY - G * spread + re * 60;
        const yD = CY + G * spread - re * 70;
        const yB = lerp(CY, yD, m);
        db.at(yD, show, lerp(22, 46, seg(t, 0.5, 0.85)), 0, '#cfd6df');
        back.at(yB, show * (1 - seg(t, 0.55, 0.8)), 22, 0, '#d5dce4');
        front.at(yF, show, 22, ai, '#dbe1e8');
        shadow.setAttribute('transform', `translate(${CX} ${(yD + 96).toFixed(1)}) ${ISO}`);
        shadow.setAttribute('opacity', show.toFixed(3));

        const lk = (a) => seg(t, a, a + 0.4, (x) => x);
        put(lF, yF, lk(-0.4));
        put(lB, yB, lk(-0.32) * (1 - seg(t, 0.12, 0.4)));
        put(lD, yD, lk(-0.24) * (1 - seg(t, 0.45, 0.65)));
        put(lS, yD, seg(t, 0.6, 0.95, (x) => x));
        ln(leads[0], yF, lk(-0.4));
        ln(leads[1], yB, lk(-0.32) * (1 - seg(t, 0.12, 0.4)));
        ln(leads[2], yD, Math.max(lk(-0.24) * (1 - seg(t, 0.45, 0.6)), seg(t, 0.6, 0.95)));

        // BaaS 的能力:两行胶囊,接在 BaaS 的标注下面
        let x = LX, row = 0;
        caps.forEach((c, i) => {
          if (i === 3) { x = LX; row = 1; }
          c.put(x, yD + 92 + row * 70, capK(i), 'l');
          x += capW[i] + 14;
        });
        // 前端 ⇄ BaaS 直连
        const dk = seg(t, 1.55, 2);
        const ax = CX - HW - 64;
        down.line(ax - 14, yF + 30, ax - 14, yD - 30, dk, 1);
        up.line(ax + 14, yD - 30, ax + 14, yF + 30, dk, 1);
        direct.put(ax - 44, (yF + yD) / 2, dk, 'r');
        direct.style.opacity = (dk * (1 - ai * 0.6)).toFixed(3);

        // AI 接管:后三个小人收起,前两个翻成 Claude、ChatGPT 的标志,再飞到前端那一层上放大成徽章
        const sr = stage.getBoundingClientRect(), sc = sr.width / 1920 || 1;
        people.forEach((p, i) => {
          const [pp, lg] = [p.children[0], p.children[1]];
          if (!lg) {
            const g = seg(t, 2.0 + (4 - i) * 0.07, 2.25 + (4 - i) * 0.07);
            pp.style.transform = `scale(${(1 - g).toFixed(3)})`; pp.style.opacity = (1 - g).toFixed(3);
            p.style.width = `${(40 * (1 - g)).toFixed(1)}px`; p.style.marginLeft = `${(-6 * g).toFixed(1)}px`;
            return;
          }
          const f = seg(t, 2.2 + i * 0.1, 2.42 + i * 0.1, (q) => q);
          const sx = Math.abs(Math.cos(Math.PI * f));
          const fly = seg(t, 2.45 + i * 0.12, 2.85 + i * 0.12, (q) => q);
          pp.style.transform = `scaleX(${sx.toFixed(3)})`; pp.style.opacity = f < 0.5 ? 1 : 0;
          lg.style.transform = `scaleX(${sx.toFixed(3)})`; lg.style.opacity = f >= 0.5 && fly <= 0 ? 1 : 0;
          // 徽章:从标注里那个小标志的位置起飞,沿一道弧线落到前端那层上,边飞边放大(落地时略冲过头再回弹)
          const b = badges[i];
          if (fly <= 0) { b.style.opacity = 0; b.style.visibility = 'hidden'; return; }
          const r = lg.getBoundingClientRect();
          const x0 = (r.left + r.width / 2 - sr.left) / sc, y0 = (r.top + r.height / 2 - sr.top) / sc;
          const x1 = CX + (i ? BADGE_DX : -BADGE_DX), y1 = yF + BADGE_DY;
          const e = inOut(fly);
          const x = lerp(x0, x1, e), y = lerp(y0, y1, e) - 90 * Math.sin(Math.PI * e);
          const s = lerp(40 / BADGE, 1, backOut(fly));
          b.style.visibility = 'visible';
          b.style.opacity = '1';
          b.style.transform = `translate(${x.toFixed(1)}px, ${y.toFixed(1)}px) scale(${s.toFixed(4)})`;
          b.style.setProperty('--land', seg(fly, 0.7, 1, (q) => q).toFixed(3));   // 落地后才有脚下的影子
        });
        lF.classList.toggle('ai', ai > 0.5);
      }
      return { draw, tick(now) {} };
    },
  };
}
