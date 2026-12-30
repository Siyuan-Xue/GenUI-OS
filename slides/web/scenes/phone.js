/* 第 1 页:这是我们手机现在的样子。和开场视频第一个镜头同一台 3D 机身、同一个主屏幕(phone3d.js + screens.js 的 oldHome),
 * 放在画面正中,缓慢地轻轻转动。场景的搭法照抄 demo/opening-video/shared/film.js:CSS3D 画屏幕,WebGL 画机身,屏幕处挖空。 */
import * as THREE from 'three';
import { CSS3DRenderer, CSS3DObject } from 'three/addons/renderers/CSS3DRenderer.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { createPhone, setupStudio, createShadow } from '../../../design/visual/phone3d.js';
import { out, clamp01 } from '../kit.js';

const deg = THREE.MathUtils.degToRad;

export function phoneScene(beats) {
  return {
    id: 'phone', part: 'base', beats,
    async mount(layer, { SC, W, H }) {
      const css = new CSS3DRenderer();
      css.setSize(W, H);
      css.domElement.style.cssText = 'position:absolute;left:0;top:0;z-index:0;isolation:isolate;';
      layer.appendChild(css.domElement);
      const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true, preserveDrawingBuffer: true });
      const exporting = new URLSearchParams(location.search).has('export');
      const syncDpr = () => {
        renderer.setPixelRatio(exporting ? 2 : Math.max(1, Math.min(2, devicePixelRatio * Math.min(innerWidth / W, innerHeight / H))));
        renderer.setSize(W, H, false);
      };
      syncDpr();
      addEventListener('resize', syncDpr);
      renderer.setClearColor(0x000000, 0);
      renderer.domElement.style.cssText = 'position:absolute;left:0;top:0;width:1920px;height:1080px;z-index:1;pointer-events:none;';
      layer.appendChild(renderer.domElement);
      const scene = new THREE.Scene();
      const FOV = 16;
      const camera = new THREE.PerspectiveCamera(FOV, W / H, 1200, 9000);
      camera.position.set(0, 0, (H / 2) / Math.tan(deg(FOV / 2)));
      setupStudio(THREE, renderer, scene, RoomEnvironment);

      const holeMat = new THREE.MeshBasicMaterial({ color: 0x000000, blending: THREE.NoBlending, transparent: false, toneMapped: false });
      holeMat.opacity = 0;
      const p = createPhone(THREE, { variant: 'old', finish: 'light' });
      const wrap = document.createElement('div');
      wrap.style.cssText = 'width:402px;height:874px;backface-visibility:hidden;';
      wrap.innerHTML = '<div class="screen old light" data-sq><div class="lay"></div></div>';
      const lay = wrap.querySelector('.lay');
      lay.innerHTML = SC.oldHome();
      window.GenUIStatus.fill(lay);
      p.screenAnchor.add(new CSS3DObject(wrap));
      p.screenOff.material = holeMat;
      const shadow = createShadow(THREE);
      scene.add(p.group, shadow);
      await Promise.all([...lay.querySelectorAll('img')].map((i) => i.decode().catch(() => {})));

      let k = 1, lastNow = 0;
      const pose = (now) => {
        const y = -36 * (1 - k);
        p.group.position.set(0, y - 6, 0);
        p.group.scale.setScalar(0.93);
        p.group.rotation.set(deg(1.5 + 1.2 * Math.sin(now * 0.37 + 1)), deg(-13 + 4 * Math.sin(now * 0.42)), 0);
        shadow.follow(p);
        renderer.render(scene, camera);
        css.render(scene, camera);
      };
      pose(0);
      await window.GenUIGlass.apply(wrap);
      pose(0);

      return {
        draw(t) { k = out(clamp01(t + 1)); if (exporting) pose(0); },
        tick(now) { lastNow = now; pose(now); },
      };
    },
  };
}
