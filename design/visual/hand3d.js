/* GenUI 视频里的手(唯一来源)。模型是 W3C 沉浸式网页工作组发布的通用手部模型(assets/models/hand/,MIT 许可,
 * 2026-11-18 经用户批准下载),带 25 个关节。这里负责:读模型、换成皮肤材质、按关节角度摆姿势、把手放到手机上。
 *
 * 用法:
 *   import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
 *   const hand = await loadHand(THREE, GLTFLoader, url);    // url → assets/models/hand/right.glb
 *   hand.holdPhone(phone, { mirror: false });              // 右手握住手机(phone = phone3d.js 的 createPhone 返回值),
 *                                                          // 拇指贴在右侧 Agent 键上;mirror: true 变成左手,拇指在左侧
 *   hand.thumb({ lift: 0..1, press: 0..1 });               // 拇指抬离按键 / 按下(每帧调用)
 *   hand.holder.position.set(x, y, z);                      // 整只手相对握持位置的偏移(手伸进来、离开画面时用)
 *   hand.root.visible = false;                             // 不需要手的镜头
 *
 * 单位:1 = 1 CSS 像素,和 phone3d.js 一致(机身 900 高 = 真机 149.6 毫米,手按真实比例放大到 6016 倍)。
 *
 * 摆姿势的办法:每根手指的弯曲轴 = 手指方向 × 掌心法线(在模型的静止姿势里量出来),
 * 于是"弯 30 度"对每个关节都是同一个意思,和模型内部的坐标约定无关。
 */

export const PX_PER_M = 6016;

/* 皮肤(2026-11-18 第三版:用户说看不到指甲、褶皱,手心手背没有颜色差)。模型本身没有贴图,这里在着色器里画:
 *   - 手心手背颜色不同:掌心一侧明显浅、偏粉,手背一侧深一些、偏暖;指尖、指关节发红(每个顶点的 aTone);
 *   - 指甲:末节手背一侧一块圆头的甲片,甲床淡粉、根部一弯浅色的半月、前端发白,边缘一道细沟,比皮肤光滑(aNailUV 给出
 *     每一点离指尖多远、偏离中线多远,在像素里画出清楚的轮廓);
 *   - 褶皱:手背一侧每个指关节上几道细纹,掌心一侧每个关节两道深一点的折痕(aJoint:离最近关节的距离、朝手背还是掌心);
 *   - 皮肤表面:细小的凹凸和颜色斑驳,用跟着手走的三维噪声(按静止姿势的位置取,所以手动起来纹理不滑动);
 *   - 不穿模:每个顶点算到手机外壳(圆角盒子 + 侧面的 Agent 键)的距离,进到里面就推回表面,像手指压在机身上。 */
const SKIN_GLSL = `
float skHash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float skNoise(vec3 x) {
  vec3 i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f);
  return mix(mix(mix(skHash(i), skHash(i + vec3(1, 0, 0)), f.x), mix(skHash(i + vec3(0, 1, 0)), skHash(i + vec3(1, 1, 0)), f.x), f.y),
             mix(mix(skHash(i + vec3(0, 0, 1)), skHash(i + vec3(1, 0, 1)), f.x), mix(skHash(i + vec3(0, 1, 1)), skHash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
vec3 skPerturb(vec3 surf_pos, vec3 surf_norm, vec2 dHdxy, float faceDir) {
  vec3 sx = normalize(dFdx(surf_pos)), sy = normalize(dFdy(surf_pos));
  vec3 r1 = cross(sy, surf_norm), r2 = cross(surf_norm, sx);
  float det = dot(sx, r1) * faceDir;
  vec3 grad = sign(det) * (dHdxy.x * r1 + dHdxy.y * r2);
  return normalize(abs(det) * surf_norm - grad);
}`;
const COLLIDE_GLSL = `
uniform mat4 uToPhone; uniform mat4 uFromPhone; uniform vec4 uBody; uniform vec4 uKey; uniform float uCollide;
float skBox(vec3 p) {                       // 机身:xy 圆角矩形(半宽、半高、圆角)拉伸出厚度,背面边缘倒圆。
  // 手只会在机身背后和两侧,所以把机身当成"一直延伸到屏幕前面":进到里面的部分只往背后或侧面推,
  // 不会被推到屏幕正面上(那样会在屏幕上贴出一片皮肤)
  float e = 6.0;
  vec2 q = abs(p.xy) - (uBody.xy - uBody.z);
  float d2 = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - uBody.z + e;
  vec2 w = vec2(d2, -p.z - (uBody.w - e));
  float d = min(max(w.x, w.y), 0.0) + length(max(w, 0.0)) - e;
  if (uKey.w > 0.5) {                       // 右侧的 Agent 键
    vec3 k = abs(p - vec3(uKey.x, uKey.y, 0.0)) - vec3(2.6, 56.0, 7.0);
    d = min(d, length(max(k, 0.0)) + min(max(k.x, max(k.y, k.z)), 0.0) - 1.2);
  }
  return d;
}`;

