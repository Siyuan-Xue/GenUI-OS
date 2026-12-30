/* GenUI 玻璃 —— 对 npm 库 apple-liquid-glass-webgl(MIT,2.6.0)的薄封装。
 * 折射、色散、边缘高光全部由该库的着色器完成,这里不自己实现。
 * 库用的是 vendor/ 里改过两处的那一份(圆角上限放宽到短边的 50%;挂全局变量),说明见该文件开头。
 *
 * 用的是库里的画布渲染器 LiquidGlassWebGLV1,原因只有一个:它的材质有 squircle 参数(超椭圆指数),
 * 设成 4 就是连续曲率圆角,和 CSS 的 corner-shape: squircle 是同一条曲线。
 * 库的默认入口 LiquidGlass(V2)画的是普通圆弧角,和 CSS 的平滑圆角叠在一起会出现"两层圆角",所以不用。
 * 圆角分两类(见 tokens.css):圆角矩形按 shape: "rect" 传入,走材质的 squircle: 4;
 * 胶囊按 shape: "pill" 传入,vendor 里改过的库把它画成"连续曲率胶囊"(原版是半圆接直线),曲线与 squircle.js 相同。
 * apply / refresh 顺带调用 GenUISquircle.clipCapsules(),把胶囊元素的 CSS 外形裁成同一条曲线(需先加载 squircle.js)。
 *
 * 这里只做三件事:
 *   1. 约定写法:<div data-glass="card|pill|bar|dock|darkpill|kb"> 就是一块玻璃(淡色在 tokens.css);
 *   2. 一块屏幕(.screen 或 [data-glass-scope])一张画布、一个 WebGL 上下文;
 *      背后折射的是这块屏幕的壁纸(取自它的 CSS background-image,按 cover 铺满);
 *      屏幕里还可以再套一层 [data-glass-scope](如系统键盘那一层,盖在界面上面):它有自己的画布,折射所在屏幕的壁纸,
 *      里面的玻璃只画在这一层,不画在屏幕那张画布上;
 *   3. 量出每块玻璃的位置、大小、圆角,交给库。
 *
 * 用法(样张):先加载 vendor/apple-liquid-glass-webgl-2.6.0.iife.js(全局变量 LiquidGlassLib),再加载本文件,
 *            字体就绪后 await GenUIGlass.apply(document)。
 * 用法(视频工程):不要 npm install 原版。import 'design/visual/vendor/apple-liquid-glass-webgl-2.6.0.iife.js'
 *            (它会挂上 globalThis.LiquidGlassLib),再 import 本文件;或 GenUIGlass.use(LiquidGlassLib.LiquidGlassWebGLV1)。
 * 3D 场景里:屏幕被 CSS 3D 变换贴到机身上也没关系,量位置时会临时去掉祖先的变换,量的是屏幕自己的平面坐标。
 * 逐帧渲染时:每一帧在画面更新后调用 GenUIGlass.refresh(),再截图。
 * 屏幕换壁纸后:调用 GenUIGlass.apply(那块屏幕的父元素) 重新建立。
 */
