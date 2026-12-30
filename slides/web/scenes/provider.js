/* 第 7 页:开发商 → 服务提供商。
 *   t = 0  今天:开发商 → APP → 应用商店 → 用户
 *   t = 1  开发商变成服务提供商:APP 拆成细粒度的服务;应用商店变成一份写给 AI 看的服务声明(何时用 · 怎么用);AI 读它,为用户生成界面
 *   t = 2  没有商店以后靠分享:一个功能从一个人传给另一个人 */
import { stageSVG, titles, kw, chip, person, ai, iconNode, arrow, seg, out, lerp, css } from '../kit.js';

export function providerScene(beats) {
  return {
    id: 'provider', part: 'base', beats,
    async mount(layer) {
      const T = titles(layer, [[0, '开发商<span class="to">→</span>服务提供商']]);
      const svg = stageSVG(layer);
      const arr = [0, 1, 2, 3].map(() => arrow(svg));
      const shareA = arrow(svg);
      const dev = iconNode(svg, 'building', '开发商');
      const app = iconNode(svg, 'app', 'APP');
      const store = iconNode(svg, 'store', '应用商店');
      const A = ai(svg, 'AI', { r: 62 });
      const U = person(svg, '用户');
      const me = person(svg, '我'), friend = person(svg, '朋友');
      const decl = [chip(layer, '何时用'), chip(layer, '怎么用')];
      const forAI = kw(layer, '写给 AI 看', '', 'ai');
      const fn = chip(layer, '一个功能', 'ai');
      const share = kw(layer, '分享', '细粒度 · 更轻', 'big l');
      window.GenUISquircle.clipCapsules(layer);
      let lastT = 0;

      function draw(t) {
        lastT = t;
        T.draw(t);
        const inK = seg(t, -0.8, -0.1, out);
        const sw = seg(t, 0.1, 0.8);                        // 换成新的一套
        const up = seg(t, 1.1, 1.6);                        // 让出下面给"分享"
        const Y = lerp(560, 450, up);
        const xs4 = [420, 800, 1180, 1540], xs5 = [300, 630, 960, 1290, 1620];
        dev.at(lerp(xs4[0], xs5[0], sw), Y, 1, inK);
        app.at(lerp(xs4[1], xs5[1], sw), Y, 1, inK);
        store.at(lerp(xs4[2], xs5[2], sw), Y, 1, inK);
        A.at(xs5[3], Y, lerp(0.6, 1, sw), sw);
        U.at(lerp(xs4[3], xs5[4], sw), Y, 1.1, inK);
        // 换图标和名字(过半时换)
        const half = sw >= 0.5;
        dev.label(half ? '服务提供商' : '开发商');
        app.setIcon(half ? 'blocks' : 'app'); app.label(half ? '服务' : 'APP');
        store.setIcon(half ? 'doc' : 'store'); store.label(half ? '服务声明' : '应用商店');
        const blink = 1 - Math.sin(Math.PI * sw) * 0.85;
        [dev, app, store].forEach((n) => n.g.setAttribute('opacity', (inK * blink).toFixed(3)));
        arr[0].between(dev, app, seg(t, -0.5, -0.1), 1);
        arr[1].between(app, store, seg(t, -0.4, 0), 1);
        if (sw < 0.5) { arr[2].between(store, U, seg(t, -0.3, 0.1), 1 - sw * 2); arr[3].hide(); }
        else { arr[2].between(store, A, 1, (sw - 0.5) * 2); arr[3].between(A, U, 1, (sw - 0.5) * 2); }
        decl[0].put(xs5[2] - 82, Y + 162, seg(t, 0.6, 0.95, (x) => x), 'c');
        decl[1].put(xs5[2] + 82, Y + 162, seg(t, 0.7, 1.05, (x) => x), 'c');
        forAI.put(xs5[2], Y - 125, seg(t, 0.75, 1.05, (x) => x), 'c');

        // 分享
        const sk = seg(t, 1.3, 1.8, out);
        me.at(700, 820, 1, sk); friend.at(1220, 820, 1, sk);
        shareA.between(me, friend, seg(t, 1.45, 1.8), 1);
        const f = 0.78 * seg(t, 1.6, 1.95);
        const [fx, fy] = shareA.at(f);
        fn.put(f > 0 ? fx : 760, (f > 0 ? fy : 820) - 56, seg(t, 1.55, 1.75, (x) => x), 'c');
        share.put(1360, 820, seg(t, 1.7, 2, (x) => x), 'l');
      }
      return {
        draw,
        tick(n) {
          arr.forEach((a, i) => a.flow(n, { n: 1, speed: 0.55, color: i >= 2 && lastT > 0.6 ? css('--agent') : '#14181d' }));
        },
      };
    },
  };
}
