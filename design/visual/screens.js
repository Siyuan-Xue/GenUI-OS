/* GenUI · 按状态生成界面(唯一来源)。两版视频都从这里取界面,文字和数据只来自 assets/data/screens.json(和 app-icons.json)。
 * 样式在 screens.css(GenUI 的界面)和 device.css(状态栏、灵动岛、旧手机的主屏幕)。
 *
 * 用法:<script src="squircle.js">、<script src="statusbar.js"> 之后加载本文件。
 *   const S = GenUIScreens.create({ screens, apps, iconDir });   // screens = screens.json,apps = app-icons.json
 *   S.oldHome()                   旧手机的系统主屏幕(每个应用格子、小组件、程序坞带 data-vanish="序号",用来逐个消失)
 *   S.home({ say, typed })        GenUI 主屏幕;say: true 时意图入口换成说的话和声波线(typed = 已经说出的字数)
 *   S.booking('train' | 'flight' | 'afternoon', { bar, typed, live })   订票:afternoon 是写了"只看下午三点到四点起飞的"之后;bar 输入栏(轻按 · 写),live 顶部胶囊的文字
 *   S.confirm({ ok })             确认界面(叠在订票界面上);ok: true 时面容圆环里换成对勾
 *   S.look('finder' | 'result', { live })   看:取景画面 / 定格成圆角图片后的维修界面
 *   S.menu({ live })              碰一下:菜单(三道菜,每道一句为你写的提示:猜你喜欢、和上次吃过的菜比辣度、建议避雷);live 顶部胶囊
 *   S.keyboard({ text, typed, key }) 系统键盘和上方的输入栏(接在任何界面后面)
 *   S.memo(text)                  系统提示"已记住":对界面的意见记进用户偏好(接在界面后面)
 *   S.share('mine' | 'friend')    旅行分账:我的(环形图 + 四个人) / 朋友的(没有环形图,三行大字)
 *   S.friendHome()                朋友手机自己的主屏幕(屏幕加 class "sage" 换壁纸)
 *   S.example(key, 'a' | 'b')     汇报幻灯片的四个例子(travel / rent / job / paper):写的一方如实记下的事 / 读的一方按自己的条件生成的界面
 *   S.exampleOn(key, form, { row }) 同一个例子在别的设备上(form = 'desktop' | 'tablet' | 'watch' | 'hud'):电脑、平板、手表的界面,眼镜镜片里的一条提示
 *   每个都返回一段 HTML,放进 .screen(402×874)里;放好后调用 GenUIStatus.fill(屏幕) 填状态栏,再 GenUIGlass.apply / refresh。
 *   GenUIScreens.wavePath(seed) → 声波线的 SVG path(几条正弦叠加,两端收成零)。
 */
