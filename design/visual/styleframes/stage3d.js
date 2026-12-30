/* 样张的 3D 部分:四台手机(旧手机正面、GenUI 正面、右侧、背面)。
 * 机身来自 ../phone3d.js;屏幕是上方 2D 样张里同一份 HTML(克隆过来),用 CSS3DRenderer 贴到机身正面。
 * 视频工程照这个写法搭场景:WebGL 画机身,CSS3D 画屏幕,两者用同一台相机。 */
import * as THREE from 'three';
import { CSS3DRenderer, CSS3DObject } from 'three/addons/renderers/CSS3DRenderer.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { SVGLoader } from 'three/addons/loaders/SVGLoader.js';
import { createPhone, setupStudio, createShadow, logoShapesFromSVG } from '../phone3d.js';

const logo = logoShapesFromSVG(THREE, SVGLoader, await (await fetch('../../../assets/brand/genui-logo.svg')).text());

const stage = document.getElementById('stage3d');
const W = stage.clientWidth, H = stage.clientHeight;

const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true, preserveDrawingBuffer: true });
renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
renderer.setSize(W, H);
stage.appendChild(renderer.domElement);

const css = new CSS3DRenderer();
css.setSize(W, H);
css.domElement.classList.add('css3d');
stage.appendChild(css.domElement);

const scene = new THREE.Scene();
const FOV = 16;                                         // 长焦,产品照的透视感
// 近、远裁切面贴着手机所在的深度设,深度精度才够,贴合的面(模组和背板、标志和背板)不会互相打架出锯齿
const camera = new THREE.PerspectiveCamera(FOV, W / H, 1500, 9000);
camera.position.set(0, 0, (H / 2) / Math.tan(THREE.MathUtils.degToRad(FOV / 2)));   // z = 0 处 1 单位 = 1 像素
setupStudio(THREE, renderer, scene, RoomEnvironment);

// 2D 样张里的屏幕:0 = 旧手机主屏幕,1 = GenUI 主屏幕
const screens2d = [...document.querySelectorAll('.sec2d .screen')];
function cloneScreen(i) {
  const el = screens2d[i].cloneNode(true);
  if (screens2d[i].closest('.pw.old')) el.classList.add('old');
  el.querySelectorAll('.glass-canvas').forEach((c) => c.remove());
  el.style.backfaceVisibility = 'hidden';
  return el;
}

const deg = THREE.MathUtils.degToRad;
const SPECS = [
  { variant: 'old', screen: 0, ry: 14, rx: 3 },
  { variant: 'genui', screen: 1, ry: -24, rx: 4 },
  { variant: 'genui', screen: 1, ry: -76, rx: 2 },
  { variant: 'genui', screen: null, ry: 176, rx: 12 },   // 背面:略向前俯,亮面背板的下半部反射出一道横向的柔光
];
// ?solo=0..3 只看其中一台,放大居中(检查细节用);再加 &ry=度数&rx=度数 可以换角度
const Q = new URLSearchParams(location.search);
const SOLO = Q.get('solo');
const LIST = SOLO === null ? SPECS : [{ ...SPECS[+SOLO], ...(Q.has('ry') && { ry: +Q.get('ry') }), ...(Q.has('rx') && { rx: +Q.get('rx') }) }];
const colW = W / LIST.length;
const phones = LIST.map((sp, i) => {
  const phone = createPhone(THREE, { variant: sp.variant, logo });
  phone.group.position.set(colW * (i + 0.5) - W / 2, 10, 0);
  if (SOLO !== null) phone.group.scale.setScalar(1.2);
  phone.group.rotation.set(deg(sp.rx), deg(sp.ry), 0);
  scene.add(phone.group);
  if (sp.screen !== null) {
    const obj = new CSS3DObject(cloneScreen(sp.screen));
    phone.screenAnchor.add(obj);
    phone.screenOff.visible = false;
  }
  phone.setAgentGlow(1);
  phone.shadow = createShadow(THREE);
  scene.add(phone.shadow);
  phone.shadow.follow(phone);
  return phone;
});

function render() {
  phones.forEach((p) => p.shadow.follow(p));
  renderer.render(scene, camera);
  css.render(scene, camera);
}
render();

// 拖动旋转
let drag = null;
stage.addEventListener('pointerdown', (e) => {
  const r = stage.getBoundingClientRect();
  drag = { i: Math.min(phones.length - 1, Math.floor((e.clientX - r.left) / (r.width / phones.length))), x: e.clientX, y: e.clientY };
  stage.setPointerCapture(e.pointerId);
});
stage.addEventListener('pointermove', (e) => {
  if (!drag) return;
  const g = phones[drag.i].group;
  g.rotation.y += (e.clientX - drag.x) * 0.01;
  g.rotation.x = Math.max(-0.6, Math.min(0.6, g.rotation.x + (e.clientY - drag.y) * 0.006));
  drag.x = e.clientX; drag.y = e.clientY;
  render();
});
stage.addEventListener('pointerup', () => { drag = null; });

// 屏幕里的玻璃:等字体和图片就绪后建立(量位置时 glass.js 会临时去掉 3D 变换)
document.fonts.ready
  .then(() => Promise.all([...stage.querySelectorAll('img')].map((i) => i.decode().catch(() => {}))))
  .then(() => window.GenUIGlass.apply(stage))
  .then(() => { render(); document.documentElement.dataset.ready3d = '1'; });

window.__stage3d = { THREE, scene, camera, renderer, css, phones, render };
