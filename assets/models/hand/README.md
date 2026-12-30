# 手的 3D 模型

视频里按 Agent 键、拿手机、两部手机相碰用的手。

- `right.glb`、`left.glb`:W3C 沉浸式网页工作组(Immersive Web)发布的通用手部模型 generic-hand,
  来自 npm 包 `@webxr-input-profiles/assets` 1.0.19(经 jsDelivr 下载),MIT 许可,见 `LICENSE.md`。
  2026-11-18 经用户批准下载。带 25 个关节;关节彼此没有父子关系,弯曲由 `design/visual/hand3d.js` 一节节算。
- 视频只用 `right.glb`:左手由它左右翻转得到(`hand.holdPhone(phone, { mirror: true })`)。`left.glb` 备用。
- 姿势、皮肤颜色、握手机的位置都在 `design/visual/hand3d.js`;摆姿势的试验台是 `design/visual/styleframes/hands-lab.html`。
- 握手机的姿势(2026-11-18 第二次)按用户拍的透明手机壳握持照片量点解出,对照图 `design/visual/styleframes/grip-compare.png`。