(function (global) {
  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const status = (time) => `<div class="status" data-time="${esc(time)}"></div>`;
  const live = (text) => (text ? `<div class="live solid" data-cap><span class="dot"></span>${esc(text)}</div>` : '');
  const spark = '<span class="spark"></span>';

  /* 声波线:几条频率不同的正弦叠在一起,两端收成零(线两头没有端帽,自然消失)。phase 让它跳动 */
  function wavePath(phase = 0, amp = 1) {
    const W = 358, H = 52, N = 180, pts = [];
    for (let i = 0; i <= N; i++) {
      const t = i / N, env = Math.sin(Math.PI * t) ** 1.6;
      const y = H / 2 - amp * env * 20 * (0.55 * Math.sin(t * 31 + phase) + 0.3 * Math.sin(t * 57 + 1.3 - phase * 1.7) + 0.15 * Math.sin(t * 97 + 0.4 + phase * 2.3));
      pts.push((i ? 'L' : 'M') + (t * W).toFixed(2) + ' ' + y.toFixed(2));
    }
    return pts.join('');
  }

  // 个别图标 PNG 四周留了透明边,裁掉再铺满(同 styleframes/index.html 的 ICON_CROP)
  const ICON_CROP = { settings: 'inset(10.2% 10.9% 11.7% 10.9%)', appstore: 'inset(1.4%)' };
  const SEARCH_ICON = '<svg viewBox="0 0 12 12" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><circle cx="5" cy="5" r="3.6"/><path d="M8 8l3 3"/></svg>';
  const FACE_ICON = '<svg viewBox="0 0 40 40" fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 13v-1c0-6.363.637-7 7-7h1M27 5h1c6.363 0 7 .637 7 7v1M35 27v1c0 6.363-.637 7-7 7h-1M13 35h-1c-6.363 0-7-.637-7-7v-1"/><path d="M14 15v3.5M26 15v3.5M20.5 15v6.5q0 1.6-2 1.6M14 27q6 4.4 12 0"/></svg>';
  const OK_ICON = '<svg viewBox="0 0 40 40" fill="none" stroke="#fff" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M11 21l6 6 12-13"/></svg>';
  // 地图小组件的底图(虚构的街区:几块楼、一片公园、一条河、一条主干道、几条小街),颜色由 device.css 的 .m-* 决定(浅色 / 深色)
  const MAP_SVG = '<svg viewBox="0 0 159 159"><rect class="m-bg" width="159" height="159"/>'
    + '<path class="m-park" d="M98 -2 H161 V58 Q140 66 120 54 Q102 44 98 22 Z"/>'
    + '<path class="m-water" d="M-4 128 C 30 118, 52 136, 82 130 S 132 112, 163 122" />'
    + '<g class="m-block"><rect x="8" y="10" width="34" height="26" rx="3"/><rect x="50" y="8" width="38" height="22" rx="3"/><rect x="8" y="46" width="26" height="30" rx="3"/><rect x="104" y="72" width="44" height="24" rx="3"/><rect x="44" y="86" width="40" height="22" rx="3"/><rect x="8" y="86" width="26" height="22" rx="3"/></g>'
    + '<g class="m-road-o"><path d="M-4 41 H163"/><path d="M46 -4 V112"/><path d="M96 -4 V112"/><path d="M-4 80 H163"/><path d="M38 112 H163"/></g>'
    + '<g class="m-road"><path d="M-4 41 H163"/><path d="M46 -4 V112"/><path d="M96 -4 V112"/><path d="M-4 80 H163"/><path d="M38 112 H163"/></g>'
    + '<path class="m-major-o" d="M-4 150 L 163 18"/><path class="m-major" d="M-4 150 L 163 18"/>'
    + '<circle class="m-halo" cx="72" cy="60" r="17"/><circle cx="72" cy="60" r="11.5" fill="#fff"/><circle class="m-pin" cx="72" cy="60" r="9.5"/>'
    + '<path d="M67.2 61.2 L72 56.8 L76.8 61.2 V65 H74 V62.4 H70 V65 H67.2 Z" fill="#fff"/></svg>';
  // 提醒事项小组件左上角的列表图标(蓝色圆底上一个日历形状)
  const REM_ICON = '<svg viewBox="0 0 28 28"><circle cx="14" cy="14" r="14" fill="#0a84ff"/><rect x="8" y="9" width="12" height="11" rx="2.2" fill="none" stroke="#fff" stroke-width="1.8"/><path d="M8 12.6 H20" stroke="#fff" stroke-width="1.8"/><path d="M11 7.4 V10 M17 7.4 V10" stroke="#fff" stroke-width="1.8" stroke-linecap="round"/></svg>';

  function create({ screens: D, apps: A, iconDir }) {
    const tile = (a, i, name = true) => `<div class="app"${i === null ? '' : ` data-vanish="${i}"`}><img data-sq src="${iconDir}${a.icon}.png" onerror="this.onerror=null;this.src='${iconDir}${a.icon}.svg'"${ICON_CROP[a.icon] ? ` style="object-view-box:${ICON_CROP[a.icon]}"` : ''} alt="">${a.badge ? `<b class="badge" data-cap data-badge="${a.icon}">${a.badge}</b>` : ''}${name ? `<span>${esc(a.name)}</span>` : ''}</div>`;

    function oldHome() {
      const r = A.widgets.reminders, m = A.widgets.maps;
      let i = 0;
      return status(D.home.time) + '<div class="island" data-cap></div><div class="ios">'
        + `<div class="widgets"><div class="widget w-rem" data-sq data-vanish="${i++}"><div class="hd">${REM_ICON}<b>${r.count}</b></div><div class="ttl">${esc(r.title)}</div><ul>${r.items.map((x) => `<li>${esc(x)}</li>`).join('')}</ul></div>`
        + `<div class="widget w-map" data-sq data-vanish="${i++}">${MAP_SVG}<div class="place" data-sq><b>${esc(m.place)}</b><small>${esc(m.city)}</small></div></div></div>`
        + `<div class="wlabel" style="left:28px" data-vanish="0">${esc(r.label)}</div><div class="wlabel" style="right:28px" data-vanish="1">${esc(m.label)}</div>`
        + `<div class="apps">${A.grid.map((a) => tile(a, i++)).join('')}</div>`
        + `<div class="search" data-glass="darkpill" data-vanish="${i++}">${SEARCH_ICON}搜索</div>`
        + `<div class="dock" data-glass="dock" data-vanish="${i++}">${A.dock.map((a) => tile(a, null, false)).join('')}</div></div>`;
    }

    function homeBody(h, { say = false, typed = 0, spoken = '' } = {}) {
      const cards = h.cards.map((c, k) => `<div class="card" data-glass="card"${c.agentMark ? ' data-agent' : ''}${k === 0 ? ' style="margin-top:14px"' : ''}>`
        + `<div class="t">${esc(c.title)}</div><div class="d">${esc(c.detail)}</div>`
        + (c.buttons ? `<div class="btns">${c.buttons.map((b, j) => (j === 0 ? `<span class="btn pri" data-cap>${esc(b)}</span>` : `<span class="btn" data-glass="pill">${esc(b)}</span>`)).join('')}</div>` : '')
        + '</div>').join('');
      const foot = say
        ? `<div class="spoken">${esc(spoken.slice(0, Math.max(1, typed)))}<span class="caret"></span></div><svg class="wave" viewBox="0 0 358 52" preserveAspectRatio="none"><path d="${wavePath()}"/></svg>`
        : `<div class="chips">${h.pinned.map((p) => `<span class="chip" data-glass="pill">${esc(p)}</span>`).join('')}</div><div class="ask" data-glass="bar">${spark}${esc(D.home.askPlaceholder)}</div>`;
      return `<div class="body"><div class="hello">${esc(h.greeting)}</div><div class="date">${esc(h.date)}</div>${cards}<div class="grow"></div>${foot}</div>`;
    }

    const home = (o = {}) => status(D.home.time) + live(D.home.live) + homeBody(D.home, { ...o, spoken: D.booking.spoken });

    const chips = (list, changed, cls = '') => `<div class="chips${cls}">${spark}${list.map((c, k) => `<span class="chip" data-glass="pill"${k === changed ? ' data-agent' : ''}>${esc(c)}</span>`).join('')}</div>`;

    function booking(which, { bar = false, typed = 0, live: liveText = '' } = {}) {
      const B = D.booking;
      const st = which === 'train' ? B.stateTrain : which === 'afternoon' ? B.stateAfternoon : B.stateFlight;
      const list = `<div class="list" data-glass="card" style="margin-top:10px">${st.rows.map((r) =>
        `<div class="rowi"><div><div class="time">${esc(r.time)}</div><div class="d">${esc(r.detail)}</div>${r.tag ? `<div class="tag">${esc(r.tag)}</div>` : ''}</div><div class="price">${esc(r.price)}</div></div>`).join('')}</div>`;
      const input = bar ? `<div class="ask fb" data-glass="bar">${spark}<span class="ft">${esc(B.typed.slice(0, typed))}</span><span class="caret"></span></div>` : '';
      return status(B.time) + live(liveText) + `<div class="body">${chips(st.chips, which === 'train' ? -1 : st.changedChipIndex, ' tight')}${list}<div class="grow"></div>${input}<div class="btn pri cta" data-cap>${esc(st.cta)}</div></div>`;
    }

    function confirm({ ok = false, data = null } = {}) {
      const c = data || D.booking.confirm;                 // 付款的内容:默认是机票,菜单付款时传 D.menu.confirm
      return `<div class="dim"></div><div class="sheet" data-sq><div class="lbl">${esc(c.label)}</div><div class="amount"><sup>${esc(c.currency)}</sup>${esc(c.amount)}</div>`
        + `<div class="d">${c.detail.map(esc).join('<br>')}</div><div class="face${ok ? ' ok' : ''}">${ok ? OK_ICON : FACE_ICON}</div><div style="font:500 16px/1 var(--font-cn)">${esc(c.action)}</div></div>`;
    }

    function look(which, { live: liveText = '', video = '' } = {}) {
      const L = D.look;
      const vf = (h, ring) => `<div class="vf" data-sq style="height:${h}px">${video ? `<video src="${video}" muted playsinline preload="auto"></video>` : ''}${ring ? `<span class="ring" style="left:calc(${L.pointer.x * 100}% - 30px);top:calc(${L.pointer.y * 100}% - 30px)"></span>` : ''}</div>`;
      if (which === 'finder') return status(L.time) + `<div class="body" style="top:62px">${vf(600, false)}</div>`;
      return status(L.time) + live(liveText) + `<div class="body" style="top:62px">${vf(344, true)}`
        + `<div class="chips" style="margin-top:6px">${spark}${L.chips.map((c, k) => `<span class="chip" data-glass="pill"${k === L.changedChipIndex ? ' data-agent' : ''}>${esc(c)}</span>`).join('')}</div>`
        + `<div class="list" data-glass="card" style="margin-top:6px">${L.rows.map((r) => `<div class="rowi"><div><div class="t">${esc(r.title)}</div><div class="d">${esc(r.detail)}</div></div><div class="price">${esc(r.price)}<small>${esc(r.priceSuffix || '')}</small></div></div>`).join('')}</div></div>`;
    }

    // 菜单(2026-11-18 第六版;2026-12-19 用户:要看得出它懂你,但视频里这个画面很短,元素越简约越好):店名和桌号,
    // 一张卡片三道菜,每道只有菜名、价格和一句为你写的提示(胶囊):猜你喜欢(雾蓝实心)、和上次吃过的菜比辣度、偏甜建议避雷(菜名变淡,浅红底红字)
    function menu({ live: liveText = '' } = {}) {
      const M = D.menu;
      const row = (r) => `<div class="rowi${r.pick ? ' pick' : ''}${r.avoid ? ' avoid' : ''}"><div class="main"><div class="hd"><span class="t">${esc(r.title)}</span><span class="price">${esc(r.price)}</span></div>`
        + (r.note ? `<span class="mnote-w"><span class="mnote" data-cap>${esc(r.note)}</span></span>` : '') + '</div></div>';
      return status(M.time) + live(liveText) + `<div class="body"><div class="hello" style="margin-top:18px">${esc(M.title)}</div><div class="date">${esc(M.table)}</div>`
        + `<div class="list menu-list" data-glass="card" style="margin-top:14px">${M.rows.map(row).join('')}</div>`
        + `<div class="grow"></div><div class="btn pri cta" data-cap>${esc(M.cta)}</div></div>`;
    }

    // 系统键盘(轻按 Agent 键后弹出;2026-11-19 按用户意见改成液态玻璃,和 GenUI 其他界面同一种材质):
    // 一整块玻璃,左、右、下三边贴着屏幕边(玻璃比屏幕宽,边缘的高光被屏幕裁掉),只有上面两个角是圆角;
    // 上面是输入行(雾蓝圆点 + 打出的字 + 光标 + 雾蓝的发送键,发送是交给 Agent,所以用雾蓝),下面是圆角矩形的按键。
    // 放进一层 data-glass-scope="kb" 里(见 glass.js),玻璃才盖得住下面的界面。typed 已经打出的字数,key 正在按下的键(字母或 'send')
    const ICON_UP = '<svg viewBox="0 0 20 20" width="18" height="18"><path d="M10 15.5V4.8M5.4 9.2L10 4.6l4.6 4.6" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>';
    const ICON_SHIFT = '<svg viewBox="0 0 20 20" width="18" height="18"><path d="M10 3.8l6.4 6.6h-3.6v5.6H7.2v-5.6H3.6z" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"/></svg>';
    const ICON_DEL = '<svg viewBox="0 0 22 18" width="20" height="16"><path d="M7 2.5h11.5a1.5 1.5 0 0 1 1.5 1.5v10a1.5 1.5 0 0 1-1.5 1.5H7L1.8 9z" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"/><path d="M10.5 6.3l5.2 5.4M15.7 6.3l-5.2 5.4" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg>';
    const ICON_RET = '<svg viewBox="0 0 20 20" width="18" height="18"><path d="M15.5 4.5v5.2a2 2 0 0 1-2 2H4.8M8.2 8.4L4.8 11.7l3.4 3.3" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>';
    function keyboard({ text = '', typed = 0, key = '' } = {}) {
      const K = D.keyboard;
      const cap = (c) => `<span class="k${key === c ? ' on' : ''}" data-sq>${c}</span>`;
      return `<div class="kb" data-glass="kb"><div class="kbin" data-cap>${spark}<span class="ft">${esc(text.slice(0, typed))}</span><span class="caret"></span>`
        + `<span class="go${key === 'send' ? ' on' : ''}">${ICON_UP}</span></div>`
        + `<div class="kr">${[...K.rows[0]].map(cap).join('')}</div><div class="kr r2">${[...K.rows[1]].map(cap).join('')}</div>`
        + `<div class="kr"><span class="k fn" data-sq>${ICON_SHIFT}</span>${[...K.rows[2]].map(cap).join('')}<span class="k fn" data-sq>${ICON_DEL}</span></div>`
        + `<div class="kr"><span class="k fn w" data-sq>${esc(K.num)}</span><span class="k sp" data-sq>${esc(K.space)}</span><span class="k fn w" data-sq>${ICON_RET}</span></div></div>`;
    }

    // 环形图:按每个人付的钱分段,只用墨色的深浅(雾蓝只属于 Agent)
    function donut(people) {
      const v = people.map((p) => parseFloat(String(p.paid).replace(/[^\d.]/g, ''))), sum = v.reduce((a, b) => a + b, 0);
      const R = 50, C = 2 * Math.PI * R, gap = 3;
      let acc = 0;
      const shades = [0.88, 0.6, 0.36, 0.18];
      const segs = v.map((x, k) => { const len = (x / sum) * C; const s = `<circle cx="62" cy="62" r="${R}" fill="none" stroke="rgba(28,32,38,${shades[k % 4]})" stroke-width="16" stroke-dasharray="${Math.max(0, len - gap).toFixed(2)} ${C.toFixed(2)}" stroke-dashoffset="${(-acc).toFixed(2)}" transform="rotate(-90 62 62)"/>`; acc += len; return s; });
      return `<svg viewBox="0 0 124 124">${segs.join('')}</svg>`;
    }

    function share(which) {
      const S = D.share;
      if (which === 'friend') {
        const F = S.friend;
        return status(S.time) + `<div class="body"><div class="share-h">${esc(S.toolName)}</div><div class="date">${esc(F.trip)}</div>`
          + `<div class="list big" data-glass="card" style="margin-top:18px">${F.people.map((p) => `<div class="rowi"><div class="t">${esc(p.name)}</div><div class="settle">${esc(p.settle)}</div></div>`).join('')}</div></div>`;
      }
      return status(S.time) + `<div class="body"><div class="share-h">${esc(S.toolName)}</div><div class="date">${esc(S.trip)}</div>`
        + `<div class="card donut" data-glass="card" style="margin-top:14px">${donut(S.people)}<div class="sum">${esc(S.total)}<small>${S.people.length} 个人</small></div></div>`
        + `<div class="list" data-glass="card">${S.people.map((p) => `<div class="rowi"><div><div class="t">${esc(p.name)}</div><div class="d">付了 ${esc(p.paid)}</div></div><div class="settle">${esc(p.settle)}</div></div>`).join('')}</div></div>`;
    }

    const friendHome = () => status(D.share.time) + homeBody({ ...D.share.friend, cards: D.share.friend.cards.map((c) => ({ ...c, agentMark: false })) });

    // 系统提示:这次修改已经记进用户的偏好(以后的界面都照这样)。屏幕下方一颗墨黑的胶囊,前面一个"更新完成"的标记(雾蓝圆底、白色对勾)
    const MEMO_ICON = '<svg viewBox="0 0 20 20" width="20" height="20"><circle cx="10" cy="10" r="10" fill="var(--agent)"/><path d="M5.6 10.3l3 3 5.8-6.2" fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>';
    const memo = (text) => `<div class="memo" data-cap>${MEMO_ICON}<span>${esc(text)}</span></div>`;

    // 汇报幻灯片 One More Thing 的例子(2026-12-18):攻略、房源描述、简历、论文。数据在 screens.json 的 examples
    //   kind 'record' 写的一方的手机:如实记下的事(每处一行,右边一个值,底下一行合计)
    //   kind 'plan'   读的一方的手机:按他的条件生成的界面;条目下的雾蓝小字是出处或理由
    function example(key, side) {
      const E = D.examples[key][side];
      if (E.kind === 'record') {
        return status(E.time) + `<div class="body"><div class="hello">${esc(E.title)}</div><div class="date">${esc(E.date)}</div>`
          + `<div class="list" data-glass="card" style="margin-top:14px">${E.rows.map((r) => `<div class="rowi"><div><div class="t">${esc(r.title)}</div><div class="d">${esc(r.detail)}</div></div><div class="price">${esc(r.value)}</div></div>`).join('')}</div>`
          + `<div class="card" data-glass="card" style="min-height:0;flex-direction:row;justify-content:space-between;align-items:center;padding:18px 20px"><div class="t">${esc(E.totalLabel)}</div><div class="price">${esc(E.total)}</div></div></div>`;
      }
      return status(E.time) + `<div class="body">${chips(E.chips, E.changedChipIndex)}`
        + `<div class="list" data-glass="card" style="margin-top:10px">${E.rows.map((r) => `<div class="rowi"><div><div class="time">${esc(r.time)}</div><div class="t" style="margin-top:6px">${esc(r.title)}</div><div class="tag">${esc(r.tag)}</div></div></div>`).join('')}</div>`
        + `<div class="grow"></div><div class="btn pri cta" data-cap>${esc(E.cta)}</div></div>`;
    }

    // 同一个例子在别的设备上(2026-12-19,One More Thing 的全家桶:电脑、平板、手表、眼镜都运行 GenUI)。读的一方的界面(side 'b'),排法随屏幕变,样式在 screens.css 的 .ex
    //   form 'desktop' 电脑 | 'tablet' 平板:理解条目、第一条做成大卡片、其余两条并排、底部按钮
    //   form 'watch'   手表:右上角时间、第 row 条、按钮
    //   form 'hud'     眼镜镜片里的一条提示(第 row 条)
    function exampleOn(key, form, { row = 0 } = {}) {
      const E = D.examples[key].b;
      const lines = (r) => `<div class="time">${esc(r.time)}</div><div class="t">${esc(r.title)}</div><div class="tag">${esc(r.tag)}</div>`;
      const card = (r, cls = '') => `<div class="card${cls ? ' ' + cls : ''}" data-glass="card">${lines(r)}</div>`;
      const cta = `<div class="btn pri cta" data-cap>${esc(E.cta)}</div>`;
      if (form === 'hud') return `<div class="ex hud"><div class="hud">${spark}<div>${lines(E.rows[row])}</div></div></div>`;
      if (form === 'watch') return `<div class="wt">${esc(E.time)}</div><div class="ex watch">${card(E.rows[row])}${cta}</div>`;
      const [first, ...rest] = E.rows;
      return status(E.time) + `<div class="ex ${form === 'desktop' ? 'desk' : 'tab'}">${chips(E.chips, E.changedChipIndex)}${card(first, 'hero')}`
        + `<div class="pair">${rest.map((r) => card(r)).join('')}</div>${cta}</div>`;
    }

    return { oldHome, home, booking, confirm, look, menu, share, friendHome, keyboard, memo, example, exampleOn };
  }

  global.GenUIScreens = { create, wavePath };
})(typeof window !== 'undefined' ? window : globalThis);
