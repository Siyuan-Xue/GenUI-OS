/* 第 8 页:云侧 · 端侧(用户第 15 轮:端侧算力撑不起精美、完备的界面组件,是大模型与端侧算力的配合)。
 * 版式(2026-12-18 重做):左右两栏对称 —— 左边一朵云(云侧 · 大模型),右边一部 GenUI 手机(端侧 · 个人信息不出手机)。
 * 两样东西中心在同一条水平线上,名字在同一条基线上,胶囊在同一行;中间那一栏先放来回的箭头,后放三层界面。
 *   t = 0  只有云和手机,各自的名字
 *   t = 1  复杂的意图从手机流向云端(云端:理解意图 · 规划任务 · 设计结构);云端只传回一张"图纸"(界面的结构),
 *          落到手机的第一张卡片上,手机用自己的组件库就地渲染
 *   t = 2  箭头退场,中间换成三层界面:即时层(云端生成)、复用层(端侧)、固定层(无需模型),三层一样厚、间距相同。
 *          每层右边一根竖的刻度条表示界面有多少出自这一层:用得越久,复用层的满起来,即时层的降下去
 * 第一步合并(用户 2026-12-19):进入这一页时 t=0 和 t=1 一起放完,一开场就有来回的箭头;页内只剩一次点击(到 t=2)。
 *   所以 deck 给的 t 先换算一下:入场 -1..0 → 上面的 -1..1,之后 0..1 → 1..2。
 * 手机是 device.css 的平面画法:视频之前不露出 GenUI 的界面,所以是原样的 iPhone 和 screens.js 的 oldHome(),图纸落在第一个小组件上。 */
import { stageSVG, svgEl, htmlEl, titles, kw, chip, icon, ai, arrow, flatPhone, seg, out, lerp, css, INK } from '../kit.js';

const CLOUD = 'M20 50h31a13 13 0 0 0 1-26 19 19 0 0 0-36 6A10 10 0 0 0 20 50Z';
const Y0 = 505;                  // 云和手机的中心线
const PS = 0.56;                 // 手机缩放:240 × 504
const PH = 900 * PS, PW = 428 * PS;
const CW = 400;                  // 云的宽度
const CL = 480, CR = 1405;       // 两栏的中心(两栏中心与两件东西的内边缘,对画面中线都只差十几像素)
const MID = ((CL + CW / 2) + (CR - PW / 2)) / 2;
const CAP_Y = 845, CHIP_Y = 945; // 名字、胶囊的中心

