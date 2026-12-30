# 视频素材(实拍画面)

## `s5-faucet.mp4`:S5 的取景画面(连按两下 Agent 键,看)

连按两下 Agent 键打开的是**相机取景**,画面应该是活的,所以用一段实拍(或视频模型生成的写实)短片,不用静态照片。
片子先占满屏幕上方大半播放约 1.5 秒;用户点了漏水处之后,画面**定格在当时那一帧**,缩成屏幕上部的一块圆角图片(定格帧从视频里取,不需要另外的照片)。

| 项目 | 要求 |
|---|---|
| 文件 | `assets/video/s5-faucet.mp4`(H.264,不要声音) |
| 画幅 | 竖向 9:16,不小于 1080×1920 |
| 时长 | 4–6 秒,30 帧每秒 |
| 内容 | 一个正在滴水的不锈钢厨房水龙头,近景,像手机随手对着拍的取景画面 |
| 出水口位置 | 画面横向约 70%、纵向约 45% 处(雾蓝色的指向圆环落在这里)。位置不同时改 `assets/data/screens.json` 里 `look.pointer` |
| 色调 | 冷、干净、浅灰白,和雾蓝主题协调;不要暖黄光 |
| 不要 | 人、手、文字、品牌标志、水印、屏幕界面元素、快速运镜、变焦、剪切 |

### 给视频生成模型的提示词(英文效果最好,直接复制)

```
Photorealistic smartphone camera viewfinder footage, vertical 9:16, 5 seconds, 30 fps.
A modern brushed stainless-steel kitchen faucet over a clean white ceramic sink, seen from slightly above at close range (about 40 cm).
A single water drop slowly swells at the tip of the spout and falls about once per second, catching a small bright highlight; a few small droplets already rest on the sink below.
The spout tip, where the drops form, sits right of center: about 70% from the left edge and 45% from the top of the frame, in sharp focus.
Soft, cool morning daylight from a window on the left; clean light-grey and white tones; light grey tiles behind, gently out of focus (shallow depth of field).
Camera almost still, with only very subtle natural handheld micro-movement. No zoom, no cuts, no camera moves.
Realistic water physics and reflections. Calm, quiet, minimal.
No people, no hands, no text, no logos or brand marks, no watermark, no on-screen interface, no audio.
```

负面提示词(模型支持时填):

```
hands, people, face, text, letters, logo, brand, watermark, UI overlay, subtitles, fast camera movement, zoom, cuts, strong water stream, splashing, cartoon, CGI look, warm orange light, dirty sink, cluttered background
```

### 先出首帧图再"图生视频"(可选,位置更好控制)

首帧图提示词:

```
Photorealistic photo taken with a smartphone, vertical 9:16. Close-up of a modern brushed stainless-steel kitchen faucet over a clean white ceramic sink, seen from slightly above. A water drop is forming at the tip of the spout, which sits right of center (about 70% from the left, 45% from the top). Soft cool morning daylight from the left, light-grey and white tones, light grey tiles behind softly out of focus. Minimal, calm, realistic. No people, no hands, no text, no logos, no watermark.
```

再用这张图生成视频,运动提示词:`The water drop swells and falls about once per second; camera almost still with subtle handheld micro-movement; no zoom, no cuts.`

拿到片子后:放到 `assets/video/s5-faucet.mp4`;如果出水口不在约定位置,告诉 Agent 改 `look.pointer` 的坐标即可。

## 现状(2026-11-18)

用户已提供:`s5-faucet.mp4` 来自用户的视频生成片段(960×960、6 秒,去掉了声音和封面)。渲染用同一段转成的 `s5-faucet.webm`(VP9,所有浏览器都能解码)。出水口在画面横向正中、纵向 42% 处,已写进 `screens.json` 的 `look.pointer`。