function skinMaterial(THREE) {
  const m = new THREE.MeshPhysicalMaterial({
    color: '#c9a291', roughness: 0.58, metalness: 0, specularIntensity: 0.4,
    sheen: 0.3, sheenRoughness: 0.6, sheenColor: new THREE.Color('#d4a398'),
    clearcoat: 0.06, clearcoatRoughness: 0.5,
  });
  m.userData.uniforms = {
    uToPhone: { value: new THREE.Matrix4() }, uFromPhone: { value: new THREE.Matrix4() },
    uBody: { value: new THREE.Vector4(214, 450, 117, 23) }, uKey: { value: new THREE.Vector4(216, 144, 0, 0) }, uCollide: { value: 0 },
  };
  m.onBeforeCompile = (sh) => {
    Object.assign(sh.uniforms, m.userData.uniforms);
    sh.vertexShader = sh.vertexShader
      .replace('#include <common>', `#include <common>
attribute vec3 aTone; attribute vec3 aNailUV; attribute vec2 aNailSz; attribute vec3 aJoint; attribute vec3 aPalm; varying vec3 vTone; varying vec3 vNailUV; varying vec2 vNailSz; varying vec3 vJoint; varying vec3 vPalm; varying vec3 vRest; varying float vContact;${COLLIDE_GLSL}`)
      .replace('#include <skinning_vertex>', `#include <skinning_vertex>
vTone = aTone; vNailUV = aNailUV; vNailSz = aNailSz; vJoint = aJoint; vPalm = aPalm; vRest = position * ${PX_PER_M.toFixed(1)};
vContact = 0.0;
if (uCollide > 0.5) {
  vec3 pp = (uToPhone * vec4(transformed, 1.0)).xyz;
  float d = skBox(pp), m = 1.2, k = 8.0;
  if (d < m + 6.0 * k) {                    // 柔和地推(k 越大过渡越宽):离表面越近推得越少,接缝不会出现锯齿
    vec2 h = vec2(1.5, 0.0);
    vec3 n = normalize(vec3(skBox(pp + h.xyy) - skBox(pp - h.xyy), skBox(pp + h.yxy) - skBox(pp - h.yxy), skBox(pp + h.yyx) - skBox(pp - h.yyx)));
    float dd = m + k * log(1.0 + exp((d - m) / k));
    pp += n * (dd - d);
    transformed = (uFromPhone * vec4(pp, 1.0)).xyz;
    // 压在机身上的那片皮肤:法线转向机身表面的方向(像软组织贴着机身被压平),不再沿用原来的弧面明暗,边界不显得像被切开
    #ifndef FLAT_SHADED
    float pushK = clamp((dd - d) / 10.0, 0.0, 1.0) * 0.9;
    vNormal = normalize(mix(vNormal, normalize(normalMatrix * normalize(mat3(uFromPhone) * n)), pushK));
    #endif
    vContact = exp(-max(dd - 1.2, 0.0) / 7.0);                     // 越贴近机身,接触阴影越深
  }
}`);
    sh.fragmentShader = sh.fragmentShader
      .replace('#include <common>', `#include <common>
varying vec3 vTone; varying vec3 vNailUV; varying vec2 vNailSz; varying vec3 vJoint; varying vec3 vPalm; varying vec3 vRest; varying float vContact;${SKIN_GLSL}
// ——— 指甲(单位毫米,照用户的手部特写):短而宽,盖住指尖大半个宽度;甲片半透明的粉米色,根部一道甲上皮(细的深色线)
//     和一弯浅色半月,两侧是皮肤的甲沟;最前端只有约 1 毫米半透明发白的游离缘;表面有很淡的纵纹,很亮
// along 从这根手指最前端往回量(负数),lat 偏离甲面中线,dor 朝手背的程度
float skNailMask(vec3 n, vec2 sz, out float lun, out float tipE, out float cut, out float side) {
  // 每根手指自己的大小(用户):长度差不多,拇指略长;拇指最宽,食指、中指、无名指窄一些,小指最窄;都是偏长的,不是正方形
  float along = n.x, lat = abs(n.y), dor = n.z, hw = sz.x, base = -sz.y;
  float prox = base + 2.4 * (lat / hw) * (lat / hw);
  float inside = smoothstep(0.32, 0.55, dor) * (1.0 - smoothstep(hw - 0.7, hw + 0.1, lat));
  float m = inside * smoothstep(prox - 0.2, prox + 0.4, along);
  cut = inside * exp(-((along - prox + 0.35) / 0.35) * ((along - prox + 0.35) / 0.35));       // 甲上皮:甲根外面一道细线
  side = smoothstep(0.32, 0.55, dor) * exp(-((lat - hw) / 0.6) * ((lat - hw) / 0.6)) * smoothstep(prox, prox + 2.0, along);   // 两侧甲沟
  lun = m * (1.0 - smoothstep(prox + 0.6, prox + 1.6, along)) * (1.0 - smoothstep(hw * 0.4, hw * 0.75, lat));
  tipE = m * smoothstep(-0.32, -0.12, along) * 0.45;                                // 游离缘几乎没有:只在最前端一道很淡的细边(用户)
  return m;
}
// ——— 褶皱(单位毫米):d 离最近指关节,dor 朝手背(+)还是掌心(-),j 是哪个关节(1 掌指、2 近节、3 远节;0 不在手指上)
float skCrease(vec3 jt, out float palmar) {
  float d = jt.x, dor = jt.y, j = jt.z;
  float on = step(0.5, j);
  float sc = j < 1.5 ? 0.85 : (j < 2.5 ? 1.0 : 0.62);                    // 中间那个关节的皱纹最大
  float arc = 8.0 * acos(clamp(dor, -1.0, 1.0));                          // 离手背中线的弧长
  float e = length(vec2(d / (5.2 * sc), arc / (6.5 * sc)));               // 椭圆的一团
  float bend = d + 1.6 * sc * (arc / 6.5) * (arc / 6.5) + (skNoise(vec3(d * 0.4, arc * 0.4, j * 7.0)) - 0.5) * 1.1;
  float lines = pow(0.5 + 0.5 * cos(6.2832 * bend / (1.05 * sc)), 5.0) * mix(0.35, 1.0, skNoise(vec3(floor(bend / (1.05 * sc)), arc * 0.3, j)));
  float dorsal = on * smoothstep(0.05, 0.4, dor) * (1.0 - smoothstep(0.65, 1.15, e)) * lines;
  // 掌心一侧:近节关节两道、远节一道、指根(掌指)一道比较深的折痕
  float p2 = exp(-((d - 0.9) / 0.3) * ((d - 0.9) / 0.3)) + exp(-((d + 0.9) / 0.3) * ((d + 0.9) / 0.3));
  float p1 = exp(-(d / 0.35) * (d / 0.35));
  palmar = on * smoothstep(0.05, 0.4, -dor) * (j > 1.5 && j < 2.5 ? p2 : p1 * 1.15) * (1.0 - smoothstep(4.0, 6.0, arc * 0.5 + abs(d)));
  return dorsal;
}
// ——— 皮肤上很细的交叉纹(手背、手掌都有),线是断断续续的
float skHatch(vec3 p) {
  float k = 6.2832 / 9.0;                                                 // 约 1.5 毫米一道
  float n = skNoise(p * 0.05) * 6.0;
  float a = pow(1.0 - abs(sin(dot(p, normalize(vec3(0.8, 0.5, 0.33))) * k + n)), 14.0);
  float b = pow(1.0 - abs(sin(dot(p, normalize(vec3(-0.45, 0.85, 0.3))) * k + n * 0.8)), 14.0);
  return (a + b) * smoothstep(0.35, 0.75, skNoise(p * 0.03 + 3.1));
}
// ——— 掌纹:感情线、智慧线、生命线(掌面坐标 u 从手腕 0 到指根 1,v 从食指侧 -1 到小指侧 +1;w = 1 在手掌心一侧)
float skPalmLines(vec3 pm) {
  float u = pm.x, v = pm.y;
  if (pm.z < 0.5) return 0.0;
  float heart = abs(u - (0.80 - 0.09 * (v - 0.3) + 0.03 * (v - 0.3) * (v - 0.3))) * 95.0;
  heart = exp(-(heart / 0.7) * (heart / 0.7)) * step(-0.45, v) * step(v, 1.12);
  float head = abs(u - (0.70 - 0.11 * (v + 1.05))) * 95.0;
  head = exp(-(head / 0.6) * (head / 0.6)) * step(-1.05, v) * step(v, 0.65);
  float lr = length(vec2((v + 1.05) / 0.62, (u - 0.1) / 0.6));
  float life = abs(lr - 1.0) * 0.6 * 95.0;
  life = exp(-(life / 0.75) * (life / 0.75)) * step(-1.02, v) * step(0.1, u) * step(u, 0.74);
  return clamp(heart + head + life, 0.0, 1.0) * mix(0.6, 1.0, skNoise(vec3(u * 40.0, v * 40.0, 1.0)));
}
// ——— 手背的浅静脉:几条分叉的淡蓝色,只在手背上
float skVein(vec3 p, vec3 pm) {
  if (pm.z > -0.5) return 0.0;
  float r = 1.0 - abs(skNoise(p * 0.012) * 2.0 - 1.0);
  return pow(r, 18.0) * smoothstep(0.15, 0.45, pm.x) * (1.0 - smoothstep(0.75, 0.95, pm.x));
}`)
      .replace('#include <color_fragment>', `#include <color_fragment>
float skMottle = skNoise(vRest * 0.045) * 0.6 + skNoise(vRest * 0.11) * 0.4;
diffuseColor.rgb *= vTone * mix(0.93, 1.05, skMottle);
float skPalm; float skDors = skCrease(vJoint, skPalm);
float skHt = skHatch(vRest), skPl = skPalmLines(vPalm), skVn = skVein(vRest, vPalm);
diffuseColor.rgb *= 1.0 - 0.26 * skDors - 0.34 * skPalm - 0.07 * skHt - 0.3 * skPl;
diffuseColor.rgb = mix(diffuseColor.rgb, diffuseColor.rgb * vec3(0.94, 0.8, 0.78), clamp(skDors + skPalm + skPl, 0.0, 1.0) * 0.5);
diffuseColor.rgb = mix(diffuseColor.rgb, diffuseColor.rgb * vec3(0.86, 0.9, 1.02), skVn * 0.5);
float skLun, skTip, skCut, skSide; float skNail = skNailMask(vNailUV, vNailSz, skLun, skTip, skCut, skSide);
skNail = 0.0; skLun = 0.0; skTip = 0.0; skCut = 0.0; skSide = 0.0;   // 2026-11-18 用户:不要指甲(指甲的画法保留在 skNailMask 里,去掉这一行就恢复)
float skStri = 0.5 + 0.5 * sin(vNailUV.y * 7.0 + skNoise(vec3(vNailUV.y * 3.0, vNailUV.x * 0.2, 2.0)) * 2.0);   // 很淡的纵纹
vec3 skNailC = diffuseColor.rgb * vec3(1.04, 0.96, 0.95) * mix(0.97, 1.03, skStri) + vec3(0.05, 0.045, 0.04);  // 半透明:透着下面的肉色
skNailC = mix(skNailC, vec3(0.93, 0.85, 0.82), 0.55 * skLun);
skNailC = mix(skNailC, vec3(0.95, 0.92, 0.86), 0.85 * skTip);
diffuseColor.rgb = mix(diffuseColor.rgb, skNailC, skNail);
diffuseColor.rgb *= 1.0 - 0.3 * skCut - 0.18 * skSide;
diffuseColor.rgb *= 1.0 - 0.32 * vContact;                                   // 和机身接触的地方:柔和的接触阴影`)
      .replace('#include <roughnessmap_fragment>', `#include <roughnessmap_fragment>
float skFine = skNoise(vRest * 0.42) * 0.65 + skNoise(vRest * 0.9) * 0.35;
roughnessFactor = mix(roughnessFactor * mix(0.9, 1.08, skFine), 0.14, skNail);`)
      .replace('#include <lights_physical_fragment>', `#include <lights_physical_fragment>
#ifdef USE_CLEARCOAT
material.clearcoat = mix(material.clearcoat, 0.9, skNail);            // 指甲很亮
material.clearcoatRoughness = mix(material.clearcoatRoughness, 0.08, skNail);
#endif`)
      .replace('#include <normal_fragment_maps>', `#include <normal_fragment_maps>
float skH = (skNoise(vRest * 0.3) * 0.75 + skNoise(vRest * 0.75) * 0.25) * (1.0 - skNail) * 0.32 - (0.9 * skDors + 1.3 * skPalm + 0.25 * skHt + 1.0 * skPl) + 0.9 * skNail - 0.6 * skCut + 0.5 * skVn;
normal = skPerturb(-vViewPosition, normal, vec2(dFdx(skH), dFdy(skH)), faceDirection);`);
  };
  m.customProgramCacheKey = () => 'genui-skin-v15';
  return m;
}

