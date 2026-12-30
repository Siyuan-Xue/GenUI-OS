# 工具与环境

两个工具的资料是 2026-11-13 查的。**以装好之后的版本为准**:命令或参数与本文不一致时,看 `npx hyperframes <命令> --help` 和 Remotion 官方文档,不要照抄本文硬试。

## 一、安装规则(用户定的)

1. 能用 `brew install` 装的,直接装。
2. brew 里没有的,**先列清单给用户,得到批准再装**。尽量一次问完。

## 二、先检查

```
sw_vers -productVersion     # macOS 版本。Remotion 文档要求 15 以上
brew --version
node -v                     # 需要 22 以上
ffmpeg -version
```

## 三、brew 能装的(不用问)

| 用途 | 命令 |
|---|---|
| Node.js(两个工具都要,22 以上) | `brew install node` |
| FFmpeg(HyperFrames 渲染要用;也用来检查成片) | `brew install ffmpeg` |

字体不用装:渲染在这台 Mac 上进行,`tokens.css` 的字体栈直接用系统自带的苹方和 San Francisco。

## 四、需要用户批准的(brew 里没有)

**2026-11-14 用户已一次批准下表全部内容(含 3D 用的库),不用再问。** 表以外的新东西仍要先问。

| 要装的东西 | 来源 | 做什么用 | 是否必需 |
|---|---|---|---|
| `hyperframes` | npm(通过 `npx`) | HyperFrames 的命令行:建工程、预览、渲染 | HyperFrames 版必需 |
| HyperFrames 的 Agent skills | `npx skills add heygen-com/hyperframes`,或 Claude Code 插件 `claude plugin marketplace add heygen-com/hyperframes` 再 `claude plugin install hyperframes@hyperframes` | 让 Agent 按该工具的规范写合成 | 建议 |
| `three`(0.187.0,MIT) | npm;样张用的几个文件已放在 `design/visual/vendor/three/` | 3D 机身的建模和渲染(`design/visual/phone3d.js`) | 两版都必需 |
| `create-video` 和 `remotion` 相关包 | npm | Remotion 的工程模板和渲染器 | Remotion 版必需 |
| `@remotion/three`、`@react-three/fiber`、`@react-three/drei` | npm | Remotion 里放 3D 手机;`drei` 的 `<Html transform>` 把屏幕贴到机身上 | Remotion 版必需 |
| Remotion 的 Agent skills | `npx skills add remotion-dev/skills` | 同上 | 建议 |
| 渲染用的无界面浏览器 | 两个工具首次渲染时各自自动下载 | 逐帧截图 | 必需 |
| 中文字体包(仅当 brew 装不上时) | npm `@fontsource/noto-sans-sc`,或从 Google Fonts 下载字体文件放进 `assets/fonts/` | 界面和字幕的中文 | 二选一 |

都是开源或对个人免费的工具:HyperFrames 是 Apache-2.0;Remotion 对个人免费。

## 五、HyperFrames 版

工程目录 `demo/opening-video/hyperframes/`。

```
npx hyperframes init hyperframes      # 在 demo/opening-video/ 下执行
npx hyperframes doctor                # 检查环境
npx hyperframes preview               # 浏览器里预览
npx hyperframes lint                  # 检查合成写法
npx hyperframes render --output ../out/opening-hyperframes.mp4 --fps 30 --quality high
```

要点:

- 合成就是 HTML。每个片段是一个带 `class="clip"` 的元素,用 `data-start`、`data-duration` 标时间;动画必须是**可按时间定位的**(能跳到任意一帧得到确定的画面),不要用依赖真实时钟的写法。
- 手机用 3D:`design/visual/phone3d.js` 建机身,屏幕是样张里同样的 HTML 界面,用 three.js 的 CSS3DRenderer 贴到机身正面,写法照 `design/visual/styleframes/stage3d.js`(import map 指向 three)。每一帧先按时间设好机身的位置和角度,再渲染 WebGL 和 CSS3D,再 `GenUIGlass.refresh()`。
- `tokens.css`、`squircle.js`、`glass.js`、`phone3d.js`、壁纸用相对路径引用,**内容不要改**。玻璃库用 `design/visual/vendor/apple-liquid-glass-webgl-2.6.0.iife.js`(改过三处的那一份),**不要** `npm install` 原版。
- 音乐:用工程支持的音频片段方式加入 `assets/audio/bgm.mp3`,从 `audioOffset`(3.995 秒)开始播,见 `timeline.synced.json`。
- 玻璃的注意事项见 `design/visual/design-system.md` 第七节:每一帧刷新、渲染时开启 WebGL、不做旋转。

