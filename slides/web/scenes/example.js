/* 第 16 页:四个例子放在一页(用户 2026-12-18:四个例子大同小异,图一样,只是内容不同,适合一起展示)。
 * 同一条链排成四行:写的一方 → AI → 媒介 → AI → 读的一方。两列 AI 上下对齐,媒介在正中一列。
 *   t = 0  四行依次出现;论文那一行下面一个数字:ICLR 2026 约 21% 的审稿意见完全由 AI 生成
 *   t = 1  媒介列变化:攻略、房源描述升起消失,两边的 AI 直接相连(干脆拿掉);简历、论文换成给 AI 读的结构(换一种形式)
 *   t = 2  表退场,同一家族的设备叠放在一起,全部运行 GenUI(2026-12-19 用户:One More Thing 是更大的愿景,手机只是其中一部分):
 *          后面是电脑(论文),左前是平板(求职),右前是手机和手表(旅行),最前面一副 AI 眼镜(租房:看房时镜片里的一条提示)。
 *          叠法照苹果全家福的惯例:最大的电脑在后,其余的越靠前越小、落点越低,彼此压住一角;每台设备底下一团接触阴影。
 * 设备是 device.css 的平面画法(眼镜在 kit.js 的 flatGlasses),界面来自 screens.js 的 example / exampleOn,文字在 screens.json 的 examples。 */
import { stageSVG, titles, kw, chip, icon, ai, arrow, flatPhone, flatDevice, flatGlasses, PHONE_H, seg, out, lerp, css } from '../kit.js';

const XW = 430, XI1 = 610, XM = 960, XI2 = 1310, XR = 1490;   // 写的一方(右对齐)、AI、媒介、AI、读的一方(左对齐)
const ROW_Y = [330, 480, 630, 780];
const OR = 34, GAP = 16;
/* t = 2 的全家福:每台设备的落点(底边中点)和缩放,按从后到前的顺序叠放;in 是它开始出现的 t。
 * 电脑露出键盘那一面(俯视一点),眼镜放在它前面,挡住触控板的下半,键盘露在外面 */
const FAM = {
  mac:     { x: 930,  y: 958,  s: 0.64, in: 1.30 },
  tab:     { x: 420,  y: 990,  s: 0.60, in: 1.40 },
  phone:   { x: 1404, y: 1004, s: 0.50, in: 1.48 },
  watch:   { x: 1612, y: 1010, s: 0.66, in: 1.56 },
  glasses: { x: 900,  y: 1046, s: 0.80, in: 1.64 },
};
/* 圆角统一:每台设备在画面上的机身圆角都和 GenUI 手机一样大(手机机身圆角 117 × 它的缩放),换算回各自的逻辑像素交给 device.css 的 --dv-r */
const FAM_R = 117 * FAM.phone.s;

