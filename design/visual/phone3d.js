/* GenUI 3D 机身(唯一来源)。两版视频和样张都从这里取 3D 手机,不要各写一套。
 *
 * 外形是 iPhone 16 Pro 的比例:平的钛金属中框、前后两块玻璃、边缘圆润过渡。所有尺寸取自 tokens.css(屏幕 402×874、黑边 7、
 * 中框 6、屏幕圆角 --phone-r-screen、厚度 --phone-depth),单位是屏幕的逻辑像素(1 单位 = 1 CSS px)。机身 428 × 900 × 46
 * (黑边、厚度、摄像头都比真机略窄略薄,用户要求)。
 * 所有轮廓用 squircle.js 的两条曲线:机身、屏幕、摄像头岛是圆角矩形(四次超椭圆);按键、接口是连续曲率胶囊;
 * 镜头、闪光灯是正圆;中框前后边缘的截面也是超椭圆,所以没有任何"圆弧接直线"。
 *
 *   颜色(2026-11-18 起):finish 'dark' / 'light' 两套,跟着用户给的深、浅两张壁纸(tokens.css 的 --body-*);抛光钛合金,不是磨砂。
 *   GenUI 手机(variant 'genui'):高度抛光的镜面金属中框;亮面玻璃背板(两者都反射条形灯影棚,见 setupStudio);
 *     背面靠上是横向胶囊形的摄像头模组
 *     (参考新一代 Pixel):背板自己平滑隆起(S 形斜坡,曲率连续),顶上一圈极细的抛光金属围着黑色玻璃窗,
 *     窗里三颗镜头一字排开,右端闪光灯、传感器、麦克风孔。背面正中是用户设计的 GenUI 标志
 *     (assets/brand/genui-logo.svg),主题色(雾蓝),亮面,压在深色亮面背板上。没有苹果标志。
 *     左侧:电源键(小)、音量加、音量减;右侧只有 Agent 键(雾蓝,微微凸起,外面没有光晕)。正面一整块屏幕,没有开孔。
 *   旧手机(variant 'old'):机身材质和颜色与 GenUI 手机相同,背面是原样的 Pro 式方形摄像头岛;左侧操作按钮、音量加减;右侧电源键。
 *     不做独立的相机控制键(用户要求)。灵动岛画在屏幕(HTML)里。
 *
 * 屏幕不是贴图,是 HTML 界面:createPhone() 返回 screenAnchor(正面屏幕的中心点),
 * 调用方用 three.js 的 CSS3DRenderer 把 .screen 元素(402×874)挂在它上面,和机身一起转动。
 * 玻璃(glass.js)在 3D 里照常工作:量位置时会临时去掉 3D 变换。写法见 styleframes/stage3d.js。
 *
 * 用法:
 *   import * as THREE from 'three';
 *   import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
 *   import { createPhone, setupStudio, createShadow } from '.../design/visual/phone3d.js';
 *   setupStudio(THREE, renderer, scene, RoomEnvironment);   // 先调用:它同时建好亮面金属反射用的条形灯影棚
 *   import { SVGLoader } from 'three/addons/loaders/SVGLoader.js';
 *   const logo = logoShapesFromSVG(THREE, SVGLoader, await (await fetch('.../assets/brand/genui-logo.svg')).text());
 *   const phone = createPhone(THREE, { variant: 'genui', logo });  scene.add(phone.group);
 *   phone.setAgentGlow(1);        // Agent 键自己透出的光:0 熄灭,1 常亮,>1 按下时更亮(没有外面的光晕)
 *   phone.setAgentPress(0..1);    // Agent 键被按下的深度(内缩 1.5)
 */
import './squircle.js';

const SQ = globalThis.GenUISquircle;

/* ---------- 从 tokens.css 读尺寸和颜色(读不到时用后面的值) ---------- */
function cssVar(name) {
  if (typeof document === 'undefined') return '';
  return getComputedStyle(document.documentElement).getPropertyValue(name).trim();
}
export function readSpec() {
  const num = (n, f) => { const v = parseFloat(cssVar(n)); return Number.isFinite(v) ? v : f; };
  const col = (n, f) => cssVar(n) || f;
  const s = {
    screenW: num('--phone-w', 402), screenH: num('--phone-h', 874),
    bezel: num('--phone-bezel', 7), frame: num('--phone-frame', 6),
    rScreen: num('--phone-r-screen', 104), depth: num('--phone-depth', 46),
    agent: col('--agent', '#95aec5'),
    mist: Object.fromEntries([200, 300, 400, 500, 600, 700, 800, 900].map((k) => [k, col('--mist-' + k, null)])),
    finish: {
      dark: { frame: col('--body-dark', '#59607f'), back: col('--body-dark-back', '#3a3f5c') },
      light: { frame: col('--body-light', '#c3d5e2'), back: col('--body-light-back', '#aec4d3') },
    },
  };
  s.W = s.screenW + 2 * (s.bezel + s.frame);
  s.H = s.screenH + 2 * (s.bezel + s.frame);
  s.rBody = s.rScreen + s.bezel + s.frame;
  return s;
}

/* ---------- 几何:一块"板" ----------
 * 轮廓(xy 平面,逆时针,中心为原点)沿 z 方向拉出厚度 depth,前后两面是平的,侧面一圈的截面是:
 * 前缘超椭圆过渡 → 平直侧面 → 后缘超椭圆过渡(过渡半径 edge)。
 * 材质分组:0 侧面一圈,1 前面(+z),2 后面(−z)。 */
