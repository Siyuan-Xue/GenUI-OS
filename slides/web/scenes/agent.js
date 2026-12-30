/* 第 9 页:个人 Agent(用户第 16 轮:AI 已经是系统级的角色,手上的这块屏幕可以成为真正意义上的 personal agent,
 * 它对我们有更多的感知,所以更了解我们)。
 *   t = 0  三层:硬件 / 系统 / APP。AI 只是 APP 里的一个功能(APP 那层上一个雾蓝的圆)
 *   t = 1  AI 沉到系统那层,系统变成雾蓝;APP 那层消失 —— 系统级角色
 *   t = 2  三层收成一部手机;位置、日程、相机、消息、健康、习惯从两边流进来 —— 感知
 *   t = 3  手机主屏上出现为你准备好的卡片 —— 更了解你
 * 少一次点击(用户 2026-12-19):前两步不变;"更了解你"不再单独点一下,和第三步(感知)合成一步 ——
 * 点一下,手机和感知出来,停一下,"更了解你"自动跟着出现。所以页内只有三步:deck 的 t 是 -1..2,
 * 2 这一步里画面要走完上面的 1..3。这一步的 t 是缓动过的,先换回真实的秒数,再按 KEYS 映射。 */
import { stageSVG, svgEl, htmlEl, titles, kw, ai, iconNode, arrow, slab, flatPhone, seg, out, lerp, css } from '../kit.js';

const CX = 760, CY = 600, G = 150;
// 第三步里 [点下去后第几秒, 画到 1..3 的哪里]:2.0 到 2.45 的平台是停顿(那段里本来就没有动画)
const KEYS = [[0, 1], [1.5, 2.0], [2.1, 2.45], [2.8, 3]];
const DUR = KEYS[KEYS.length - 1][0];
const unInOut = (y) => (y < 0.5 ? Math.cbrt(y / 4) : 1 - Math.cbrt(2 * (1 - y)) / 2);   // kit.js inOut 的反函数
function phase(t) {
  if (t <= 1) return t;
  if (t >= 2) return 3;
  const s = unInOut(t - 1) * DUR;
  for (let i = 1; i < KEYS.length; i++) {
    const [s1, u1] = KEYS[i], [s0, u0] = KEYS[i - 1];
    if (s <= s1) return lerp(u0, u1, (s - s0) / (s1 - s0));
  }
  return 3;
}

function glyph(face, kind) {
  const r = (x, y, w, h, rr) => svgEl('rect', { x, y, width: w, height: h, rx: rr, 'vector-effect': 'non-scaling-stroke', 'stroke-width': 3.2 }, face);
  const l = (d) => svgEl('path', { d, 'vector-effect': 'non-scaling-stroke', 'stroke-width': 3.2 }, face);
  if (kind === 'apps') [[-92, -92], [8, -92], [-92, 8], [8, 8]].forEach(([x, y]) => r(x, y, 84, 84, 26));
  if (kind === 'os') { r(-112, -112, 224, 224, 40); l('M -112 -56 H 112'); }
  if (kind === 'chip') { r(-70, -70, 140, 140, 26); l('M -40 -70 V -104 M 0 -70 V -104 M 40 -70 V -104 M -40 70 V 104 M 0 70 V 104 M 40 70 V 104 M -70 -40 H -104 M -70 0 H -104 M -70 40 H -104 M 70 -40 H 104 M 70 0 H 104 M 70 40 H 104'); }
}

