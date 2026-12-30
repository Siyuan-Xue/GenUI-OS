/* 第 12–15 页:One more thing 的推演,一条链连续变下去,标题随页换。
 *   t = 0  第 12 页  我们的交流方式多种多样(2026-12-19 由"多媒体技术"改):A → 媒介 → B。媒介在声音、幻灯片、文字、图像、视频之间轮换,箭头上是对应的动作(讲 → 听、做 → 看……)
 *   t = 1  第 13 页  AI 时代:两头各插进一个 AI —— A → AI(写)→ 媒介 → AI(读)→ B
 *   t = 2  第 14 页  还需要媒介吗:媒介上标出"为人而生"
 *   t = 3  第 14 页  一条路:换一种形式(下面一条小的、淡的链:A → AI → ? → AI → B)
 *   t = 4  第 14 页  另一条路:干脆拿掉。媒介升起消失,两个 AI 合成一个:A → AI → B
 *   t = 5  第 15 页  回到 APP:链重新展开,换成 用户 → AI(调研)→ 需求 → AI(写成 APP)→ 用户
 *   t = 6  第 15 页  需求两端都是 AI,拿掉:用户 → AI → 用户
 *   t = 7  第 15 页  首尾是同一个人:右边的用户沿下方的弧绕回左边,连成环,环里是 GenUI */
import { stageSVG, htmlEl, titles, kw, chip, person, ai, iconNode, unknown, arrow, seg, out, lerp, css } from '../kit.js';

const Y = 560, RR = 250, NS = 1.1;
const MEDIA = [['wave', '声音', '讲', '听'], ['slide', '幻灯片', '做', '看'], ['text', '文字', '写', '读'], ['image', '图像', '画', '看'], ['video', '视频', '拍', '看']];
const STEP = 1.7;                                          // 媒介轮换一次的秒数