export function slabGeometry(THREE, outline, { depth, edge, profileSteps = 8 }) {
  const n = outline.length, hz = depth / 2, e = Math.max(0.001, Math.min(edge, hz));
  const N = outline.map((p, i) => {
    const a = outline[(i - 1 + n) % n], b = outline[(i + 1) % n];
    const tx = b[0] - a[0], ty = b[1] - a[1], L = Math.hypot(tx, ty) || 1;
    return [ty / L, -tx / L];
  });
  // 截面:[向外偏移 o, z, 法线 no, 法线 nz]
  const prof = [];
  for (let k = 0; k <= profileSteps; k++) {                       // 前缘:从前面的边(o = −e)转到侧面(o = 0)
    const th = (Math.PI / 2) * (1 - k / profileSteps), c = Math.cos(th), s = Math.sin(th);
    const nn = Math.hypot(c ** 1.5, s ** 1.5) || 1;
    prof.push([-e + e * Math.sqrt(c), hz - e + e * Math.sqrt(s), c ** 1.5 / nn, s ** 1.5 / nn]);
  }
  for (let k = 0; k <= profileSteps; k++) {                       // 后缘:从侧面转到后面的边
    const th = (Math.PI / 2) * (k / profileSteps), c = Math.cos(th), s = Math.sin(th);
    const nn = Math.hypot(c ** 1.5, s ** 1.5) || 1;
    prof.push([-e + e * Math.sqrt(c), -hz + e - e * Math.sqrt(s), c ** 1.5 / nn, -(s ** 1.5) / nn]);
  }
  const m = prof.length;
  const pos = [], nor = [], uv = [], idx = [];
  let minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity;
  outline.forEach(([x, y]) => { minX = Math.min(minX, x); maxX = Math.max(maxX, x); minY = Math.min(minY, y); maxY = Math.max(maxY, y); });
  const bw = maxX - minX || 1, bh = maxY - minY || 1;

  // 侧面一圈
  for (let i = 0; i < n; i++) {
    for (let j = 0; j < m; j++) {
      const [o, z, no, nz] = prof[j];
      pos.push(outline[i][0] + N[i][0] * o, outline[i][1] + N[i][1] * o, z);
      nor.push(N[i][0] * no, N[i][1] * no, nz);
      uv.push(i / n, j / (m - 1));
    }
  }
  for (let i = 0; i < n; i++) {
    const i2 = (i + 1) % n;
    for (let j = 0; j < m - 1; j++) {
      const a = i * m + j, b = i2 * m + j, c = i2 * m + j + 1, d = i * m + j + 1;
      idx.push(a, c, b, a, d, c);          // 从外面看是逆时针
    }
  }
  const sideCount = idx.length;

  // 前后两面:扇形三角化(轮廓都是凸的)
  const cap = (z, nz) => {
    const start = pos.length / 3;
    pos.push(0, 0, z); nor.push(0, 0, nz); uv.push((0 - minX) / bw, (0 - minY) / bh);
    for (let i = 0; i < n; i++) {
      const x = outline[i][0] - N[i][0] * e, y = outline[i][1] - N[i][1] * e;
      pos.push(x, y, z); nor.push(0, 0, nz); uv.push((x - minX) / bw, (y - minY) / bh);
    }
    const s0 = idx.length;
    for (let i = 0; i < n; i++) {
      const a = start + 1 + i, b = start + 1 + ((i + 1) % n);
      if (nz > 0) idx.push(start, a, b); else idx.push(start, b, a);
    }
    return [s0, idx.length - s0];
  };
  const [fs, fc] = cap(hz, 1);
  const [bs, bc] = cap(-hz, -1);

  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  g.setIndex(idx);
  g.addGroup(0, sideCount, 0);
  g.addGroup(fs, fc, 1);
  g.addGroup(bs, bc, 2);
  return g;
}

/* ---------- 几何:平滑隆起的"岛"(GenUI 的摄像头模组) ----------
 * 底部轮廓 outline 贴在背板上(xy 平面,逆时针,中心为原点),向 +z 隆起 height。
 * 侧面不是直上直下的台阶,而是一段 S 形斜坡:从背板相切地升起,再相切地收成平的顶面,
 * 用 smootherstep(6u⁵ − 15u⁴ + 10u³),两端的一阶、二阶导数都是零,所以和背板、顶面之间曲率连续。
 * slope = 斜坡的水平宽度。材质分组:0 斜坡,1 顶面。底部埋在背板里,不封口。 */
export function bumpGeometry(THREE, outline, { height, slope, steps = 14 }) {
  const n = outline.length;
  const N = outline.map((p, i) => {
    const a = outline[(i - 1 + n) % n], b = outline[(i + 1) % n];
    const tx = b[0] - a[0], ty = b[1] - a[1], L = Math.hypot(tx, ty) || 1;
    return [ty / L, -tx / L];
  });
  const prof = [];                                   // [向外偏移 o, z, 法线 no, 法线 nz],由顶边(u = 0)到底边(u = 1)
  for (let k = 0; k <= steps; k++) {
    const u = k / steps;
    const sm = u * u * u * (u * (u * 6 - 15) + 10);
    const ds = 30 * u * u * (u - 1) * (u - 1);
    const nn = Math.hypot(height * ds, slope) || 1;
    prof.push([-slope * (1 - u), height * (1 - sm), (height * ds) / nn, slope / nn]);
  }
  const m = prof.length, pos = [], nor = [], idx = [];
  for (let i = 0; i < n; i++) for (const [o, z, no, nz] of prof) {
    pos.push(outline[i][0] + N[i][0] * o, outline[i][1] + N[i][1] * o, z);
    nor.push(N[i][0] * no, N[i][1] * no, nz);
  }
  for (let i = 0; i < n; i++) {
    const i2 = (i + 1) % n;
    for (let j = 0; j < m - 1; j++) {
      const a = i * m + j, b = i2 * m + j, c = i2 * m + j + 1, d = i * m + j + 1;
      idx.push(a, c, b, a, d, c);
    }
  }
  const sideCount = idx.length, start = pos.length / 3;
  pos.push(0, 0, height); nor.push(0, 0, 1);
  for (let i = 0; i < n; i++) { pos.push(outline[i][0] - N[i][0] * slope, outline[i][1] - N[i][1] * slope, height); nor.push(0, 0, 1); }
  const topStart = idx.length;
  for (let i = 0; i < n; i++) idx.push(start, start + 1 + i, start + 1 + ((i + 1) % n));
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
  g.setIndex(idx);
  g.addGroup(0, sideCount, 0);
  g.addGroup(topStart, idx.length - topStart, 1);
  return g;
}

