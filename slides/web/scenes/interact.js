/* 第 10 页:交互设计。碰屏幕是做事,按 Agent 键是和它说话(用户:单独的、更加排外的全职 Agent 按键)。
 * 一步到位(用户 2026-12-18):整页的动画都在入场里放完(t 从 -1 到 0),顺序是
 *   手机:屏幕上一个点按的圆点 —— 触屏 · 做事;右侧的 Agent 键 —— Agent 键 · 表达
 *   → 从 Agent 键分出三种按法(实线箭头):按住 · 说,轻按 · 打字,连按两下 · 拍 → 第四种(虚线箭头):不用表达 · 系统预测
 *   不再轮播高亮不同按法,保持清晰静态展示。
 *   "不用表达"的标记(2026-12-19 用户:虚线圆圈不够醒目,要强调):比另外三种按法大一圈的雾蓝虚线圆环,慢慢转动,
 *   背后一团柔光在呼吸,外面一圈波纹不断向外扩散——系统没等你开口,一直在感知、在准备。
 * 机身是 GenUI 的(要讲 Agent 键),屏幕是旧手机的主屏幕:视频之前不露出 GenUI 的界面。 */
import { stageSVG, svgEl, titles, kw, iconNode, arrow, flatPhone, seg, out, lerp, css, INK } from '../kit.js';

const PX = 560, PY = 600, PS = 0.62;
const ROWS = [
  { icon: 'mic', name: '说', sub: '按住' },
  { icon: 'keyboard', name: '打字', sub: '轻按' },
  { icon: 'camera', name: '拍', sub: '连按两下' },
  { icon: 'spark', name: '不用表达', sub: '系统预测', ai: true },
];
const RX = 1130, RY = [330, 500, 670, 840];