export function examplesScene({ title, rows, stat }, beats) {
  return {
    id: 'examples', part: 'omt', beats,
    async mount(layer, { SC }) {
      const T = titles(layer, Array.isArray(title) ? title : [[0, title]]);  // 可以是一行标题,也可以是 [[从第几步起, 标题], …]
      const svg = stageSVG(layer);
      const R = rows.map((r) => ({
        ...r,
        w: kw(layer, r.a[0], '', 'r'),
        b: kw(layer, r.b[0], '', 'l'),
        i1: ai(svg, '', { r: OR }), i2: ai(svg, '', { r: OR }),
        m: chip(layer, `${icon('doc', '')}${r.medium}`, 'lg'),
        f: r.mode === 'form' ? chip(layer, `${icon('blocks', '')}结构`, 'ai lg') : null,
        ar: [0, 1, 2, 3].map(() => arrow(svg)),
      }));
      const dropKw = kw(layer, '干脆拿掉', '', 'note'), formKw = kw(layer, '换一种形式', '', 'note');
      const st = stat ? kw(layer, stat[0], stat[1], 'big ai') : null;
      const fam = {
        mac: flatDevice(layer, 'mac', SC.exampleOn('paper', 'desktop')),
        tab: flatDevice(layer, 'tab', SC.exampleOn('job', 'tablet')),
        phone: flatPhone(layer, SC.example('travel', 'b')),
        watch: flatDevice(layer, 'watch', SC.exampleOn('travel', 'watch')),
        glasses: flatGlasses(layer, SC.exampleOn('rent', 'hud', { row: 1 })),
      };
      /* 手机的 at() 以中心为准,换成和其他设备一样以底边中点为准 */
      const phoneAt = fam.phone.at;
      fam.phone.at = (x, y, s, o) => phoneAt(x, y - PHONE_H * s / 2, s, o);
      Object.entries(fam).forEach(([k, d]) => {
        window.GenUIStatus.fill(d.el);
        if (k === 'mac' || k === 'tab' || k === 'watch') d.el.style.setProperty('--dv-r', (FAM_R / FAM[k].s).toFixed(1) + 'px');
        d.at(FAM[k].x, FAM[k].y, FAM[k].s, 0);
      });
      await Promise.all([...layer.querySelectorAll('img')].map((i) => i.decode().catch(() => {})));
      await window.GenUIGlass.apply(layer);
      window.GenUISquircle.clipCapsules(layer);
      R.forEach((r) => { r.mw = r.m.offsetWidth; r.fw = r.f ? r.f.offsetWidth : 0; });
      let lastT = 0;
      const ys = [];

      function draw(t) {
        lastT = t;
        T.draw(t);
        const away = 1 - seg(t, 1.05, 1.35, (x) => x);       // t = 2:表退场
        R.forEach((r, i) => {
          const y = ROW_Y[i];
          ys[i] = y;
          const inK = seg(t, -0.75 + i * 0.1, -0.35 + i * 0.1, out) * away;
          const k = seg(t, 0.1 + i * 0.1, 0.5 + i * 0.1);     // 这一行的媒介变化
          r.w.put(XW, y, inK, 'r');
          r.b.put(XR, y, inK, 'l');
          // 干脆拿掉(2026-12-19 用户:中间不需要两个 AI,一个就够):媒介飘走,两边的 AI 向中间靠拢,合成一个,落定时轻轻弹一下
          const mk = r.mode === 'drop' ? seg(k, 0.25, 0.85) : 0;
          const x1 = lerp(XI1, XM, mk), x2 = lerp(XI2, XM, mk);
          const pop = r.mode === 'drop' ? 1 + 0.16 * Math.sin(Math.PI * seg(k, 0.75, 1, (x) => x)) : 1;
          r.i1.at(x1, y, pop, inK);
          r.i2.at(x2, y, pop, inK * (mk >= 1 ? 0 : 1));
          let half;
          if (r.mode === 'drop') {
            r.m.put(XM, y - 46 * k, inK * (1 - k));
            half = r.mw / 2;
          } else {
            r.m.put(XM, y, inK * (1 - seg(k, 0, 0.5, (x) => x)));
            r.f.put(XM, y, inK * seg(k, 0.4, 1, (x) => x), 'c', 0);
            half = lerp(r.mw, r.fw, k) / 2;
          }
          const draw0 = seg(t, -0.6 + i * 0.1, -0.3 + i * 0.1);
          const mo = r.mode === 'drop' ? 1 - seg(k, 0, 0.4, (x) => x) : 1;
          r.ar[0].line(XW + 22, y, x1 - OR - GAP, y, draw0, away);
          r.ar[1].line(XI1 + OR + GAP, y, XM - half - GAP, y, draw0, away * mo);
          r.ar[2].line(XM + half + GAP, y, XI2 - OR - GAP, y, draw0, away * mo);
          r.ar[3].line(x2 + OR + GAP, y, XR - 22, y, draw0, away);
        });
        const lk = seg(t, 0.7, 1, (x) => x) * away;
        dropKw.put(XM, (ROW_Y[0] + ROW_Y[1]) / 2, lk);
        formKw.put(XM, (ROW_Y[2] + ROW_Y[3]) / 2, lk);
        if (st) st.put(XM, 900, seg(t, -0.3, 0, (x) => x) * (1 - seg(t, 0.05, 0.3, (x) => x)));

        // t = 2:全家福,从后往前依次落下
        Object.entries(fam).forEach(([k, d]) => {
          const f = FAM[k], e = seg(t, f.in, f.in + 0.42, out);
          d.at(f.x, f.y + (1 - e) * 36, f.s, seg(t, f.in, f.in + 0.2, (x) => x));   // 先变实、再落定:叠在一起时不会互相透出来
        });
      }
      return {
        draw,
        tick(now) {
          R.forEach((r, i) => {
            const on = lastT < 1.1 ? 1 : 0;
            r.ar.forEach((a, j) => a.flow(now + i * 0.21 + j * 0.13, { n: 1, speed: 0.55, color: css('--agent'), o: on }));
          });
        },
      };
    },
  };
}