/* ---------- 材质 ---------- */
let GLOSS_ENV = null;          // setupStudio() 建好的"条形灯影棚"环境,只给 GenUI 手机的亮面金属和亮面背板用

function makeMaterials(THREE, S, variant, env = GLOSS_ENV, finish = 'dark') {
  const P = (o) => new THREE.MeshPhysicalMaterial(o);
  const genui = variant !== 'old';
  const mist = (k, f) => S.mist[k] || f;
  // 2026-11-18 起:旧手机和 GenUI 手机同一种颜色,让开场前后只有"有没有应用"这一处不同;深色、浅色两套跟着壁纸走。
  // 颜色取自 tokens.css 的 --body-*。用户要求:锃亮的金属光泽、钛合金、不要磨砂 —— 中框和背板都是抛光钛,
  // 金属度 1、很低的粗糙度,外面再一层清漆;反射的环境比别的部分亮一些,条形灯在金属上拉出清楚的亮带。
  const F = S.finish[finish] || S.finish.dark;
  const GM = env ? { envMap: env, envMapIntensity: GLOSS_ENV_INTENSITY * 1.9 } : {};
  const frameColor = F.frame, backColor = F.back;
  // 亮面部分(中框、按键、背板、标志)反射的是条形灯影棚:暗底上几条锐利的长条灯,
  // 弧形边上是一道道清楚的白色高光,平的背板上是一片柔和的渐变反光。
  const G = env ? { envMap: env, envMapIntensity: GLOSS_ENV_INTENSITY } : {};
  return {
    // 金属度略低于 1,让底色在暗处也透出来;清漆层负责锐利的白色高光
    frame: P({ color: frameColor, metalness: 1, roughness: 0.1, clearcoat: 1, clearcoatRoughness: 0.02, ...GM }),
    front: P({ color: '#040506', metalness: 0, roughness: 0.05, clearcoat: 1, clearcoatRoughness: 0.03 }),
    // 背板:抛光钛(2026-11-18 用户要求整机钛合金、锃亮,不要磨砂)
    back: P({ color: backColor, metalness: 1, roughness: 0.13, clearcoat: 1, clearcoatRoughness: 0.02, ...GM }),
    screenOff: P({ color: '#07080a', metalness: 0, roughness: 0.08, clearcoat: 1, clearcoatRoughness: 0.03 }),
    plateau: P({ color: backColor, metalness: 0, roughness: 0.12, clearcoat: 1, clearcoatRoughness: 0.06 }), // 摄像头岛是亮面玻璃
    ring: P({ color: frameColor, metalness: 0.9, roughness: 0.24 }),
    camRing: P({ color: '#dfe7ee', metalness: 0.95, roughness: 0.05, clearcoat: 1, clearcoatRoughness: 0.02, ...G }), // 摄像头窗外一圈极细的抛光金属(偏亮,才看得出这一圈)
    camWindow: P({ color: '#090a0d', metalness: 0, roughness: 0.05, clearcoat: 1, clearcoatRoughness: 0.03 }), // 模组上的黑色玻璃窗
    lensRing: P({ color: '#2b3038', metalness: 0.9, roughness: 0.3 }),
    lens: P({ color: '#06070a', metalness: 0, roughness: 0.04, clearcoat: 1, clearcoatRoughness: 0.02,
      iridescence: 0.85, iridescenceIOR: 1.7, iridescenceThicknessMinimum: 180, iridescenceThicknessMaximum: 520 }),
    aperture: P({ color: '#010102', metalness: 0, roughness: 0.02, clearcoat: 1 }),
    flash: P({ color: '#efe9dd', metalness: 0, roughness: 0.32, clearcoat: 0.6 }),
    lidar: P({ color: '#0d0e11', metalness: 0.1, roughness: 0.12, clearcoat: 1, iridescence: 0.4, iridescenceIOR: 1.5 }),
    hole: P({ color: '#0b0c0e', metalness: 0, roughness: 0.7 }),
    portInner: P({ color: '#26282c', metalness: 0.3, roughness: 0.5 }),
    antenna: P({ color: F.back, metalness: 0.15, roughness: 0.55 }),
    key: P({ color: frameColor, metalness: 1, roughness: 0.1, clearcoat: 1, clearcoatRoughness: 0.02, ...GM }),
    // 标志:主题色(雾蓝)的抛光金属,压在深色的亮面背板上
    logo: P({ color: mist(500, '#95aec5'), metalness: 0.35, roughness: 0.22, clearcoat: 1, clearcoatRoughness: 0.03, ...G,
      side: THREE.DoubleSide, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }),
    // Agent 键:雾蓝的抛光金属,里面透出一点光(只有按键自己亮,外面不画光晕)
    agentKey: P({ color: S.agent, metalness: 0.6, roughness: 0.16, clearcoat: 1, clearcoatRoughness: 0.05, ...G,
      emissive: S.agent, emissiveIntensity: 0.3 }),
  };
}

