# three.js 0.187.0(MIT)

GenUI 的 3D 机身(`design/visual/phone3d.js`)用。只取了用到的几个文件,内容与 npm 发布版逐字相同:

- `build/three.module.js`、`build/three.core.js`
- `examples/jsm/renderers/CSS3DRenderer.js`:把屏幕(HTML 界面)按 3D 位置贴到机身正面
- `examples/jsm/environments/RoomEnvironment.js`:摄影棚式的环境光,给金属和玻璃反光
- `examples/jsm/loaders/SVGLoader.js`:把 GenUI 标志(`assets/brand/genui-logo.svg`)读成 3D 形状,放到机身背面
- `examples/jsm/loaders/GLTFLoader.js` 和它用到的 `examples/jsm/utils/BufferGeometryUtils.js`、`SkeletonUtils.js`:读视频里手的模型(`assets/models/hand/`,见 `design/visual/hand3d.js`)。2026-11-18 加入,同一版本

页面里用 import map 指过来:`"three": ".../vendor/three/build/three.module.js"`、`"three/addons/": ".../vendor/three/examples/jsm/"`。
视频工程里 `npm install three@0.187.0`,版本保持一致。2026-11-14 经用户批准引入。
