/* GenUI 连续曲率圆角的曲线(唯一来源)。CSS、玻璃库、SVG、3D 机身用的都是这里定义的两条曲线。
 *
 * 圆角分两类(取值规则见 tokens.css),两类都没有"圆弧接直线",和直边相接处曲率为零:
 *   圆角矩形:每个角是四次超椭圆 |x/r|^4 + |y/r|^4 = 1。
 *             = CSS corner-shape: squircle = 玻璃库材质 squircle: 4。
 *   胶囊:    "连续曲率胶囊"。两端各是一段 |x/L|^3 + |y/r|^2 = 1(r = 高度一半,L = 1.4r):
 *             尖处和半圆一样圆,靠近直边时曲率慢慢降到零。看起来就是胶囊,但没有半圆接直线的突变。
 *             = vendor 里改过的玻璃库的 "pill"(着色器 sdGenuiCapsule)。
 *             CSS 原生画不出这条曲线,所以胶囊元素由 clipCapsules() 按这条曲线设置 clip-path。
 *
 * 用法:<script src="squircle.js"> 或 import './squircle.js'(副作用:挂上 globalThis.GenUISquircle)
 *   GenUISquircle.points(w, h, r, steps)     → 圆角矩形的轮廓点,中心为原点、y 向上、逆时针 [[x, y], …](给 three.js)
 *   GenUISquircle.capsulePoints(w, h, steps) → 胶囊的轮廓点
 *   GenUISquircle.circlePoints(d, steps)     → 正圆
 *   GenUISquircle.path(x, y, w, h, r)        → 圆角矩形的 SVG d 属性(左上角在 x, y,y 向下)
 *   GenUISquircle.capsulePath(x, y, w, h)    → 胶囊的 SVG d 属性
 *   GenUISquircle.clipCapsules(root)         → 给 root 里所有胶囊元素设置 clip-path(布局或尺寸变了之后再调一次;
 *                                              GenUIGlass.apply / refresh 会自动调用);顺带调用 clipRects
 *   GenUISquircle.clipRects(root)            → 浏览器不支持 CSS corner-shape 时(Safari,2026-12),给圆角矩形元素
 *                                              按同一条超椭圆设置 clip-path;支持时什么都不做。不然 Safari 画成圆弧,
 *                                              圆角显得大得多,和 3D 机身、玻璃库画的超椭圆对不上,角上露缝。
 *                                              做法:元素自己的圆角改成 0.53 倍(0.543 倍以内的圆弧整条落在超椭圆外侧,
 *                                              不会比它切得多),再用 clip-path 裁成超椭圆;原来的圆角记在 data-sq-r,
 *                                              glass.js 从那里读。代价:被裁元素外侧的投影在 Safari 里看不到。
 */