/* ---------- 机身 ---------- */
export function createPhone(THREE, { variant = 'genui', logo = null, env = GLOSS_ENV, finish = 'dark' } = {}) {
  const S = readSpec();
  const { W, H, depth: D } = S;
  const hz = D / 2;
  const genui = variant !== 'old';
  const M = makeMaterials(THREE, S, variant, env, finish);
  const group = new THREE.Group();
  group.name = 'phone-' + variant;
  const add = (geo, mat, setup) => { const mesh = new THREE.Mesh(geo, mat); setup && setup(mesh); group.add(mesh); return mesh; };

  // 1. 机身:中框一圈 + 前玻璃(黑)+ 背板。中框露在正面的宽度 = --phone-frame
  add(slabGeometry(THREE, SQ.points(W, H, S.rBody, 64), { depth: D, edge: S.frame, profileSteps: 12 }), [M.frame, M.front, M.back]);

  // 2. 屏幕:熄屏时的黑色(HTML 界面盖在上面)。screenAnchor 是挂 HTML 界面的位置
  const screenOff = add(slabGeometry(THREE, SQ.points(S.screenW, S.screenH, S.rScreen, 48), { depth: 0.2, edge: 0.05, profileSteps: 1 }),
    [M.screenOff, M.screenOff, M.screenOff], (m) => { m.position.z = hz + 0.05; });
  const screenAnchor = new THREE.Object3D();
  screenAnchor.position.z = hz + 0.4;
  group.add(screenAnchor);

  // 3. 侧边按键:2D 样张里的位置(从机身顶部量起)。t = 按键在厚度方向的宽度,p = 凸出的高度
  const keyGeo = (len, t, p, embed = 1.5) => slabGeometry(THREE, SQ.capsulePoints(t, len, 24), { depth: p + embed, edge: Math.min(1.3, (p + embed) / 2), profileSteps: 6 });
  const addKey = (side, top, len, { t = 12, p = 3, mat = M.key } = {}) => {
    const embed = 1.5;
    return add(keyGeo(len, t, p, embed), [mat, mat, mat], (k) => {
      k.rotation.y = side === 'left' ? -Math.PI / 2 : Math.PI / 2;
      k.position.set((side === 'left' ? -1 : 1) * (W / 2 + (p - embed) / 2), H / 2 - (top + len / 2), 0);
      k.userData.rest = k.position.x;
    });
  };
  let agentKey = null;
  if (genui) {
    addKey('left', 176, 32);              // 电源键
    addKey('left', 238, 58);              // 音量加
    addKey('left', 310, 58);              // 音量减
    // Agent 键:比普通按键长,微微凸起。2026-11-18 按用户意见去掉了按键四周的光晕,从正面、背面只看得到这个凸起的键
    agentKey = addKey('right', 250, 112, { t: 14, p: 3.6, mat: M.agentKey });
  } else {
    addKey('left', 176, 32);              // 操作按钮
    addKey('left', 238, 58);
    addKey('left', 310, 58);
    addKey('right', 262, 96);             // 电源键(不做独立的相机控制键)
  }

  // 4. 天线断点:左右两侧和上下两端各两条细带,落在圆角之后的直边上
  const flatZ = D - 2 * S.frame - 2;
  [-1, 1].forEach((sx) => [-1, 1].forEach((sy) => {
    add(new THREE.PlaneGeometry(flatZ, 3), M.antenna, (m) => {
      m.rotation.y = sx * Math.PI / 2;
      m.position.set(sx * (W / 2 + 0.06), sy * (H / 2 - 133.5), 0);
    });
    add(new THREE.PlaneGeometry(3, flatZ), M.antenna, (m) => {
      m.rotation.x = -sy * Math.PI / 2;
      m.position.set(sx * (W / 2 - 133.5), sy * (H / 2 + 0.06), 0);
    });
  }));

  // 5. 底部:USB-C 接口(胶囊)、两侧各一排扬声器/麦克风孔
  const onBottom = (geo, mat, x, lift = 0.05) => add(geo, [mat, mat, mat], (m) => {
    m.rotation.x = Math.PI / 2;           // 板的 +z 朝下(朝外),板的 y 对着机身厚度方向
    m.position.set(x, -H / 2 - lift, 0);
  });
  onBottom(slabGeometry(THREE, SQ.capsulePoints(54, 16, 20), { depth: 0.6, edge: 0.25, profileSteps: 2 }), M.hole, 0, -0.2);
  onBottom(slabGeometry(THREE, SQ.capsulePoints(34, 4.5, 12), { depth: 0.4, edge: 0.15, profileSteps: 2 }), M.portInner, 0, -0.05);
  for (let k = 0; k < 6; k++) {          // 孔要落在底边的直段上(|x| ≤ W/2 − 机身圆角)
    const hole = () => slabGeometry(THREE, SQ.circlePoints(4.2, 20), { depth: 0.6, edge: 0.2, profileSteps: 2 });
    onBottom(hole(), M.hole, -(44 + k * 8.5), -0.2);
    onBottom(hole(), M.hole, 44 + k * 8.5, -0.2);
  }

  // 6. 背面。背面朝 −z;从背后看,左边 = 模型的 +x
  const onBack = (geo, mat, x, y, zOuter, thick) => add(geo, [mat, mat, mat], (m) => {
    m.rotation.y = Math.PI;               // 板的 +z(前面)朝外
    m.position.set(x, y, zOuter + thick / 2);
  });
  if (genui) {
    // GenUI:横向胶囊形的摄像头模组(参考新一代 Pixel 的横条),居中靠上。
    // 隆起是背板自己鼓起来的(同一种雾蓝亮面玻璃),侧面是平滑的 S 形斜坡(bumpGeometry),不是直上直下的台阶;
    // 顶上只有一圈极细的抛光金属(宽 2.2),里面是黑色玻璃胶囊窗。
    // 窗里从左到右(从背后看)三颗镜头,右端是闪光灯、传感器和麦克风孔。
    const bw = Math.round(W * 0.84), bh = 132, bumpH = 9, slope = 16, ring = 2.2;
    const bx0 = 0, by0 = H / 2 - 56 - bh / 2;
    const at = (bx, by) => [bx0 - bx, by0 + by];                     // 从背后看的坐标(向右 bx、向上 by)→ 模型坐标
    add(bumpGeometry(THREE, SQ.capsulePoints(bw, bh, 40), { height: bumpH, slope }), [M.back, M.back], (m) => {
      m.rotation.y = Math.PI;
      m.position.set(bx0, by0, -hz + 0.4);                          // 底部埋进背板 0.4,交界处不打架
    });
    const top = -hz + 0.4 - bumpH;                                  // 隆起的顶面
    const tw = bw - 2 * slope, th = bh - 2 * slope;                  // 顶面大小
    onBack(slabGeometry(THREE, SQ.capsulePoints(tw, th, 40), { depth: 1.6, edge: 0.9, profileSteps: 6 }), M.camRing, bx0, by0, top - 1.0, 1.6);
    const ww = tw - 2 * ring, wh = th - 2 * ring;                    // 黑色玻璃窗:金属圈只露出 ring 宽
    onBack(slabGeometry(THREE, SQ.capsulePoints(ww, wh, 32), { depth: 0.8, edge: 0.3, profileSteps: 3 }), M.camWindow, bx0, by0, top - 1.15, 0.8);
    const win = top - 1.15;
    const ringD = wh - 22, gap = 6, lx0 = -ww / 2 + wh / 2 + 2;
    [0, 1, 2].forEach((k) => {
      const [x, y] = at(lx0 + k * (ringD + gap), 0);
      onBack(slabGeometry(THREE, SQ.circlePoints(ringD, 96), { depth: 2.4, edge: 0.6, profileSteps: 5 }), M.lensRing, x, y, win - 1.4, 2.4);
      onBack(slabGeometry(THREE, SQ.circlePoints(ringD * 0.84, 96), { depth: 0.6, edge: 0.25, profileSteps: 3 }), M.lens, x, y, win - 1.6, 0.6);
      onBack(slabGeometry(THREE, SQ.circlePoints(ringD * 0.48, 64), { depth: 0.4, edge: 0.15, profileSteps: 2 }), M.lens, x, y, win - 1.75, 0.4);
      onBack(slabGeometry(THREE, SQ.circlePoints(ringD * 0.22, 48), { depth: 0.3, edge: 0.1, profileSteps: 2 }), M.aperture, x, y, win - 1.85, 0.3);
    });
    const rx = lx0 + 3 * (ringD + gap) - gap / 2;                    // 镜头右边的空位
    onBack(slabGeometry(THREE, SQ.circlePoints(18, 48), { depth: 0.8, edge: 0.3, profileSteps: 3 }), M.flash, ...at(rx + 12, 12), win - 0.3, 0.8);
    onBack(slabGeometry(THREE, SQ.circlePoints(16, 48), { depth: 0.8, edge: 0.3, profileSteps: 3 }), M.lidar, ...at(rx + 12, -14), win - 0.3, 0.8);
    onBack(slabGeometry(THREE, SQ.circlePoints(4.5, 24), { depth: 0.5, edge: 0.15, profileSteps: 2 }), M.hole, ...at(rx + 32, 0), win - 0.1, 0.5);
  } else {
  // 旧手机:Pro 式的方形摄像头岛(圆角矩形),左上角
  const plate = Math.round(W * 0.5), off = 20;                      // 岛的边长约为机身宽的一半,离顶边、侧边 20
  const camX = W / 2 - off - plate / 2, camY = H / 2 - off - plate / 2;
  const plateR = Math.min(S.rBody - off, plate * 0.38);             // 与机身圆角同心,但不超过短边的 38%
  const at = (bx, by) => [camX - bx, camY + by];                    // 从背后看的坐标(向右 bx、向上 by)→ 模型坐标
  const plateauH = 6.5, ringH = 8.5;                                 // 比真机略薄(用户要求)
  onBack(slabGeometry(THREE, SQ.points(plate, plate, plateR, 40), { depth: plateauH + 1, edge: 3, profileSteps: 8 }),
    M.plateau, camX, camY, -hz - plateauH, plateauH + 1);
  const po = -hz - plateauH;                                         // 岛的外表面
  const step = plate * 0.236, ringD = plate * 0.435;
  [[-step, step], [-step, -step], [step, 0]].forEach(([bx, by]) => {   // 三颗镜头:左边上下两颗,右边中间一颗
    const [x, y] = at(bx, by);
    onBack(slabGeometry(THREE, SQ.circlePoints(ringD, 96), { depth: ringH + 1, edge: 2.2, profileSteps: 8 }), M.ring, x, y, po - ringH, ringH + 1);
    onBack(slabGeometry(THREE, SQ.circlePoints(ringD * 0.76, 96), { depth: 0.8, edge: 0.3, profileSteps: 3 }), M.lens, x, y, po - ringH - 0.3, 0.8);
    onBack(slabGeometry(THREE, SQ.circlePoints(ringD * 0.44, 64), { depth: 0.5, edge: 0.2, profileSteps: 2 }), M.lens, x, y, po - ringH - 0.55, 0.5);
    onBack(slabGeometry(THREE, SQ.circlePoints(ringD * 0.2, 48), { depth: 0.4, edge: 0.15, profileSteps: 2 }), M.aperture, x, y, po - ringH - 0.75, 0.4);
  });
  const flashD = plate * 0.1, lidarD = plate * 0.11;
  onBack(slabGeometry(THREE, SQ.circlePoints(flashD, 48), { depth: 1.2, edge: 0.4, profileSteps: 3 }), M.flash, ...at(step * 1.25, step * 1.3), po - 0.5, 1.2);
  onBack(slabGeometry(THREE, SQ.circlePoints(lidarD, 48), { depth: 1.2, edge: 0.4, profileSteps: 3 }), M.lidar, ...at(step * 1.25, -step * 1.3), po - 0.5, 1.2);
  onBack(slabGeometry(THREE, SQ.circlePoints(5, 24), { depth: 0.6, edge: 0.2, profileSteps: 2 }), M.hole, ...at(step * 0.42, step * 1.78), po - 0.15, 0.6);
  }

  // 7. 标志:只有 GenUI 手机有。宽 150,放在背面正中,读起来是正的(从背后看)
  if (genui && logo && logo.length) {
    const geo = new THREE.ShapeGeometry(logo, 16);
    const LOGO_W = 150;
    geo.scale(LOGO_W, LOGO_W, 1);
    add(geo, M.logo, (m) => { m.rotation.y = Math.PI; m.position.set(0, 0, -hz - 0.06); });
  }

  // ---------- 动作 ----------
  const baseEmissive = M.agentKey.emissiveIntensity;
  function setAgentGlow(k) {                // 只改按键自己透出的光
    if (!agentKey) return;
    M.agentKey.emissiveIntensity = baseEmissive * Math.max(0, k);
  }
  function setAgentPress(k) {
    if (!agentKey) return;
    agentKey.position.x = agentKey.userData.rest - 1.5 * Math.max(0, Math.min(1, k));
  }

  return { group, screenAnchor, screenOff, materials: M, spec: S, setAgentGlow, setAgentPress, hasAgentKey: !!agentKey };
}

