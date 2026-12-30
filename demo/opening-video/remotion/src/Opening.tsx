/* GenUI 开场视频 · Remotion 版(粗剪)。
 * 画面全部在 public/genui/film/film.js(两个版本共用,见 ../../shared/);这里只把它放进 Remotion,按帧调用 renderAt,并配上音乐。
 * public/genui/ 下面是指向仓库 design、assets 的链接,内容不在这里另写。 */
import { useEffect, useLayoutEffect, useRef, useState } from "react";
import {
  AbsoluteFill,
  Audio,
  cancelRender,
  continueRender,
  delayRender,
  interpolate,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from "remotion";
import timeline from "../../timeline.synced.json";
import screens from "../../../../assets/data/screens.json";
import apps from "../../../../assets/data/app-icons.json";

type Film = { renderAt: (t: number) => Promise<void> };

const abs = (p: string) => new URL(staticFile(p), window.location.href).href;

// film.js 是浏览器原生的 ES 模块(和 HyperFrames 版同一份),three.js 用 import map 指向仓库里那一份
function loadFilm(el: HTMLDivElement): Promise<Film> {
  if (!document.querySelector('script[type="importmap"][data-genui]')) {
    const m = document.createElement("script");
    m.type = "importmap";
    m.dataset.genui = "1";
    m.textContent = JSON.stringify({
      imports: {
        three: abs("genui/design/visual/vendor/three/build/three.module.js"),
        "three/addons/": abs("genui/design/visual/vendor/three/examples/jsm/"),
      },
    });
    document.head.appendChild(m);
  }
  return import(/* webpackIgnore: true */ abs("genui/film/film.js")).then(
    // 三份 JSON 由打包直接从唯一来源引入,交给 film.js(不经过 public/)
    (mod: { createFilm: (el: HTMLDivElement, o: object) => Promise<Film> }) =>
      mod.createFilm(el, { data: { timeline, screens, apps } }),
  );
}

export const Opening: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps, durationInFrames } = useVideoConfig();
  const ref = useRef<HTMLDivElement>(null);
  const started = useRef(false);
  const [film, setFilm] = useState<Film | null>(null);
  const [initHandle] = useState(() => delayRender("载入 3D 场景", { timeoutInMilliseconds: 180000 }));

  useEffect(() => {
    if (started.current || !ref.current) return;
    started.current = true;
    loadFilm(ref.current).then(
      (f) => {
        setFilm(f);
        continueRender(initHandle);
      },
      (e) => cancelRender(e),
    );
  }, [initHandle]);

  // 每一帧:等 film.js 画完(玻璃、3D、屏幕都到位)再截图
  useLayoutEffect(() => {
    if (!film) return;
    const h = delayRender(`第 ${frame} 帧`, { timeoutInMilliseconds: 60000 });
    film.renderAt(frame / fps).then(
      () => continueRender(h),
      (e) => cancelRender(e),
    );
  }, [film, frame, fps]);

  // 音乐:视频 0 秒 = 音乐 audioOffset 秒;开头淡入、结尾淡出(都取自 timeline.synced.json)
  const a = timeline.audio;
  return (
    <AbsoluteFill style={{ background: "#fff" }}>
      <div ref={ref} style={{ width: timeline.width, height: timeline.height }} />
      <Audio
        src={staticFile("genui/assets/audio/bgm.mp3")}
        trimBefore={Math.round(a.audioOffset * fps)}
        volume={(f) =>
          interpolate(
            f,
            [0, a.fadeIn * fps, durationInFrames - a.fadeOut * fps, durationInFrames],
            [0, a.volume, a.volume, 0],
            { extrapolateLeft: "clamp", extrapolateRight: "clamp" },
          )
        }
      />
    </AbsoluteFill>
  );
};