(function (global) {
  let Renderer = global.LiquidGlassLib && global.LiquidGlassLib.LiquidGlassWebGLV1;
  const instances = new Map();   // scope -> { glass, canvas }

  /* 材质:库的 "clear" 预设为底。squircle: 4 = 连续曲率圆角。两版视频都用这一份。
   * 2026-11-14 改得更清凉:中间几乎不模糊、不额外提亮(初版的 brightness 0.02 加 blur 3 像一层白雾),
   * 带一点冷色,边缘的折射、色散和高光更清楚。 */
  const MATERIAL = {
    squircle: 4,
    bevel: 16, height: 20, refractScale: 1.7, ior: 1.6, dispersion: 0.09,
    blurPlateau: 1.1, blurRim: 0.5,
    specular: 0.55, fresnel: 1.0, edgeLine: 0.42,
    tintColor: [0.88, 0.95, 1.0], tintAmount: 0.05, tintAdapt: 0,
    saturation: 1.1, brightness: 0,
    shadow: 0.10, shadowSize: 5, shadowOffset: 2,
  };
  /* 系统键盘那一层(data-glass-scope="kb"):盖在界面上面,下面的界面要看不清,所以磨砂多一点、提亮一点;边缘的折射和高光照旧 */
  const SCOPE_MATERIAL = {
    kb: { blurPlateau: 9, blurRim: 3, brightness: 0.05, tintAmount: 0.1, saturation: 1.15, shadow: 0.16, shadowSize: 10 },
  };
  /* 圆角上限:短边的一半(vendor 里改过的库与此一致)。圆角矩形实际取值不超过 38%,见 tokens.css。 */
  const RADIUS_CAP = 0.5;

  function use(RendererClass) { Renderer = RendererClass; }

  const SCOPES = '[data-glass-scope], .screen';
  // 这一层自己没有壁纸时(套在屏幕里的一层),用所在屏幕的壁纸
  function wallpaperOf(scope) {
    for (let a = scope; a; a = a.parentElement && a.parentElement.closest(SCOPES)) {
      const m = /url\(["']?(.+?)["']?\)/.exec(getComputedStyle(a).backgroundImage || '');
      if (m) return m[1];
    }
    return null;
  }

  function loadImage(src) {
    return new Promise((resolve, reject) => {
      const img = new Image();
      img.onload = () => resolve(img);
      img.onerror = () => reject(new Error('GenUIGlass: 读不到壁纸 ' + src + '(要通过本地服务器打开页面)'));
      img.src = src;
    });
  }

  /* 把壁纸按 cover 画进一张和屏幕等大的画布,作为玻璃背后的画面 */
  function coverCanvas(img, w, h) {
    const k = 2, c = document.createElement('canvas');
    c.width = w * k; c.height = h * k;
    const iw = img.naturalWidth || w, ih = img.naturalHeight || h;
    const s = Math.max(c.width / iw, c.height / ih);
    c.getContext('2d').drawImage(img, (c.width - iw * s) / 2, (c.height - ih * s) / 2, iw * s, ih * s);
    return c;
  }

  /* 屏幕自己和祖先元素上的变换(3D 场景里把屏幕贴到机身上的 matrix3d、镜头的缩放平移)临时去掉,量完再恢复。
   * 同一段脚本里改了又改回,浏览器不会画出中间状态。 */
  const TRANSFORM_PROPS = ['transform', 'translate', 'scale', 'rotate'];
  function flatten(scope) {
    const undo = [];
    for (let a = scope; a && a !== document.documentElement; a = a.parentElement) {
      const cs = getComputedStyle(a);
      if (TRANSFORM_PROPS.some((p) => cs[p] && cs[p] !== 'none')) {
        undo.push([a, TRANSFORM_PROPS.map((p) => a.style[p])]);
        TRANSFORM_PROPS.forEach((p) => { a.style[p] = 'none'; });
      }
    }
    return () => undo.forEach(([a, vals]) => TRANSFORM_PROPS.forEach((p, i) => { a.style[p] = vals[i]; }));
  }

  /* 量出 scope 里每块玻璃的位置(以屏幕自己的平面为准;scope 被缩放、位移、放进 3D 场景时都对) */
  function measure(scope) {
    const restore = flatten(scope);
    try {
      const sr = scope.getBoundingClientRect();
      const k = sr.width / scope.offsetWidth || 1;
      // 只量属于这一层的玻璃(套在里面的 [data-glass-scope] 自己量自己的)
      return [...scope.querySelectorAll('[data-glass]')].filter((el) => el.offsetParent !== null && el.closest(SCOPES) === scope).map((el, i) => {
        const r = el.getBoundingClientRect();
        const w = r.width / k, h = r.height / k;
        const cssRadius = parseFloat(el.dataset.sqR || getComputedStyle(el).borderTopLeftRadius) || 0;   // data-sq-r:Safari 里 squircle.js 改小了 CSS 圆角,原值记在这里
        const pill = cssRadius >= Math.min(w, h) / 2 - 0.5;                 // 胶囊:CSS 写 999px
        const radius = Math.min(cssRadius, Math.min(w, h) * RADIUS_CAP);
        return { id: 'g' + i, shape: pill ? 'pill' : 'rect', x: (r.left - sr.left) / k, y: (r.top - sr.top) / k, width: w, height: h, radius };
      });
    } finally { restore(); }
  }

  async function applyScope(scope) {
    const old = instances.get(scope);
    if (old) { old.glass.destroy(); old.canvas.remove(); instances.delete(scope); }
    if (!scope.querySelector('[data-glass]')) return;

    const canvas = document.createElement('canvas');
    canvas.className = 'glass-canvas';
    canvas.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;pointer-events:none;z-index:0;';
    scope.insertBefore(canvas, scope.firstChild);

    const src = wallpaperOf(scope);
    const backdrop = src ? coverCanvas(await loadImage(src), scope.offsetWidth, scope.offsetHeight) : null;
    // 一层可以在 data-glass-scope 里写材质的名字(见 SCOPE_MATERIAL),其余用 MATERIAL
    const material = { ...MATERIAL, ...(SCOPE_MATERIAL[scope.getAttribute('data-glass-scope')] || {}) };
    const glass = new Renderer(canvas, { compositeMode: 'overlay', material, respectReducedTransparency: false });
    if (backdrop) glass.setBackdrop(backdrop, { update: 'static', shouldRender: false });
    glass.setElements(measure(scope), false);
    glass.render({ force: true });
    instances.set(scope, { glass, canvas, base: { ...glass.material } });   // base:建立时的完整材质,tweak(null) 恢复到它
    clipCapsules(scope);
  }

  function clipCapsules(scope) { if (global.GenUISquircle) global.GenUISquircle.clipCapsules(scope); }

  function apply(root) {
    if (!Renderer) throw new Error('GenUIGlass: 先加载 apple-liquid-glass-webgl');
    root = root || document;
    const scopes = [...root.querySelectorAll(SCOPES)];
    if (root.matches && root.matches(SCOPES)) scopes.unshift(root);     // 也可以直接传一层进来,只重建这一层
    return Promise.all(scopes.map(applyScope));
  }

  /* 画面动了之后调用:重新量位置并重画 */
  function refresh() {
    instances.forEach(({ glass }, scope) => { clipCapsules(scope); glass.setElements(measure(scope), false); glass.render({ force: true }); });
  }

  /* 临时改一块屏幕上玻璃的材质并重画(Agent 提示时让玻璃的高光流动,见 agentcue.js)。
   * partial 只写要改的参数(如 lightX、lightY、specular、edgeLine),其余取建立时的材质;传 null 恢复原样。逐帧调用也可以。 */
  function tweak(scope, partial) {
    const inst = instances.get(scope);
    if (!inst) return;
    inst.glass.setMaterial({ ...inst.base, ...(partial || {}) }, false);
    inst.glass.render({ force: true });
  }

  global.GenUIGlass = { use, apply, refresh, tweak, MATERIAL };
})(typeof window !== 'undefined' ? window : globalThis);