/* ---------- 标志:把 SVG 读成 three.js 的形状,宽度归一为 1、以中心为原点、y 向上 ----------
 * SVGLoader 由调用方传入(three/addons/loaders/SVGLoader.js),phone3d.js 本身不依赖 addons。 */
export function logoShapesFromSVG(THREE, SVGLoader, svgText) {
  const data = new SVGLoader().parse(svgText);
  const shapes = data.paths.flatMap((p) => SVGLoader.createShapes(p));
  const box = new THREE.Box2();
  shapes.forEach((s) => s.extractPoints(8).shape.forEach((v) => box.expandByPoint(v)));
  const c = box.getCenter(new THREE.Vector2()), w = box.max.x - box.min.x || 1;
  const m = new THREE.Matrix3().set(1 / w, 0, -c.x / w, 0, -1 / w, c.y / w, 0, 0, 1);   // 缩放、居中、翻转 y
  const done = new Set();                                            // 相邻曲线可能共用端点,每个点只变换一次
  const xf = (curves) => curves.forEach((cv) => ['v0', 'v1', 'v2', 'v3'].forEach((k) => {
    const v = cv[k];
    if (v && !done.has(v)) { v.applyMatrix3(m); done.add(v); }
  }));
  shapes.forEach((s) => { xf(s.curves); s.holes.forEach((h) => xf(h.curves)); });
  return shapes;
}

