/* 入口:读界面数据(screens.json、app-icons.json),搭好每一页,开始放映。?presenter 打开演讲者视图。 */
import { createDeck, presenterView } from './deck.js';
import { scenes } from './pages.js';

const ROOT = new URL('../../', import.meta.url).href;
const q = new URLSearchParams(location.search);

if (q.has('presenter')) {
  const beats = [];
  scenes.forEach((sc) => sc.beats.forEach((b) => beats.push(b)));
  let lastTitle = '', lastPage = 0;
  for (const b of beats) {
    if (b.page === undefined) b.page = lastPage;
    if (b.title === undefined) b.title = b.page === lastPage ? lastTitle : '';
    lastPage = b.page; lastTitle = b.title;
  }
  presenterView(document.body, beats, Math.max(...beats.map((b) => (typeof b.page === 'number' ? b.page : 0))));
} else {
  const [screens, apps] = await Promise.all(['assets/data/screens.json', 'assets/data/app-icons.json'].map((p) => fetch(ROOT + p, { cache: 'no-cache' }).then((r) => r.json())));
  const SC = window.GenUIScreens.create({ screens, apps, iconDir: ROOT + 'assets/icons/ios/' });
  await createDeck(document.getElementById('stage'), scenes, { SC, data: screens });
}