/* 前臂:模型只到手腕,从侧面、背面看得到切开的截面。把手腕末端最后 12 毫米的顶点沿前臂方向拉长到 28 厘米、
 * 并往肘部略微变粗,直接用模型自己的网格长出前臂,所以没有接缝。末端在画面外。 */
function addForearm(THREE, mesh) {
  const g = mesh.geometry, P = g.attributes.position, bones = mesh.skeleton.bones, inv = mesh.skeleton.boneInverses;
  const at = (name) => new THREE.Vector3().setFromMatrixPosition(inv[bones.findIndex((b) => b.name === name)].clone().invert());
  const W = at('wrist'), M = at('middle-finger-phalanx-proximal');
  const d = new THREE.Vector3().subVectors(W, M).normalize();                     // 指向肘部
  const v = new THREE.Vector3();
  let maxP = -Infinity;
  for (let i = 0; i < P.count; i++) { v.fromBufferAttribute(P, i); maxP = Math.max(maxP, v.clone().sub(W).dot(d)); }
  const from = maxP - 0.012, LEN = 0.28;
  // 截面中心:末端那一圈顶点的平均位置
  const c = new THREE.Vector3(); let n = 0;
  for (let i = 0; i < P.count; i++) { v.fromBufferAttribute(P, i); if (v.clone().sub(W).dot(d) > maxP - 0.003) { c.add(v); n++; } }
  c.divideScalar(n);
  for (let i = 0; i < P.count; i++) {
    v.fromBufferAttribute(P, i);
    const t = Math.max(0, Math.min(1, (v.clone().sub(W).dot(d) - from) / 0.012));
    if (t <= 0) continue;
    const q = t * t * (3 - 2 * t);
    const r = v.clone().sub(c); r.sub(d.clone().multiplyScalar(r.dot(d)));            // 离中轴的径向
    v.add(d.clone().multiplyScalar(LEN * q)).add(r.multiplyScalar(0.25 * q));
    P.setXYZ(i, v.x, v.y, v.z);
  }
  P.needsUpdate = true;
  g.computeVertexNormals();
  g.computeBoundingSphere();
}