/* ---------- 检测浏览器是否原生支持 Canvas 2D filter:
 * Chrome / Edge 原生支持 GPU 加速的高斯模糊,直接走原生路径以保持最佳画质;
 * 仅在不支持 ctx.filter 的浏览器(如 Safari)上回退到像素级分离模糊。 ---------- */
const HAS_CANVAS_FILTER = typeof CanvasRenderingContext2D !== 'undefined' && 'filter' in CanvasRenderingContext2D.prototype;

function blurCanvas(src, sigma) {
  const scale = sigma >= 8 ? 0.5 : 1;
  const w = Math.max(1, Math.round(src.width * scale));
  const h = Math.max(1, Math.round(src.height * scale));
  const r = Math.max(1, Math.round(sigma * scale));
  const work = document.createElement('canvas');
  work.width = w; work.height = h;
  const ctx = work.getContext('2d');
  ctx.drawImage(src, 0, 0, w, h);
  const img = ctx.getImageData(0, 0, w, h);
  const d = img.data, len = w * h;
  const a = new Float32Array(len * 4), b = new Float32Array(len * 4);
  for (let i = 0; i < len; i++) {
    const k = i * 4, al = d[k + 3] / 255;
    a[k] = d[k] * al; a[k + 1] = d[k + 1] * al; a[k + 2] = d[k + 2] * al; a[k + 3] = d[k + 3];
  }
  const div = 1 / (2 * r + 1);
  for (let pass = 0; pass < 3; pass++) {
    for (let y = 0; y < h; y++) {
      const row = y * w, first = row * 4, last = (row + w - 1) * 4;
      let s0 = 0, s1 = 0, s2 = 0, s3 = 0;
      for (let dx = -r; dx <= r; dx++) {
        const idx = (row + Math.max(0, Math.min(w - 1, dx))) * 4;
        s0 += a[idx]; s1 += a[idx + 1]; s2 += a[idx + 2]; s3 += a[idx + 3];
      }
      for (let x = 0; x < w; x++) {
        const out = (row + x) * 4;
        b[out] = s0 * div; b[out + 1] = s1 * div; b[out + 2] = s2 * div; b[out + 3] = s3 * div;
        const addIdx = x + r + 1 < w ? (row + x + r + 1) * 4 : last;
        const remIdx = x - r >= 0 ? (row + x - r) * 4 : first;
        s0 += a[addIdx] - a[remIdx]; s1 += a[addIdx + 1] - a[remIdx + 1];
        s2 += a[addIdx + 2] - a[remIdx + 2]; s3 += a[addIdx + 3] - a[remIdx + 3];
      }
    }
    for (let x = 0; x < w; x++) {
      const first = x * 4, last = ((h - 1) * w + x) * 4;
      let s0 = 0, s1 = 0, s2 = 0, s3 = 0;
      for (let dy = -r; dy <= r; dy++) {
        const idx = (Math.max(0, Math.min(h - 1, dy)) * w + x) * 4;
        s0 += b[idx]; s1 += b[idx + 1]; s2 += b[idx + 2]; s3 += b[idx + 3];
      }
      for (let y = 0; y < h; y++) {
        const out = (y * w + x) * 4;
        a[out] = s0 * div; a[out + 1] = s1 * div; a[out + 2] = s2 * div; a[out + 3] = s3 * div;
        const addIdx = y + r + 1 < h ? ((y + r + 1) * w + x) * 4 : last;
        const remIdx = y - r >= 0 ? ((y - r) * w + x) * 4 : first;
        s0 += b[addIdx] - b[remIdx]; s1 += b[addIdx + 1] - b[remIdx + 1];
        s2 += b[addIdx + 2] - b[remIdx + 2]; s3 += b[addIdx + 3] - b[remIdx + 3];
      }
    }
  }
  for (let i = 0; i < len; i++) {
    const k = i * 4, al = a[k + 3];
    if (al > 0.5) {
      const inv = 255 / al;
      d[k] = Math.min(255, Math.round(a[k] * inv));
      d[k + 1] = Math.min(255, Math.round(a[k + 1] * inv));
      d[k + 2] = Math.min(255, Math.round(a[k + 2] * inv));
      d[k + 3] = Math.min(255, Math.round(al));
    } else {
      d[k] = d[k + 1] = d[k + 2] = d[k + 3] = 0;
    }
  }
  ctx.putImageData(img, 0, 0);
  const dst = document.createElement('canvas');
  dst.width = src.width; dst.height = src.height;
  const dctx = dst.getContext('2d');
  dctx.imageSmoothingEnabled = true;
  dctx.imageSmoothingQuality = 'high';
  dctx.drawImage(work, 0, 0, dst.width, dst.height);
  return dst;
}

