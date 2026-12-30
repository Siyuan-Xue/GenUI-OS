/* 图:设备外观(旧手机正面、GenUI 正面、右侧、背面),浅色一套。机身来自 phone3d.js,屏幕来自 screens.js。 */
import * as THREE from 'three';
import { CSS3DRenderer, CSS3DObject } from 'three/addons/renderers/CSS3DRenderer.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { SVGLoader } from 'three/addons/loaders/SVGLoader.js';
import { createPhone, setupStudio, createShadow, logoShapesFromSVG } from '../../../design/visual/phone3d.js';

const { S } = await Kit.load();
const logo = logoShapesFromSVG(THREE, SVGLoader, await (await fetch('../../../assets/brand/genui-logo.svg')).text());

const stage = document.getElementById('stage3d');
const W = stage.clientWidth, H = stage.clientHeight;
const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true, preserveDrawingBuffer: true });
renderer.setPixelRatio(window.devicePixelRatio || 1);
renderer.setSize(W, H);
stage.appendChild(renderer.domElement);
const css = new CSS3DRenderer();
css.setSize(W, H);
css.domElement.classList.add('css3d');
stage.appendChild(css.domElement);

const scene = new THREE.Scene();
const FOV = 16;
const camera = new THREE.PerspectiveCamera(FOV, W / H, 1500, 9000);
camera.position.set(0, 0, (H / 2) / Math.tan(THREE.MathUtils.degToRad(FOV / 2)));
setupStudio(THREE, renderer, scene, RoomEnvironment);

const deg = THREE.MathUtils.degToRad, K = 0.5;
const SPECS = [
  { variant: 'old', html: S.oldHome(), old: true, ry: 14, rx: 3, cap: '旧手机（对照）', sub: '应用图标铺满主屏幕' },
  { variant: 'genui', html: S.home(), ry: -22, rx: 4, cap: 'GenUI 手机 · 正面', sub: '整块屏幕，没有开孔' },
  { variant: 'genui', html: S.home(), ry: -76, rx: 2, cap: '右侧', sub: '只有一个 Agent 键' },
  { variant: 'genui', html: null, ry: 176, rx: 12, cap: '背面', sub: '横向摄像头模组与 GenUI 标志' },
];
const colW = W / SPECS.length;
const phones = SPECS.map((sp, i) => {
  const phone = createPhone(THREE, { variant: sp.variant, logo, finish: 'light' });
  phone.group.position.set(colW * (i + 0.5) - W / 2, 16, 0);
  phone.group.scale.setScalar(K);
  phone.group.rotation.set(deg(sp.rx), deg(sp.ry), 0);
  scene.add(phone.group);
  if (sp.html) {
    const el = Kit.screen(sp.html, { theme: 'light', old: !!sp.old });
    el.style.backfaceVisibility = 'hidden';
    phone.screenAnchor.add(new CSS3DObject(el));
    phone.screenOff.visible = false;
  }
  phone.setAgentGlow(1);
  phone.shadow = createShadow(THREE);
  scene.add(phone.shadow);
  phone.shadow.follow(phone);
  return phone;
});
document.querySelector('.caps').innerHTML = SPECS.map((s, i) => `<div class="cap-s">${String.fromCharCode(97 + i)}) ${s.cap}<small>${s.sub}</small></div>`).join('');

function render() { phones.forEach((p) => p.shadow.follow(p)); renderer.render(scene, camera); css.render(scene, camera); }
render();
GenUIStatus.fill(stage);
await document.fonts.ready;
await Promise.all([...document.images].map((i) => i.decode().catch(() => {})));
await GenUIGlass.apply(stage);
GenUISquircle.clipCapsules(stage);
render();
await new Promise((r) => setTimeout(r, 600));
render();
document.documentElement.dataset.ready2d = '1';
