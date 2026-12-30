/* 整场汇报的页、每一下点击和讲稿(唯一来源:网页版的演讲者视图和 PPT 版的备注都从这里取)。
 * 结构 2026-12-18 用户批准:封面 → 基础推导 → 开场视频 → One More Thing;页码与批准的大纲一致(封面是第 0 页)。
 * 版式按苹果发布会的标准(2026-12-18 用户要求):一页一件事,大标题 + 一句灰色说明,产品画面要大。
 * title 是这一页的标题(演讲者视图里显示);画面上的标题由各页自己排。notes 是讲稿要点,不是逐字稿。 */
import { coverScene, holdScene } from './scenes/cover.js';
import { phoneScene } from './scenes/phone.js';
import { layersScene } from './scenes/layers.js';
import { loopScene } from './scenes/loop.js';
import { providerScene } from './scenes/provider.js';
import { cloudScene } from './scenes/cloud.js';
import { agentScene } from './scenes/agent.js';
import { interactScene } from './scenes/interact.js';
import { mediaScene } from './scenes/media.js';
import { examplesScene } from './scenes/example.js';
import { statementScene, videoScene, todoScene } from './scenes/simple.js';

const VIDEO = '../../demo/opening-video/out/opening-v15.mp4';

export const scenes = [
  coverScene([
    { page: 0, title: '封面', notes: '(开场前停在这一页)' },
  ], { wordmark: true, author: '', meta: '多媒体技术 · 期末汇报 · 2026 年 12 月' }),

  /* ================= 基础推导 ================= */
  phoneScene([
    { page: 1, title: '今天的手机', notes: '这是我们手机现在的样子。\n屏幕上每一个图标背后，都是一家开发商：他们把自己的服务做成 APP，分发给我们，满足我们的需求。\n但在 AI 时代，软件开发的工作方式已经发生了天翻地覆的变化。' },
  ]),
  layersScene([
    { page: 2, title: 'APP 的构成', dur: 1.2, notes: '先看今天一个 APP 是怎么做出来的。\n它由三层组成：前端，是我们看到、点到的界面；后端，处理业务逻辑、提供接口、做鉴权；数据库，存放数据。\n每一层背后都有一支团队，按传统的比例，前端的人最多，后端其次，数据库最少。' },
    { page: 3, title: 'BaaS', notes: '先看后端。BaaS，Backend as a Service，后端即服务。以 Supabase 为代表，它把后端合并到了数据库这一层。\n接口由数据库的结构自动生成；鉴权、行级权限、实时订阅、文件存储，都是现成的服务。前端可以直接连到这一层。\n后端不再需要一支独立于数据库的团队。' },
    { page: 4, title: 'AI 接管前端', dur: 2.4, notes: '再看前端。前端工程师的工作，正在被 AI 完全接管。我听说很多大厂已经取消了这个岗位。' },
  ]),
  loopScene([
    { page: 5, title: '无脑的循环', dur: 2.2, notes: '于是，整个 APP 的开发几乎变成了这样一个圈：发现用户的需求，程序员对着 AI 复述这些需求，AI 交付新版本的应用，用户再来使用。\n那么，用户的需求，为什么要兜这么大一圈？\nAI 的能力进化并没有停滞。在这样的背景下，我们需要重新思考软件开发和用户之间的关系。' },
    { page: 6, title: '程序员驱动 → 用户驱动', dur: 1.8, notes: '于是，前端也从程序员驱动，变成用户驱动：用户的需求直接交给 AI，界面由 AI 实时生成。' },
    { page: 6, dur: 1.2, notes: '这就是 GenUI。' },
  ]),
  providerScene([
    { page: 7, title: '开发商 → 服务提供商', notes: '今天，开发商把服务做成 APP，放进应用商店，用户下载使用。' },
    { page: 7, dur: 1.6, notes: '没有了 APP，开发商就变成了服务提供商。应用商店不再存在，取而代之的是一份写给 AI 看的服务声明：我的服务什么时候用、怎么用。用户不需要知道该调用哪项服务，这是 AI 知道的。' },
    { page: 7, dur: 1.4, notes: '没有商店以后，发现新东西更要靠分享。服务拆得更细，分享也更轻：朋友只想要其中一个功能，就只分享这一个功能。' },
  ]),
  cloudScene([
    { page: 8, title: '云侧 · 端侧', dur: 1.8, notes: '端侧的算力，还不足以生成精美、完备的界面组件，所以这是大模型和端侧算力的配合。\n云侧的大模型，负责理解复杂的意图、规划任务、设计界面的结构；端侧负责即时的触控响应，个人信息不出手机。\n复杂的意图交给云端；云端传回来的不是画面，是一张图纸，也就是界面的结构。手机用自己的组件库，就地渲染出来。' },
    { page: 8, dur: 1.8, notes: '界面分三层：固定层不需要模型，复用层在端侧，只有新的需求才要云端生成。用得越久，复用层越厚，需要云端的情况越少。' },
  ]),
  agentScene([
    { page: 9, title: '个人 Agent', notes: '过去，AI 只是 APP 里的一个功能。' },
    { page: 9, dur: 1.4, notes: '现在，AI 已经成为一个系统级的角色。' },
    { page: 9, notes: '那么，我们手上的这块屏幕，就可以成为真正意义上的 personal agent：它对我们有更多的感知，也就更了解我们，不用开口，它已经准备好了。' },
  ]),
  interactScene([
    { page: 10, title: '交互设计', dur: 4.2, notes: '碰屏幕是做事，按 Agent 键是和它说话。长按在屏幕上已经有别的用途，所以我们给 Agent 一个单独的、全职的按键。\n按住是说，轻按是打字，连按两下是拍。\n还有第四种：不用表达。系统会根据它对你的了解，提前准备好。\n那么，它长什么样？' },
  ]),

  /* ================= 开场视频 ================= */
  videoScene(VIDEO, [
    { page: '视频', title: '开场视频', notes: '(播放视频，不说话。播完自动停在下一张停留页，不会提前进入 One more thing)' },
  ]),
  holdScene([
    { page: '过渡', title: 'GenUI 小结', notes: '(视频播完自动停在这一页，等待你现场口头总结并引出 One more thing；准备好后再主动点击进入下一页)' },
  ]),

  /* ================= One More Thing ================= */
  statementScene('omt', 'One more thing', [
    { page: 11, title: 'One more thing', notes: 'One more thing.' },
  ], { cls: 'latin' }),
  mediaScene([
    { page: 12, title: '我们的交流方式多种多样', notes: '我们的世界无时无刻不在发生着交流。正如我现在讲话、你们在听；我做了 PPT、你们在看。信息以多种媒介的形式，从一个人流向另一个人。' },
    { page: 13, title: 'AI 时代', dur: 1.6, notes: '到了 AI 时代，两端各多了一个 AI：A 让 AI 帮他写，B 让 AI 帮他读。' },
    { page: 14, title: '还需要媒介吗？', notes: '可中间这个媒介，是为人设计的。两端既然都是 AI，它还需要以这种形式存在吗？' },
    { page: 14, dur: 1.3, notes: '一条路，是把它换成一种更适合 AI 的形式。' },
    { page: 14, dur: 1.6, notes: '另一条路，是干脆拿掉它：A 的 AI 直接和 B 的 AI 对接。' },
    { page: 15, title: '回到 APP', dur: 1.6, notes: '回到开头的 APP。用户被 AI 调研，变成需求；需求再由 AI 写成 APP，服务于用户。这正是同一个模型。' },
    { page: 15, dur: 1.6, notes: '中间的需求，两端都是 AI，拿掉它。' },
    { page: 15, dur: 1.9, notes: '而这条链的首尾，是同一个人。把它画成一个环，就是 GenUI。' },
  ]),
  examplesScene({
    title: [[0, '不止如此……'], [2, '重新思考……']],
    rows: [
      { key: 'travel', title: '旅行攻略', mode: 'drop', medium: '攻略', a: ['去过的人', '一路记下的经历'], b: ['你', '为你生成的行程'] },
      { key: 'rent', title: '租房', mode: 'drop', medium: '房源描述', a: ['房东', '如实记下的房子'], b: ['租客', '按你的条件生成'] },
      { key: 'job', title: '求职', mode: 'form', medium: '简历', a: ['求职者', '做过的事'], b: ['招聘方', '按岗位生成'] },
      { key: 'paper', title: '论文', mode: 'form', medium: '论文', a: ['作者', '实验与结论'], b: ['审稿人', '按关注点生成'] },
    ],
    stat: ['21%', 'ICLR 2026 · 完全由 AI 生成的审稿意见'],
  }, [
    { page: 16, title: '不止如此……', dur: 1.8, notes: '不止如此。同样的链，到处都是，我们只挑了四个。旅行攻略：去过的人用 AI 写，要去的人用 AI 读。租房：房东写房源描述，租客一条条地看。求职：求职者用 AI 写简历，招聘方用 AI 筛简历。论文：ICLR 2026 大约 21% 的审稿意见，已经完全由 AI 生成。' },
    { page: 16, dur: 1.8, notes: '攻略和房源描述，可以干脆拿掉：去过的人、房东的手机，如实记下真实的经历和这套房子。简历和论文，换一种形式：变成给 AI 读的结构。\n打开脑洞，值得这样改变的，还有太多太多。' },
    { page: 17, title: '重新思考……', dur: 1.8, notes: '读的一方拿到的，是按自己的条件生成的界面。而且不只在手机上：审稿人在电脑上读按关注点整理的论文，招聘方在平板上看按岗位组织的经历，手机和手表上是为你生成的行程，看房的时候，眼镜里就是房东实测的采光。\n手机只是其中之一。每一块屏幕，都值得用 GenUI 重新思考。' },
  ]),
  coverScene([
    { page: 18, title: '结尾', notes: '中间物会一件件消失，但节点永远是人。\n下一种媒介，也许不再有形态。\n谢谢。' },
  ], { id: 'end', part: 'end', thanks: '谢谢', author: '' }),
];