/* ---------- 落在背后的柔和投影(不随手机转动;位置、宽度由调用方按手机的朝向更新) ---------- */
export function createShadow(THREE) {
  const S = readSpec();
  const raw = document.createElement('canvas');
  raw.width = 512; raw.height = 1024;
  const g = raw.getContext('2d');
  if (HAS_CANVAS_FILTER) g.filter = 'blur(56px)';
  g.fillStyle = '#000';
  const path = new Path2D(SQ.path(128, 150, 256, 724, 70));
  g.fill(path);
  const c = HAS_CANVAS_FILTER ? raw : blurCanvas(raw, 56);
  const t = new THREE.CanvasTexture(c);
  const mesh = new THREE.Mesh(new THREE.PlaneGeometry(1, 1),
    new THREE.MeshBasicMaterial({ map: t, color: '#18202c', opacity: 0.42, depthWrite: false, depthTest: false, toneMapped: false,
      // 不标 transparent:这样它和不透明物体一起、按 renderOrder 最先画,手机永远盖在它上面
      // (标成 transparent 会排到手机之后,手机转动时背板穿到投影面后面,会被投影盖出一道斜线)
      transparent: false, blending: THREE.CustomBlending, blendSrc: THREE.SrcAlphaFactor, blendDst: THREE.OneMinusSrcAlphaFactor }));
  mesh.renderOrder = -10;
  /* 跟随手机:phone 是 createPhone 的返回值 */
  /* 与 2D 的 .pshadow 一致:宽为机身的 86%,上缘在 12% 处、下缘超出 3% */
  mesh.follow = (phone, { offsetY = -66, behind = 70 } = {}) => {
    const r = phone.group.rotation, p = phone.group.position, sc = phone.group.scale.x;
    const w = (S.W * Math.abs(Math.cos(r.y)) + S.depth * Math.abs(Math.sin(r.y))) * sc * 0.86;
    mesh.scale.set(w * 2, S.H * sc * 0.91 * 1.414, 1);
    mesh.position.set(p.x, p.y + offsetY * sc, p.z - behind * sc);
  };
  return mesh;
}

/* ---------- 条形灯影棚:给亮面金属和亮面玻璃反射用的环境 ----------
 * 拍亮面产品的布光:四周是暗的(深灰的棚),几盏又长又窄的条形灯和一块大的渐变柔光板。
 * 镜面反射出来就是"暗底上几道锐利的白光":中框的弧形边上一条条细长的高光,平的背板上一片由亮到暗的柔和渐变。
 * 世界坐标:镜头在 +z,手机在原点,y 向上。单位随意(PMREM 只看方向)。 */