/* 每个顶点的属性(按静止姿势算):肤色倍数 aTone;指甲坐标 aNailUV(离指尖多远、偏离甲面中线多远、朝手背的程度,毫米);
 * 关节 aJoint(离最近指关节的距离、朝手背还是掌心、是否在手指上)。坐标是模型绑定时的空间(米),乘 1000 换成毫米。 */
function skinAttributes(THREE, mesh) {
  const g = mesh.geometry, P = g.attributes.position, N = g.attributes.normal, J = g.attributes.skinIndex, Wt = g.attributes.skinWeight;
  const bones = mesh.skeleton.bones, inv = mesh.skeleton.boneInverses;
  const at = (name) => { const i = bones.findIndex((b) => b.name === name); return new THREE.Vector3().setFromMatrixPosition(inv[i].clone().invert()); };
  const wrist = at('wrist'), idx = at('index-finger-phalanx-proximal'), pky = at('pinky-finger-phalanx-proximal');
  const palm = new THREE.Vector3().subVectors(idx, wrist).cross(new THREE.Vector3().subVectors(pky, wrist)).normalize();   // 右手:朝掌心
  // 每根手指的关节链:掌指关节、近节、远节关节、指尖
  const F = {
    thumb: ['thumb-phalanx-proximal', 'thumb-phalanx-distal', 'thumb-tip'],
    ...Object.fromEntries(['index', 'middle', 'ring', 'pinky'].map((f) => [f, [f + '-finger-phalanx-proximal', f + '-finger-phalanx-intermediate', f + '-finger-phalanx-distal', f + '-finger-tip']])),
  };
  const chain = Object.fromEntries(Object.entries(F).map(([f, names]) => [f, names.map(at)]));
  const fingerOf = (name) => Object.keys(F).find((f) => name.startsWith(f));
  const tone = new Float32Array(P.count * 3), nail = new Float32Array(P.count * 3), nailSz = new Float32Array(P.count * 2), joint = new Float32Array(P.count * 3), palmUV = new Float32Array(P.count * 3);
  const midM = at('middle-finger-phalanx-proximal');
  const PU = new THREE.Vector3().subVectors(midM, wrist).normalize(), PL = midM.distanceTo(wrist);
  const PV = new THREE.Vector3().subVectors(pky, idx); PV.sub(PU.clone().multiplyScalar(PV.dot(PU))).normalize();
  const PH = Math.abs(pky.clone().sub(idx).dot(PV)) / 2, PC = idx.clone().add(pky).multiplyScalar(0.5).sub(wrist).dot(PV);
  // 指尖是圆头的。先量每根手指肉的最前端(末节上沿"远节 → 指尖"方向最远的点),
  // 再把指尖的轮廓当成一段圆弧:偏离中线 l 毫米处,肉的最前端往回缩 R - sqrt(R² - l²)。
  // 指甲坐标从这条圆弧往回量,所以发白的游离缘沿着圆头一样宽
  const front = {}, TIP_R = { thumb: 7.5, index: 6.0, middle: 6.2, ring: 5.9, pinky: 5.0 };
  // 指甲大小(半宽, 长),毫米:拇指 9.4 宽 × 11 长;食指、中指、无名指约 7.5 宽 × 10 长;小指 6.2 宽 × 9.4 长
  const NAIL = { thumb: [4.7, 11.0], index: [3.75, 10.0], middle: [3.85, 10.2], ring: [3.65, 9.9], pinky: [3.1, 9.4] };
  for (let i = 0; i < P.count; i++) {
    let best = 0, bw = -1;
    for (let k = 0; k < 4; k++) { const w = Wt.getComponent(i, k); if (w > bw) { bw = w; best = J.getComponent(i, k); } }
    const name = bones[best].name, f = fingerOf(name);
    if (!f || !(name.endsWith('distal') || name.endsWith('tip'))) continue;
    const c = chain[f], tip = c[c.length - 1], dist = c[c.length - 2];
    const a = new THREE.Vector3().subVectors(tip, dist).normalize();
    front[f] = Math.max(front[f] ?? -1, new THREE.Vector3().fromBufferAttribute(P, i).sub(tip).dot(a) * 1000);
  }
  const tipEnd = (f, l) => { const R = TIP_R[f] || 7, q = Math.min(Math.abs(l), R); return (front[f] ?? 0) - (R - Math.sqrt(R * R - q * q)); };
  const v = new THREE.Vector3(), n = new THREE.Vector3(), t1 = new THREE.Vector3(), t2 = new THREE.Vector3();
  const dorsalOf = (axis) => palm.clone().negate().sub(axis.clone().multiplyScalar(-palm.dot(axis))).normalize();
  for (let i = 0; i < P.count; i++) {
    v.fromBufferAttribute(P, i); n.fromBufferAttribute(N, i);
    let best = 0, bw = -1;
    for (let k = 0; k < 4; k++) { const w = Wt.getComponent(i, k); if (w > bw) { bw = w; best = J.getComponent(i, k); } }
    const name = bones[best].name, f = fingerOf(name);
    const palmSide = n.dot(palm);                                     // >0 掌心一侧
    // 肤色:掌心浅、偏粉;手背深一些、偏暖(两边差得要看得出来)
    let r = 1, gg = 1, b = 1;
    if (palmSide > 0) { const k = Math.min(1, palmSide * 1.4); r *= 1 + 0.09 * k; gg *= 1 - 0.03 * k; b *= 1 - 0.05 * k; }       // 掌心:明显偏粉、偏红
    else { const k = Math.min(1, -palmSide * 1.4); r *= 1 - 0.05 * k; gg *= 1 - 0.09 * k; b *= 1 - 0.14 * k; }                    // 手背:米色、偏暖
    // 掌面坐标:u 从手腕 0 到指根 1,v 从食指侧 -1 到小指侧 +1;只给手掌(掌骨、手腕)上的点
    { const rel = v.clone().sub(wrist); const u = rel.dot(PU) / PL, vv = (rel.dot(PV) - PC) / PH;
      palmUV[3 * i] = u; palmUV[3 * i + 1] = vv; palmUV[3 * i + 2] = /metacarpal|wrist/.test(name) ? (palmSide > 0.3 ? 1 : palmSide < -0.3 ? -1 : 0) : 0; }
    if (f) {
      const c = chain[f], tip = c[c.length - 1], dist = c[c.length - 2];
      // 指尖发红(掌心一侧更明显)
      const dt = v.distanceTo(tip);
      if (dt < 0.02) { const k = (1 - dt / 0.02) * (palmSide > 0 ? 1 : 0.5); r *= 1 + 0.04 * k; gg *= 1 - 0.07 * k; b *= 1 - 0.06 * k; }
      // 指甲坐标:只在末节
      if (name.endsWith('distal') || name.endsWith('tip')) {
        const a = t1.subVectors(tip, dist).normalize(), dorsal = dorsalOf(a), lat = t2.crossVectors(a, dorsal).normalize();
        const rel = v.clone().sub(tip), along = rel.dot(a);
        const radial = v.clone().sub(tip.clone().sub(a.clone().multiplyScalar(0.005)));          // 从指尖往回 5 毫米处的轴线量
        radial.sub(a.clone().multiplyScalar(radial.dot(a)));
        nail[3 * i] = along * 1000 - tipEnd(f, rel.dot(lat) * 1000); nail[3 * i + 1] = rel.dot(lat) * 1000; nail[3 * i + 2] = radial.lengthSq() > 1e-10 ? radial.normalize().dot(dorsal) : 0;   // along 从这一处圆头的最前端往回量
        nailSz[2 * i] = NAIL[f][0]; nailSz[2 * i + 1] = NAIL[f][1];
      }
      // 关节:离这根手指上最近的关节(不含指尖)多远、在手背还是掌心
      let bd = Infinity, bj = 0, bdor = 0;
      for (let j = 0; j < c.length - 1; j++) {
        const prev = j ? c[j - 1] : wrist, next = c[j + 1];
        const ax = new THREE.Vector3().subVectors(next, prev).normalize();
        const rel = v.clone().sub(c[j]), d = rel.dot(ax);
        if (Math.abs(d) < Math.abs(bd)) { bd = d; bj = j; const radial = rel.clone().sub(ax.clone().multiplyScalar(d)); bdor = radial.lengthSq() > 1e-10 ? radial.normalize().dot(dorsalOf(ax)) : 0; }
      }
      joint[3 * i] = bd * 1000; joint[3 * i + 1] = bdor; joint[3 * i + 2] = Math.abs(bd) < 0.009 && !/metacarpal|wrist/.test(name) ? bj + 1 : 0;
      // 手背的指关节发红、略深
      if (bdor > 0.2 && Math.abs(bd) < 0.007) { const k = (1 - Math.abs(bd) / 0.007) * bdor; r *= 1 - 0.01 * k; gg *= 1 - 0.06 * k; b *= 1 - 0.06 * k; }
    } else { nail[3 * i + 2] = -1; }
    tone[3 * i] = r; tone[3 * i + 1] = gg; tone[3 * i + 2] = b;
  }
  g.setAttribute('aTone', new THREE.BufferAttribute(tone, 3));
  g.setAttribute('aNailUV', new THREE.BufferAttribute(nail, 3));
  g.setAttribute('aJoint', new THREE.BufferAttribute(joint, 3));
  g.setAttribute('aNailSz', new THREE.BufferAttribute(nailSz, 2));
  g.setAttribute('aPalm', new THREE.BufferAttribute(palmUV, 3));
}

