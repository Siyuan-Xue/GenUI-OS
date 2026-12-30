/* 简单的几种页:一句话的大字页(One more thing)、视频、还没做的页。 */
import { htmlEl, titles, clamp01 } from '../kit.js';

/* 一句话的大字页,居中 */
export function statementScene(id, text, beats, { cls = '', part = 'omt' } = {}) {
  return {
    id, part, beats,
    async mount(layer) {
      const el = htmlEl('div', 'kn-statement ' + cls, text, layer);
      return { draw(t) { const k = clamp01((t + 1) / 0.7); el.style.opacity = k.toFixed(3); el.style.transform = `translateY(calc(-50% + ${((1 - k) * 24).toFixed(1)}px))`; } };
    },
  };
}

/* 开场视频:翻到这一页从头播放,播完自动进入下一页 */
export function videoScene(src, beats) {
  return {
    id: 'video', part: 'video', entrance: false, beats,
    async mount(layer) {
      const v = htmlEl('video', 'dk-video', '', layer);
      v.src = src;
      v.preload = 'auto';
      v.playsInline = true;
      // 放完自动进下一页。除了 ended,播到最后 0.25 秒也算放完:有的浏览器(Safari)在服务器不支持按范围取文件时
      // 不一定报告 ended,幻灯片就停在最后一帧。只在还停在视频这一页时往下走一次
      let here = false;
      const done = () => { if (!here) return; here = false; window.DECK && window.DECK.next(); };
      v.addEventListener('ended', done);
      v.addEventListener('timeupdate', () => { if (v.duration && v.currentTime >= v.duration - 0.25) done(); });
      return {
        draw() {},
        enter({ instant }) { here = !instant; v.currentTime = 0; if (!instant) v.play().catch(() => {}); },
        leave() { here = false; v.pause(); },
      };
    },
  };
}

/* 还没做的页:标题照常排,底下一行小字说明画面还没做,方便连起来试讲 */
export function todoScene(id, part, title, beats) {
  return {
    id, part, beats,
    async mount(layer) {
      const T = titles(layer, [[0, title]]);
      const n = htmlEl('div', 'kn-todo', `第 ${beats[0].page} 页 · 画面待做`, layer);
      return { draw(t) { T.draw(t); n.style.opacity = clamp01(t + 1).toFixed(3); } };
    },
  };
}