const GLOSS_ENV_INTENSITY = 0.66;
function createGlossEnvironment(THREE, pmrem) {
  const scene = new THREE.Scene();
  const R = 15;                                   // 棚是边长 30 的方盒子
  // 墙:竖向渐变的底(上亮下暗:平的背板、侧面上是一片上亮下暗的柔和渐变),上面再画几块柔光箱(柔边的圆角矩形)。
  // 坐标 0..1,从墙里面看左上为原点
  const wall = (k, [top, bottom], boxes = []) => {
    const c = document.createElement('canvas'); c.width = c.height = 512;
    const g = c.getContext('2d'), lg = g.createLinearGradient(0, 0, 0, 512);
    lg.addColorStop(0, `rgb(${top},${top},${top})`); lg.addColorStop(1, `rgb(${bottom},${bottom},${bottom})`);
    g.fillStyle = lg; g.fillRect(0, 0, 512, 512);
    if (boxes.length) {
      if (HAS_CANVAS_FILTER) {
        g.filter = 'blur(30px)';
        boxes.forEach(([x, y, w, h, v = 255]) => {
          g.fillStyle = `rgb(${v},${v},${v})`;
          g.fill(new Path2D(SQ.path(x * 512, y * 512, w * 512, h * 512, Math.min(w, h) * 512 * 0.3)));
        });
      } else {
        const boxCanvas = document.createElement('canvas');
        boxCanvas.width = boxCanvas.height = 512;
        const bg = boxCanvas.getContext('2d');
        boxes.forEach(([x, y, w, h, v = 255]) => {
          bg.fillStyle = `rgb(${v},${v},${v})`;
          bg.fill(new Path2D(SQ.path(x * 512, y * 512, w * 512, h * 512, Math.min(w, h) * 512 * 0.3)));
        });
        g.drawImage(blurCanvas(boxCanvas, 30), 0, 0);
      }
    }
    const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace;
    return new THREE.MeshBasicMaterial({ map: t, color: new THREE.Color(1, 1, 1).multiplyScalar(k), side: THREE.DoubleSide });
  };
  const put = (geo, mat, pos, up = [0, 1, 0]) => {
    const m = new THREE.Mesh(geo, mat);
    m.position.set(...pos); m.up.set(...up); m.lookAt(0, 0, 0); scene.add(m);
  };
  const W = new THREE.PlaneGeometry(2 * R, 2 * R);
  put(W, wall(5, [150, 40], [[0.06, 0.06, 0.36, 0.34]]), [0, 0, R]);                   // 镜头背后
  put(W, wall(5, [190, 18], [[0.7, 0.1, 0.22, 0.3, 230]]), [-R, 0, 0]);                 // 左
  put(W, wall(5, [180, 18], [[0.08, 0.14, 0.2, 0.28, 210]]), [R, 0, 0]);                // 右
  put(W, wall(6, [170, 170], [[0.25, 0.15, 0.5, 0.35]]), [0, R, 0], [0, 0, -1]);        // 顶
  put(W, wall(1.6, [150, 150]), [0, -R, 0], [0, 0, 1]);                                 // 地面:白色无缝背景纸的回光
  put(W, wall(5, [70, 20]), [0, 0, -R]);                                                // 手机背后
  // 条形灯:又长又窄、很亮。弧形边、侧面、按键上一道道锐利的白光就是它们
  const strip = (w, h, k, pos, up) => put(new THREE.PlaneGeometry(w, h),
    new THREE.MeshBasicMaterial({ color: new THREE.Color(1, 1, 1).multiplyScalar(k), side: THREE.DoubleSide }), pos, up);
  strip(1.5, 26, 16, [-14.4, 0, 2]);              // 左侧竖条
  strip(1.3, 26, 13, [14.4, 0, -2]);              // 右侧竖条(稍靠后)
  strip(26, 1.3, 14, [0, 14.4, 4], [0, 0, -1]);   // 顶上横条
  strip(1.1, 24, 11, [11, 0, 14.4]);              // 镜头背后右边的竖条
  strip(1.2, 24, 10, [-5, 0, -14.4]);             // 手机背后的竖条
  strip(24, 0.9, 6, [0, -7, 14.4]);               // 镜头背后偏低的横条:下端的弧形边
  const env = pmrem.fromScene(scene, 0.008, 0.1, 100).texture;
  scene.traverse((o) => { o.geometry?.dispose(); if (o.material) { o.material.map?.dispose(); o.material.dispose(); } });
  return env;
}

/* ---------- 摄影棚:白色环境光 + 一盏柔和的主光。颜色管理与色调映射 ----------
 * 另外建一个条形灯影棚(见上),只给 GenUI 手机的亮面部分反射;要先调用本函数,再 createPhone()。 */
export function setupStudio(THREE, renderer, scene, RoomEnvironment) {
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.NeutralToneMapping;
  renderer.toneMappingExposure = 1.0;
  const pmrem = new THREE.PMREMGenerator(renderer);
  scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
  scene.environmentIntensity = 0.62;     // 白色影棚的环境光偏强,调到让雾蓝机身看上去就是主题色 #95aec5
  GLOSS_ENV = createGlossEnvironment(THREE, pmrem);
  const key = new THREE.DirectionalLight('#ffffff', 0.75);
  key.position.set(-900, 1400, 2200);
  scene.add(key);
  const rim = new THREE.DirectionalLight('#eef3f8', 0.45);
  rim.position.set(1600, 400, -1200);
  scene.add(rim);
  return { pmrem, key, rim, glossEnv: GLOSS_ENV };
}