(function (global) {
  const RECT_N = 4;       // 圆角矩形:CSS squircle = superellipse(2) = 指数 2^2
  const CAP_K = 1.4;      // 胶囊端部的长度 L = 1.4 × 半高
  const CAP_SELECTOR = '[data-cap], [data-glass="pill"], [data-glass="bar"], [data-glass="darkpill"]';

  /* 圆角矩形的一个角:从一条边上的切点,沿超椭圆转 90° 到另一条边上的切点 */
  function corner(cx, cy, r, a0, steps, n) {
    const pts = [];
    for (let i = 0; i <= steps; i++) {
      const t = a0 + (Math.PI / 2) * (i / steps);
      const c = Math.cos(t), s = Math.sin(t);
      pts.push([cx + r * Math.sign(c) * Math.abs(c) ** (2 / n), cy + r * Math.sign(s) * Math.abs(s) ** (2 / n)]);
    }
    return pts;
  }

  function dedupe(pts) {
    return pts.filter((p, i) => { const q = pts[(i + 1) % pts.length]; return Math.hypot(p[0] - q[0], p[1] - q[1]) > 1e-6; });
  }

  function points(w, h, r, steps = 24) {
    r = Math.max(0, Math.min(r, w / 2, h / 2));
    const hx = w / 2 - r, hy = h / 2 - r;
    if (r === 0) return [[hx, -hy], [hx, hy], [-hx, hy], [-hx, -hy]];
    return dedupe([
      ...corner(hx, hy, r, 0, steps, RECT_N),                 // 右上
      ...corner(-hx, hy, r, Math.PI / 2, steps, RECT_N),      // 左上
      ...corner(-hx, -hy, r, Math.PI, steps, RECT_N),         // 左下
      ...corner(hx, -hy, r, Math.PI * 1.5, steps, RECT_N),    // 右下
    ]);
  }

  /* 连续曲率胶囊。横放时两端是端部曲线;竖放(高大于宽)时上下两端是。steps = 每个端部的分段数 */
  function capsulePoints(w, h, steps = 32) {
    const vertical = h > w;
    const len = vertical ? h : w, r = (vertical ? w : h) / 2;
    const L = Math.min(CAP_K * r, len / 2), x0 = len / 2 - L;
    const cap = (sideSign) => {
      const pts = [];
      for (let i = 0; i <= steps; i++) {
        const th = -Math.PI / 2 + Math.PI * (i / steps);          // −90° → 90°:从下方直边经尖端到上方直边
        const c = Math.max(Math.cos(th), 0);
        pts.push([sideSign * (x0 + L * c ** (2 / 3)), sideSign * r * Math.sin(th)]);
      }
      return pts;
    };
    const pts = dedupe([...cap(1), ...cap(-1)]);                  // 右端(由下到上),再左端(由上到下):逆时针
    return vertical ? pts.map(([x, y]) => [-y, x]) : pts;        // 竖放:转 90°,仍是逆时针
  }

  const circlePoints = (d, steps = 48) => Array.from({ length: steps }, (_, i) => {
    const t = (2 * Math.PI * i) / steps;
    return [(d / 2) * Math.cos(t), (d / 2) * Math.sin(t)];
  });

  function toPath(pts, x, y, w, h) {
    const cx = x + w / 2, cy = y + h / 2, f = (v) => +v.toFixed(3);
    return pts.map(([px, py], i) => (i ? 'L' : 'M') + f(cx + px) + ' ' + f(cy - py)).join('') + 'Z';
  }
  const path = (x, y, w, h, r, steps = 12) => toPath(points(w, h, r, steps), x, y, w, h);
  const capsulePath = (x, y, w, h, steps = 24) => toPath(capsulePoints(w, h, steps), x, y, w, h);

  /* CSS 的胶囊:元素仍写 border-radius: 999px(给阴影、描边一个近似的形状),外形由 clip-path 精确裁成连续曲率胶囊 */
  function clipCapsules(root) {
    root = root || document;
    const els = [...root.querySelectorAll(CAP_SELECTOR)];
    if (root.matches && root.matches(CAP_SELECTOR)) els.push(root);
    for (const el of els) {
      const w = el.offsetWidth, h = el.offsetHeight;
      if (!w || !h) continue;
      const key = w + 'x' + h;
      if (el.dataset.capClip === key) continue;
      el.style.clipPath = `path("${capsulePath(0, 0, w, h)}")`;
      el.dataset.capClip = key;
    }
    clipRects(root);
  }

  /* 写了 corner-shape: squircle 的元素(tokens.css、device.css、screens.css 里的规则,和所有 data-sq) */
  const RECT_SELECTOR = '[data-sq], [data-glass="card"], [data-glass="dock"], [data-glass="kb"], .ios .widget, .ios .w-map .place, .ios .app img, .kb .k';
  const HAS_CORNER_SHAPE = typeof CSS !== 'undefined' && CSS.supports && CSS.supports('corner-shape', 'squircle');

  function clipRects(root) {
    if (HAS_CORNER_SHAPE || typeof document === 'undefined') return;
    root = root || document;
    const els = [...root.querySelectorAll(RECT_SELECTOR)];
    if (root.matches && root.matches(RECT_SELECTOR)) els.push(root);
    for (const el of els) {
      if (el.matches(CAP_SELECTOR) || el.classList.contains('pshadow')) continue;
      const w = el.offsetWidth, h = el.offsetHeight;
      if (!w || !h) continue;
      let r = parseFloat(el.dataset.sqR);
      if (!(r >= 0)) {
        const raw = getComputedStyle(el).borderTopLeftRadius || '0';
        r = raw.includes('%') ? parseFloat(raw) * Math.min(w, h) / 100 : parseFloat(raw);
      }
      if (!r) continue;
      r = Math.min(r, w / 2, h / 2);
      const key = w + 'x' + h + 'r' + r;
      if (el.dataset.sqClip === key) continue;
      el.dataset.sqR = r;
      el.style.borderRadius = (r * 0.53).toFixed(2) + 'px';
      el.style.clipPath = `path("${path(0, 0, w, h, r, 40)}")`;
      el.dataset.sqClip = key;
    }
  }

  global.GenUISquircle = { RECT_N, CAP_K, points, capsulePoints, circlePoints, path, capsulePath, clipCapsules, clipRects, HAS_CORNER_SHAPE };
})(typeof window !== 'undefined' ? window : globalThis);
