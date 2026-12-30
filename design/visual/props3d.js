/* 视频里的道具(唯一来源)。现在只有一样:餐厅桌上的"碰一碰"装置(2026-11-18 按用户要求重新设计建模)。
 *
 * 样子:一块白色陶瓷的方形小座(连续曲率圆角,和手机同一套曲线 squircle.js),约 50 毫米见方、11 毫米高,四边圆润;
 * 顶面正中嵌一块深色玻璃圆片,外面一圈很细的拉丝金属;玻璃上一圈雾蓝色的光环,中间是店名和一行小字。
 * 手机碰上去时,光环亮起来(setGlow)。单位和手机一样:1 = 1 CSS 像素(机身 900 高 = 149.6 毫米)。
 *
 *   import { createTableBeacon } from '.../design/visual/props3d.js';
 *   const b = createTableBeacon(THREE, { name: '山野小馆', hint: '轻碰 · 看菜单', agent: '#95aec5' });
 *   scene.add(b.group);        // 顶面朝 +y;b.top 是顶面中心(组里的坐标)
 *   b.setGlow(0..1.5);
 */
import { slabGeometry } from './phone3d.js';
import './squircle.js';

const SQ = globalThis.GenUISquircle;

export function createTableBeacon(THREE, { name = '', hint = '', agent = '#95aec5', size = 300, height = 66 } = {}) {
  const group = new THREE.Group();
  group.name = 'table-beacon';
  // 1. 陶瓷座:圆角方块,板的 +z 面转成顶面(+y)
  const ceramic = new THREE.MeshPhysicalMaterial({ color: '#f4f3f0', roughness: 0.42, clearcoat: 0.35, clearcoatRoughness: 0.35, sheen: 0.2, sheenColor: new THREE.Color('#ffffff') });
  const body = new THREE.Mesh(slabGeometry(THREE, SQ.points(size, size, size * 0.3, 64), { depth: height, edge: 18, profileSteps: 10 }), [ceramic, ceramic, ceramic]);
  body.rotation.x = -Math.PI / 2;
  group.add(body);
  const topY = height / 2;
  // 2. 顶面:一圈拉丝金属,里面一块深色玻璃(稍稍凸起一点点)
  const glassD = size * 0.7;
  const metal = new THREE.MeshPhysicalMaterial({ color: '#c9cdd3', metalness: 1, roughness: 0.32 });
  const ring = new THREE.Mesh(slabGeometry(THREE, SQ.circlePoints(glassD + 10, 96), { depth: 2.4, edge: 1, profileSteps: 3 }), [metal, metal, metal]);
  ring.rotation.x = -Math.PI / 2; ring.position.y = topY + 0.6;
  group.add(ring);
  // 玻璃上的图案:光环 + 店名 + 小字。光环单独做成发光贴图,碰到时调亮
  const c = document.createElement('canvas'); c.width = c.height = 1024;
  const g = c.getContext('2d');
  g.fillStyle = '#1c2027'; g.fillRect(0, 0, 1024, 1024);
  g.fillStyle = '#f2f4f6'; g.textAlign = 'center'; g.textBaseline = 'middle';
  g.font = '500 92px "Songti SC", "STSong", serif'; g.fillText(name, 512, 470);
  g.fillStyle = 'rgba(242,244,246,.6)'; g.font = '400 46px "PingFang SC", sans-serif'; g.fillText(hint, 512, 590);
  const tex = new THREE.CanvasTexture(c); tex.colorSpace = THREE.SRGBColorSpace; tex.anisotropy = 8;
  const e = document.createElement('canvas'); e.width = e.height = 1024;
  const eg = e.getContext('2d');
  eg.fillStyle = '#000'; eg.fillRect(0, 0, 1024, 1024);
  eg.strokeStyle = '#fff'; eg.lineWidth = 22; eg.shadowColor = '#fff'; eg.shadowBlur = 40;
  eg.beginPath(); eg.arc(512, 512, 410, 0, Math.PI * 2); eg.stroke();
  const etex = new THREE.CanvasTexture(e); etex.colorSpace = THREE.SRGBColorSpace;
  const glassMat = new THREE.MeshPhysicalMaterial({ map: tex, roughness: 0.08, clearcoat: 1, clearcoatRoughness: 0.03,
    emissive: new THREE.Color(agent), emissiveMap: etex, emissiveIntensity: 0.6 });
  const glass = new THREE.Mesh(new THREE.CircleGeometry(glassD / 2, 96), glassMat);
  glass.rotation.x = -Math.PI / 2; glass.position.y = topY + 1.9;
  group.add(glass);
  return {
    group,
    top: new THREE.Vector3(0, topY + 2, 0),
    setGlow(k) { glassMat.emissiveIntensity = 0.6 + 2.4 * Math.max(0, k); },
  };
}
