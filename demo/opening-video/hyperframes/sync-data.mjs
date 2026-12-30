// 渲染前把三份 JSON 和手的模型(.glb)从唯一来源复制到 data/(HyperFrames 渲染时不带工程以外的 JSON、模型文件)。
// data/ 只是渲染用的副本:不要改它,改仓库里的原文件;npm run render 每次都会重新复制。
import { copyFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
const here = dirname(fileURLToPath(import.meta.url));
const repo = join(here, '../../..');
mkdirSync(join(here, 'data'), { recursive: true });
for (const f of ['demo/opening-video/timeline.synced.json', 'assets/data/screens.json', 'assets/data/app-icons.json', 'assets/models/hand/right.glb']) {
  copyFileSync(join(repo, f), join(here, 'data', f.split('/').pop()));
}
console.log('data/ 已从唯一来源同步');