/* 右手握手机的姿势。2026-11-18 按用户拍的握持示意(左手拿透明手机壳,正面、背面各一张)重新定:
 * 从照片量出拇指、四根手指各关节和手腕的位置,左右翻转成右手,放到我们的手机上,再解出各关节角度
 * (解法在 styleframes/hands-lab.html 里,按住关节活动范围,手的大小取真人的 0.9)。
 * 手掌贴在手机背面下半部,指根大约在背面正中,四根手指几乎水平地横过背面,指尖勾过左侧边、露出指甲;
 * 拇指伸直沿右侧边向上,指腹压在 Agent 键上;手腕在右下角外侧。
 * GRIP_PLACE:手(root)在手机坐标里的位置、转角(度,YXZ 顺序)和大小。手机坐标:x 向右,y 向上,z 朝屏幕外。 */
export const GRIP = {
  // 2026-11-18 第三次(用户意见):食指较直,中指、无名指、小指按各自长度弯曲,让指腹贴在机身左侧边框上(不盖到屏幕),指间留缝;
  // 拇指伸直成一条线(第一关节不上翘),只有指腹轻轻贴在 Agent 键上,指关节不碰机身。
  // 解的时候检查的是蒙皮后的真实表面:手指末节最靠里的一点在边框外 0–3 像素,拇指指腹到按键表面 0 像素,拇指关节离边框约 9 像素。
  fingers: { index: [8.1, 0.1, 23.9], middle: [3.8, 52.6, 78.4], ring: [0.7, 63.9, 69.2], pinky: [3.8, 51.7, 77.3],
    spread: { index: 20, middle: 14.3, ring: 7.3, pinky: 3.5 } },
  thumb: { cmc: [-42.56, -3.52, -20.56], mcp: 15, ip: 4 },
};
export const GRIP_PLACE = { pos: [143.77, -234.03, 98], rot: [42.27, -119.72, 167.45], scale: 0.9 };
// 拇指:cmc 的第二个角(靠拢)每减 10 度,指尖向外抬起约 50 像素;加 1.5 度,向里压进约 7 像素(按键行程 1.5)
const THUMB_LIFT = -10, THUMB_PRESS = 1.5;

