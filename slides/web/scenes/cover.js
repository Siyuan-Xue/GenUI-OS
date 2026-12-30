/* 封面、视频后停留页和结尾:
 * - 封面:GenUI 标志、宣传语、演讲者姓名与学号、课程信息
 * - 视频后停留页(holdScene):视频播完自动停在这一页,展示 GenUI 标志、宣传语和三条核心关键词,等待现场演讲者主动点击进入 One more thing
 * - 结尾:GenUI 标志、宣传语、醒目的"谢谢",下面是较小的姓名与学号
 * 标志取自 assets/brand/genui-logo.svg(用户设计),宣传语与开场视频片尾相同(screens.json 的 captions.S8_tagline)。 */
import { htmlEl, icon, rise, clamp01 } from '../kit.js';

export function coverScene(beats, { author = '', meta = '', thanks = '', id = 'cover', part = 'cover', wordmark = false } = {}) {
  return {
    id, part, beats,
    async mount(layer, { data }) {
      const cap = data.captions;
      const tag = cap.S8_tagline;
      const brand = wordmark
        ? `<div class="wordmark">GenUI</div>`
        : `<img class="logo" src="../../assets/brand/genui-logo.svg" alt="GenUI">`;
      const foot = thanks
        ? `<div class="foot"><div class="thanks">${thanks}</div>${author ? `<div class="author">${author}</div>` : ''}</div>`
        : author
          ? `<div class="foot"><div class="author">${author}</div><div class="meta">${meta}</div></div>`
          : `<div class="meta">${meta}</div>`;
      const el = htmlEl('div', 'kn-cover ' + part, `${brand}<div class="tag">${tag}</div>${foot}`, layer);
      const head = el.querySelector('.wordmark') || el.querySelector('.logo');
      const tg = el.querySelector('.tag');
      const ft = el.querySelector('.foot') || el.querySelector('.meta');
      if (head.decode) await head.decode().catch(() => {});
      return {
        draw(t) {
          const k = (a) => clamp01((t + 1 - a) / 0.55);
          rise(head, k(0), 24); rise(tg, k(0.22), 20); rise(ft, k(0.36), 12);
        },
      };
    },
  };
}

/* 视频播完后的停留页:承接片尾,展示产品核心特性,等演讲者口头过渡后手动点击进入 One more thing */
export function holdScene(beats) {
  const pillars = [
    { ic: 'blocks', title: '没有 APP', sub: '服务按需调度' },
    { ic: 'ui', title: '实时生成界面', sub: '说 · 写 · 看 · 碰' },
    { ic: 'spark', title: '个人 Agent', sub: '系统级感知', ai: true },
  ];
  return {
    id: 'hold', part: 'base', beats,
    async mount(layer, { data }) {
      const tag = data.captions.S8_tagline;
      const cards = pillars.map((p) =>
        `<div class="kn-pillar${p.ai ? ' ai' : ''}" data-sq>${icon(p.ic, 'ic')}<b>${p.title}</b><small>${p.sub}</small></div>`
      ).join('');
      const el = htmlEl('div', 'kn-cover hold',
        `<img class="logo" src="../../assets/brand/genui-logo.svg" alt="GenUI"><div class="tag">${tag}</div><div class="kn-pillars">${cards}</div>`,
        layer);
      const logo = el.querySelector('.logo');
      const tg = el.querySelector('.tag');
      const ps = [...el.querySelectorAll('.kn-pillar')];
      await logo.decode().catch(() => {});
      if (window.GenUISquircle) window.GenUISquircle.clipRects(layer);
      return {
        draw(t) {
          const k = (a) => clamp01((t + 1 - a) / 0.55);
          rise(logo, k(0), 20);
          rise(tg, k(0.18), 16);
          ps.forEach((p, i) => rise(p, k(0.32 + i * 0.1), 18));
        },
      };
    },
  };
}
