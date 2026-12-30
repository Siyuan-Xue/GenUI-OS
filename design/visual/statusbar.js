/* GenUI · 状态栏的图标(唯一来源):信号、无线网、电量。旧手机和 GenUI 手机共用,两版视频和样张都从这里取。
 *
 * 所有转角都是连续曲率(和 squircle.js 同一种四次超椭圆),没有尖角,也没有"圆弧接直线"。
 * 无线网图标(2026-11-17 重画):三层同心的扇形,同一个圆心、同一个张角(左右各 45°);
 *   上面两层是等宽的弧带,最下面是一块扇形;层与层之间的空隙相等。
 *
 * 用法:<script src="squircle.js"> 之后加载本文件。
 *   GenUIStatus.fill(root)   → 把 root 里所有 .status[data-time] 填上时间和三个图标
 *   GenUIStatus.ICONS        → 三个图标的 HTML(颜色取 currentColor,尺寸由 device.css 的 .status svg 决定)
 */
(function (global) {
  const SQ = global.GenUISquircle;
  const N = SQ ? SQ.RECT_N : 4;
  const f = (v) => +v.toFixed(3);

  /* 一段边,按弧长 s 取点和单位切线:直线,或绕圆心 c 的圆弧(角度从正上方起算,顺时针为正,y 向下) */
  function line(a, b) {
    const L = Math.hypot(b[0] - a[0], b[1] - a[1]), d = [(b[0] - a[0]) / L, (b[1] - a[1]) / L];
    return { len: L, at: (s) => [a[0] + d[0] * s, a[1] + d[1] * s], tan: () => d };
  }
  function arc(c, r, a0, a1) {
    const dir = Math.sign(a1 - a0), ang = (s) => a0 + (dir * s) / r;
    return {
      len: r * Math.abs(a1 - a0),
      at: (s) => [c[0] + r * Math.sin(ang(s)), c[1] - r * Math.cos(ang(s))],
      tan: (s) => [dir * Math.cos(ang(s)), dir * Math.sin(ang(s))],
    };
  }

  /* 闭合轮廓(一圈边),每个转角用四次超椭圆过渡:从前一条边上离角 d 的切点,转到后一条边上离角 d 的切点。
   * 超椭圆在两端的曲率为零,所以和边相接处曲率连续。d 可以是一个数,或每个角一个(第 k 个角在第 k−1 条边和第 k 条边之间)。 */
  function rounded(edges, d, steps = 10) {
    const n = edges.length, dk = (k) => (Array.isArray(d) ? d[k] : d), pts = [];
    for (let k = 0; k < n; k++) {
      const p = edges[(k - 1 + n) % n], e = edges[k];
      const T1 = p.at(p.len - dk(k)), a = p.tan(p.len - dk(k));
      const s0 = dk(k), s1 = e.len - dk((k + 1) % n);
      const T2 = e.at(s0), b = e.tan(s0);
      // 两条切线的交点 P:T1 + s·a = T2 − t·b
      const det = a[0] * b[1] - a[1] * b[0];
      const s = ((T2[0] - T1[0]) * b[1] - (T2[1] - T1[1]) * b[0]) / det;
      const P = [T1[0] + a[0] * s, T1[1] + a[1] * s];
      const A = [P[0] - T1[0], P[1] - T1[1]], B = [T2[0] - P[0], T2[1] - P[1]], Q = [T1[0] + B[0], T1[1] + B[1]];
      for (let i = 0; i <= steps; i++) {
        const phi = (Math.PI / 2) * (i / steps), sa = Math.sin(phi) ** (2 / N), cb = Math.cos(phi) ** (2 / N);
        pts.push([Q[0] + A[0] * sa - B[0] * cb, Q[1] + A[1] * sa - B[1] * cb]);
      }
      const m = Math.max(1, Math.ceil((s1 - s0) / 0.4));
      for (let i = 1; i < m; i++) pts.push(e.at(s0 + ((s1 - s0) * i) / m));
    }
    return 'M' + pts.map(([x, y]) => f(x) + ' ' + f(y)).join('L') + 'Z';
  }

  /* 无线网:画布 17×12。圆心在下方正中,张角左右各 45°;扇形半径 3.6,两条弧带各宽 2.25,空隙都是 1.4 */
  function wifiPaths() {
    const c = [8.5, 11.6], th = Math.PI / 4, at = (r, a) => [c[0] + r * Math.sin(a), c[1] - r * Math.cos(a)];
    const band = (ra, rb) => rounded([arc(c, rb, -th, th), line(at(rb, th), at(ra, th)), arc(c, ra, th, -th), line(at(ra, -th), at(rb, -th))], 0.95);
    const fan = (rb) => rounded([arc(c, rb, -th, th), line(at(rb, th), c), line(c, at(rb, -th))], [0.95, 0.95, 1.1]);
    return [fan(3.6), band(5.0, 7.25), band(8.65, 10.9)];
  }

  const sq = (x, y, w, h, r) => (SQ ? SQ.path(x, y, w, h, r) : `M${x} ${y}h${w}v${h}h${-w}z`);
  const ICONS = `<span class="ic">
    <svg viewBox="0 0 18 12"><path d="${sq(0, 8, 3, 4, 1.1)}"/><path d="${sq(5, 5.5, 3, 6.5, 1.1)}"/><path d="${sq(10, 3, 3, 9, 1.1)}"/><path d="${sq(15, 0, 3, 12, 1.1)}" opacity=".35"/></svg>
    <svg viewBox="0 0 17 12">${wifiPaths().map((d) => `<path d="${d}"/>`).join('')}</svg>
    <svg class="bat" viewBox="0 0 27 13"><path d="${sq(0.5, 0.5, 23, 12, 4.4)}" fill="none" stroke="currentColor" opacity=".4"/><path d="${sq(2, 2, 20, 9, 3.3)}"/><path d="M25 4.5v4c.8-.3 1.5-1.1 1.5-2s-.7-1.7-1.5-2z" opacity=".45"/></svg></span>`;

  function fill(root) {
    (root || document).querySelectorAll('.status[data-time]').forEach((s) => { s.innerHTML = `<span class="tm">${s.dataset.time}</span>` + ICONS; });
  }

  global.GenUIStatus = { fill, ICONS };
})(typeof window !== 'undefined' ? window : globalThis);