export function interactScene(beats) {
  return {
    id: 'interact', part: 'base', beats,
    async mount(layer, { SC }) {
      const T = titles(layer, [[0, '交互设计']]);
      const svg = stageSVG(layer);
      const phone = flatPhone(layer, SC.oldHome(), { cls: 'light old' });
      window.GenUIStatus.fill(phone.el);
      phone.at(PX, PY, PS);
      const tapLine = svgEl('path', { stroke: 'rgba(20, 24, 29, .4)', 'stroke-width': 2.4, fill: 'none' }, svg);
      const keyLine = svgEl('path', { stroke: css('--agent'), 'stroke-width': 2.4, fill: 'none' }, svg);
      const over = stageSVG(layer);                         // 盖在手机上面的一层:点按的圆点、Agent 键的光
      const keyGlow = svgEl('ellipse', { rx: 16, ry: 46, fill: css('--agent'), filter: `url(#${over.glowId})` }, over);
      const tap = svgEl('circle', { r: 30, fill: 'rgba(20, 24, 29, .22)', stroke: 'rgba(255, 255, 255, .9)', 'stroke-width': 3 }, over);
      const touch = kw(layer, '触屏', '做事', 'r');
      const agentK = kw(layer, 'Agent 键', '表达', 'ai l');
      const fans = ROWS.map((r) => arrow(svg, { color: css('--agent'), dash: !!r.ai }));
      const rows = ROWS.map((r) => {
        const g = svgEl('g', {}, svg);
        // 按法:按住 = 一段长条,轻按 = 一个点,连按两下 = 两个点
        if (r.sub === '按住') svgEl('rect', { x: -48, y: -13, width: 96, height: 26, rx: 13, fill: INK }, g);
        if (r.sub === '轻按') svgEl('circle', { r: 13, fill: INK }, g);
        if (r.sub === '连按两下') { svgEl('circle', { cx: -22, r: 13, fill: INK }, g); svgEl('circle', { cx: 22, r: 13, fill: INK }, g); }
        let fx = null;
        if (r.ai) {
          const halo = svgEl('circle', { r: 36, fill: css('--agent'), filter: `url(#${svg.glowId})` }, g);
          const ripples = [0, 0.5].map(() => svgEl('circle', { r: 26, fill: 'none', stroke: css('--agent'), 'stroke-width': 3.5 }, g));
          const ring = svgEl('circle', { r: 26, fill: 'rgba(149, 174, 197, .16)', stroke: css('--mist-700'), 'stroke-width': 5,
            pathLength: 100, 'stroke-dasharray': '5.5 4.5', 'stroke-linecap': 'round' }, g);
          fx = { halo, ripples, ring };
          fx.set = (now) => {
            ring.setAttribute('transform', `rotate(${((now * 36) % 360).toFixed(1)})`);
            ripples.forEach((rp, j) => {                     // 两圈波纹错开半拍,每 2.4 秒各向外扩散一次
              const ph = ((now / 2.4) + j * 0.5) % 1;
              rp.setAttribute('r', (26 + 44 * out(ph)).toFixed(1));
              rp.setAttribute('opacity', (0.95 * (1 - ph) ** 1.4).toFixed(3));
            });
            halo.setAttribute('opacity', (0.62 + 0.22 * Math.sin(now * 2.6)).toFixed(3));
          };
          fx.set(0.6);
        }
        const icon = iconNode(svg, r.icon, '', { size: 104, kind: r.ai ? 'ai' : 'plain' });
        const label = kw(layer, r.name, r.sub, 'l big' + (r.ai ? ' ai' : ''));
        return { g, icon, label, fx };
      });
      await Promise.all([...layer.querySelectorAll('img')].map((i) => i.decode().catch(() => {})));
      await window.GenUIGlass.apply(layer);
      window.GenUISquircle.clipCapsules(layer);
      const stage = layer.parentElement;
      const chipEl = phone.el.querySelector('.ios .apps .app img');
      let lastT = 0, chipAt = [PX, PY + 200];

      // 入场的 t(-1 → 0)换算成原来分三步的时间 u(-0.8 → 1.8)
      function draw(t) {
        T.draw(t);
        t = -0.8 + 2.6 * Math.min(1, Math.max(0, t + 1));
        lastT = t;
        const inK = seg(t, -0.8, -0.1, out);
        phone.at(PX, PY, PS, inK);
        // 点按的位置:主屏上第一个应用图标
        const sr = stage.getBoundingClientRect(), sc = sr.width / 1920, r = chipEl.getBoundingClientRect();
        if (r.width) chipAt = [(r.left + r.width / 2 - sr.left) / sc, (r.top + r.height / 2 - sr.top) / sc];
        const tk = seg(t, -0.4, 0, out);
        tap.setAttribute('cx', chipAt[0].toFixed(1)); tap.setAttribute('cy', chipAt[1].toFixed(1));
        tap.setAttribute('opacity', tk.toFixed(3));
        const tx = PX - 214 * PS - 70;
        tapLine.setAttribute('d', `M ${chipAt[0] - 34} ${chipAt[1]} H ${tx + 16}`);
        tapLine.setAttribute('opacity', tk.toFixed(3));
        touch.put(tx, chipAt[1], tk, 'r');

        const [kx, ky] = phone.keyAt();
        keyGlow.setAttribute('cx', (kx + 2).toFixed(1)); keyGlow.setAttribute('cy', ky.toFixed(1));
        const ak = seg(t, -0.3, 0.1, (x) => x);
        const up = seg(t, 0.1, 0.6);                        // 标注从键旁边移到四行上面
        const ax = lerp(kx + 70, RX - 60, up), ay = lerp(ky, 210, up);
        keyLine.setAttribute('d', `M ${kx + 14} ${ky} H ${kx + 56}`);
        keyLine.setAttribute('opacity', (ak * (1 - up)).toFixed(3));
        agentK.put(ax, ay, ak, 'l');

        rows.forEach((row, i) => {
          const k = i < 3 ? seg(t, 0.35 + i * 0.15, 0.8 + i * 0.15, out) : seg(t, 1.25, 1.7, out);
          const y = RY[i];
          row.g.setAttribute('transform', `translate(${RX} ${y + (1 - k) * 16})`);
          row.g.setAttribute('opacity', k.toFixed(3));
          row.icon.at(RX + 160, y + (1 - k) * 16, 1, k);
          row.label.put(RX + 250, y, k, 'l');
          const fk = i < 3 ? seg(t, 0.3 + i * 0.15, 0.75 + i * 0.15) : seg(t, 1.2, 1.65);
          fans[i].line(kx + 30, ky, RX - 90, y, fk, 1);
        });
        keyGlow.setAttribute('opacity', (seg(t, -0.3, 0.1, out) * 0.45).toFixed(3));
      }
      return {
        draw,
        tick(now) {
          fans.forEach((a) => a.flow(now, { n: 1, speed: 0.5, color: css('--agent') }));
          rows.forEach((row) => row.fx && row.fx.set(now));
        },
      };
    },
  };
}