/* 模型只有 1360 个顶点,特写时指尖能看出棱角。读进来后细分两次(每个三角形分成四个),
 * 新的点按两端的法线向外鼓(Phong 细分),轮廓变圆;关节权重取两端的平均,保留最大的四个。 */
function smoothSkinned(THREE, geo, times = 2, alpha = 0.7) {
  for (let it = 0; it < times; it++) {
    const P = geo.attributes.position, N = geo.attributes.normal, UV = geo.attributes.uv;
    const J = geo.attributes.skinIndex, Wt = geo.attributes.skinWeight, idx = geo.index.array;
    const pos = Array.from(P.array), nor = Array.from(N.array), uv = UV ? Array.from(UV.array) : null;
    const ji = Array.from(J.array), jw = Array.from(Wt.array);
    const mid = new Map(), out = [];
    const v3 = (a, i) => [a[3 * i], a[3 * i + 1], a[3 * i + 2]];
    function midpoint(a, b) {
      const key = a < b ? a * 1e7 + b : b * 1e7 + a;
      if (mid.has(key)) return mid.get(key);
      const pa = v3(pos, a), pb = v3(pos, b), na = v3(nor, a), nb = v3(nor, b);
      const m = pa.map((v, k) => (v + pb[k]) / 2);
      const proj = (p, n) => { const d = (m[0] - p[0]) * n[0] + (m[1] - p[1]) * n[1] + (m[2] - p[2]) * n[2]; return m.map((v, k) => v - d * n[k]); };
      const qa = proj(pa, na), qb = proj(pb, nb);
      const np = m.map((v, k) => (1 - alpha) * v + alpha * (qa[k] + qb[k]) / 2);
      const nn = na.map((v, k) => v + nb[k]); const L = Math.hypot(...nn) || 1;
      const id = pos.length / 3;
      pos.push(...np); nor.push(...nn.map((v) => v / L));
      if (uv) uv.push((uv[2 * a] + uv[2 * b]) / 2, (uv[2 * a + 1] + uv[2 * b + 1]) / 2);
      const w = new Map();
      for (const v of [a, b]) for (let k = 0; k < 4; k++) { const j = ji[4 * v + k], x = jw[4 * v + k] / 2; if (x > 0) w.set(j, (w.get(j) || 0) + x); }
      const top = [...w.entries()].sort((x, y) => y[1] - x[1]).slice(0, 4), sum = top.reduce((s, x) => s + x[1], 0) || 1;
      for (let k = 0; k < 4; k++) { ji.push(top[k] ? top[k][0] : 0); jw.push(top[k] ? top[k][1] / sum : 0); }
      mid.set(key, id);
      return id;
    }
    for (let t = 0; t < idx.length; t += 3) {
      const [a, b, c] = [idx[t], idx[t + 1], idx[t + 2]];
      const ab = midpoint(a, b), bc = midpoint(b, c), ca = midpoint(c, a);
      out.push(a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca);
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
    g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
    if (uv) g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    g.setAttribute('skinIndex', new THREE.Uint16BufferAttribute(ji, 4));
    g.setAttribute('skinWeight', new THREE.Float32BufferAttribute(jw, 4));
    g.setIndex(out);
    geo = g;
  }
  geo.computeVertexNormals();
  return geo;
}

const FINGERS = ['index-finger', 'middle-finger', 'ring-finger', 'pinky-finger'];
const SEG = ['phalanx-proximal', 'phalanx-intermediate', 'phalanx-distal'];

export async function loadHand(THREE, GLTFLoader, src, { side = 'right' } = {}) {
  // src:模型的网址,或已经读好的 ArrayBuffer(视频渲染时由宿主读好传进来)
  const gltf = typeof src === 'string' ? await new GLTFLoader().loadAsync(src) : await new GLTFLoader().parseAsync(src.slice(0), '');
  const model = gltf.scene;
  model.scale.setScalar(PX_PER_M);
  let mesh = null;
  model.traverse((o) => { if (o.isSkinnedMesh) mesh = o; });
  mesh.material = skinMaterial(THREE);
  mesh.frustumCulled = false;
  mesh.geometry = smoothSkinned(THREE, mesh.geometry);
  skinAttributes(THREE, mesh);
  addForearm(THREE, mesh);
  const root = new THREE.Group();           // 外层:放到手机上、跟着动
  root.name = 'hand-' + side;
  root.add(model);

  // 模型里 25 个关节都直接挂在 Armature 下(WebXR 的手由设备逐个给出每个关节的位置),彼此没有父子关系,
  // 所以弯曲要自己沿着"手腕 → 掌骨 → 指节 → 指尖"一节节算下去(正向运动学),再把结果写回每个关节。
  const bones = {};
  model.traverse((o) => { if (o.isBone) bones[o.name] = o; });
  const arm = bones.wrist.parent;
  model.updateMatrixWorld(true);
  const restA = Object.fromEntries(Object.entries(bones).map(([k, b]) => [k, b.matrix.clone()]));   // 相对 Armature
  const posA = (n) => new THREE.Vector3().setFromMatrixPosition(restA[n]);
  const CHAINS = {
    thumb: ['wrist', 'thumb-metacarpal', 'thumb-phalanx-proximal', 'thumb-phalanx-distal', 'thumb-tip'],
    ...Object.fromEntries(FINGERS.map((f) => [f, ['wrist', f + '-metacarpal', ...SEG.map((s) => f + '-' + s), f + '-tip']])),
  };
  const parentOf = {};
  Object.values(CHAINS).forEach((c) => c.forEach((n, i) => { if (i) parentOf[n] = c[i - 1]; }));
  const restLocal = {};
  Object.keys(parentOf).forEach((n) => { restLocal[n] = new THREE.Matrix4().copy(restA[parentOf[n]]).invert().multiply(restA[n]); });
  const restRot = Object.fromEntries(Object.entries(restA).map(([k, m]) => [k, new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().extractRotation(m))]));

  // 方向(Armature 坐标)
  const wrist = posA('wrist');
  const idx = posA('index-finger-phalanx-proximal'), pky = posA('pinky-finger-phalanx-proximal');
  const palm = new THREE.Vector3().subVectors(idx, wrist).cross(new THREE.Vector3().subVectors(pky, wrist)).normalize();   // 掌心朝向
  if (side === 'left') palm.negate();
  const axes = {};
  for (const f of FINGERS) {
    const dir = new THREE.Vector3().subVectors(posA(f + '-tip'), posA(f + '-phalanx-proximal')).normalize();
    const flex = new THREE.Vector3().crossVectors(dir, palm).normalize();
    [f + '-metacarpal', ...SEG.map((s) => f + '-' + s)].forEach((k) => { axes[k] = { flex, spread: palm.clone() }; });
  }
  const tdir = new THREE.Vector3().subVectors(posA('thumb-tip'), posA('thumb-phalanx-proximal')).normalize();
  const tflex = new THREE.Vector3().crossVectors(tdir, palm).normalize();
  const tside = new THREE.Vector3().crossVectors(tflex, tdir).normalize();
  ['thumb-metacarpal', 'thumb-phalanx-proximal', 'thumb-phalanx-distal'].forEach((k) => { axes[k] = { flex: tflex, spread: tside, twist: tdir }; });
  const mdir = new THREE.Vector3().subVectors(posA('middle-finger-phalanx-proximal'), wrist).normalize();
  axes.wrist = { flex: new THREE.Vector3().crossVectors(mdir, palm).normalize(), spread: palm.clone(), twist: mdir };

  // 关节的转动:轴是 Armature 坐标里的方向,换到这个关节静止时自己的坐标里再转
  function delta(name, list) {
    const q = new THREE.Quaternion();
    for (const [axis, ang] of list) {
      if (!ang) continue;
      const a = axis.clone().applyQuaternion(restRot[name].clone().invert()).normalize();
      q.multiply(new THREE.Quaternion().setFromAxisAngle(a, (ang * Math.PI) / 180));
    }
    return new THREE.Matrix4().makeRotationFromQuaternion(q);
  }

  /* 姿势:{ fingers: { index: [根节, 中节, 末节], …, spread: { index, middle, ring, pinky } },
   *        thumb: { cmc: [弯, 靠拢, 扭], mcp, ip }, wrist: [弯, 侧偏] }   全是度,正数 = 朝掌心弯 */
  const posed = {};
  function pose(p = {}) {
    const F = p.fingers || {}, T = p.thumb || {}, w = p.wrist || [0, 0];
    const short = { 'index-finger': 'index', 'middle-finger': 'middle', 'ring-finger': 'ring', 'pinky-finger': 'pinky' };
    const D = { wrist: [[axes.wrist.flex, w[0]], [axes.wrist.spread, w[1]]] };
    for (const f of FINGERS) {
      const a = F[short[f]] || [0, 0, 0];
      SEG.forEach((s, i) => { D[f + '-' + s] = [[axes[f + '-' + s].flex, a[i]]]; });
      const sp = F.spread && F.spread[short[f]];
      if (sp) D[f + '-phalanx-proximal'].unshift([axes[f + '-phalanx-proximal'].spread, sp]);
    }
    const cmc = T.cmc || [0, 0, 0];
    D['thumb-metacarpal'] = [[tflex, cmc[0]], [tside, cmc[1]], [tdir, cmc[2]]];
    D['thumb-phalanx-proximal'] = [[tflex, T.mcp || 0]];
    D['thumb-phalanx-distal'] = [[tflex, T.ip || 0]];
    posed.wrist = new THREE.Matrix4().copy(restA.wrist).multiply(delta('wrist', D.wrist));
    for (const c of Object.values(CHAINS)) for (let i = 1; i < c.length; i++) {
      const n = c[i];
      posed[n] = new THREE.Matrix4().copy(posed[c[i - 1]]).multiply(restLocal[n]).multiply(delta(n, D[n] || []));
    }
    for (const [n, m] of Object.entries(posed)) m.decompose(bones[n].position, bones[n].quaternion, bones[n].scale);
    model.updateMatrixWorld(true);
  }

  // 某个关节此刻在 root 坐标里的位置(用来把拇指尖对准按键)
  const rootInv = new THREE.Matrix4();
  function jointInRoot(name) {
    root.updateMatrixWorld(true);
    rootInv.copy(root.matrixWorld).invert();
    return new THREE.Vector3().setFromMatrixPosition(bones[name].matrixWorld).applyMatrix4(rootInv);
  }

  // 握住手机:root 挂到手机上(mirror 时中间隔一层 x 方向翻转的组,右手变左手、拇指换到左侧)
  const deg = Math.PI / 180;
  let holder = null;
  function holdPhone(phone, { mirror = false } = {}) {
    if (holder) holder.removeFromParent();
    holder = new THREE.Group();
    if (mirror) holder.scale.x = -1;
    holder.add(root);
    phone.group.add(holder);
    // 不穿模:每次画之前,把"手的网格 → 手机"的变换交给着色器
    const U = mesh.material.userData.uniforms, S = phone.spec;
    U.uBody.value.set(S.W / 2, S.H / 2, S.rBody, S.depth / 2);
    U.uKey.value.set(S.W / 2 + 2, S.H / 2 - 306, 0, phone.hasAgentKey ? 1 : 0);
    U.uCollide.value = 1;
    const tmp = new THREE.Matrix4();
    mesh.onBeforeRender = () => {
      phone.group.updateWorldMatrix(true, false);
      tmp.copy(phone.group.matrixWorld).invert();
      U.uToPhone.value.multiplyMatrices(tmp, mesh.matrixWorld);
      U.uFromPhone.value.copy(U.uToPhone.value).invert();
    };
    root.position.set(...GRIP_PLACE.pos);
    root.rotation.set(GRIP_PLACE.rot[0] * deg, GRIP_PLACE.rot[1] * deg, GRIP_PLACE.rot[2] * deg, 'YXZ');
    root.scale.setScalar(GRIP_PLACE.scale || 1);
    pose(GRIP);
    return holder;
  }
  // 拇指:lift 0 贴着按键 → 1 抬起;press 0 → 1 按到底
  let lastThumb = '';
  function thumb({ lift = 0, press = 0 } = {}) {
    const key = lift.toFixed(3) + ',' + press.toFixed(3);
    if (key === lastThumb) return;
    lastThumb = key;
    const c = GRIP.thumb.cmc;
    pose({ ...GRIP, thumb: { ...GRIP.thumb, cmc: [c[0], c[1] + THUMB_LIFT * lift + THUMB_PRESS * press, c[2]] } });
  }

  return { root, model, mesh, bones, pose, jointInRoot, side, palm, holdPhone, thumb, get holder() { return holder; } };
}
