/* 开场视频的画面(第六版,2026-11-18:按用户给的字幕重排演示顺序,共 12 段,见 timeline.synced.json)。HyperFrames 工程只是把它放进页面、按帧调用 renderAt(秒数)。
 *
 *   import { createFilm } from '<genui>/film/film.js';
 *   const film = await createFilm(rootEl, { mirror });   // rootEl:1920×1080 的空元素
 *     mirror:可选,JSON 和手部模型副本所在的网址(HyperFrames 渲染时不带工程外的 JSON、.glb,见 getFile)
 *   await film.renderAt(12.5);                            // 同一个时间永远得到同一帧,顺序随意
 *   theme:'dark' | 'light',用户给的深色、浅色壁纸两套(机身颜色、界面字色跟着变);朋友的手机用另一套
 *
 * 部署要求:<genui>/ 下面是 design/(→ 仓库的 design)、assets/(→ 仓库的 assets)、film/(→ 本目录)、timeline.synced.json;
 * 页面先有 import map,把 'three' 和 'three/addons/' 指向 design/visual/vendor/three/。
 *
 * 内容全部来自唯一来源:镜头时间 timeline.synced.json;文字和数据 screens.json、app-icons.json(经 design/visual/screens.js);
 * 3D 机身 phone3d.js;手 hand3d.js;玻璃 glass.js;Agent 键的光 agentcue.js;状态栏 statusbar.js;样式 tokens.css、device.css、screens.css。
 *
 * 第二版按用户意见:
 *   - 镜头一直在动。界面里哪里变了,镜头就推近到哪里(aim():把屏幕上的某一点放到画面的某个位置,并给出放大倍数);
 *     字幕在左侧时,手机不越过画面左边 830 像素(keepLeft),字幕不会压在手机上。
 *   - 按 Agent 键、拿手机、碰标签、两部手机相碰,都由 3D 的手来做(hand3d.js);点屏幕仍用半透明圆点。
 *   - 开场应用消失放慢,给特写,不加字幕。旧手机和 GenUI 手机同一机身颜色、同一壁纸。
 *
 * 画面的层次(从下到上):CSS 画布背景 → CSS3D 的屏幕(HTML 界面)→ WebGL(机身、手、标签;屏幕的位置挖空,
 * 露出下面的 HTML 界面,所以挡在屏幕前面的手指能盖住屏幕)→ 画布上的字幕、飞出的卡片、细环、字标。
 */
import * as THREE from 'three';
import { CSS3DRenderer, CSS3DObject } from 'three/addons/renderers/CSS3DRenderer.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { SVGLoader } from 'three/addons/loaders/SVGLoader.js';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { createPhone, setupStudio, createShadow, logoShapesFromSVG } from '../design/visual/phone3d.js';
import { loadHand } from '../design/visual/hand3d.js';
import { createTableBeacon } from '../design/visual/props3d.js';

const BASE = new URL('../', import.meta.url).href;
const U = (p) => new URL(p, BASE).href;

const loadCSS = (href) => new Promise((res, rej) => {
  if ([...document.styleSheets].some((s) => s.href === href)) return res();
  const l = Object.assign(document.createElement('link'), { rel: 'stylesheet', href, onload: res, onerror: () => rej(new Error('样式加载失败 ' + href)) });
  document.head.appendChild(l);
});
const loadJS = (src) => new Promise((res, rej) => {
  if ([...document.scripts].some((s) => s.src === src)) return res();
  const s = Object.assign(document.createElement('script'), { src, onload: res, onerror: () => rej(new Error('脚本加载失败 ' + src)) });
  document.head.appendChild(s);
});
// 先读唯一来源;读不到时(HyperFrames 渲染时不带 JSON、.glb)读宿主在渲染前同步的副本
async function getFile(p, mirror, as = 'json') {
  let r = await fetch(U(p)).catch(() => null);
  if (!r || !r.ok) {
    if (!mirror) throw new Error('读不到 ' + p);
    r = await fetch(new URL(p.split('/').pop(), mirror).href);
    if (!r.ok) throw new Error('读不到 ' + p + ',也没有副本');
  }
  return as === 'json' ? r.json() : r.arrayBuffer();
}

const clamp01 = (x) => Math.max(0, Math.min(1, x));
const lerp = (a, b, k) => a + (b - a) * k;
const smooth = (a, b, x) => { const u = clamp01((x - a) / (b - a)); return u * u * (3 - 2 * u); };
const easeOut = (x) => 1 - (1 - clamp01(x)) ** 3;
const backOut = (x) => { x = clamp01(x); const c = 1.4; return 1 + (c + 1) * (x - 1) ** 3 + c * (x - 1) ** 2; };
const inOut = (x) => { x = clamp01(x); return x < 0.5 ? 4 * x * x * x : 1 - (-2 * x + 2) ** 3 / 2; };
const quartOut = (x) => 1 - (1 - clamp01(x)) ** 4;
/* 弹簧:从 from 走到 1(欠阻尼,冲过头一点再回来)。k 秒;hz 快慢;z 阻尼(越小越弹) */
const spring = (k, from = 0, hz = 1.7, z = 0.6) => {
  if (k <= 0) return from;
  const w = 2 * Math.PI * hz, wd = w * Math.sqrt(1 - z * z);
  return 1 - (1 - from) * Math.exp(-z * w * k) * (Math.cos(wd * k) + (z * w / wd) * Math.sin(wd * k));
};
/* 焦点"弹一下":先放大,再轻轻回弹,0.9 秒停下。peak 是最大的放大量(0.05 = 放大 5%) */
const popScale = (k, peak) => (k <= 0 || k >= 0.9 ? 1 : 1 + (peak / 0.51) * Math.exp(-k * 5.5) * Math.sin(k * 2 * Math.PI * 1.8));
const deg = THREE.MathUtils.degToRad;
const PROPS = ['x', 'y', 'z', 's', 'rx', 'ry', 'rz'];

/* 关键帧:[[时间, 姿态], …],两帧之间缓入缓出,第一帧之前、最后一帧之后保持 */
function track(keys, t) {
  if (t <= keys[0][0]) return keys[0][1];
  for (let i = 1; i < keys.length; i++) {
    const [t1, b] = keys[i];
    if (t <= t1) {
      const [t0, a] = keys[i - 1];
      const k = t1 > t0 ? inOut((t - t0) / (t1 - t0)) : 1;
      const o = {};
      for (const p of PROPS) o[p] = lerp(a[p] ?? 0, b[p] ?? 0, k);
      return o;
    }
  }
  return keys[keys.length - 1][1];
}
const pose = (o) => ({ x: 0, y: 0, z: 0, s: 1, rx: 0, ry: 0, rz: 0, ...o });

/* cap:字幕的几种做法(2026-11-19 用户要三版对比,其余画面相同;看过后要第四版,把三版结合起来)
 *   1 不强调:字幕在左侧,淡入、上浮一点(第七版的做法)
 *   2 强调:先在画面正中大字出现、背后虚化,再缩到左侧;关键词雾蓝、底下划一道雾蓝底色(第八版)
 *   3 优雅:逐字柔和浮现(由虚到实、微微上浮),关键词随后由墨色过渡成雾蓝;
 *     手机和字幕左右交替:每段之间镜头先推到正中的特写,再把手机放到另一侧,字幕出现在刚空出来的一边
 *   4 结合(用户选定):第三版的逐字浮现;功能相似的几段不换边,全片只换两次(用户觉得每段都换边晃得晕);
 *     只有"如果AI可以实时生成界面?"一句用第二版的全屏大字、背景虚化,大字也是逐字浮现 */
