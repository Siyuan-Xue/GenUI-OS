import { Composition } from "remotion";
import timeline from "../../timeline.synced.json";
import { Opening } from "./Opening";

// 时长、帧率、尺寸都取自 timeline.synced.json(唯一来源)
export const RemotionRoot: React.FC = () => {
  return (
    <Composition
      id="Opening"
      component={Opening}
      durationInFrames={timeline.totalFrames}
      fps={timeline.fps}
      width={timeline.width}
      height={timeline.height}
    />
  );
};
