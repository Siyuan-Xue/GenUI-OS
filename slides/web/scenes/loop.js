/* 第 5–6 页:无脑的循环 → 程序员驱动变成用户驱动(两页的标题都写成"之前 → 之后")。
 *   t = 0  第 5 页  一步到位(用户 2026-12-18):一个圈 —— 用户(发现需求)→ 程序员(复述给 AI)→ AI(交付新版本)→ APP(用户使用)→ 用户,
 *                   圈上有点在流动;圈中间一个大问号(只有问号,不加字)
 *   t = 1  第 6 页  程序员和 APP 退场,圈拉直:用户 → AI → 界面(下面什么都不放)
 *   t = 2  第 6 页  GenUI 的标志 */
import { stageSVG, htmlEl, titles, kw, person, ai, iconNode, arrow, arcGap, seg, out, lerp, css } from '../kit.js';

const C = [960, 620], R = 262;

export function loopScene(beats) {
  return {
    id: 'loop', part: 'base', beats,
    async mount(layer) {
      const T = titles(layer, [[0, '无脑的循环'], [1, '程序员驱动<span class="to">→</span>用户驱动']]);
      const svg = stageSVG(layer);
      const arcs = [0, 1, 2, 3].map(() => arrow(svg));
      const st = [0, 1].map(() => arrow(svg));
      const U = person(svg, '用户'), P = person(svg, '程序员'), A = ai(svg, 'AI', { r: 62 }), APP = iconNode(svg, 'app', 'APP', { size: 124 });
      const UI = iconNode(svg, 'ui', '界面', { size: 128 });
      // 圈左右两侧的名字放到外侧,不压在弧上
      P.txt.setAttribute('x', 62); P.txt.setAttribute('y', 12); P.txt.setAttribute('text-anchor', 'start');
      APP.txt.setAttribute('x', -80); APP.txt.setAttribute('y', 11); APP.txt.setAttribute('text-anchor', 'end');
      const arcKw = ['发现需求', '复述给 AI', '交付新版本', '用户使用'].map((s) => kw(layer, s, ''));
      const q = kw(layer, '?', '', 'huge');
      const logo = htmlEl('img', '', '', layer);
      logo.src = '../../assets/brand/genui-logo.svg';
      Object.assign(logo.style, { position: 'absolute', left: '960px', top: '850px', height: '120px', translate: '-50% -50%' });
      await logo.decode().catch(() => {});
      let lastT = 0;

      // 圈上四个位置(屏幕坐标,角度顺时针):上、右、下、左
      const ang = [-Math.PI / 2, 0, Math.PI / 2, Math.PI];
      const pos = (a, r = R) => [C[0] + r * Math.cos(a), C[1] + r * Math.sin(a)];

      function draw(t) {
        lastT = t;
        T.draw(t);
        const inK = seg(t, -0.8, -0.1, out);
        const col = seg(t, 0.1, 0.9);                    // 圈拉直
        const LY = 560;
        const [ux, uy] = pos(ang[0]), [px, py] = pos(ang[1]), [axx, ayy] = pos(ang[2]), [qx, qy] = pos(ang[3]);
        U.at(lerp(ux, 480, col), lerp(uy, LY, col), 1, inK);
        P.at(lerp(px, 960, col), lerp(py, C[1], col), lerp(1, 0.6, col), inK * (1 - col));
        A.at(lerp(axx, 960, col), lerp(ayy, LY, col), 1, inK);
        APP.at(lerp(qx, 960, col), lerp(qy, C[1], col), lerp(1, 0.6, col), inK * (1 - col));
        UI.at(1440, LY, lerp(0.7, 1, col), col);

        // 圈:四段弧
        const nodes = [U, P, A, APP];
        for (let i = 0; i < 4; i++) {
          const a0 = ang[i], a1 = i === 3 ? ang[0] + 2 * Math.PI : ang[i + 1];
          const g0 = arcGap(nodes[i], R, a0, 26), g1 = arcGap(nodes[(i + 1) % 4], R, a1, 26);
          if (col < 0.02) arcs[i].arc(C[0], C[1], R, a0 + g0, a1 - g1, seg(t, -0.6 + i * 0.08, -0.3 + i * 0.08), 1);
          else arcs[i].arc(C[0], C[1], R, a0 + g0, a1 - g1, 1, 1 - col * 2);
          const mid = (a0 + a1) / 2, [kx, ky] = pos(mid, R + 120);
          arcKw[i].put(kx, ky, seg(t, -0.45 + i * 0.08, -0.15 + i * 0.05, (x) => x) * (1 - seg(t, 0.05, 0.4)), 'c');
        }
        q.put(C[0], C[1], seg(t, -0.3, 0, (x) => x) * (1 - seg(t, 0.05, 0.35)), 'c');

        // 拉直以后:用户 → AI → 界面
        st[0].between(U, A, seg(t, 0.6, 0.95), 1);
        st[1].between(A, UI, seg(t, 0.75, 1), 1);
        const lk = seg(t, 1.35, 1.85, (x) => x);
        logo.style.opacity = lk.toFixed(3);
        logo.style.transform = `translateY(${((1 - out(lk)) * 20).toFixed(1)}px)`;
      }
      return {
        draw,
        tick(n) {
          if (lastT < 0.1) arcs.forEach((a, i) => a.flow(n, { n: 1, speed: 0.5, o: 1 }));
          else arcs.forEach((a) => a.flow(n, { n: 1, o: 0 }));
          st.forEach((a) => a.flow(n, { n: 2, speed: 0.6, color: css('--agent'), o: lastT > 0.9 ? 1 : 0 }));
        },
      };
    },
  };
}