export async function createFilm(root, { mirror = null, theme = 'light', cap = 3 } = {}) {
  await Promise.all(['design/visual/tokens.css', 'design/visual/device.css', 'design/visual/screens.css', 'film/film.css'].map((p) => loadCSS(U(p))));
  for (const p of ['design/visual/squircle.js', 'design/visual/statusbar.js', 'design/visual/vendor/apple-liquid-glass-webgl-2.6.0.iife.js',
    'design/visual/glass.js', 'design/visual/agentcue.js', 'design/visual/screens.js']) await loadJS(U(p));
  const [TL, D, A, logoSVG, handBuf] = await Promise.all([
    getFile('timeline.synced.json', mirror), getFile('assets/data/screens.json', mirror), getFile('assets/data/app-icons.json', mirror),
    fetch(U('assets/brand/genui-logo.svg')).then((r) => r.text()), getFile('assets/models/hand/right.glb', mirror, 'buffer')]);
  const { GenUIGlass, GenUIAgentCue, GenUIStatus, GenUIScreens, GenUISquircle } = window;
  const SC = GenUIScreens.create({ screens: D, apps: A, iconDir: U('assets/icons/ios/') });

  /* ---------- 时间:全部取自 timeline.synced.json(第六版:按用户给的字幕排的 12 段) ---------- */
  const SH = Object.fromEntries(TL.shots.map((s) => [s.id, s]));
  const km = (id, i) => SH[id].keyMoments[i].at;
  const st = (id) => SH[id].start, en = (id) => SH[id].end;
  const HB = TL.audio.beatInterval / 2;                      // 半拍
  const K = {
    vanish: km('S1', 0), last: km('S1', 1), pop: km('S2', 0), lit: km('S3', 0), back: km('S3', 1),
    tap1: km('S4', 0), type1: km('S5', 0), send1: km('S5', 1), res1: km('S5', 2),
    tap2: km('S6', 0), send2: km('S6', 1), filter: km('S6', 2), cheap: km('S6', 3), hold: km('S7', 0), release: km('S7', 1),
    double: km('S8', 0), point: km('S8', 1), result: km('S8', 2), pick: km('S8', 3),
    dIn: km('S9', 0), touch: km('S9', 1), menu: km('S9', 2), h1: km('S9', 3), h2: km('S9', 4), h3: km('S9', 5),
    cta: km('S10', 0), face: km('S10', 1), paid: km('S10', 2),
    shIn: km('S11', 0), shTouch: km('S11', 1), shFly: km('S11', 2), shSide: km('S11', 3),
    merge: km('S12', 0), word: km('S12', 1), tag: km('S12', 2), fade: km('S12', 3),
  };
  K.type2 = K.tap2 + 0.5;
  const DG = 0.3;                                           // 双击两下的间隔
  K.shrink = K.merge + 5 * HB;
  // Agent 键的光:轻按写新需求、按住说、连按两下看 → 边缘流光;轻按对界面写意见 → 玻璃流光
  const EVENTS = [
    { type: 'tap', at: K.tap1, until: K.send1, mode: 'ask' },
    { type: 'tap', at: K.tap2, until: K.send2, mode: 'revise' },
    { type: 'hold', at: K.hold, until: K.release, mode: 'ask' },
    { type: 'double', at: K.double, gap: DG, until: K.point, mode: 'ask' },
  ];
  // 拇指真正按下去的时间段:单击 0.14 秒;长按整段;双击两下各 0.1 秒,中间隔 0.3 秒
  const PRESSES = [
    [[K.tap1, K.tap1 + 0.14]], [[K.tap2, K.tap2 + 0.14]], [[K.hold, K.release]],
    [[K.double, K.double + 0.1], [K.double + DG, K.double + DG + 0.1]],
  ];
  // 字幕:出现、消失的时间(文字在 screens.json 的 captions,用户给定)。S11 两部手机,字幕在上方
  const V3 = cap === 3, V4 = cap === 4, CHARS = V3 || V4;    // CHARS:逐字浮现(第三、四版)
  // 每段手机在哪一侧(字幕在另一侧)。S9 碰一碰的装置在手机左上方,所以 S9 手机一定在右。
  //   第三版:往前往后依次交替。第四版:按功能分组,开场提问(S1、S2)在右;Agent 键和打字(S3–S6)在左;
  //   其他理解方式和付款(S7–S10)在右。全片只换两次边,都经过正中的特写
  const SIDE = V3 ? { S1: 'R', S2: 'L', S3: 'R', S4: 'L', S5: 'R', S6: 'L', S7: 'R', S8: 'L', S9: 'R', S10: 'L' }
    : V4 ? { S1: 'R', S2: 'R', S3: 'L', S4: 'L', S5: 'L', S6: 'L', S7: 'R', S8: 'R', S9: 'R', S10: 'R' } : {};
  const capSide = (id) => (SIDE[id] === 'L' ? 'r' : 'l');
  const CAPS = V3 ? [
    // 换边时,上一句先走,镜头经过正中的特写,手机到另一侧之后下一句再来
    ['S1', 0.5, K.last + 0.55], ['S2', st('S2') + 0.55, K.pop + 1.2], ['S3', K.lit + 0.6, K.back + 0.15],
    ['S4', st('S4') + 0.3, K.tap1 + 0.75], ['S5', st('S5') + 0.55, en('S5') - 0.55], ['S6', st('S6') + 0.6, en('S6') - 0.55],
    ['S7', st('S7') + 0.55, en('S7') - 0.5], ['S8', st('S8') + 0.6, en('S8') - 0.6], ['S9', st('S9') + 0.55, en('S9') - 0.55],
    ['S10', st('S10') + 0.6, en('S10') - 0.25],
    ['S11', st('S11') + 0.2, en('S11') - 0.25, 'top'],
  ] : V4 ? [
    // 只在两次换边处让上一句早走、下一句晚来;S2 用全屏大字引入(lead:停到界面弹出前 0.75 秒,再用 0.5 秒缩到左侧)。
    // 第十二版(用户:画面同时只有一个焦点):每句都在这一段的演示开始前落定、读完(timeline 里每段的第一个动作排在字幕之后)
    ['S1', 0.4, K.last + 0.95], ['S2', st('S2') + 0.2, K.pop + 1.2, null, { hold: K.pop - 0.75 - (st('S2') + 0.2), move: 0.5 }],
    ['S3', K.lit + 0.6, K.back + 0.6], ['S4', st('S4') + 0.2, en('S4') - 0.2], ['S5', st('S5') + 0.12, en('S5') - 0.25], ['S6', st('S6') + 0.12, en('S6') - 0.8],
    ['S7', st('S7') + 0.3, en('S7') - 0.25], ...['S8', 'S9', 'S10'].map((id) => [id, st(id) + 0.12, en(id) - 0.25]),
    ['S11', st('S11') + 0.2, en('S11') - 0.25, 'top'],
  ] : [
    ['S1', 0.5, K.last + 0.95], ['S2', st('S2') + 0.2, K.pop + 1.5], ['S3', K.lit + 0.25, K.back + 0.6],
    ['S4', K.tap1 - 0.6, en('S4') - 0.2],
    ...['S5', 'S6', 'S7', 'S8', 'S9', 'S10'].map((id) => [id, st(id) + 0.12, en(id) - 0.25]),
    ['S11', st('S11') + 0.2, en('S11') - 0.25, 'top'],
  ];

  /* ---------- 画布:CSS3D 画屏幕,WebGL 画机身和手(盖在上面,屏幕处挖空) ---------- */
  root.classList.add('film', 'cap' + cap);
  root.innerHTML = '';
  const W = 1920, H = 1080;
  const css = new CSS3DRenderer();
  css.setSize(W, H);
  css.domElement.classList.add('css3d');
  root.appendChild(css.domElement);
  const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true, preserveDrawingBuffer: true });
  renderer.setPixelRatio(2);                                  // 按两倍分辨率画再缩小:手和机身的边缘没有锯齿、不闪
  renderer.setSize(W, H);
  renderer.setClearColor(0x000000, 0);
  root.appendChild(renderer.domElement);
  const scene = new THREE.Scene();
  const FOV = 16;
  const camera = new THREE.PerspectiveCamera(FOV, W / H, 1200, 9000);
  const CAMZ = (H / 2) / Math.tan(deg(FOV / 2));             // z = 0 处 1 单位 = 1 像素
  camera.position.set(0, 0, CAMZ);
  setupStudio(THREE, renderer, scene, RoomEnvironment);
  const logo = logoShapesFromSVG(THREE, SVGLoader, logoSVG);

  // 屏幕位置的"洞":不透明、写入透明色,下面的 HTML 屏幕露出来;比它近的手指照常画在上面
  const holeMat = new THREE.MeshBasicMaterial({ color: 0x000000, blending: THREE.NoBlending, transparent: false, toneMapped: false });
  holeMat.opacity = 0;
  function makePhone(variant, screenClass, finish) {
    const p = createPhone(THREE, { variant, logo: variant === 'genui' ? logo : null, finish });
    const wrap = document.createElement('div');                // CSS3D 挂的是外层,glass.apply(wrap) 才能找到里面的 .screen
    wrap.style.cssText = 'width:402px;height:874px;backface-visibility:hidden;';
    wrap.innerHTML = `<div class="screen${screenClass ? ' ' + screenClass : ''}" data-sq><div class="lay"></div></div>`;
    p.wrap = wrap;
    p.screen = wrap.firstChild;
    p.lay = p.screen.firstChild;
    p.screenAnchor.add(new CSS3DObject(wrap));
    p.screenOff.material = holeMat;
    p.shadow = createShadow(THREE);
    scene.add(p.group, p.shadow);
    p.layerKey = null;
    return p;
  }
  const other = theme === 'light' ? 'dark' : 'light';
  const cls = (th) => (th === 'light' ? 'light' : '');
  const oldP = makePhone('old', ('old ' + cls(theme)).trim(), theme);
  const ours = makePhone('genui', cls(theme), theme);
  const friend = makePhone('genui', cls(other), other);

  // 手:我们的右手(S3 末到 S10)、我们的左手(S11,拇指在左侧)、朋友的右手(S11)
  const hands = {
    right: await loadHand(THREE, GLTFLoader, handBuf),
    left: await loadHand(THREE, GLTFLoader, handBuf),
    friend: await loadHand(THREE, GLTFLoader, handBuf),
  };
  hands.right.holdPhone(ours);
  hands.left.holdPhone(ours, { mirror: true });
  hands.friend.holdPhone(friend);

  // S9 餐桌上的碰一碰装置(props3d.js):斜放,顶面大半朝向镜头;和手机同一比例
  const beacon = createTableBeacon(THREE, { name: D.menu.tagText, hint: D.menu.tagHint, agent: getComputedStyle(document.documentElement).getPropertyValue('--agent').trim() || '#95aec5' });
  const BEACON_TILT = 66, BEACON_S = 0.74, BEACON_AT = [940, 330];   // 玻璃面大半朝向镜头,看得到光环和店名
  beacon.group.rotation.x = deg(BEACON_TILT);
  beacon.group.scale.setScalar(BEACON_S);
  scene.add(beacon.group);

  // 屏幕里的触摸圆点、雾蓝细环(只在我们的手机上)
  ours.screen.insertAdjacentHTML('beforeend', '<div class="kbov" data-glass-scope="kb"></div><div class="touch"><i></i></div><div class="burst"></div>');
  const kbov = ours.screen.querySelector('.kbov');
  const touchEl = ours.screen.querySelector('.touch'), touchRing = touchEl.firstChild, burstEl = ours.screen.querySelector('.burst');

  // 画布上的东西
  // 第二版:字幕下面一层白色的虚化蒙版,字幕大字居中时盖住画面,让人先读字
  root.insertAdjacentHTML('beforeend', '<div class="veil"></div>');
  const veilEl = root.querySelector('.veil');
  const escH = (x) => x.replace(/[&<>]/g, (ch) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' }[ch]));
  // 第三版逐字出现:每个字一个 <span class="ch">,关键词的字再加 kw
  const charSpans = (text, kw = false) => [...text].map((c) => `<span class="ch${kw ? ' kw' : ''}">${escH(c)}</span>`).join('');
  const capEls = CAPS.map(([id, a, b, pos, lead]) => {
    const el = document.createElement('div');
    el.className = 'cap' + (pos === 'top' ? ' top' : CHARS ? ' ' + capSide(id) : '');
    // '|' 是换行的位置,'[ ]' 是要强调的词(第一版不强调,第二版雾蓝 + 底色,第三版雾蓝)
    const lines = D.captions[id].split('|');
    el.innerHTML = CHARS
      ? lines.map((line) => line.split(/(\[.+?\])/).map((seg) => (/^\[.+\]$/.test(seg) ? charSpans(seg.slice(1, -1), true) : charSpans(seg))).join('')).join('<br>')
      : lines.map((line) => escH(line).replace(/\[(.+?)\]/g, '<em>$1</em>')).join('<br>');
    root.appendChild(el);
    return { el, a, b, lead, top: pos === 'top', chs: [...el.querySelectorAll('.ch')], kws: [...el.querySelectorAll('.ch.kw')] };
  });
  const S = D.share;
  root.insertAdjacentHTML('beforeend', `<div class="flycard" data-sq><div class="t">${S.toolName}</div><div class="d">${S.trip}</div></div><div class="sburst"></div>`
    + `<div class="word">${logoSVG}</div><div class="tagline">${D.captions.S8_tagline}</div><div class="fade"></div>`);
  const flyEl = root.querySelector('.flycard'), sburst = root.querySelector('.sburst');
  const wordEl = root.querySelector('.word'), wordGroup = wordEl.querySelector('g'), taglineEl = root.querySelector('.tagline'), fadeEl = root.querySelector('.fade');
  if (CHARS) { taglineEl.innerHTML = charSpans(D.captions.S8_tagline); }
  const tagChs = [...taglineEl.querySelectorAll('.ch')];

  /* ---------- 每台手机在每个时刻显示哪个界面:[开始时间, 名字, 生成界面, 进场方式] ---------- */
  const B = D.booking, M = D.menu;
  const VIDEO = U(D.look.video), FINDER_T0 = K.double + DG + 0.15;   // 取景画面:用户给的视频(S8 我见你所见)
  const OURS = [
    [-1, 'home', () => SC.home(), 'rise'],
    [K.res1, 'flight', () => SC.booking('flight'), 'rise'],
    [K.filter, 'pm', () => SC.booking('afternoon'), 'filter'],   // 2026-12-19:写"只看下午三点到四点起飞的",顶部多出条件,列表换成这个时段的三班
    [st('S7') + 0.05, 'home2', () => SC.home(), 'fade'],
    [K.hold, 'say', () => SC.home({ say: true, typed: 1 }), 'say'],
    [st('S8') + 0.05, 'home3', () => SC.home(), 'fade'],
    [FINDER_T0, 'finder', () => SC.look('finder', { video: VIDEO }), 'fade'],
    [K.result, 'result', () => SC.look('result', { video: VIDEO }), 'rise'],
    [K.pick + 0.3, 'resultLive', () => SC.look('result', { live: D.look.liveAfter, video: VIDEO }), 'pill'],
    [st('S9') + 0.2, 'home4', () => SC.home(), 'fade'],
    [K.menu, 'menu', () => SC.menu(), 'rise'],
    [K.cta + 0.15, 'mconfirm', () => SC.menu() + SC.confirm({ data: M.confirm }), 'sheet'],
    [K.face, 'mconfirmOk', () => SC.menu() + SC.confirm({ ok: true, data: M.confirm }), null],
    [K.paid, 'menuLive', () => SC.menu({ live: M.liveAfter }), 'pill'],
    [K.shIn, 'shareMine', () => SC.share('mine'), 'rise'],
    [K.merge + 0.3, 'home5', () => SC.home(), 'fade'],
  ];
  const FRIEND_L = [[-1, 'friendHome', () => SC.friendHome(), null], [K.shFly + 0.45, 'shareFriend', () => SC.share('friend'), 'rise']];
  const layerAt = (list, t) => { let cur = list[0]; for (const L of list) if (t >= L[0]) cur = L; return cur; };
  // 键盘上逐字打出:[打字开始, 打完(发送前), 文字]
  // 键盘是屏幕上单独的一层(.kbov),弹出、打字、收起都不重建下面的界面:[弹出, 打字开始, 打完, 发送, 文字]
  const KBS = [[K.tap1 + 0.1, K.type1, K.send1 - 0.35, K.send1, B.spoken], [K.tap2 + 0.1, K.type2, K.send2 - 0.35, K.send2, B.typed]];
  let kbShown = null;
  // 焦点(2026-11-19 用户意见):S2 是全部组件一起出现;之后每段只强调一个组件,让它弹一下,观众知道该看哪里。
  // S4 的键盘、S6 新加的条件在各自的进场动画里弹;其余在这里:[手机, 界面名, 选择器, 时间, 放大量]
  const POPS = [
    [ours, ['flight'], '.list', V3 ? K.res1 + 1.65 : V4 ? K.res1 + 0.85 : K.res1 + 1.95, 0.05],     // S5 生成的航班列表(镜头推到时;第四版升起后马上弹)
    [ours, ['pm'], '.list .rowi:nth-child(2)', K.cheap, 0.07],               // S6 下午这三班里最便宜的一班
    [ours, ['say'], '.spoken', K.release, 0.09],                               // S7 说完的那句话
    [ours, ['result', 'resultLive'], '.list .rowi', K.pick, 0.07],            // S8 点中的那一行
    [ours, ['menu'], '.menu-list .rowi:nth-child(1) .mnote-w', K.h1, 0.14],   // S9 猜你喜欢
    [ours, ['menu'], '.menu-list .rowi:nth-child(2) .mnote-w', K.h2, 0.12],   // 没上次的水煮牛肉辣,放心试
    [ours, ['menu'], '.menu-list .rowi.avoid .mnote-w', K.h3, 0.12],          // 偏甜,建议避雷
    [ours, ['mconfirmOk'], '.face', K.face, 0.18],                            // S10 面容通过
    [friend, ['shareFriend'], '.list', K.shSide + 0.6, 0.05],                 // S11 朋友手机上的新排版
  ];
  let popped = [];

  /* ---------- 预先量好屏幕上要推近的位置(屏幕坐标,402×874) ---------- */
  const probe = document.createElement('div');
  probe.style.cssText = 'position:absolute;left:-4000px;top:0;';
  probe.innerHTML = `<div class="screen${cls(theme) ? ' ' + cls(theme) : ''}" data-sq><div class="lay"></div></div>`;
  root.appendChild(probe);
  const probeLay = probe.querySelector('.lay');
  const probeScreen = probe.firstChild;
  await document.fonts.load('600 120px "GenUI Inter"');
  await document.fonts.ready;
  function measure(html, sel, fx = 0.5, fy = 0.5) {
    probeLay.innerHTML = html;
    GenUIStatus.fill(probeLay);
    const el = probeLay.querySelector(sel), r = el.getBoundingClientRect(), s = probeScreen.getBoundingClientRect();
    return [r.left - s.left + r.width * fx, r.top - s.top + r.height * fy];
  }
  const KBH = SC.home() + `<div class="kbov">${SC.keyboard({ text: B.spoken, typed: 3 })}</div>`;
  const P = {
    kbin: measure(KBH, '.kbin'), goKey: measure(KBH, '.kbin .go'),
    fchip: measure(SC.booking('afternoon'), '.chips .chip[data-agent]'), cheap: measure(SC.booking('afternoon'), '.list .rowi:nth-child(2)'),
    speech: measure(SC.home({ say: true, typed: 3 }), '.spoken', 0.5, 1.2),
    list: measure(SC.booking('flight'), '.list'),
    vf: measure(SC.look('finder'), '.vf', D.look.pointer.x, D.look.pointer.y),
    row1: measure(SC.look('result'), '.list .rowi'),
    liveL: measure(SC.look('result', { live: D.look.liveAfter }), '.live'),
    menuFeat: measure(SC.menu(), '.menu-list .rowi:nth-child(1) .mnote'),
    menuList: measure(SC.menu(), '.menu-list'), menuCta: measure(SC.menu(), '.cta'),
    spice: measure(SC.menu(), '.menu-list .rowi:nth-child(2) .mnote'), avoid: measure(SC.menu(), '.menu-list .rowi.avoid .mnote'),
    mface: measure(SC.menu() + SC.confirm({ data: M.confirm }), '.face'),
    liveM: measure(SC.menu({ live: M.liveAfter }), '.live'),
    shareF: measure(SC.share('friend'), '.list'),
    donut: measure(SC.share('mine'), '.donut'),
  };
  const TOUCHES = [
    { at: K.send1, xy: P.goKey }, { at: K.send2, xy: P.goKey },
    { at: K.point, xy: P.vf }, { at: K.pick, xy: P.row1 }, { at: K.cta, xy: P.menuCta },
  ];
  const BURSTS = [
    { at: K.send1, xy: P.kbin, size: 22 }, { at: K.send2, xy: P.kbin, size: 22 },
    { at: K.release, xy: [201, 806], size: 26 }, { at: K.point, xy: P.vf, size: 7 },
  ];
  // 旧手机:格子从四周向中间逐个消失,最后正中一个
  probeLay.innerHTML = SC.oldHome();
  probeScreen.classList.add('old');
  const vanishCenter = [201, 437];
  const vanishIds = [...new Set([...probeLay.querySelectorAll('[data-vanish]')].map((e) => e.dataset.vanish))];
  const dist = Object.fromEntries(vanishIds.map((id) => {
    const r = probeLay.querySelector(`[data-vanish="${id}"]`).getBoundingClientRect(), s = probeScreen.getBoundingClientRect();
    return [id, Math.hypot(r.left - s.left + r.width / 2 - vanishCenter[0], r.top - s.top + r.height / 2 - vanishCenter[1])];
  }));
  const order = [...vanishIds].sort((a, b) => dist[b] - dist[a]);
  const VANISH = 0.75;                                        // 每个格子消失用 0.75 秒
  const vanishAt = Object.fromEntries(order.map((id, k) => [id, k === order.length - 1
    ? K.last - VANISH : K.vanish + (k / (order.length - 2)) * (K.last - 0.75 - VANISH - K.vanish)]));
  probe.remove();

  /* ---------- 镜头:把手机上的某一点放到画面的某个位置 ----------
   * L = 手机坐标里的点(x 向右、y 向上、z 朝屏幕外,机身 428×900×46);aim() 用屏幕坐标(左上为原点,402×874)。
   * keepLeft:手机最左边不越过这个横坐标(左侧有字幕时用 830);越过就把手机往右挪,挪到目标点超出 1700 时缩小一点。
   * keepRight:同理,手机最右边不越过这个横坐标(第三版字幕在右侧时用 1050,看拇指时 960)。 */
  const proj = (v) => [960 + (v.x * CAMZ) / (CAMZ - v.z), 540 - (v.y * CAMZ) / (CAMZ - v.z)];
  const OUTLINE = [[-214, 450, 23], [-214, 0, 23], [-214, -450, 23], [214, 450, 23], [214, -450, 23], [-214, 450, -23], [-214, -450, -23], [214, 450, -23]];
  function poseMatrix(o) {
    return new THREE.Matrix4().compose(new THREE.Vector3(o.x, o.y, o.z), new THREE.Quaternion().setFromEuler(new THREE.Euler(deg(o.rx), deg(o.ry), deg(o.rz))), new THREE.Vector3(o.s, o.s, o.s));
  }
  function aimL(L, o) {
    let p = pose(o);
    const at = o.at || [1250, 540], keep = o.keepLeft || 0, keepR = o.keepRight || 0;
    let tx = at[0];
    for (let i = 0; i < 14; i++) {
      const v = new THREE.Vector3(...L).multiplyScalar(p.s).applyEuler(new THREE.Euler(deg(p.rx), deg(p.ry), deg(p.rz)));
      p = { ...p, x: tx - 960 - v.x, y: 540 - at[1] - v.y, z: -v.z };
      if (!keep && !keepR) break;
      const Mx = poseMatrix(p);
      const xs = OUTLINE.map((c) => proj(new THREE.Vector3(...c).applyMatrix4(Mx))[0]);
      if (keep) {
        const minX = Math.min(...xs);
        if (minX >= keep - 1) break;
        tx += keep - minX;
        if (tx > 1700) { tx = at[0]; p.s *= 0.93; }
      } else {
        const maxX = Math.max(...xs);
        if (maxX <= keepR + 1) break;
        tx -= maxX - keepR;
        if (tx < 220) { tx = at[0]; p.s *= 0.93; }
      }
    }
    return p;
  }
  const aim = ([lx, ly], o) => aimL([lx - 201, 437 - ly, 23.4], o);
  const KEYPT = [216, 144, 0];                                 // Agent 键(机身右侧)
  const CAP = { keepLeft: 830 };                               // 左侧有字幕
  /* 几种取景。side:手机在画面右侧 'R'(字幕在左,第一、二版一直这样)、左侧 'L'(第三版,字幕在右)、正中 'C'(换边时经过的特写)。
   * 左侧是右侧的镜像:画面上的位置左右对调,转向(ry)反过来;只有看拇指和 Agent 键的两种(THUMB、KEYCU)不反转,
   * 键在机身右侧,要转过来才看得见。 */
  function views(side) {
    const Lf = side === 'L', Cn = side === 'C';
    const X = (x) => (Cn ? 960 : Lf ? 1920 - x : x);
    const keep = Cn ? {} : Lf ? { keepRight: 1050 } : CAP;
    const fl = (ry) => (Cn ? ry * 0.5 : Lf ? -ry : ry);
    const opt = (base, o, flip = true) => {
      const m = { ...base, ...o };
      return { ...m, ry: flip ? fl(m.ry) : m.ry, at: [X(m.at[0]), m.at[1]], ...keep };
    };
    const ZOOM = (pt, s, o = {}) => aim(pt, opt({ s, rx: 2, ry: -10, at: [1280, 540] }, o));
    return {
      FULL: (o = {}) => aim([201, 437], opt({ s: 1.06, rx: 3, ry: -14, at: [1265, 540] }, o)),
      // 拇指和按键,看得到屏幕右半边。手机在左侧时拇指在手机右边,伸向字幕那一侧,所以手机再往左让出 90
      THUMB: (o = {}) => aim([300, 300], { ...opt({ s: 1.55, rx: 4, ry: Lf ? -24 : -32, at: [1260, 500] }, o, false), ...(Lf ? { keepRight: 960 } : {}) }),
      ZOOM,
      KEYCU: (s, o = {}) => aimL(KEYPT, opt({ s, rx: 8, ry: -78, at: [1300, 545] }, o, false)),
      TYPEV: (s, o = {}) => ZOOM(P.kbin, s, { ry: -12, at: [1270, 470], ...o }),          // 输入栏 + 键盘
    };
  }
  const { FULL, THUMB, ZOOM, KEYCU, TYPEV } = views('R');

  // S9:碰一碰装置的位置(世界坐标)和顶面中心在画面上的位置
  const beaconPos = (k) => new THREE.Vector3(BEACON_AT[0] - 960, 540 - BEACON_AT[1] + 700 * (1 - k), 0);   // 从上方滑入
  const beaconTopCanvas = proj(beaconPos(1).add(beacon.top.clone().multiplyScalar(BEACON_S).applyEuler(new THREE.Euler(deg(BEACON_TILT), 0, 0))));
  // 碰一碰(第七版):装置立在手机左上方,正面大半朝向镜头;手机向左倾,左上角碰到装置的右侧面。
  // 手(右下方)、拇指(右侧边)都在另一边,画面里看得清碰的那一下,也不会穿进装置
  const BEACON_HALF = 150 * BEACON_S;                          // 装置半宽(画面上)
  const BEACON_HIT = [BEACON_AT[0] + BEACON_HALF + 4, BEACON_AT[1] + 12];   // 碰到的那一点(装置右侧面)
  const TOUCHP = aimL([-206, 446, 0], { s: 0.74, rx: 6, ry: -8, rz: 20, at: BEACON_HIT });

  const L11 = aim([201, 437], { s: 0.72, rx: 3, ry: 14, at: [640, 650] });
  // S12(2026-11-19 用户:字标和一句话单独出现,不带手机):两部手机在画面正中合成一部,停一拍,向上离开画面
  const C12M = aim([201, 437], { s: 0.6, rx: 3, ry: -4, at: [960, 540] });
  const UP = (o, k = 1) => ({ ...o, y: o.y + 1150 * k, s: o.s * (1 - 0.1 * k), rx: o.rx - 10 * k });
  const R = views('R'), Lv = views('L'), Cv = views('C');
  // 第四版的取景:WF 整台手机在画面里(左侧时转向仍朝左,看得到右侧的拇指和 Agent 键,手机让出 940 以右给字幕和拇指);
  // NUDGE 朝界面上的某处偏过去三成;KEYV 转过来露出 Agent 键;STEPS 把"在某时刻、用多长时间、移到哪"连成关键帧,中间停住
  const wfOpt = (side, s, o) => ({ s, rx: 3, ry: side === 'L' ? -16 : -14, at: [side === 'L' ? 655 : 1265, 540], ...(side === 'L' ? { keepRight: 940 } : CAP), ...o });
  const WF = (side, s, o = {}) => aim([201, 437], wfOpt(side, s, o));
  const NUDGE = (side, pt, s, o = {}) => aim([201 + 0.3 * (pt[0] - 201), 437 + 0.3 * (pt[1] - 437)], wfOpt(side, s, o));
  const KEYV = (s) => aimL(KEYPT, { s, rx: 6, ry: -56, at: [780, 520], keepRight: 1050 });
  function STEPS(first, ...moves) {
    const out = [first];
    let cur = first[1];
    for (const [t, p, d = 0.7] of moves) { out.push([t, cur], [t + d, p]); cur = p; }
    return out;
  }
  // S9 碰一碰、S9 之后两段:三版相同,只是第三版前后的取景在另一侧
  const S9 = (from) => [
    [from, aim([201, 437], { s: 0.74, rx: 4, ry: -12, at: [1290, 540], ...CAP })], [K.touch - 0.55, aim([201, 437], { s: 0.74, rx: 5, ry: -12, rz: 6, at: [1270, 520], ...CAP })],
    [K.touch, TOUCHP], [K.touch + 0.25, TOUCHP],
    [K.menu + 0.5, ZOOM(P.menuFeat, 1.3, { ry: -12, at: [1250, 560] })],
    [K.h1, ZOOM(P.menuFeat, 1.6, { ry: -8, at: [1250, 540] })], [K.h2 - 0.3, ZOOM(P.menuFeat, 1.6, { ry: -8, at: [1250, 540] })],
    [K.h2, ZOOM(P.spice, 1.6, { ry: -8, at: [1250, 540] })], [K.h3 - 0.3, ZOOM(P.spice, 1.6, { ry: -8, at: [1250, 540] })],
    [K.h3, ZOOM(P.avoid, 1.6, { ry: -8, at: [1250, 540] })], [K.h3 + 0.5, ZOOM(P.menuList, 1.4, { ry: -12, at: [1250, 560] })],
  ];
  const S10 = (V) => [
    [K.cta - 0.2, V.FULL()], [K.face - 0.5, V.FULL({ ry: -12 })], [K.face - 0.1, V.ZOOM(P.mface, 2.2)], [K.paid - 0.05, V.ZOOM(P.mface, 2.3)],
    [K.paid + 0.4, V.ZOOM(P.liveM, 2.3, { at: [1300, 420] })], [st('S11') - 0.1, V.ZOOM(P.liveM, 2.35, { at: [1300, 420] })],
  ];
  const TAIL = [
    // S11 分享(字幕在上方):我们的手机在左
    [K.shIn + 0.6, L11], [K.shTouch - 0.55, { ...L11, x: L11.x + 10 }],
    [K.shTouch, aimL([206, 452, 0], { s: 0.72, rx: 8, ry: 10, rz: -15, at: [954, 380] })], [K.shTouch + 0.3, aimL([206, 452, 0], { s: 0.72, rx: 8, ry: 10, rz: -15, at: [954, 380] })],
    [K.shFly + 0.3, L11], [K.shSide + 0.15, L11],
    [K.shSide + 0.7, aim([201, 437], { s: 0.72, rx: 3, ry: 24, at: [-520, 650] })], [en('S11') - 0.9, aim([201, 437], { s: 0.72, rx: 3, ry: 24, at: [-520, 650] })],
    // S12 合成一部,停一拍,向上离开;字标随后在画面正中出现
    [K.word - 0.55, C12M], [K.word - 0.3, { ...C12M, ry: -2 }], [K.word + 0.35, UP({ ...C12M, ry: -2 })],
  ];
  const MAIN = V3 ? [
    // S1 应用消失(手机在右,字幕在左),推近空了的屏幕
    [0, aim([201, 450], { s: 1.15, rx: 4, ry: -12, at: [1250, 545], ...CAP })], [0.6, aim([201, 450], { s: 1.3, rx: 2, ry: -6, at: [1260, 540], ...CAP })],
    [K.last + 0.05, aim([201, 440], { s: 1.75, rx: 0, ry: 4, at: [1270, 525], ...CAP })], [K.last + 0.6, aim([201, 440], { s: 1.8, rx: 0, ry: 3, at: [1275, 525], ...CAP })],
    // → 正中的特写 → S2 手机到左侧(字幕在右),空屏上弹出界面
    [st('S2'), aim([201, 440], { s: 1.85, rx: 0, ry: 0, at: [960, 530] })],
    [st('S2') + 0.85, Lv.FULL({ s: 1.02, ry: -10 })], [K.pop - 0.2, Lv.FULL({ s: 1.02, ry: -12 })], [K.pop + 0.6, Lv.FULL({ s: 1.12, ry: -14 })], [st('S3') - 0.45, Lv.FULL({ s: 1.12, ry: -16 })],
    // S3 Agent 键:正中的特写 → 移到右侧(字幕在左)
    [K.lit, Cv.KEYCU(2.6, { at: [1010, 545] })], [K.lit + 0.75, R.KEYCU(2.7)], [K.back - 0.2, R.KEYCU(2.9, { ry: -70, at: [1300, 560] })], [K.back + 0.15, R.KEYCU(2.9, { ry: -68, at: [1300, 560] })],
    // → 正中看拇指 → S4 手机到左侧:轻点,键盘升起
    [st('S4') - 0.1, Cv.THUMB()], [st('S4') + 0.45, Lv.THUMB()], [K.tap1 + 0.15, Lv.THUMB({ s: 1.6 })], [K.tap1 + 0.75, Lv.TYPEV(1.5)],
    // → 正中看键盘 → S5 手机到右侧:你想要什么
    [st('S5'), Cv.TYPEV(1.7)], [st('S5') + 0.6, R.TYPEV(1.9)], [K.send1, R.TYPEV(1.95)],
    [K.res1 + 0.45, R.FULL()], [K.res1 + 1.1, R.FULL({ ry: -11 })], [K.res1 + 1.6, R.ZOOM(P.list, 1.55, { ry: -12 })], [en('S5') - 0.5, R.ZOOM(P.list, 1.6, { ry: -12 })],
    // → 正中看列表 → S6 手机到左侧:你想改什么
    [st('S6'), Cv.ZOOM(P.list, 1.7)], [st('S6') + 0.6, Lv.THUMB({ s: 1.55 })], [K.tap2 + 0.2, Lv.THUMB({ s: 1.6 })], [K.tap2 + 0.8, Lv.TYPEV(1.9)], [K.send2, Lv.TYPEV(1.95)],
    [K.filter, Lv.ZOOM(P.fchip, 1.6, { ry: -12 })], [K.cheap - 0.2, Lv.ZOOM(P.list, 1.6, { ry: -11 })],
    [K.cheap + 0.45, Lv.ZOOM(P.cheap, 2.05, { ry: -10 })], [en('S6') - 0.5, Lv.ZOOM(P.cheap, 2.1, { ry: -10 })],
    // → 正中看提示 → S7 手机到右侧:直接说
    [st('S7'), Cv.ZOOM(P.cheap, 2.2, { at: [1270, 600] })], [st('S7') + 0.6, R.THUMB()], [K.hold + 0.75, R.THUMB({ s: 1.62 })],
    [K.hold + 1.35, R.ZOOM(P.speech, 2.0, { ry: -18, at: [1270, 600] })], [K.release, R.ZOOM(P.speech, 2.05, { ry: -16, at: [1270, 600] })],
    // → 正中看说的话 → S8 手机到左侧:我见你所见
    [st('S8'), Cv.ZOOM(P.speech, 2.1, { at: [1270, 560] })], [st('S8') + 0.6, Lv.FULL()],
    [K.double - 0.15, Lv.THUMB({ s: 1.5 })], [K.double + DG + 0.25, Lv.THUMB({ s: 1.55 })],
    [K.point - 0.55, Lv.FULL({ ry: -8 })], [K.point - 0.1, Lv.ZOOM(P.vf, 1.9, { ry: -6 })], [K.result + 0.05, Lv.ZOOM(P.vf, 1.95, { ry: -6 })],
    [K.result + 0.6, Lv.FULL()], [K.pick - 0.5, Lv.FULL({ ry: -11 })], [K.pick - 0.1, Lv.ZOOM(P.row1, 2.0)], [K.pick + 0.3, Lv.ZOOM(P.row1, 2.05)],
    [K.pick + 0.7, Lv.ZOOM(P.liveL, 2.3, { at: [1300, 420] })], [en('S8') - 0.6, Lv.ZOOM(P.liveL, 2.35, { at: [1300, 420] })],
    // → 正中看顶部胶囊 → S9 手机到右侧:碰一碰
    [st('S9') - 0.05, Cv.ZOOM(P.liveL, 2.4, { at: [1300, 400] })], ...S9(K.dIn + 0.85), [en('S9') - 0.5, R.ZOOM(P.menuList, 1.45, { ry: -12, at: [1250, 560] })],
    // → 正中看菜单 → S10 手机到左侧:付款
    [st('S10'), Cv.ZOOM(P.menuList, 1.55, { at: [1250, 560] })], ...S10(Lv),
    ...TAIL,
  ] : V4 ? [
    /* 第四版的镜头(第五支起,用户:推拉太多看着晕;一步到位,不要来回推拉;每次只推近一点点,配合组件自己的动效):
     * 每组里整台手机都在画面里,界面哪里变了,就在它动的同时朝那里推近一点点(放大 2%–4%、偏过去三成),推过去就停住,
     * 一组之内只往里推、不往外拉;换组时一步移到另一侧。只有 S9 碰装置、S11 两部手机是动作本身要退远 */
    ...STEPS([0, WF('R', 1.08, { ry: -10 })],
      [K.vanish, WF('R', 1.14, { ry: -8 }), K.last + 0.3 - K.vanish],          // S1 应用消失时慢慢推近一点
      [K.pop, WF('R', 1.2, { ry: -14 }), 0.8],                                  // S2 界面弹出
      [st('S3') - 0.7, KEYV(1.25), K.lit + 1.05 - st('S3')],                   // 第一次换边:一步移到左侧,同时转过来露出 Agent 键
      [K.back - 0.5, WF('L', 1.1), 0.9],                                      // 转回正面(手随后才伸进来):Agent 键和打字(S3–S6)手机在左
      [K.tap1 + 0.1, NUDGE('L', P.kbin, 1.14)],                               // S4 键盘升起
      [K.res1, NUDGE('L', P.list, 1.17), 0.8],                                // S5 生成的列表
      [K.tap2 + 0.1, NUDGE('L', P.kbin, 1.19)],                               // S6 键盘再升起
      [K.filter, NUDGE('L', P.fchip, 1.21)],                                  // 新加的条件"15–16 点起飞"
      [K.cheap, NUDGE('L', P.cheap, 1.24)],                                   // 下午这三班里最便宜的一班
      [en('S6') - 0.65, WF('R', 1.1), st('S7') + 0.5 - (en('S6') - 0.65)],    // 第二次换边:一步移到右侧(说、看、碰、付款)
      [K.hold + 0.2, NUDGE('R', P.speech, 1.14)],                             // S7 说的话出现
      [FINDER_T0, NUDGE('R', P.vf, 1.18)],                                    // S8 取景画面
      [K.result, NUDGE('R', P.row1, 1.2)],                                    // 维修结果
      [st('S9') - 0.1, aim([201, 437], { s: 0.78, rx: 4, ry: -12, at: [1290, 540], ...CAP }), 1.0],   // S9 拿手机去碰装置
      [K.touch - 0.6, TOUCHP, 0.6], [K.menu, WF('R', 1.1), 0.8],              // 碰上,碰完一步回来看菜单
      [K.h1, NUDGE('R', P.menuFeat, 1.16)],                                   // 2026-12-19 三条为你写的提示依次推近(只往里推):猜你喜欢
      [K.h2, NUDGE('R', P.spice, 1.24)],                                      // 没上次的水煮牛肉辣,放心试
      [K.h3, NUDGE('R', P.avoid, 1.32)],                                      // 偏甜,建议避雷
      [K.cta + 0.1, NUDGE('R', P.mface, 1.32)]),                              // S10 付款界面升起
    [st('S11') - 0.1, NUDGE('R', P.mface, 1.32)],                              // 停住,S11 再退远看两部手机
    ...TAIL,
  ] : [
    // S1 应用消失(字幕在左)→ S2 空屏上弹出界面
    [0, aim([201, 450], { s: 1.15, rx: 4, ry: -12, at: [1250, 545], ...CAP })], [0.6, aim([201, 450], { s: 1.3, rx: 2, ry: -6, at: [1260, 540], ...CAP })],
    [K.last + 0.05, aim([201, 440], { s: 1.75, rx: 0, ry: 4, at: [1270, 525], ...CAP })], [st('S2'), FULL({ s: 1.02, ry: -10 })],
    [K.pop - 0.2, FULL({ s: 1.02, ry: -12 })], [K.pop + 0.6, FULL({ s: 1.12, ry: -14 })], [st('S3') - 0.45, FULL({ s: 1.12, ry: -16 })],
    // S3 Agent 键
    [K.lit, KEYCU(2.6)], [K.back - 0.2, KEYCU(2.9, { ry: -70, at: [1300, 560] })], [st('S4') - 0.1, THUMB()],
    // S4 轻点 → 键盘;S5 你想要什么
    [K.tap1 + 0.15, THUMB({ s: 1.6 })], [st('S5') - 0.25, TYPEV(1.45)], [st('S5') + 0.45, TYPEV(1.9)], [K.send1, TYPEV(1.95)],
    [K.res1 + 0.5, FULL()], [K.res1 + 1.3, FULL({ ry: -11 })], [K.res1 + 1.9, ZOOM(P.list, 1.55, { ry: -12 })], [st('S6') - 0.5, ZOOM(P.list, 1.6, { ry: -12 })],
    // S6 你想改什么
    [st('S6') + 0.1, THUMB({ s: 1.55 })], [K.tap2 + 0.2, THUMB({ s: 1.6 })], [K.tap2 + 0.8, TYPEV(1.9)], [K.send2, TYPEV(1.95)],
    [K.filter, ZOOM(P.fchip, 1.6, { ry: -12 })], [K.cheap - 0.2, ZOOM(P.list, 1.6, { ry: -11 })],
    [K.cheap + 0.45, ZOOM(P.cheap, 2.05, { ry: -10 })], [st('S7') - 0.3, ZOOM(P.cheap, 2.1, { ry: -10 })],   // 推近最便宜的一班
    // S7 直接说:先看拇指一直压着,再看说出的话
    [st('S7') + 0.2, THUMB()], [K.hold + 0.75, THUMB({ s: 1.62 })], [K.hold + 1.35, ZOOM(P.speech, 2.0, { ry: -18, at: [1270, 600] })],
    [K.release, ZOOM(P.speech, 2.05, { ry: -16, at: [1270, 600] })],
    [st('S8') - 0.05, FULL()],
    // S8 我见你所见
    [K.double - 0.15, THUMB({ s: 1.5 })], [K.double + DG + 0.25, THUMB({ s: 1.55 })],
    [K.point - 0.55, FULL({ ry: -8 })], [K.point - 0.1, ZOOM(P.vf, 1.9, { ry: -6 })], [K.result + 0.05, ZOOM(P.vf, 1.95, { ry: -6 })],
    [K.result + 0.6, FULL()], [K.pick - 0.5, FULL({ ry: -11 })], [K.pick - 0.1, ZOOM(P.row1, 2.0)], [K.pick + 0.3, ZOOM(P.row1, 2.05)],
    [K.pick + 0.7, ZOOM(P.liveL, 2.3, { at: [1300, 420] })], [st('S9') - 0.1, ZOOM(P.liveL, 2.35, { at: [1300, 420] })],
    // S9 我想你所想:拿着手机碰餐桌上的装置
    ...S9(K.dIn + 0.6), [st('S10') - 0.4, ZOOM(P.menuList, 1.45, { ry: -12, at: [1250, 560] })],
    // S10 敏感操作:固定的付款界面
    ...S10(R),
    ...TAIL,
  ];
  const F11 = aim([201, 437], { s: 0.72, rx: 3, ry: -14, at: [1280, 650] });
  const FBEHIND = { ...C12M, ry: -2, z: C12M.z - 160, s: C12M.s * 0.96 };
  const FRIEND = [
    [K.shIn, aim([201, 437], { s: 0.72, rx: 3, ry: -24, at: [2500, 650] })], [K.shIn + 0.65, F11], [K.shTouch - 0.55, { ...F11, x: F11.x - 10 }],
    [K.shTouch, aimL([-206, 452, 0], { s: 0.72, rx: 8, ry: -10, rz: 15, at: [966, 380] })], [K.shTouch + 0.3, aimL([-206, 452, 0], { s: 0.72, rx: 8, ry: -10, rz: 15, at: [966, 380] })],
    [K.shFly + 0.3, F11], [K.shSide + 0.15, F11],
    // 推近朋友的手机看新排版(字幕在上方,手机顶边不越过 180)
    // 第四版只推近一点点
    [K.shSide + 0.75, aim([201, 437], { s: V4 ? 0.9 : 1.05, rx: 2, ry: -12, at: [V4 ? 1100 : 1180, V4 ? 640 : 660] })], [en('S11') - 0.9, aim([201, 437], { s: V4 ? 0.92 : 1.08, rx: 2, ry: -10, at: [V4 ? 1100 : 1180, V4 ? 642 : 665] })],
    [K.word - 0.55, { ...FBEHIND, ry: -4 }], [K.word - 0.3, FBEHIND], [K.word + 0.35, UP(FBEHIND)],   // 并到我们的手机后面,被它挡住,一起离开
  ];
  /* S8"我见你所见"(2026-12-19 用户:观众不知道取景画面是摄像头拍到的):连按两下打开摄像头的那一刻,手机背后的白底化开成
   * 同一个水龙头的实景(用户给的同一段视频,放大约一倍、虚一点,像相机对焦在手机上),出水口正好在屏幕里那个出水口的后面;
   * 字幕那一侧仍然留白。维修界面升起后慢慢退回白底。实景里的水一直在流,屏幕里点了之后定格 */
  root.insertAdjacentHTML('afterbegin', '<div class="seebg"><video muted playsinline preload="auto"></video></div>');
  const seeEl = root.querySelector('.seebg'), seeVid = seeEl.firstChild;
  seeVid.src = VIDEO;
  {
    const o = track(MAIN, FINDER_T0 + 0.8), c = proj(new THREE.Vector3(P.vf[0] - 201, 437 - P.vf[1], 23.4).applyMatrix4(poseMatrix(pose(o))));
    const S = 2000;
    Object.assign(seeVid.style, { width: S + 'px', height: S + 'px', left: Math.round(c[0] - D.look.pointer.x * S) + 'px', top: Math.round(c[1] - D.look.pointer.y * S) + 'px' });
    seeEl.style.setProperty('--see-dir', CHARS && capSide('S8') === 'r' ? '270deg' : '90deg');   // 从字幕那一侧往手机那一侧化开
  }
  const SEE_IN = FINDER_T0 - 0.1, SEE_OUT = K.result + 0.2;

  function place(p, o, t) {
    // 一直有一点缓慢的漂移,画面不死
    p.group.position.set(o.x, o.y, o.z || 0);
    p.group.scale.setScalar(o.s);
    p.group.rotation.set(deg(o.rx + 0.6 * Math.sin(t * 0.4 + 1)), deg(o.ry + 1.2 * Math.sin(t * 0.55)), deg(o.rz));
    p.shadow.visible = p.group.visible && o.s < 1.1 && Math.abs(o.rx) < 20;
    p.shadow.follow(p);
  }
  // 屏幕上一点此刻在画布上的位置
  function screenToCanvas(p, [lx, ly]) {
    p.group.updateMatrixWorld(true);
    return proj(new THREE.Vector3(lx - 201, 437 - ly, 23.4).applyMatrix4(p.group.matrixWorld));
  }

  /* ---------- 手:伸进来、握住、按键、离开 ---------- */
  const handTrack = (t, enter, leave, from, to) => {
    if (t < enter[0] || t > leave[1]) return null;
    if (t < enter[1]) { const k = easeOut((t - enter[0]) / (enter[1] - enter[0])); return from.map((v) => v * (1 - k)); }
    if (t > leave[0]) { const k = inOut((t - leave[0]) / (leave[1] - leave[0])); return to.map((v) => v * k); }
    return [0, 0, 0];
  };
  // 拇指(2026-11-18 用户意见):握着的时候拇指离开按键;按的时候拇指根部的关节转动,指腹明显地敲到 Agent 键上。
  //   单击:一下快速敲下、马上弹回;双击:两下,中间抬起一次;长按:敲下后一直压着,说完才离开。
  //   lift 0 = 指腹贴着按键,1 = 离开约 75 像素;press 1 = 压下去(按键内缩)
  const REST = 0.85;
  function thumbAt(t) {
    let lift = REST, press = 0;
    for (const ps of PRESSES) {
      const first = ps[0][0], last = ps[ps.length - 1][1];
      if (t < first - 0.18 || t > last + 0.4) continue;
      if (t < first) { const k = (t - (first - 0.18)) / 0.18; lift = REST * (1 - k * k); }          // 加速转向按键
      else if (t <= last) {
        const inside = ps.find(([a, b]) => t >= a && t <= b);
        if (inside) { lift = 0; press = Math.min(1, (t - inside[0]) / 0.04); }
        else { const gi = ps.findIndex(([, b], i) => ps[i + 1] && t > b && t < ps[i + 1][0]); const a = ps[gi][1], b = ps[gi + 1][0]; lift = 0.5 * Math.sin(Math.PI * (t - a) / (b - a)); }
      } else { const k = (t - last) / 0.4; lift = REST * easeOut(k); }                              // 弹回
    }
    return { lift, press };
  }

  /* ---------- 换界面:换 .lay 的内容,填状态栏、裁胶囊,重建这块屏幕的玻璃 ---------- */
  async function setLayer(p, [, key, html]) {
    if (p.layerKey === key) return false;
    p.layerKey = key;
    p.lay.style.opacity = '';
    p.lay.innerHTML = html();
    GenUIStatus.fill(p.lay);
    await Promise.all([...p.lay.querySelectorAll('img')].map((i) => i.decode().catch(() => {})));
    await GenUIGlass.apply(p.wrap);
    if (p.cue) p.cue.refresh();
    return true;
  }
  /* 顶部胶囊(像灵动岛)的出现(2026-11-19 用户:不要从右边闪一下再跳到中间,统一成液态玻璃的出现方式):
   * 在原位从一颗小水滴长出来:先是一颗圆点,横向拉开成胶囊,带一点弹性,边缘由虚到实。界面上所有的顶部胶囊都这样出现 */
  // base:元素本来的变换(顶部胶囊靠 translateX(-50%) 居中;理解条目里新加的条件没有)
  function islandIn(el, k, base = 'translateX(-50%) ') {
    if (k >= 0.95) { el.style.transform = ''; el.style.opacity = ''; el.style.filter = ''; return; }
    const sx = spring(k, 0.22, 1.5, 0.62), sy = spring(k, 0.6, 2.1, 0.55);
    el.style.transform = `${base}scale(${sx.toFixed(4)}, ${sy.toFixed(4)})`;
    el.style.opacity = easeOut(k / 0.16).toFixed(3);
    const b = 7 * (1 - easeOut(k / 0.4));
    el.style.filter = b > 0.05 ? `blur(${b.toFixed(2)}px)` : '';
  }
  /* 进场动画(按时间算,不依赖上一帧):返回 true 表示还在动(玻璃要跟着重新量位置) */
  function enter(p, style, since, t) {
    const k = t - since;
    const lay = p.lay;
    const glassy = (el) => el.hasAttribute('data-glass');
    const show = (el, e, dy = 22, dx = 0) => {
      const q = easeOut(e);
      el.style.transform = e < 1 ? `translate(${(dx * (1 - q)).toFixed(1)}px, ${(dy * (1 - q)).toFixed(1)}px)` : '';
      if (glassy(el)) { el.style.display = e <= 0 ? 'none' : ''; [...el.children].forEach((c) => { c.style.opacity = q.toFixed(3); }); }
      else el.style.opacity = q.toFixed(3);
    };
    if (style === 'rise') {
      const isl = lay.querySelector('.live');
      if (isl) islandIn(isl, k);
      const els = [...lay.querySelectorAll('.body > *:not(.grow)')];
      els.forEach((el, i) => show(el, (k - 0.08 - i * 0.06) / 0.45));
      return k < els.length * 0.06 + 0.53;
    }
    if (style === 'kb' || style === 'kbout') {                 // 系统键盘从底部升起 / 落下,输入栏跟着走
      const q = style === 'kb' ? 1 - easeOut(k / 0.32) : inOut(k / 0.3);
      const kb = lay.querySelector('.kb'), kin = lay.querySelector('.kbin');
      if (kb) kb.style.transform = q > 0.001 ? `translateY(${(320 * q).toFixed(1)}px)` : '';
      if (kin) { kin.style.transform = q > 0.001 ? `translateY(${(320 * q).toFixed(1)}px)` : ''; kin.style.display = style === 'kbout' && q > 0.97 ? 'none' : ''; }
      return k < 0.36;
    }
    if (style === 'filter') {                                 // S6(2026-12-19):新加的条件从一颗小水滴长成胶囊,随后下午的三班依次从右边滑进来,按钮换字
      const chip = lay.querySelector('.chips .chip[data-agent]');
      if (chip) { chip.style.transformOrigin = '0 50%'; islandIn(chip, k, ''); }
      lay.querySelectorAll('.list .rowi').forEach((el, i) => {
        const q = easeOut((k - 0.2 - i * 0.08) / 0.42);
        el.style.transform = q < 1 ? `translateX(${(46 * (1 - q)).toFixed(1)}px)` : '';
        el.style.opacity = q.toFixed(3);
      });
      const cta = lay.querySelector('.cta');
      if (cta) cta.style.opacity = easeOut((k - 0.3) / 0.35).toFixed(3);
      return k < 1;
    }
    if (style === 'sheet') {
      const sh = lay.querySelector('.sheet'), dim = lay.querySelector('.dim');
      if (sh) sh.style.transform = k < 0.6 ? `translateY(${(560 * (1 - backOut(k / 0.5))).toFixed(1)}px)` : '';
      if (dim) dim.style.opacity = easeOut(k / 0.3).toFixed(3);
      return false;
    }
    if (style === 'pill') {
      const el = lay.querySelector('.live');
      if (el) islandIn(el, k);
      return false;
    }
    if (style === 'fade') { lay.style.opacity = easeOut(k / 0.3).toFixed(3); return false; }
    if (style === 'say') {
      const el = lay.querySelector('.spoken'), w = lay.querySelector('.wave');
      if (el) show(el, k / 0.3, 16); if (w) w.style.opacity = easeOut(k / 0.25).toFixed(3);
      return false;
    }
    return false;
  }
  const LETTERS = D.keyboard.rows.join('');
  function applyPops(p, t) {
    let mv = false;
    for (const [ph, keys, sel, at, peak] of POPS) {
      if (ph !== p || !keys.includes(p.layerKey) || t < at || t > at + 0.9) continue;
      const el = p.lay.querySelector(sel);
      if (!el) continue;
      const base = el.style.transform && el.style.transform !== 'none' ? el.style.transform + ' ' : '';
      el.style.transform = base + `scale(${popScale(t - at, peak).toFixed(4)})`;
      if (sel === '.spoken') el.style.transformOrigin = '0 50%';
      popped.push(el);
      if (el.hasAttribute('data-glass')) mv = true;
    }
    return mv;
  }

  // 第三版字幕:每个字 0.6 秒由虚到实、上浮 0.3 个字高,后一个字晚 0.045 秒
  const CH_STAG = 0.045, CH_DUR = 0.6;
  function revealChars(chs, k) {
    chs.forEach((ch, i) => {
      const q = quartOut((k - i * CH_STAG) / CH_DUR);
      ch.style.opacity = q.toFixed(3);
      ch.style.transform = q < 1 ? `translateY(${(0.3 * (1 - q)).toFixed(3)}em)` : '';
      ch.style.filter = q < 0.999 ? `blur(${(9 * (1 - q)).toFixed(2)}px)` : '';
    });
  }
  // 第四版(用户:每一句的出场要更醒目):每个字从 1.55 倍大、很虚的样子落下来,落定时轻轻弹一下(先略小于原大再回来);
  // 落下时是浅雾蓝、带一圈雾蓝的光,随后沉成墨色,整句像一道光扫过;后一个字晚 0.05 秒。
  // 关键词直接沉成深雾蓝,之后不再变色(第十二版,用户:着重色出场就有,不要后来再刷一遍)
  const CH4_STAG = 0.05;
  function revealChars4(chs, k) {
    chs.forEach((ch, i) => {
      const u = k - i * CH4_STAG;
      const to = ch.classList.contains('kw') ? MIST : INK;
      if (u >= 1.1) { ch.style.opacity = ''; ch.style.transform = ''; ch.style.filter = ''; ch.style.textShadow = ''; ch.style.color = to === INK ? '' : `rgb(${to.join(',')})`; return; }
      const q = quartOut(u / 0.6), g = quartOut(u / 1.1);
      const sc = 1.55 - 0.55 * spring(u, 0, 1.9, 0.5);
      ch.style.opacity = clamp01(u / 0.3).toFixed(3);
      ch.style.transform = u > 0 ? `translateY(${(0.18 * (1 - q)).toFixed(3)}em) scale(${sc.toFixed(4)})` : 'scale(1.55)';
      ch.style.filter = q < 0.999 ? `blur(${(14 * (1 - q)).toFixed(2)}px)` : '';
      ch.style.textShadow = g < 0.999 ? `0 0 ${(26 * (1 - g)).toFixed(1)}px rgba(149, 174, 197, ${(0.95 * (1 - g)).toFixed(3)})` : '';
      ch.style.color = `rgb(${LIGHT.map((v, j) => Math.round(lerp(v, to[j], smooth(0.25, 1, g)))).join(',')})`;
    });
  }
  const reveal = V4 ? revealChars4 : revealChars;
  // 墨色 → 浅雾蓝(mist-600)→ 深雾蓝(mist-800),颜色取自 tokens.css
  const css3 = (name) => { const h = getComputedStyle(document.documentElement).getPropertyValue(name).trim().replace('#', ''); return [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16)); };
  const INK = css3('--ink'), MID = css3('--mist-600'), MIST = css3('--mist-800'), LIGHT = css3('--mist-500');
  const inkToMist = (k) => {
    const [p, q, u] = k < 0.5 ? [INK, MID, k * 2] : [MID, MIST, (k - 0.5) * 2];
    return `rgb(${p.map((v, i) => Math.round(lerp(v, q[i], u))).join(',')})`;
  };

  let hidden = '';                      // 旧手机上已经完全消失的格子(玻璃要跟着拿掉)

  async function frame(t) {
    // 1. 哪台手机在画面里、摆在哪
    oldP.group.visible = t < K.pop;
    ours.group.visible = t >= K.pop;
    friend.group.visible = t >= K.shIn && t < K.word + 0.4;
    ours.group.visible = ours.group.visible && t < K.word + 0.4;      // S12:向上离开画面以后不再画
    const m = track(MAIN, t);
    place(oldP, m, t); place(ours, m, t); place(friend, track(FRIEND, t), t);
    // 手
    // 第四版:手机先转回正面,手再伸进来(转着的时候伸进来,指尖会从机身左边后面露出来)
    // 伸进来、离开都从手机的后下方走(2026-11-19):原来从右下方横着进出,手指会横穿机身(以前镜头推得近看不到,
    // 第四版整台手机都在画面里就露出来了)。沿这条线走,勾在侧边的指尖始终在机身外,手掌始终在背面后面
    const BEHIND_R = [60, -760, -640], BEHIND_L = [-60, -760, -640];
    const hr = handTrack(t, V4 ? [st('S4') - 0.45, st('S4') + 0.3] : [K.back - 0.15, st('S4') - 0.25], [en('S10') - 0.55, en('S10') - 0.05], BEHIND_R, BEHIND_R);
    const hl = handTrack(t, [K.shIn + 0.05, K.shIn + 0.75], [K.merge - 0.45, K.merge + 0.15], BEHIND_L, BEHIND_L);
    const hf = handTrack(t, [K.shIn, K.shIn + 0.01], [K.merge - 0.45, K.merge + 0.15], [0, 0, 0], BEHIND_R);
    [[hands.right, hr], [hands.left, hl], [hands.friend, hf]].forEach(([h, o]) => {
      h.root.visible = !!o;
      if (o) h.holder.position.set(...o);
    });
    const th = hr ? thumbAt(t) : { lift: 0.3, press: 0 };
    if (hr) hands.right.thumb(th);
    // S9 碰一碰装置:滑入,手机碰上去时光环亮起,随后滑出
    const BEACON_IN = V3 || V4 ? K.dIn + 0.45 : K.dIn;          // 第三、四版这时手机刚移开,装置晚一点滑入
    const bk = easeOut((t - BEACON_IN) / 0.6) - inOut((t - K.touch - 0.5) / 0.5);
    beacon.group.visible = t >= BEACON_IN && t < K.touch + 1.0;
    beacon.group.position.copy(beaconPos(clamp01(bk)));
    beacon.setGlow(t >= K.touch ? 1.3 * Math.exp(-(t - K.touch) / 0.5) : 0);
    css.render(scene, camera);                                  // 先让可见的屏幕显示出来,玻璃才量得到

    // 2. 界面
    let moving = false;
    if (oldP.group.visible) {
      await setLayer(oldP, [0, 'old', () => SC.oldHome()]);
      const bump = t >= 2 * HB;                              // 两个角标的数字跳一下:它们在不停地要你注意
      oldP.lay.querySelectorAll('[data-badge]').forEach((b) => {
        const base = A.grid.concat(A.dock).find((a) => a.icon === b.dataset.badge).badge;
        b.textContent = base + (bump && b.dataset.badge !== 'phone' ? 1 : 0);
      });
      let nowHidden = '';
      oldP.lay.querySelectorAll('[data-vanish]').forEach((el) => {
        const k = clamp01((t - vanishAt[el.dataset.vanish]) / VANISH), q = inOut(k);
        el.style.opacity = (1 - q).toFixed(3);
        el.style.transform = k > 0 ? `translateY(${(-18 * q).toFixed(1)}px) scale(${(1 - 0.45 * q).toFixed(3)})` : '';
        el.style.filter = k > 0 && k < 1 ? `blur(${(4 * q).toFixed(2)}px)` : '';
        const gone = k >= 1;
        el.style.visibility = gone ? 'hidden' : '';
        if (gone && el.dataset.glass) { el.style.display = 'none'; nowHidden += el.dataset.vanish + ','; } else if (el.dataset.glass) el.style.display = '';
        if (el.dataset.glass && k > 0 && k < 1) moving = true;
      });
      if (nowHidden !== hidden) { hidden = nowHidden; moving = true; }
    }
    // S8 手机背后的实景:随取景画面亮起化开,维修界面升起后用 1 秒退回白底
    const seeK = smooth(SEE_IN, SEE_IN + 0.5, t) * (1 - smooth(SEE_OUT, SEE_OUT + 1.0, t));
    seeEl.style.opacity = seeK.toFixed(3);
    seeEl.style.display = seeK > 0.001 ? 'block' : 'none';
    if (seeK > 0.001) {
      const vt = clamp01((t - FINDER_T0) / 5.9) * 5.9;
      if (seeVid.readyState < 2) await new Promise((r) => { seeVid.addEventListener('loadeddata', r, { once: true }); setTimeout(r, 8000); });
      if (Math.abs(seeVid.currentTime - vt) > 0.004) { seeVid.currentTime = vt; await new Promise((r) => { seeVid.addEventListener('seeked', r, { once: true }); setTimeout(r, 4000); }); }
    }
    if (ours.group.visible) {
      if (!ours.cue) ours.cue = GenUIAgentCue.attach(ours.screen);   // 屏幕显示出来之后才量得到尺寸
      const L = layerAt(OURS, t);
      await setLayer(ours, L);
      popped.forEach((el) => { el.style.transform = ''; }); popped = [];
      if (L[3]) moving = enter(ours, L[3], L[0] < 0 ? K.pop + 0.05 : L[0], t) || moving;
      moving = applyPops(ours, t) || moving;
      const cue = GenUIAgentCue.stateAt(t, EVENTS);
      // 说话:逐字出现,声波线随音量跳动
      const sp = ours.lay.querySelector('.spoken');
      if (sp) {
        const n = Math.max(1, Math.floor(clamp01((t - K.hold - HB) / (K.release - K.hold - 2 * HB)) * B.spoken.length));
        sp.firstChild.nodeValue = B.spoken.slice(0, n);
        ours.lay.querySelector('.wave path').setAttribute('d', GenUIScreens.wavePath(t * 7, 0.25 + 0.9 * cue.voice));
      }
      // 键盘:从底部升起,逐字打出(按下的键变亮),打完按雾蓝的发送键,随后落下
      // 键盘是一整块液态玻璃(2026-11-19):升起时带一点弹性(这一段要看的就是它),落下干脆;动的时候玻璃跟着重新量位置
      const kbs = KBS.find(([from, , , send]) => t >= from && t < send + 0.4);
      if (!kbs) { kbov.style.display = 'none'; if (kbShown) { kbov.innerHTML = ''; kbShown = null; } }
      else {
        const [from, a, b, send, text] = kbs;
        kbov.style.display = '';
        if (kbShown !== kbs) { kbov.innerHTML = SC.keyboard({ text }); kbShown = kbs; await GenUIGlass.apply(kbov); }
        const off = t < send ? 1 - spring(t - from, 0, 1.6, 0.68) : inOut((t - send - 0.05) / 0.3);
        kbov.querySelector('.kb').style.transform = Math.abs(off) > 0.0005 ? `translateY(${(420 * off).toFixed(1)}px)` : '';
        if (t - from < 1.0 || t > send) moving = true;
        kbov.querySelector('.ft').textContent = text.slice(0, Math.floor(clamp01((t - a) / (b - a)) * text.length));
        const keys = [...kbov.querySelectorAll('.k')];
        keys.forEach((k) => k.classList.remove('on'));
        if (t >= a && t < b) { const i = Math.floor((t - a) * 9); if ((t - a) * 9 - i < 0.6) { const c = LETTERS[(i * 7 + 3) % LETTERS.length]; const el = keys.find((k) => k.textContent === c); if (el) el.classList.add('on'); } }
        kbov.querySelector('.go').classList.toggle('on', t >= send - 0.2 && t < send + 0.12);
      }
      // 取景:用户给的视频按时间逐帧放;点了出水口之后定格在那一帧
      const vid = ours.lay.querySelector('.vf video');
      if (vid) {
        const vt = ours.layerKey === 'finder' ? clamp01((t - FINDER_T0) / 5.9) * 5.9 : K.point - FINDER_T0;
        if (vid.readyState < 2) await new Promise((r) => { vid.addEventListener('loadeddata', r, { once: true }); setTimeout(r, 8000); });
        if (Math.abs(vid.currentTime - vt) > 0.004) { vid.currentTime = vt; await new Promise((r) => { vid.addEventListener('seeked', r, { once: true }); setTimeout(r, 4000); }); }
      }
      // S6:发出"只看下午三点到四点起飞的"之后、新列表出来之前,上午的三班向左滑走,按钮的字淡出
      if (ours.layerKey === 'flight') {
        ours.lay.querySelectorAll('.list .rowi').forEach((el, i) => {
          const q = inOut((t - (K.filter - 0.42) - i * 0.06) / 0.3);
          el.style.transform = q > 0 ? `translateX(${(-46 * q).toFixed(1)}px)` : '';
          el.style.opacity = q > 0 ? (1 - q).toFixed(3) : '';
        });
        const cta = ours.lay.querySelector('.cta');
        if (cta) { const q = inOut((t - (K.filter - 0.42)) / 0.3); cta.style.opacity = q > 0 ? (1 - q).toFixed(3) : ''; }
      }
      // S9(2026-12-19):三条为你写的提示依次亮一下:猜你喜欢 → 没上次的水煮牛肉辣 → 偏甜建议避雷(亮红光)
      if (ours.layerKey === 'menu') {
        const glow = (at) => Math.exp(-(((t - at - 0.2) / 0.45) ** 2));
        [[K.h1, '.menu-list .rowi:nth-child(1) .mnote-w', '255,255,255'], [K.h2, '.menu-list .rowi:nth-child(2) .mnote-w', '255,255,255'], [K.h3, '.menu-list .rowi.avoid .mnote-w', '255,59,48']].forEach(([at, sel, rgb]) => {
          const el = ours.lay.querySelector(sel), h = glow(at);
          if (el) el.style.filter = h > 0.02 ? `drop-shadow(0 0 ${(16 * h).toFixed(1)}px rgba(${rgb},${h.toFixed(2)}))` : '';
        });
      }
      ours.cue.set(cue);
      // 触摸圆点
      const tc = TOUCHES.find((c) => t >= c.at - 0.3 && t < c.at + 0.5);
      if (tc) {
        touchEl.style.left = tc.xy[0] + 'px'; touchEl.style.top = tc.xy[1] + 'px';
        touchEl.style.opacity = (smooth(tc.at - 0.3, tc.at - 0.15, t) * (1 - smooth(tc.at + 0.3, tc.at + 0.5, t))).toFixed(3);
        touchEl.style.transform = `scale(${t >= tc.at && t < tc.at + 0.2 ? 0.85 : 1})`;
        const k = clamp01((t - tc.at) / 0.45);
        touchRing.style.transform = `scale(${(1 + 1.3 * easeOut(k)).toFixed(3)})`;
        touchRing.style.opacity = (t >= tc.at ? 0.9 * (1 - k) : 0).toFixed(3);
      } else touchEl.style.opacity = 0;
      const bc = BURSTS.find((b) => t >= b.at && t < b.at + 0.8);
      if (bc) {
        const k = (t - bc.at) / 0.8;
        burstEl.style.left = bc.xy[0] + 'px'; burstEl.style.top = bc.xy[1] + 'px';
        burstEl.style.transform = `scale(${(1 + bc.size * easeOut(k)).toFixed(3)})`;
        burstEl.style.opacity = (0.95 * (1 - k)).toFixed(3);
      } else burstEl.style.opacity = 0;
      // Agent 键:变成 GenUI 手机后亮起;S3 特写时最亮,随后呼吸;按下时更亮并内缩;片尾随拍子呼吸
      let glow = 0.5 * smooth(K.pop, K.pop + 0.4, t);
      if (t >= K.lit) glow = 0.9 + 1.0 * Math.exp(-(t - K.lit) / 0.45) + (t < K.back ? 0.35 * Math.max(0, Math.sin(Math.PI * (t - K.lit) / (4 * HB))) : 0);
      if (t >= K.word) glow = 1 + 0.4 * (0.5 + 0.5 * Math.sin(2 * Math.PI * (t - K.word) / (4 * HB)));
      ours.setAgentGlow(th.press > 0 ? 1.9 : glow);
      ours.setAgentPress(th.press);
    }
    if (friend.group.visible) {
      const L = layerAt(FRIEND_L, t);
      await setLayer(friend, L);
      if (L[3]) moving = enter(friend, L[3], L[0], t) || moving;
      moving = applyPops(friend, t) || moving;
      friend.setAgentGlow(0.9);
    }
    if (moving) GenUIGlass.refresh();

    // 3. 画布上的东西:字幕、飞过去的卡片、细环、字标、淡入淡出
    let veil = 0;
    if (cap === 1) {
      // 第一版:淡入、上浮一点
      capEls.forEach(({ el, a, b }) => {
        const kin = easeOut((t - a) / 0.4), kout = smooth(b - 0.3, b, t);
        el.style.opacity = (t < a || t > b ? 0 : kin * (1 - kout)).toFixed(3);
        el.style.transform = `translateY(calc(-50% + ${((1 - kin) * 16).toFixed(1)}px))`;
      });
    } else if (cap === 2) {
      // 第二版:先在画面正中大字出现(背景虚化),停约 0.8 秒,再缩小移到自己的位置;关键词底下的雾蓝底色在居中时划过
      const CAP_HOLD = 0.8, CAP_MOVE = 0.45, CAP_BIG = 1.45;
      capEls.forEach((c) => {
        const { el, a, b } = c;
        if (t < a || t > b) { el.style.opacity = 0; return; }
        if (c.w === undefined) { c.w = el.offsetWidth; c.h = el.offsetHeight; c.left = el.offsetLeft; }
        const kin = easeOut((t - a) / 0.35), kout = smooth(b - 0.3, b, t);
        const mv = inOut((t - a - CAP_HOLD) / CAP_MOVE);                    // 0 = 居中大字,1 = 到位
        const sc = CAP_BIG + (1 - CAP_BIG) * mv;
        // 居中时:字幕中心对准画面中心(上方字幕对准画面竖直中心)
        const dx = c.top ? 0 : (960 - (c.left + c.w * CAP_BIG / 2)) * (1 - mv);
        const dy = c.top ? (540 - 112) * (1 - mv) : 0;
        el.style.opacity = (kin * (1 - kout)).toFixed(3);
        el.style.transform = `translate(${dx.toFixed(1)}px, ${dy.toFixed(1)}px) translateY(-50%) translateY(${((1 - kin) * 18).toFixed(1)}px) scale(${sc.toFixed(4)})`;
        el.style.setProperty('--mk', `${(100 * easeOut((t - a - 0.25) / 0.5)).toFixed(1)}%`);
        veil = Math.max(veil, easeOut((t - a) / 0.25) * (1 - inOut((t - a - CAP_HOLD) / (CAP_MOVE + 0.1))));
      });
    } else {
      // 第三版:逐字柔和浮现(由虚到实、微微上浮,一个接一个);整句出来以后,关键词由墨色经过一道浅雾蓝,落成深雾蓝;
      // 离开时整句轻轻上浮、变虚、淡出
      // 第四版的 S2 带 lead:先在画面正中放大 1.45 倍逐字出现(背后虚化蒙白),停一下,再缩小移到左侧
      capEls.forEach((c) => {
        const { el, a, b, chs, kws, lead } = c;
        if (t < a || t > b) { el.style.opacity = 0; return; }
        const kout = smooth(b - 0.45, b, t);
        el.style.opacity = (1 - kout).toFixed(3);
        let big = '';
        if (lead) {
          if (c.tw === undefined) {                    // 文字本身的宽度(字幕框是固定宽,居中要按字算)
            const r = document.createRange(); r.selectNodeContents(el);
            c.tw = r.getBoundingClientRect().width; c.left = el.offsetLeft;
          }
          const BIG = 1.45, mv = inOut((t - a - lead.hold) / lead.move), sc = BIG + (1 - BIG) * mv;
          big = `translateX(${((960 - (c.left + c.tw * BIG / 2)) * (1 - mv)).toFixed(1)}px) `;
          el.style.transformOrigin = '0 50%';
          veil = Math.max(veil, easeOut((t - a) / 0.3) * (1 - inOut((t - a - lead.hold) / (lead.move + 0.15))));
          el.style.transform = `${big}translateY(-50%) translateY(${(-14 * kout).toFixed(1)}px) scale(${sc.toFixed(4)})`;
        } else el.style.transform = `translateY(-50%) translateY(${(-14 * kout).toFixed(1)}px)`;
        el.style.filter = kout > 0.002 ? `blur(${(6 * kout).toFixed(2)}px)` : '';
        reveal(chs, t - a);
        const t0 = a + chs.length * CH_STAG + 0.2;      // 第三版:整句出来以后关键词再变色(第四版关键词落下时就是雾蓝)
        if (!V4) kws.forEach((ch, j) => { ch.style.color = inkToMist(smooth(0, 1, (t - t0 - j * 0.07) / 0.6)); });
      });
    }
    veilEl.style.opacity = veil.toFixed(3);
    // S11:分账卡片从我的手机飞到朋友的手机
    const fk = (t - K.shFly) / 0.55;
    if (fk > -0.05 && fk < 1.15) {
      const a = screenToCanvas(ours, P.donut), b = screenToCanvas(friend, P.shareF), q = inOut(fk);
      flyEl.style.left = lerp(a[0], b[0], q).toFixed(1) + 'px';
      flyEl.style.top = (lerp(a[1], b[1], q) - 150 * Math.sin(Math.PI * clamp01(fk))).toFixed(1) + 'px';
      flyEl.style.transform = `translate(-50%, -50%) scale(${(0.75 + 0.35 * Math.sin(Math.PI * clamp01(fk))).toFixed(3)}) rotate(${(-6 * Math.sin(Math.PI * clamp01(fk))).toFixed(2)}deg)`;
      flyEl.style.opacity = (smooth(-0.05, 0.08, fk) * (1 - smooth(0.9, 1.15, fk))).toFixed(3);
    } else flyEl.style.opacity = 0;
    const sb = [[K.touch, BEACON_HIT], [K.shTouch, [960, 380]]].find(([at]) => t >= at && t < at + 0.9);
    if (sb) {
      const k = (t - sb[0]) / 0.9;
      sburst.style.left = sb[1][0] + 'px'; sburst.style.top = sb[1][1] + 'px';
      sburst.style.transform = `scale(${(1 + 9 * easeOut(k)).toFixed(3)})`;
      sburst.style.opacity = (0.9 * (1 - k)).toFixed(3);
    } else sburst.style.opacity = 0;
    // 字标(用户设计的 SVG 标志)和一句话(S12,2026-11-19 起手机离开后单独出现在画面正中)
    if (CHARS) {
      const u = (t - K.word) * 0.9;
      if (u <= 0) {
        wordEl.style.opacity = '0';
      } else if (u >= 1.15) {
        wordEl.style.opacity = '1';
        wordEl.style.transform = '';
        wordEl.style.filter = '';
        if (wordGroup) wordGroup.setAttribute('fill', '#14181d');
      } else {
        const q = quartOut(u / 0.65), g = quartOut(u / 1.15);
        const sc = V4 ? 1.32 - 0.32 * spring(u, 0, 1.9, 0.55) : 1;
        wordEl.style.opacity = clamp01(u / 0.32).toFixed(3);
        wordEl.style.transform = `translateY(${(26 * (1 - q)).toFixed(1)}px) scale(${sc.toFixed(4)})`;
        const blur = q < 0.999 ? `blur(${(14 * (1 - q)).toFixed(2)}px) ` : '';
        const glow = V4 && g < 0.999 ? `drop-shadow(0 0 ${(24 * (1 - g)).toFixed(1)}px rgba(149, 174, 197, ${(0.85 * (1 - g)).toFixed(3)}))` : '';
        wordEl.style.filter = (blur + glow).trim();
        if (wordGroup && V4) {
          wordGroup.setAttribute('fill', `rgb(${LIGHT.map((v, j) => Math.round(lerp(v, INK[j], smooth(0.25, 1, g)))).join(',')})`);
        }
      }
      taglineEl.style.opacity = t >= K.tag ? '1' : '0';
      reveal(tagChs, t - K.tag);
    } else {
      const k = easeOut((t - K.word) / 0.5);
      wordEl.style.opacity = k.toFixed(3);
      wordEl.style.transform = `translateY(${(16 * (1 - k)).toFixed(1)}px)`;
      taglineEl.style.opacity = easeOut((t - K.tag) / 0.5).toFixed(3);
    }
    fadeEl.style.opacity = Math.max(1 - clamp01(t / 0.4), smooth(K.fade, TL.duration, t)).toFixed(3);

    // 4. 画
    renderer.render(scene, camera);
    css.render(scene, camera);
  }

  // 一次只画一帧(调用方可能连续 seek)
  let chain = Promise.resolve();
  const renderAt = (t) => (chain = chain.catch(() => {}).then(() => frame(Math.max(0, Math.min(TL.duration, t)))));
  await renderAt(0);
  return { renderAt, duration: TL.duration, fps: TL.fps, K };
}