export function cloudScene(beats) {
  return {
    id: 'cloud', part: 'base', beats,
    async mount(layer, { SC }) {
      const T = titles(layer, [[0, '云侧 · 端侧']]);
      const svg = stageSVG(layer);

      // 云:ICONS 里那朵云放大到 CW 宽,按外框居中;白底墨线,不加投影
      const cg = svgEl('g', {}, svg);
      const cp = svgEl('path', { d: CLOUD, fill: '#fff', stroke: INK, 'stroke-width': 3.2, 'vector-effect': 'non-scaling-stroke' }, cg);
      const bb = cp.getBBox(), cs = CW / bb.width, CH = bb.height * cs;
      cp.setAttribute('transform', `scale(${cs.toFixed(4)}) translate(${-(bb.x + bb.width / 2)} ${-(bb.y + bb.height / 2)})`);
      const orb = ai(svg, '', { r: 50 });
      const cloudKw = kw(layer, '云侧', '大模型');
      const devKw = kw(layer, '端侧', `${icon('lock', '')}个人信息不出手机`);
      const phone = flatPhone(layer, SC.oldHome(), { cls: 'light old', old: true });

      // 中间:来回两支箭头(每一步的东西在 t 到整数之前全部到位,导出的静帧才完整)
      const up = arrow(svg), down = arrow(svg, { color: css('--agent') });
      const upKw = kw(layer, '复杂意图', ''), downKw = kw(layer, '图纸', '界面的结构', 'ai');
      const cChips = ['理解意图', '规划任务', '设计结构'].map((s) => chip(layer, s));
      const dChips = ['组件库', '就地渲染'].map((s) => chip(layer, s, 'ai'));
      // 图纸:一张线框,沿下面的箭头飞到手机上。画在手机上面的一层,不然会被手机挡住
      const top = stageSVG(layer);
      const bp = svgEl('g', {}, top);
      svgEl('path', { d: window.GenUISquircle.path(-62, -44, 124, 88, 24), fill: css('--mist-50'), stroke: css('--agent'), 'stroke-width': 2.5, 'stroke-dasharray': '7 7' }, bp);
      [[-40, -22, 52], [-40, -2, 80], [-40, 18, 64]].forEach(([x, y, w]) => svgEl('path', { d: `M ${x} ${y} h ${w}`, stroke: css('--agent-ink'), 'stroke-width': 5, 'stroke-linecap': 'round' }, bp));
      const ring = svgEl('path', { fill: 'none', stroke: css('--agent'), 'stroke-width': 4 }, top);

      // 中间:三层界面,一样厚,总高和手机一样;位置和大小不变,只淡入
      const TW = 300, TG = 18, TH = (PH - 2 * TG) / 3;
      const tiers = [['即时层', '云端生成', 'ai'], ['复用层', '端侧', ''], ['固定层', '无需模型', 'ink']].map(([a, b, c], i) => {
        const el = htmlEl('div', 'kn-tier ' + c, `<b>${a}</b><small>${b}</small><i class="meter"><i></i></i>`, layer);
        el.setAttribute('data-sq', '');
        Object.assign(el.style, { position: 'absolute', left: `${MID - TW / 2}px`, top: `${Y0 - PH / 2 + i * (TH + TG)}px`, width: `${TW}px`, height: `${TH}px`, opacity: 0 });
        return el;
      });
      const fills = tiers.map((el) => el.querySelector('.meter > i'));
      const longer = kw(layer, '用得越久', '复用 ↑　云端 ↓');

      window.GenUIStatus.fill(phone.el);
      phone.at(CR, Y0, PS);
      await Promise.all([...layer.querySelectorAll('img')].map((i) => i.decode().catch(() => {})));
      await window.GenUIGlass.apply(layer);
      window.GenUISquircle.clipCapsules(layer);
      const card = phone.el.querySelector('.widget');
      const stage = layer.parentElement;
      // 一行胶囊按总宽居中
      const row = (els, cx) => {
        const w = els.map((e) => e.offsetWidth), gap = 16, total = w.reduce((a, b) => a + b, 0) + gap * (els.length - 1);
        let x = cx - total / 2;
        return w.map((wi) => { const c = x + wi / 2; x += wi + gap; return c; });
      };
      const cX = row(cChips, CL), dX = row(dChips, CR);
      let arrowsOn = 0;

      function draw(t0) {
        const t = t0 < 0 ? 2 * t0 + 1 : t0 + 1;
        T.draw(t);
        const inK = seg(t, -0.8, -0.1, out);
        cg.setAttribute('transform', `translate(${CL} ${Y0}) scale(${lerp(0.94, 1, inK).toFixed(3)})`);
        cg.setAttribute('opacity', inK.toFixed(3));
        orb.at(CL, Y0 + CH * 0.12, 1, inK);
        phone.at(CR, Y0, PS, inK);
        cloudKw.put(CL, CAP_Y, seg(t, -0.6, -0.2, (x) => x));
        devKw.put(CR, CAP_Y, seg(t, -0.55, -0.15, (x) => x));

        // t = 1:意图上去,图纸下来;t = 2 时退场
        const gone = seg(t, 1.05, 1.35, (x) => x);
        const L = CL + CW / 2 + 40, R = CR - PW / 2 - 40;
        arrowsOn = 1 - gone;
        up.line(R, Y0 - 38, L, Y0 - 38, seg(t, 0.05, 0.35), arrowsOn);
        down.line(L, Y0 + 38, R, Y0 + 38, seg(t, 0.4, 0.7), arrowsOn);
        upKw.put(MID, Y0 - 96, seg(t, 0.1, 0.35, (x) => x) * arrowsOn);
        downKw.put(MID, Y0 + 112, seg(t, 0.45, 0.7, (x) => x) * arrowsOn);
        cChips.forEach((c, i) => c.put(cX[i], CHIP_Y, seg(t, 0.2 + i * 0.07, 0.45 + i * 0.07, (x) => x) * arrowsOn));

        // 图纸沿箭头飞到手机上,落在第一张卡片的位置,化进去
        const f = seg(t, 0.55, 0.85);
        const sr = stage.getBoundingClientRect(), sc = sr.width / 1920, r = card.getBoundingClientRect();
        const cx = (r.left + r.width / 2 - sr.left) / sc, cy = (r.top + r.height / 2 - sr.top) / sc;
        const [ax, ay] = down.at(1);
        const [fx, fy] = f < 0.6 ? down.at(f / 0.6) : [lerp(ax, cx, (f - 0.6) / 0.4), lerp(ay, cy, (f - 0.6) / 0.4)];
        bp.setAttribute('transform', `translate(${fx.toFixed(1)} ${fy.toFixed(1)}) scale(${lerp(1, 0.8, seg(f, 0.6, 1)).toFixed(3)})`);
        bp.setAttribute('opacity', (f > 0 ? 1 - seg(t, 0.82, 0.92) : 0).toFixed(3));
        const rk = seg(t, 0.8, 0.92);
        ring.setAttribute('d', window.GenUISquircle.path(cx - r.width / sc / 2 - 8, cy - r.height / sc / 2 - 8, r.width / sc + 16, r.height / sc + 16, 24));
        ring.setAttribute('opacity', (rk * (1 - gone)).toFixed(3));
        dChips.forEach((c, i) => c.put(dX[i], CHIP_Y, seg(t, 0.82 + i * 0.08, 0.92 + i * 0.08, (x) => x) * arrowsOn));

        // t = 2:三层界面。用得越久,复用层的刻度满起来,即时层的降下去,固定层不变
        const grow = seg(t, 1.6, 2.0);
        const level = [lerp(0.7, 0.2, grow), lerp(0.3, 0.85, grow), 0.5];
        tiers.forEach((el, i) => {
          el.style.opacity = seg(t, 1.3 + i * 0.08, 1.6 + i * 0.08, (x) => x).toFixed(3);
          fills[i].style.height = `${(level[i] * 100).toFixed(1)}%`;
        });
        longer.put(MID, CAP_Y, seg(t, 1.65, 2.0, (x) => x));
      }
      return {
        draw,
        tick(n) {
          up.flow(n, { n: 1, speed: 0.6, o: arrowsOn });
          down.flow(n, { n: 1, speed: 0.6, color: css('--agent'), o: arrowsOn });
        },
      };
    },
  };
}