export function mediaScene(beats) {
  return {
    id: 'media', part: 'omt', beats,
    async mount(layer) {
      const T = titles(layer, [[0, '我们的交流方式多种多样'], [1, 'AI 时代'], [2, '还需要媒介吗？'], [5, '回到 APP']]);
      const svg = stageSVG(layer);
      const arr = [0, 1, 2, 3].map(() => arrow(svg));
      const A = person(svg, 'A'), B = person(svg, 'B');
      const M = iconNode(svg, 'wave', '', { size: 132 });
      const mName = kw(layer, '媒介', '声音', 'big');
      const I1 = ai(svg, 'AI'), I2 = ai(svg, 'AI');
      const verbA = kw(layer, '讲', ''), verbB = kw(layer, '听', '');
      const forHuman = chip(layer, '为人而生', 'ink');
      // 另一条路(小、淡)
      const alt = { arr: [0, 1, 2, 3].map(() => arrow(svg)), A: person(svg, 'A'), I1: ai(svg, 'AI'), Q: unknown(svg), I2: ai(svg, 'AI'), B: person(svg, 'B') };
      const altKw = kw(layer, '换一种形式', '', 'r mute');
      const dropKw = kw(layer, '干脆拿掉', '', 'r ai big');
      const logo = htmlEl('img', '', '', layer);
      logo.src = '../../assets/brand/genui-logo.svg';
      Object.assign(logo.style, { position: 'absolute', left: '960px', top: Y + 'px', height: '120px', translate: '-50% -50%' });
      await logo.decode().catch(() => {});
      window.GenUISquircle.clipCapsules(layer);
      const aW = () => A.txt.getComputedTextLength();
      let lastT = 0, media = -1;

      function setMedia(i) {
        if (i === media) return;
        media = i;
        const [ic, name, va, vb] = MEDIA[i];
        M.setIcon(ic);
        mName.querySelector('small').textContent = name;
        verbA.querySelector('b').textContent = va; verbB.querySelector('b').textContent = vb;
      }
      setMedia(0);

      function draw(t) {
        lastT = t;
        T.draw(t);
        const inK = seg(t, -0.8, -0.1, out);
        const ins = seg(t, 0.1, 0.8);                      // 插进两个 AI
        const drop1 = seg(t, 3.1, 3.85);                   // 第一次拿掉媒介
        const back = seg(t, 4.1, 4.85);                    // 回到 APP:重新展开
        const drop2 = seg(t, 5.1, 5.85);                   // 第二次拿掉需求
        const ring = seg(t, 6.15, 6.95);                   // 成环
        const drop = drop1 * (1 - back) + drop2;           // 当前"拿掉"的程度
        const app = back > 0.5;

        // 横向位置:三节点 → 五节点 → 三节点(拿掉以后)
        const five = [300, 630, 960, 1290, 1620], three = [480, 960, 960, 960, 1440], cut = [540, 960, 960, 960, 1380];
        const xs = five.map((x, i) => lerp(lerp(three[i], x, ins), cut[i], drop));
        const ax = lerp(xs[0], 960 - RR, ring), aix = lerp(xs[1], 960 + RR, ring);
        const th = Math.PI * ring, rr = lerp(420, RR, ring);
        const bxr = ring > 0 ? 960 + rr * Math.cos(th) : xs[4], byr = ring > 0 ? Y + rr * Math.sin(th) : Y;

        // 换标签(展开到一半时换成 APP 的版本)
        A.label(app ? '用户' : 'A'); B.label(app ? '用户' : 'B');
        mName.querySelector('b').textContent = app ? '需求' : '媒介';
        if (app) { M.setIcon('lightbulb'); media = -1; mName.querySelector('small').textContent = ''; } else if (media < 0) setMedia(0);
        const swap = 1 - Math.sin(Math.PI * back) * 0.9;   // 换标签时整条链闪一下

        A.at(ax, Y, NS, inK * swap);
        B.at(bxr, byr, NS, inK * swap * (1 - seg(t, 6.75, 6.95)));
        A.txt.setAttribute('x', lerp(0, -72 - aW() / 2, ring).toFixed(1));
        A.txt.setAttribute('y', lerp(94, 12, ring).toFixed(1));
        const mo = inK * (1 - drop) * swap;
        const lift = (drop1 * (1 - back) + drop2) * 90;
        M.at(xs[2], Y - lift, NS * lerp(1, 0.8, drop), mo);
        mName.put(xs[2], Y - lift + 128, mo);
        I1.at(ring > 0 ? aix : xs[1], Y, NS * lerp(0.6, 1, ins), ins * swap).side(ring);
        I1.sub(app ? '调研' : '写', (app ? 1 - drop2 : 1 - drop1) * (ring > 0 ? 0 : 1));
        I2.at(xs[3], Y, NS * lerp(0.6, 1, ins), ins * swap * (1 - drop));
        I2.sub(app ? '写成 APP' : '读', 1);
        // 第一页的动作词:箭头上方
        const vk = inK * (1 - seg(t, 0.05, 0.3));
        verbA.put((xs[0] + xs[2]) / 2, Y - 64, vk); verbB.put((xs[2] + xs[4]) / 2, Y - 64, vk);
        forHuman.put(xs[2], Y - 150, seg(t, 1.3, 1.7, (x) => x) * (1 - drop1));

        // 箭头
        const node = (x, y, h) => ({ x, y, half: () => h.half(), round: h.round });
        if (ring > 0) {
          arr[0].curve(A, I1, RR * ring, 1, inK);
          arr[1].curve(I1, node(bxr, byr, B), RR * ring, 1, inK);
          arr[2].hide(); arr[3].hide();
        } else if (ins < 0.02) {
          arr[0].between(A, M, seg(t, -0.5, -0.1), inK); arr[1].between(M, B, seg(t, -0.4, 0), inK); arr[2].hide(); arr[3].hide();
        } else if (drop < 0.5) {
          const o = (1 - drop * 2) * swap;
          arr[0].between(A, I1, 1, inK * swap); arr[1].between(I1, node(xs[2], Y, M), 1, o);
          arr[2].between(node(xs[2], Y, M), I2, 1, o); arr[3].between(I2, B, 1, inK * swap);
        } else {
          arr[0].between(A, I1, 1, inK * swap); arr[1].between(I1, B, (drop - 0.5) * 2, inK * swap); arr[2].hide(); arr[3].hide();
        }

        // 另一条路:换一种形式(小、淡,放在下面)
        const ak = seg(t, 2.1, 2.6, out) * (1 - seg(t, 4.05, 4.4));
        const ao = ak * lerp(0.72, 0.5, drop1);
        const AY = 880, AS = 0.62, axs = [620, 800, 980, 1160, 1340];
        alt.A.at(axs[0], AY, AS, ao); alt.I1.at(axs[1], AY, AS, ao); alt.Q.at(axs[2], AY, AS, ao); alt.I2.at(axs[3], AY, AS, ao); alt.B.at(axs[4], AY, AS, ao);
        const an = [alt.A, alt.I1, alt.Q, alt.I2, alt.B];
        alt.arr.forEach((a, i) => { a.between(an[i], an[i + 1], seg(t, 2.25 + i * 0.06, 2.55 + i * 0.06), ao); });
        altKw.put(axs[0] - 90, AY, ak * lerp(1, 0.72, drop1), 'r');
        dropKw.put(cut[0] - 100, Y, seg(t, 3.55, 3.9, (x) => x) * (1 - seg(t, 4.05, 4.3)), 'r');

        logo.style.opacity = seg(t, 6.7, 7, (x) => x).toFixed(3);
        logo.style.transform = `scale(${lerp(0.9, 1, seg(t, 6.7, 7, out)).toFixed(3)})`;
      }
      return {
        draw,
        tick(now) {
          if (lastT < 1.5 && lastT > -0.5) setMedia(Math.floor(now / STEP) % MEDIA.length);
          const mist = lastT > 0.5;
          arr.forEach((a) => a.flow(now, { n: 1, speed: 0.55, color: mist ? css('--agent') : '#14181d' }));
        },
      };
    },
  };
}