## 六、Remotion 版

工程目录 `demo/opening-video/remotion/`。

```
npx create-video@latest --yes --blank --no-tailwind remotion    # 在 demo/opening-video/ 下执行
cd remotion && npm run dev                                       # 预览
npx remotion render Opening ../out/opening-remotion.mp4
```

要点:

- 合成的 ID 用 `Opening`,1920×1080,30 帧每秒,共 1350 帧。
- 时间全部从 `timeline.synced.json` 读,换成帧号(时间 × 30)。动画用 `useCurrentFrame()` 加 `interpolate()` 或 `spring()`,不要用 CSS 过渡和 `setTimeout`。
- 音乐用 `<Audio>`,起点设在 `audioOffset` 对应的帧;淡入淡出用音量回调。
- `tokens.css` 直接引入。玻璃:`import` vendor 里那份库(它会挂上 `globalThis.LiquidGlassLib`)、`squircle.js` 和 `glass.js`,用法照 `glass.js`(`apply()`、每帧 `refresh()`),材质取自它的 `MATERIAL`;每一帧用 `delayRender()` 等玻璃刷新完再继续。不要 `npm install` 原版玻璃库。
- 3D:`@remotion/three` 的 `<ThreeCanvas>` 里放 `createPhone()` 返回的 `group`(`<primitive object={...}>`),屏幕用 `drei` 的 `<Html transform>` 挂在 `screenAnchor` 上;`setupStudio()` 设光照。机身的位置、角度、Agent 键亮度都按 `useCurrentFrame()` 计算。
- 渲染时开启 WebGL:`npx remotion render ... --gl=angle`(以当前版本文档为准)。

## 七、输出规格

| 项目 | 值 |
|---|---|
| 分辨率 | 1920×1080 |
| 帧率 | 30 |
| 时长 | 45.0 秒(1350 帧) |
| 编码 | H.264,yuv420p,MP4 |
| 音频 | AAC,立体声 |
| 文件 | `demo/opening-video/out/opening-hyperframes.mp4`、`out/opening-remotion.mp4` |

检查成片:

```
ffprobe -v error -show_entries format=duration:stream=codec_name,width,height,r_frame_rate,pix_fmt out/opening-hyperframes.mp4
```

抽静帧给用户看(检查点一):

```
ffmpeg -ss 12 -i out/opening-hyperframes.mp4 -frames:v 1 out/stills/s3.png
```

## 八、常见问题

| 现象 | 原因和处理 |
|---|---|
| 玻璃看起来只是半透明,没有折射 | 渲染用的浏览器没有开 WebGL,库退化了;或没有等 `apply()` 完成就截图 |
| 玻璃是黑的 | 库读不到壁纸:页面不是通过服务器加载的,或壁纸图片跨源 |
| 玻璃的位置比内容慢一拍 | 这一帧没有调用 `GenUIGlass.refresh()`,或刷新后没等一个动画帧 |
| 圆角是普通圆角 | 玻璃没有走 `glass.js`(库的默认入口画的是普通圆弧角);或渲染用的 Chromium 低于 139,不支持 `corner-shape`。升级工具自带的浏览器;实在不行,用 npm 的 `figma-squircle`(MIT)生成裁切路径,需用户批准 |
| 样张截图缺图标、缺玻璃、缺状态栏 | 本地服务器丢了请求(`python3 -m http.server` 一次只能排队 5 个连接),或没等页面就绪就截了图。用 `design/visual/styleframes/serve.py` 起服务器,用同目录的 `render.mjs` 截图 |
| 渲染出的时长不是 45.0 秒 | 检查总帧数是否 1350 |
| 音乐和画面错开 | `audioOffset` 没有生效,音乐从头播了 |