export function agentScene(beats) {
  if (beats[2]) beats[2].dur = DUR;
  return {
    id: 'agent', part: 'base', beats,
    async mount(layer, { SC }) {
      const T = titles(layer, [[0, '个人 Agent']]);
      const svg = stageSVG(layer);
      const hw = slab(svg, { cx: CX }), os = slab(svg, { cx: CX }), apps = slab(svg, { cx: CX });
      glyph(hw.face, 'chip'); glyph(os.face, 'os'); glyph(apps.face, 'apps');
      const A = ai(svg, '', { r: 46 });
      const HW = hw.HW, LX = CX + HW + 90;
      const lHw = kw(layer, '硬件', '', 'l'), lOs = kw(layer, '系统', '', 'l'), lApp = kw(layer, 'APP', 'AI 是其中一个功能', 'l');
      const lSys = kw(layer, '系统级角色', '', 'ai big l');

      const phone = flatPhone(layer, SC.oldHome(), { cls: 'light old', old: true });   // 视频之前只用旧手机的主屏幕
      window.GenUIStatus.fill(phone.el);
      const PX = 960, PY = 610, PS = 0.55;
      phone.at(PX, PY, PS, 0);
      const senses = [['pin', '位置'], ['calendar', '日程'], ['camera', '相机'], ['chat', '消息'], ['heart', '健康'], ['clock', '习惯']]
        .map(([n, s]) => iconNode(svg, n, s, { size: 104 }));
      const pos = senses.map((_, i) => [i < 3 ? 470 : 1450, 380 + (i % 3) * 230]);
      const ins = senses.map(() => arrow(svg, { color: css('--agent') }));
      const pnode = { x: PX, y: PY, half: () => [428 / 2 * PS, 900 / 2 * PS * 0.6] };
      const sense = kw(layer, '感知', '', 'ai big');
      const know = kw(layer, '更了解你', '', 'ai big');
      await Promise.all([...layer.querySelectorAll('img')].map((i) => i.decode().catch(() => {})));
      await window.GenUIGlass.apply(layer);
      window.GenUISquircle.clipCapsules(layer);
      let lastT = 0;

      function draw(t0) {
        const t = phase(t0);
        lastT = t;
        T.draw(t);
        const inK = seg(t, -0.8, -0.1, out);
        const sink = seg(t, 0.15, 0.85);                   // AI 沉到系统层
        const gone = seg(t, 0.4, 0.9);                     // APP 层消失
        const col = seg(t, 1.1, 1.6);                      // 收成手机
        const spread = seg(t, -0.7, -0.1, out) * (1 - col);
        const yA = CY - G * spread, yO = CY + 40 * gone * (1 - col), yH = CY + G * spread;
        const sc = lerp(1, 0.5, col), so = inK * (1 - col);
        hw.at(lerp(yH + 40 * gone, PY, col), so, 22, 0, '#cfd6df', lerp(CX, PX, col), sc);
        os.at(lerp(yO, PY, col), so, 22, sink, '#d5dce4', lerp(CX, PX, col), sc);
        apps.at(lerp(yA, PY, col), so * (1 - gone), 22, 0, '#dbe1e8', CX, sc);
        A.at(CX + 120, lerp(yA - 60, yO - 30, sink), lerp(1, 0.9, sink), seg(t, -0.3, 0, out) * (1 - seg(t, 0.75, 1)));

        const lab = (el, y, k) => el.put(LX, y, k, 'l');
        lab(lApp, yA, seg(t, -0.4, 0, (x) => x) * (1 - gone));
        lab(lOs, yO, seg(t, -0.32, 0.08, (x) => x) * (1 - seg(t, 0.5, 0.8)) * (1 - col));
        lab(lSys, yO, seg(t, 0.6, 0.95, (x) => x) * (1 - col));
        lab(lHw, yH + 40 * gone, seg(t, -0.24, 0.16, (x) => x) * (1 - col));

        // 手机和感知
        const pk = seg(t, 1.35, 1.8, out);
        phone.at(PX, PY, PS, pk);
        senses.forEach((n, i) => {
          const k = seg(t, 1.45 + i * 0.04, 1.75 + i * 0.04, out);
          n.at(pos[i][0], pos[i][1], lerp(0.85, 1, k), k);
          ins[i].between(n, pnode, seg(t, 1.6 + i * 0.04, 1.8 + i * 0.04), 1);
        });
        sense.put(PX, 280, seg(t, 1.7, 2, (x) => x));
        know.put(PX, 950, seg(t, 2.5, 2.9, (x) => x));
      }
      return {
        draw,
        tick(n) { ins.forEach((a, i) => a.flow(n + i * 0.37, { n: 1, speed: 0.55, color: css('--agent') })); },
      };
    },
  };
}
