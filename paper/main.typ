// GenUI 课程期末论文
// 结构与格式依据 GB/T 7713.2—2022《学术论文编写规则》(附录 B 字号字体);
// 参考文献依据 GB/T 7714—2025,顺序编码制;标点、数字依据 GB/T 15834—2011、GB/T 15835—2011。
// 编译:typst compile paper/main.typ "paper/genui.pdf"

// ---------- 字体与字号 ----------
#let latin = (name: "Times New Roman", covers: "latin-in-cjk")
#let song = (latin, "Songti SC")
#let hei = (latin, "Heiti SC")
#let kai = (latin, "Kaiti SC")
#let fang = (latin, "Zhuque Fangsong (technical preview)")
#let 小二 = 18pt
#let 四号 = 14pt
#let 小四 = 12pt
#let 五号 = 10.5pt
#let 小五 = 9pt

#set document(title: "GenUI：界面由大模型按需生成的手机操作系统设计")
#set page(paper: "a4", margin: 2.5cm)
#set text(lang: "zh", region: "cn", font: song, size: 五号)
#set par(justify: true, leading: 1em, spacing: 1em, first-line-indent: (amount: 2em, all: true))

// ---------- 标题 ----------
#set heading(numbering: "1.1")
#show heading: set par(first-line-indent: 0pt, justify: false)
#show heading.where(level: 1): it => block(above: 1.8em, below: 1.1em, text(font: hei, size: 小四, weight: "regular")[
  #if it.numbering != none [#counter(heading).display(it.numbering)#h(1em)]#it.body])
#show heading.where(level: 2): it => block(above: 1.4em, below: 0.9em, text(font: hei, size: 五号, weight: "regular")[
  #if it.numbering != none [#counter(heading).display(it.numbering)#h(1em)]#it.body])
#show heading.where(level: 3): it => block(above: 1.2em, below: 0.8em, text(font: hei, size: 五号, weight: "regular")[
  #if it.numbering != none [#counter(heading).display(it.numbering)#h(1em)]#it.body])

// ---------- 图表:全文连续编号,图题在下、表题在上,小五号黑体 ----------
#set figure(numbering: "1", gap: 0.7em)
#show figure.where(kind: image): set figure(supplement: "图")
#show figure.where(kind: table): set figure(supplement: "表")
#show figure.where(kind: table): set figure.caption(position: top)
#show figure.where(kind: table): set block(breakable: true)
#show figure: set block(above: 1.3em, below: 1.3em)
#show figure.caption: it => {
  set text(font: hei, size: 小五)
  set par(first-line-indent: 0pt, justify: false)
  [#it.supplement#context it.counter.display(it.numbering)#h(1em)#it.body]
}
#show table: set text(size: 小五)
#show table: set par(first-line-indent: 0pt, justify: false, leading: 0.55em, spacing: 0.55em)
#show raw: set text(font: ("Menlo", "PingFang SC"), size: 8pt)
#show raw.where(block: true): set par(first-line-indent: 0pt, leading: 0.5em)

// 正文中引用图表写作"图1""表1"(数字与"图"之间不空格)
#show ref: it => {
  let el = it.element
  if el != none and el.func() == figure {
    link(el.location(), [#el.supplement#numbering(el.numbering, ..el.counter.at(el.location()))])
  } else { it }
}

// 三线表
#let tbl(cols, head, ..cells, al: left + horizon) = table(
  columns: cols, stroke: none, inset: (x: 4pt, y: 3.2pt), align: al,
  table.hline(stroke: 1.1pt),
  table.header(..head.map(h => text(font: hei)[#h])),
  table.hline(stroke: 0.55pt),
  ..cells,
  table.hline(stroke: 1.1pt),
)
#let fig(path, cap, w: 100%) = figure(image(path, width: w), caption: cap)

// ---------- 参考文献:顺序编码制,按正文中第一次引用的先后编号 ----------
#let refs = (
  zhihu: [谈一谈互联网产品设计阶段的工作流程[EB/OL]. 知乎专栏[2026-12-18]. #link("https://zhuanlan.zhihu.com/p/24178778")],
  sensortower: [Briskman J. 2026 State of Mobile: AI moves mobile into its next phase[EB/OL]. Sensor Tower, (2026-01)[2026-12-18]. #link("https://sensortower.com/blog/state-of-mobile-2026")],
  review42: [Review42 Editorial. App usage statistics 2026: time, downloads & spend[EB/OL]. (2026-10-26)[2026-12-18]. #link("https://resources.review42.com/app-usage-statistics/")],
  supabase: [Supabase. Supabase docs[EB/OL]. [2026-12-18]. #link("https://supabase.com/docs")],
  genui-blog: [Leviathan Y, Valevski D, Natchu V, et al. Generative UI: a rich, custom, visual interactive user experience for any prompt[EB/OL]. Google Research, (2025-11-18)[2026-12-18]. #link("https://research.google/blog/generative-ui-a-rich-custom-visual-interactive-user-experience-for-any-prompt/")],
  genui-paper: [Leviathan Y, Valevski D, Kalman M, et al. Generative UI: LLMs are effective UI generators[PP/OL]. arXiv: 2604.09577, 2026[2026-12-18]. #link("https://arxiv.org/abs/2604.09577")],
  wangl: [Wang L, Ma C, Feng X, et al. A survey on large language model based autonomous agents[J]. Frontiers of Computer Science, 2024, 18(6): 186345. DOI: 10.1007/s11704-024-40231-1.],
  xiz: [Xi Z, Chen W, Guo X, et al. The rise and potential of large language model based agents: a survey[PP/OL]. arXiv: 2309.07864, 2023[2026-12-18]. #link("https://arxiv.org/abs/2309.07864")],
  garrett: [Garrett J J. 用户体验要素：以用户为中心的产品设计[M]. 范晓燕, 译. 2版. 北京: 机械工业出版社, 2011.],
  cooper: [Cooper A, Reimann R, Cronin D, et al. About Face 4：交互设计精髓[M]. 倪卫国, 刘松涛, 薛菲, 等译. 北京: 电子工业出版社, 2015.],
  huxiu: [AING硬迹. 豆包手机没声了？第二代要来了[EB/OL]. 虎嗅, (2026-05-07)[2026-12-18]. #link("https://m.huxiu.com/article/4856237.html")],
  jiemian2: [齐笑. Agent手机的三条路线与一场权力游戏[EB/OL]. 界面新闻, (2026-07-25)[2026-12-18]. #link("https://www.jiemian.com/article/14825848.html")],
  nfdsb: [南方都市报. AI手机下半场竞争开启，豆包手机助手为何先问App意见[EB/OL]. 同花顺财经, (2026-09-18)[2026-12-18]. #link("https://news.10jqka.com.cn/20260918/c680072885.shtml")],
  stepx: [卜淑情. 阶跃星辰AI手机STEPX Neo正式亮相，同步发布大模型原生终端品牌[EB/OL]. 华尔街见闻, (2026-07-13)[2026-12-18]. #link("https://wallstreetcn.com/articles/3776813")],
  siri: [Thomson Reuters. Factbox: foldable iPhone, pricier 18 Pro unveiled in Apple's first event under Ternus[EB/OL]. WABX, (2026-09-09)[2026-12-18]. #link("https://wabx.net/2026/09/09/factbox-foldable-iphone-pricier-18-pro-unveiled-in-apples-first-event-under-ternus/")],
  afm: [Gunter T, Wang Z, Wang C, et al. Apple Intelligence foundation language models[PP/OL]. arXiv: 2407.21075, 2024[2026-12-18]. #link("https://arxiv.org/abs/2407.21075")],
  appagent: [Zhang C, Yang Z, Liu J, et al. AppAgent: multimodal agents as smartphone users[PP/OL]. arXiv: 2312.13771, 2023[2026-12-18]. #link("https://arxiv.org/abs/2312.13771")],
  mobileagent: [Wang J, Xu H, Ye J, et al. Mobile-Agent: autonomous multi-modal mobile device agent with visual perception[PP/OL]. arXiv: 2401.16158, 2024[2026-12-18]. #link("https://arxiv.org/abs/2401.16158")],
  nothing: [Vlad. Nothing's personalized AI-generated Essential Apps now in beta[EB/OL]. GSMArena, (2026-02-10)[2026-12-18]. #link("https://www.gsmarena.com/nothings_personalized_aigenerated_essential_apps_now_in_beta-news-71496.php")],
  appless: [thesys. appless: what if your phone had no apps[CP/OL]. GitHub[2026-12-18]. #link("https://github.com/thesysdev/appless")],
  react: [Yao S, Zhao J, Yu D, et al. ReAct: synergizing reasoning and acting in language models[C/OL]\/\/The Eleventh International Conference on Learning Representations. Kigali: ICLR, 2023[2026-12-18]. #link("https://arxiv.org/abs/2210.03629")],
  a2ui: [Google A2UI Team. Introducing A2UI: an open project for agent-driven interfaces[EB/OL]. Google for Developers Blog, (2025-12-15)[2026-12-18]. #link("https://developers.googleblog.com/en/introducing-a2ui-an-open-project-for-agent-driven-interfaces/")],
  mcpapps: [MCP Core Maintainers. MCP Apps: bringing UI capabilities to MCP clients[EB/OL]. (2026-01-26)[2026-12-18]. #link("https://blog.modelcontextprotocol.io/posts/2026-01-26-mcp-apps/")],
  mcp: [Model Context Protocol. Specification: version 2025-06-18[EB/OL]. (2025-06-18)[2026-12-18]. #link("https://modelcontextprotocol.io/specification/2025-06-18")],
  appfn: [Android Developers. AppFunctions overview[EB/OL]. [2026-12-18]. #link("https://developer.android.com/ai/appfunctions")],
  appfn-news: [Li A. Google details MCP-like 'AppFunctions' that let Gemini use Android apps[EB/OL]. 9to5Google, (2026-02-25)[2026-12-18]. #link("https://9to5google.com/2026/02/25/android-appfunctions-gemini/")],
  a2a: [Surapaneni R, Jha M, Vakoc M, et al. Announcing the Agent2Agent Protocol (A2A)[EB/OL]. Google for Developers Blog, (2025-04-09)[2026-12-18]. #link("https://developers.googleblog.com/en/a2a-a-new-era-of-agent-interoperability/")],
  tmt: [世界模型工场. 争夺AI手机入口，豆包和微信打起来了[EB/OL]. 钛媒体, (2026-06-04)[2026-12-18]. #link("https://www.tmtpost.com/8014776.html")],
  counterpoint: [Pathak T, Chauhan K. GenAI smartphone share to rise to 45% of global shipments in 2026[EB/OL]. Counterpoint Research, (2026-06-22)[2026-12-18]. #link("https://counterpointresearch.com/en/insights/genai-smartphone-share-to-rise-to-45-percent-of-global-shipments-in-2026")],
  technews: [邱倢芯. 調研：2026 年 GenAI 智慧手機將占全球出貨量 45%[EB/OL]. 科技新報, (2026-06-24)[2026-12-18]. #link("https://technews.tw/2026/06/24/2026-genai-smartphone-shipment/")],
  jiemian1: [金玙璠. 努比亚、阶跃、荣耀，谁在定义AI手机？[EB/OL]. 界面新闻, (2026-07-19)[2026-12-18]. #link("https://www.jiemian.com/article/14789977.html")],
  lanjing: [翟智超. 小米荣耀等手机厂争抢Agent入口：表面拼“懂你”，实质抢调度权[EB/OL]. 蓝鲸财经, (2026-09-21)[2026-12-18]. #link("https://www.lanjinger.com/d/1789959577527259471")],
  wscn: [黄昱. 微信支付宝双双下场：Agent开始改造小程序生态了[EB/OL]. 华尔街见闻, (2026-06-23)[2026-12-18]. #link("https://wallstreetcn.com/articles/3775293")],
  jiemian3: [郭梦仪. 一场比小程序更大的收编[EB/OL]. 界面新闻, (2026-06-12)[2026-12-18]. #link("https://www.jiemian.com/article/14581636.html")],
  norman: [Norman D A. 设计心理学1：日常的设计[M]. 小柯, 译. 北京: 中信出版社, 2015.],
)
#let cited = state("cited", ())
#let cite-nums(a, keys) = {
  let n = keys.map(k => a.position(x => x == k) + 1).sorted()
  // 连续三个以上写成"1-3"
  let out = ()
  let i = 0
  while i < n.len() {
    let j = i
    while j + 1 < n.len() and n.at(j + 1) == n.at(j) + 1 { j += 1 }
    if j - i >= 2 { out.push(str(n.at(i)) + "-" + str(n.at(j))) } else { for k in range(i, j + 1) { out.push(str(n.at(k))) } }
    i = j + 1
  }
  out.join(",")
}
#let c(..keys) = {
  let ks = keys.pos()
  for k in ks { assert(k in refs, message: "没有这条参考文献:" + k); cited.update(a => if k in a { a } else { a + (k,) }) }
  context super(typographic: false)[[#cite-nums(cited.get(), ks)]]
}

// =====================================================================
// 封面(不编页码)
// =====================================================================
#page(numbering: none, margin: (x: 3cm, top: 3.5cm, bottom: 3cm))[
  #set par(first-line-indent: 0pt, justify: false)
  #align(center)[
    #text(font: kai, size: 四号)[GenUI]
    #v(0.6cm)
    #text(font: hei, size: 26pt, tracking: 0.12em)[课程期末论文]
    #v(3.2cm)
    #text(font: hei, size: 18pt)[GenUI：界面由大模型按需生成的]
    #v(0.2cm)
    #text(font: hei, size: 18pt)[手机操作系统设计]
    #v(4cm)
    #set text(size: 小四)
    #let row(k, v) = (text(font: hei)[#k], box(width: 6.6cm, stroke: (bottom: 0.6pt), inset: (bottom: 4pt))[#align(center)[#v]])
    #grid(columns: (auto, auto), column-gutter: 0.6em, row-gutter: 1.1em, align: (right + bottom, center + bottom),
      ..row("课程名称", "多媒体技术"),
    )
    #v(2.6cm)
    #text(size: 小四)[2026 年 12 月]
  ]
]

// =====================================================================
// 目录(罗马数字页码)
// =====================================================================
#set page(numbering: "I", footer: context align(center, text(font: latin.name, size: 小五, counter(page).display("I"))))
#counter(page).update(1)
#align(center, text(font: hei, size: 四号)[目#h(1em)录])
#v(0.8em)
#show outline.entry.where(level: 1): set text(font: hei)
#show outline.entry.where(level: 1): set block(above: 0.9em)
#outline(title: none, depth: 2, indent: 2em)

// =====================================================================
// 正文(阿拉伯数字页码)
// =====================================================================
#pagebreak()
#set page(numbering: "1", footer: context align(center, text(font: latin.name, size: 小五, counter(page).display("1"))))
#counter(page).update(1)

#align(center)[
  #set par(first-line-indent: 0pt, justify: false)
  #text(font: hei, size: 小二)[GenUI：界面由大模型按需生成的手机操作系统设计]
  #v(0.6em)
  #text(font: kai, size: 小四)[GenUI]
  #v(0.2em)
  #text(size: 小五)[]
]
#v(0.6em)
#block(inset: (x: 2em))[
  #set text(size: 小五, font: fang)
  #set par(first-line-indent: 0pt, leading: 0.8em)
  #text(font: hei)[摘　要：]智能手机以应用为中心组织功能，用户办一件事往往要在多个应用之间查找、切换和重复输入。大语言模型能够理解自然语言意图、规划任务并输出结构化的界面描述，为改变这种组织方式提供了条件。本文借鉴 AI Agent 的感知、规划、行动与记忆思想，按照互联网产品设计流程，设计了一款没有应用、界面由大模型按需生成的手机操作系统 GenUI。需求分析部分基于公开数据和竞品资料完成用户分析、竞品分析与需求整理，确定“生成界面而非代为操作应用”的方向，并给出端云协同的实现方法：云端大模型理解意图、规划任务并输出声明式的界面图纸，端侧用固定组件库渲染，以固定、复用、即时三层界面兼顾速度与可靠性；服务商以能力声明接入，取代应用商店。交互设计部分以一个专用的 Agent 键统一说、写、看三种表达方式，系统先把自己的理解以可点改的条目摆在界面上，付款等敏感操作一律使用不由 AI 生成的固定确认界面。视觉设计部分以雾白、墨黑、雾蓝三种颜色和玻璃、实体两种材质区分界面的来源，建立了视觉规范和标准控件库，并制作了 65 秒的演示视频。设计表明，生成式界面能把手机从运行应用的机器变为围绕用户要办的事组织界面的个人 Agent，其落地仍取决于生成延迟、推理成本和服务商的开放程度。

  #text(font: hei)[关键词：]生成式界面；大语言模型；AI Agent；手机操作系统；产品设计；交互设计
]
#v(0.8em)
#align(center)[
  #set par(first-line-indent: 0pt, justify: false)
  #text(font: "Times New Roman", size: 小四, weight: "bold")[GenUI: Design of a Mobile Operating System Whose Interfaces Are Generated on Demand by Large Language Models]
  #v(0.4em)
  #text(font: "Times New Roman", size: 小五)[GenUI]
  #v(0.1em)
]
#v(0.4em)
#block(inset: (x: 2em))[
  #set text(size: 小五, font: "Times New Roman")
  #set par(first-line-indent: 0pt, leading: 0.65em)
  *Abstract:* Smartphones organise functions around apps, so getting one thing done often means searching, switching and re-entering information across several apps. Large language models can understand intent expressed in natural language, plan tasks and output structured interface descriptions, which makes a different organisation possible. Drawing on the perception–planning–action–memory view of AI agents and following the internet product design process, this paper designs GenUI, a mobile operating system with no apps whose interfaces are generated on demand. The requirements analysis, based on public data and competitor materials, covers users, competitors and a prioritised requirement pool, and sets the direction of generating interfaces instead of operating existing apps on the user's behalf. The implementation is device–cloud collaborative: a cloud model interprets intent, plans the task and returns a declarative interface blueprint, which the device renders with a fixed component library; fixed, reused and on-the-spot interface layers balance speed and reliability, and service providers join by declaring capabilities instead of publishing apps. The interaction design unifies speaking, typing and showing through a dedicated Agent key, puts the system's understanding on screen as editable chips, and routes every payment and other sensitive step through a fixed confirmation screen that is never generated. The visual design uses three colours (mist white, ink black, mist blue) and two materials (glass, solid) to show where each part of the interface comes from, and is delivered as a visual specification, a component library and a 65-second demo video. The design suggests that generative interfaces can turn the phone from a machine that runs apps into a personal agent that organises the interface around what the user wants done, while latency, inference cost and the openness of service providers remain the main constraints.

  *Key words:* generative user interface; large language model; AI agent; mobile operating system; product design; interaction design
]

// ---------------------------------------------------------------------
#heading(numbering: none)[0#h(1em)引言]

智能手机已经是人们办事的主要工具。Sensor Tower 的年度报告显示，全球用户平均每天在移动应用上花费约 3.6 小时#c("sensortower")。但手机组织功能的方式十多年来没有根本变化：功能装在一个个应用里，应用由开发者为所有用户预先设计。一部手机平均装有约 80 个应用，用户每天只打开其中 9 至 10 个，每月约 30 个#c("review42")。要办一件事，用户先得想好“该用哪个应用”，再在应用之间切换、重复登录和输入；同一件事的信息分散在不同公司的界面里，界面怎么排、先显示什么，用户无权改动。

本文设计的 GenUI 是一个没有应用的手机操作系统。用户说一句话、打一行字、拍一下眼前的东西，或者什么都不做，系统就理解要办的事，当场生成办这件事所需的界面，并调用相应的服务把事办成。它的主要用途是处理日常的“服务型”事务，例如出行订票、上门维修、在餐馆点餐、与朋友一起记账，以及与他人沟通租房这类需要双方协调的事。界面由用户自己的手机生成，按“事”而不是按“公司”组织，用户可以随时修改。

设计思路来自软件开发方式的变化。后端已经可以作为现成的服务直接使用，例如 Supabase 把数据库、身份认证、存储、实时消息和边缘函数做成了开箱即用的服务#c("supabase")；大语言模型又已经能够为任意请求生成可交互的界面#c("genui-blog", "genui-paper")。前端因此可以从“开发者预先做好”变为“按用户的需要即时生成”，应用开发商随之变为服务提供商，只交付能力。考虑到端侧算力目前还不足以独立生成完整而精美的界面，GenUI 由云端大模型与端侧协同完成。整个系统借鉴 AI Agent 的思想#c("wangl", "xiz")：用 Agent 键和摄像头感知用户的意图，由大模型规划任务并设计界面，通过服务接口行动，并在个人记忆库中积累偏好。

全文按互联网产品设计阶段的工作流程#c("zhihu")组织：第 1 章为需求分析，包括用户分析、竞品分析、需求整理、核心流程、技术分析和商业市场分析；第 2 章为交互设计，包括信息架构、业务流程、页面流程、低保真原型、高保真原型和交互说明；第 3 章为视觉设计，包括视觉概念稿、视觉设计图和标注切图；第 4 章为结论。本文的界面原型、设计规范与 65 秒的演示视频出自同一套设计文件，视频的分段说明见附录 A。

// ---------------------------------------------------------------------
= 需求分析

== 用户分析

本次用户分析以案头研究为主：整理公开的应用使用数据、行业报告和竞品资料，并对现有手机办事的流程逐步走查，归纳用户的目的、行为、问题、使用场景和现有的解决方式。受条件所限，没有开展访谈和问卷调查。下文的用户画像是依据上述资料构建的典型用户，用于指导设计取舍，不代表抽样统计的结果，这也是后续需要补足的工作。

从“办事”这个角度看，几乎每一位手机用户都会受益，但受益最明显的人群和受益的方面不同，见@tab:users。用户的共同目的是把一件事办成，而不是使用某个应用；他们遇到的问题集中在三处：找入口（该用哪个应用、功能藏在哪里）、在应用之间切换（比价、复制信息）、重复填写（地址、时间、偏好）。现有的解决方式是用户自己承担这些成本，或者请别人代办。

#figure(
  tbl((1.25fr, 2fr, 2.2fr, 1.7fr, 2.3fr),
    ("用户群体", "目的与行为", "遇到的问题", "现有解决方式", "GenUI 的受益点"),
    [事务繁多的职场人], [通勤、出差、开会之间频繁办事：订票、叫车、安排日程], [一件事要跨几个应用比价、切换，重复输入；常用操作藏在深层菜单], [多个应用来回切换；收藏、文件夹整理], [说一句话得到为这件事生成的界面；常用的事固定在主屏幕],
    [不擅长用手机的长辈], [叫车、挂号、缴费，和家人联系], [图标多、字小，找不到入口；不清楚自己在为什么付钱，怕误点], [请子女代办；只用少数几个应用], [直接说要做的事；付款前的固定确认界面写清金额和对象],
    [经常与人一起办事的年轻人], [出游、聚餐、合租，需要一起记账、约时间], [为一次活动要大家安装同一个应用、注册账号], [群聊里手工记账；推荐对方下载应用], [碰一下把功能分享给朋友，对方用自己的数据],
    [中小服务提供商], [提供出行、餐饮、维修等服务], [开发和维护多端应用成本高，获客依赖用户下载], [开发应用或小程序；入驻大平台], [只需声明能力，不必开发前端；按成交付费],
  ),
  caption: [目标用户与受益点],
) <tab:users>

据此构建了三个用户画像（@fig:persona）：事务繁多的产品经理林岚、退休教师王建国和大学生陈默，分别对应“办事效率”“看得懂、不怕错”和“与人一起办事”三类诉求。画像的写法参照目标导向设计的方法，每个画像只写与设计决策有关的目标和痛点#c("cooper")。

#fig("figures/persona.png", [用户画像]) <fig:persona>

故事板（@fig:story）以“家中水龙头漏水”为例，对照现在的做法和使用 GenUI 的做法。现在，用户从发现漏水到约好师傅，要先在几十个图标中找到能叫维修的应用，再搜索、比较评价和价格，打电话说清楚哪里漏、家在哪，上门之后还要打开另一个应用付款，至少经过三个应用。使用 GenUI 时，用户连按两下 Agent 键，把摄像头对准水龙头，系统认出“水龙头漏水”，列出附近能上门的师傅；用户选中王师傅，在固定的确认界面看一眼即可预约，之后进度显示在屏幕顶部的胶囊里。用户只表达了一次，中间的查找、比较和填写都交给了系统，人只在需要判断和确认的地方出现。

#fig("figures/story.png", [用户故事板：家中水龙头漏水]) <fig:story>

== 竞品分析

按参考文章的要求，本节只在产品层面比较竞品的用户需求、产品功能、交互流程和视觉展现，市场格局放到 1.6 节。与 GenUI 相关的产品可分为两条路线。

第一条是“代办”路线：保留现有应用，由系统级的智能体替用户操作应用。豆包手机是这条路线的代表。第一代于 2025 年 12 月推出，首批产品很快售罄，它通过模拟点击操作其他应用，随后遭到主流应用的限制，功能缩水#c("huxiu")；第二代改为通过 MCP、A2A 等协议与应用直接对接#c("jiemian2")，并推出了供第三方应用声明是否允许 AI 操作的协议#c("nfdsb")。阶跃星辰的 STEPX Neo 把系统能力按 MCP 标准拆成最小单元供智能体调用，首批合作方包括携程、支付宝、滴滴和美团#c("stepx")。苹果的新一代 Siri 能在系统应用和 30 万个以上的第三方应用中执行操作，并尽可能在设备端处理#c("siri")，其背后是约 30 亿参数的端侧模型与私有云上的服务器模型#c("afm")。学术界的 AppAgent、Mobile-Agent 也是让多模态大模型看懂屏幕截图，再模拟点按来操作手机应用#c("appagent", "mobileagent")。

第二条是“生成界面”路线：由模型直接生成界面。Google 的 Gemini 动态视图能为任意提示生成可交互的界面，评测中在不考虑生成速度时，评分者明显更偏好生成的界面，但生成一个界面常常需要一分钟以上#c("genui-blog", "genui-paper")。Nothing 的 Essential Apps 允许用户用文字描述生成个性化的小应用，2026 年 2 月进入测试#c("nothing")。开源项目 appless 演示了“每个界面都由模型生成”的手机，但其中的操作是模拟的，没有接入真实服务#c("appless")。五款代表性竞品与 GenUI 的对比见@tab:compete。

#figure(
  tbl((1.3fr, 1.6fr, 2fr, 2fr, 1.6fr, 2.2fr),
    ("产品", "用户需求", "产品功能", "交互流程", "视觉展现", "优势与不足"),
    [豆包手机], [少动手，让 AI 替我把事办完], [系统级助手跨应用执行任务], [说出需求，助手在应用里代为点按，用户等结果], [沿用各应用原有界面], [起步快；第一代依赖模拟点击，被应用限制，过程不透明],
    [阶跃星辰 STEPX Neo], [同上], [系统能力拆成 MCP 单元，与服务方直连], [说出需求，智能体调用服务], [沿用安卓与应用界面], [对接方式更稳；仍以应用为单位，依赖合作方],
    [苹果 Siri], [在熟悉的手机上多一个能干的助手], [在系统应用和第三方应用中执行操作], [唤起 Siri，说出需求，结果回到应用], [系统原有界面], [生态大、重隐私；界面与入口仍属于应用],
    [Gemini 动态视图], [把答案做成可交互的界面], [为任意提示生成界面], [在对话中提问，得到一个生成的页面], [每次不同，自由度高], [展示了生成界面的价值；慢，停留在聊天窗口里],
    [Nothing Essential Apps], [做一个只属于自己的小工具], [用文字描述生成小应用和小组件], [描述需求，生成后放在主屏幕], [统一的系统风格], [个性化；只做小工具，不接入交易服务],
    [GenUI（本文）], [把事办成，界面按我的需要来], [按意图生成界面并调用服务], [按 Agent 键说、写、看，在生成的界面上点按完成], [统一的组件库与材质], [界面和选择权归用户；依赖服务商开放，生成有延迟],
  ),
  caption: [竞品对比],
) <tab:compete>

两条路线各有短板。代办路线保留了应用和应用的界面，智能体隔着界面替人点按：一方面受制于应用方，模拟点击很容易被封禁；另一方面用户看不见中间过程，也很难在中途纠正。生成界面路线证明了生成的界面更受欢迎，但目前只存在于聊天窗口或小组件中，既没有接入真实的服务，也没有成为手机的系统本身。由此可见 GenUI 的机会有三点：第一，生成界面而不是代为操作应用，让用户看见并参与整个过程；第二，界面和选择权都属于用户，服务的排序不出售；第三，把同一套机制延伸到人与人之间，由双方的 Agent 交换必要的信息。

== 需求整理

需求来自三处：用户分析中归纳的“找、切、填”三类问题；竞品分析中暴露的过程不透明、生成慢、与真实服务脱节等问题；以及产品构想阶段对现有手机逐项审视得到的想法。初步收集后，先删去不合理或与产品方向冲突的需求，理由如下。

第一，以语音为主的交互。地铁、会议、图书馆等很多场合不便说话；语音适合发起一件事，不适合在二十个航班里比较和选择；生成的界面本来就是给人看和点的。因此改为说、写、看三种表达方式并列，用手指在界面上完成操作。第二，无屏或全新形态的硬件。让用户同时接受新硬件和新交互，风险会叠加，GenUI 仍是一部手机。第三，纯聊天的形态。订票时要看的是航班列表和价格对比，而不是一段文字。第四，由用户手动“保存界面”。常用界面的复用是系统内部的机制，用户只需感到常做的事出现得又快又稳。第五，服务商主动推送通知。没有应用之后，能打扰用户的只应有用户自己发起的事和真人发来的消息。第六，出售推荐排序，这与“选择权属于用户”的原则冲突。

保留的需求先按功能框架分为意图表达、界面生成、执行与确认、主屏幕、连接与分享、人与人六个模块，再按用户量、使用频率、开发难度和商业价值排序，形成需求池（@tab:pool）。P0 是没有它产品就不成立的需求：意图表达与界面生成、理解可见可改、固定的确认界面；P1 让产品好用并形成差异：主屏幕预测、界面复用、碰一下、分享；P2 是面向未来的延伸：由双方 Agent 完成人与人之间的事务沟通。

#figure(
  tbl((0.6fr, 3.4fr, 1.1fr, 0.7fr, 0.7fr, 0.7fr, 0.8fr, 0.7fr),
    ("编号", "需求", "模块", "用户量", "频率", "难度", "商业价值", "优先级"),
    al: (center + horizon, left + horizon, left + horizon, center + horizon, center + horizon, center + horizon, center + horizon, center + horizon),
    [R01], [按 Agent 键用说、写、看表达意图], [意图表达], [高], [高], [中], [高], [P0],
    [R02], [按意图生成界面，并调用服务完成], [界面生成], [高], [高], [高], [高], [P0],
    [R03], [系统的理解以条目显示在界面顶部，可点改], [界面生成], [高], [高], [中], [中], [P0],
    [R04], [对眼前的界面提意见，系统修改并记住偏好], [界面生成], [中], [中], [中], [中], [P0],
    [R05], [付款、发送、删除使用固定的确认界面], [执行与确认], [高], [中], [低], [高], [P0],
    [R06], [按事授权，办完即止], [执行与确认], [高], [中], [中], [高], [P0],
    [R07], [进行中的事以胶囊常驻屏幕顶部], [执行与确认], [高], [高], [低], [中], [P1],
    [R08], [常用界面复用，只刷新数据], [界面生成], [高], [高], [中], [中], [P1],
    [R09], [主屏幕显示预测卡片和用户固定的常用的事], [主屏幕], [高], [高], [中], [中], [P1],
    [R10], [拍摄眼前的东西，由系统看懂并生成界面], [意图表达], [中], [中], [高], [中], [P1],
    [R11], [手机碰一下标签获取服务（如点餐）], [连接与分享], [中], [中], [中], [高], [P1],
    [R12], [把一个功能分享给朋友，对方用自己的数据], [连接与分享], [中], [低], [中], [中], [P1],
    [R13], [断网时固定层和复用层照常可用], [界面生成], [高], [低], [中], [低], [P1],
    [R14], [由双方 Agent 完成人与人之间的事务沟通], [人与人], [中], [中], [高], [高], [P2],
    [R15], [换机时迁移个人记忆库], [主屏幕], [高], [低], [中], [中], [P2],
  ),
  caption: [需求池],
) <tab:pool>

“没有应用”并不意味着所有软件都由 AI 生成。按用户真正想要的东西，现有应用可分为六类，在 GenUI 中分别处理（@tab:apptypes）。判断的标准是“界面是手段，还是界面本身就是价值”：只有重工具和游戏这两小块的界面是多年打磨的成果，需要整体保留提供方的界面；其余各类的界面都可以由系统生成或统一提供。GenUI 也不打算减少人们刷视频和聊天的时间，它减少的是花在办事上的时间。

#figure(
  tbl((1.4fr, 1.6fr, 2.2fr, 3.8fr),
    ("类型", "用户要的是什么", "例子", "在 GenUI 中的处理方式"),
    [服务型], [把现实中的事办成], [打车、外卖、订票、缴费、维修], [服务商声明能力，界面由系统生成；GenUI 的主场],
    [工具型（轻）], [处理一点东西], [计算器、记账、翻译、扫描], [按需生成，可以为个人定制],
    [工具型（重）], [专业的制作], [视频剪辑、绘图、编程], [界面即价值，保留提供方的界面，在本地运行],
    [内容型（流式）], [看和听], [短视频、音乐、新闻、长视频], [平台只供应内容，系统提供统一的播放和浏览界面],
    [内容型（体验）], [玩], [大型游戏], [保留提供方的界面；云游戏在云端渲染后把画面传回],
    [关系型], [和别人保持联系], [即时通讯、社交网络], [界面由系统生成，人与人直接沟通；事务性沟通可交给双方的 Agent],
    [个人数据型], [保管自己的东西], [相册、文件、笔记、健康记录], [并入个人记忆库，需要时生成查看界面],
    [凭证与系统型], [证明身份、控制设备], [支付、证件、门禁、设置], [归入系统固定层，不由 AI 生成],
  ),
  caption: [各类应用在 GenUI 中的处理方式],
) <tab:apptypes>

== 核心流程

核心流程描述 GenUI 办一件事的通用过程，涉及四个角色：用户、端侧系统、云端大模型和服务提供商（@fig:core）。用户按 Agent 键，用说、写、拍或点改条目的方式表达意图。端侧先判断这一次是新的需求，还是对眼前界面的修改；如果有可以复用的界面，就直接用组件库渲染，只刷新数据，不经过云端。否则，端侧只把筛选后的必要情境发给云端，大模型理解意图、规划任务，查询服务目录中各服务商声明的能力、价格和时段，再生成声明式的界面图纸。端侧渲染界面，并把系统的理解以条目的形式放在顶部。用户检查理解和界面是否合用，不合用就点改条目或再按一次 Agent 键；合用就在界面上操作。凡是付款、发送、删除，都进入固定的确认界面，面容确认后，授权只限这一件事，服务商才执行订单。执行期间，进度以墨黑胶囊显示在屏幕顶部；完成后，偏好和常用的事写入个人记忆库。

#fig("figures/core.png", [核心流程泳道图]) <fig:core>

== 技术分析

本节说明 GenUI 的实现方法。按参考文章的要求，研发成本应与技术负责人共同评估；本文作为课程设计，只对各项技术的现有基础、成熟度和难度作定性判断。

=== 系统架构

GenUI 本身就是操作系统，而不是运行在另一个系统上的应用。它仍有负责驱动硬件、调度资源的内核，取消的只是“应用平台”这一层：桌面、应用商店、安装和更新，以及每个应用各自的权限。取而代之的是四个新部件：让模型常驻运行的模型运行环境、把图纸画成界面的渲染引擎、统一处理身份和支付的服务调用层，以及保存偏好、常用的事和授权记录的个人记忆库。系统固定层（确认界面、面容识别、安全芯片）独立于模型之外。整体架构见@fig:arch，端侧与云端的分工见@tab:split。

#fig("figures/arch.png", [系统架构]) <fig:arch>

#figure(
  tbl((1.2fr, 3fr, 3fr),
    ("工作", "端侧", "云端"),
    [意图理解], [语音识别；处理简单意图（定闹钟、打电话）；判断交给谁处理], [理解复杂或模糊的意图；拆解多步骤任务],
    [界面], [用组件库渲染；复用常用界面，只刷新数据；保证触控即时响应], [第一次遇到某类需求时设计界面结构，输出图纸],
    [服务], [统一的身份与支付确认；执行前的授权], [查询服务目录，比较各家的价格和时段，提交订单],
    [感知], [相机取景、情境感知（时间、位置、运动）], [复杂画面的多模态理解],
    [记忆与隐私], [个人记忆库；决定哪些信息可以发出，哪些必须留在本地], [不保存个人记忆，每次只接收端侧筛选后的必要情境],
  ),
  caption: [端侧与云端的分工],
) <tab:split>

端云之间的分界线不是固定的。随着手机芯片进步，越来越多的工作可以从云端移到本地，而整个架构不需要改变。

=== 大模型技术与 AI Agent

基于大模型的自主 Agent 通常由画像、记忆、规划和行动等模块构成#c("wangl")，也可以概括为由大模型担任“大脑”，配合感知与行动#c("xiz")。GenUI 把这些要素落到一部手机上，对应关系和用到的大模型能力见@tab:agent。其中规划与行动交替进行：模型先推理需要哪些信息，调用服务取回结果，再据此推理下一步，这与 ReAct 让推理和行动交替的做法一致#c("react")。

#figure(
  tbl((0.9fr, 3.2fr, 2.6fr),
    ("Agent 要素", "在 GenUI 中的对应", "用到的大模型能力"),
    [感知], [Agent 键的说、写、看；碰一下标签或另一部手机；位置、时间、运动等情境], [语音识别；多模态视觉理解],
    [规划], [理解意图，拆解任务，决定调用哪些服务；设计界面的结构], [意图理解；任务规划；生成式界面],
    [行动], [调用服务查询和下单；渲染界面；在用户确认后执行], [工具调用；结构化输出],
    [记忆], [个人记忆库：偏好、常用的事、每一次纠正；复用的界面], [个性化记忆；检索与摘要],
  ),
  caption: [AI Agent 要素与 GenUI 的对应],
) <tab:agent>

=== 界面生成方法

大模型生成的不是画面，也不是可执行的代码，而是一份“图纸”：用哪些组件、怎样排列、填什么数据、每个控件能做什么操作。端侧拿到图纸后，用预先设计、存放在手机里的组件库渲染。以订票为例，图纸大致如下：

```json
{ "understanding": ["明天", "北京 → 上海", "飞机"],
  "layout": [
    { "component": "list", "source": "flights", "sort": "price",
      "row": ["time", "carrier", "price", "tag"] },
    { "component": "button", "style": "primary",
      "label": "订 12:40 这一班", "action": "book", "confirm": "fixed" } ] }
```

这种做法与 Google 开源的 A2UI 一致：Agent 发送的是声明式的数据而不是代码，客户端只用自己信任的组件目录来渲染#c("a2ui")；MCP 的第一个官方扩展 MCP Apps 也把界面能力带进了 MCP 客户端#c("mcpapps")。它有四点好处：端侧不执行模型写的代码，更安全；界面是否精美由组件库保证，不取决于模型；传回的数据量小；同一份图纸可以在不同尺寸的屏幕上渲染。

界面按来源分为三层。固定层是电话、相机、确认界面这类必须即时、不出错的界面，由系统预置，从不生成，也不需要联网。复用层是用户常做的事，第一次生成之后，下次直接调出同一个界面，只刷新数据，在端侧完成。即时层是偶尔才有的需求，由云端生成、端侧渲染，需要一到几秒。即时生成的界面用过几次之后，系统会把它留在复用层；长期不用的则自然淡出。用得越久，复用层越厚，需要云端的情况越少，手机也越快、越省电。复用的界面与应用的区别在于：它从用户自己的使用中产生，每个人的都不一样；用户说一句话就能修改；它围绕一件事组织，背后可以同时调用几家服务。

=== 服务接入

没有应用商店之后，服务商在“服务声明处”向 AI 声明自己能做什么、什么时候适用、价格和时段、怎样调用。用户不需要知道一件事背后调用了哪项服务。技术上已有可用的基础：MCP 是连接大模型应用与外部数据和工具的开放协议#c("mcp")；Android 的 AppFunctions 让应用把自己的能力以工具的形式提供给智能体，目前仍是实验性功能#c("appfn")，Google 同时也在发展通过界面自动化操作应用的方式#c("appfn-news")；A2A 协议用于 Agent 与 Agent 之间的互通#c("a2a")，参与的组织已超过 150 家#c("tmt")。

服务目录遵循四条规则：声明必须真实、可检验；排序不能出售，只按用户设定的偏好执行并显示理由；用户平时不浏览目录，但看得见、管得了；“发现新的可能”由系统建议和朋友的分享来承担。数据流动遵循“数据不动，服务过来”的原则。以点餐为例，手机碰一下餐桌上的标签，只发出店名和桌号；餐馆把完整的菜单发给顾客的手机，由手机在本地按口味偏好给出提示，偏好不交给商家。餐馆一方也不需要手机，一个可以碰的标签就够了。

=== 硬件要求

GenUI 对硬件的要求主要在算力和感知，能割舍的部件很少。AI 处理器和内存要让模型常驻，它的速度直接决定界面出现得快不快；安全芯片要保管个人记忆库和 AI 的代理权限，重要性大幅上升；蜂窝和无线网络承担服务调用、云端推理和云游戏，连接质量直接影响体验；低功耗的传感器持续提供情境。按键方面，右侧只保留一个 Agent 键，作为整部手机与 AI 对话的入口；左侧保留电源键和音量键，保证在系统或 AI 出问题时，用户仍有不依赖软件的方式关机、求助和调音量；不再设单独的相机键和静音拨片。正面是一整块屏幕，没有开孔，摄像头和面容识别置于屏下，因为生成的界面需要完整的画面，而面容识别要为每一次重要操作授权。电池是最大的瓶颈：模型常驻、传感器常开都在耗电，应对思路是小模型处理日常、大模型按需唤醒、常用界面直接复用而不重新生成。

=== 研发成本与可行性

各项关键技术的现有基础、成熟度和难度见@tab:feas。总体上，意图理解、多模态理解和端侧模型已经较成熟；声明式界面生成和服务接入协议刚刚起步；真正的难点不只在技术，还在于服务商是否愿意开放。

#figure(
  tbl((1.8fr, 3fr, 1fr, 0.8fr),
    ("关键技术", "现有基础", "成熟度", "难度"),
    [意图理解与任务规划], [通用大模型；推理与行动交替的 Agent 方法], [较成熟], [中],
    [声明式界面生成], [Gemini 动态视图；A2UI;MCP Apps], [起步], [高],
    [端侧模型], [约 30 亿参数的端侧模型已用于量产手机#c("afm")], [较成熟], [中],
    [服务接入协议], [MCP;AppFunctions;A2A], [起步], [中],
    [服务商生态], [小程序向 AI 开放；服务方协议直连], [起步], [高],
    [多模态视觉理解], [多模态大模型], [较成熟], [中],
    [个人记忆与隐私筛选], [端侧存储；安全芯片], [部分成熟], [中],
    [固定确认与面容支付], [现有的手机支付体系], [成熟], [低],
  ),
  caption: [关键技术的成熟度与难度],
) <tab:feas>

主要难点及对策如下。生成延迟：Google 的报告指出生成一个界面常常需要一分钟以上#c("genui-blog")。对策是渐进呈现，先立刻显示理解条目和界面骨架，再逐步填入内容；同时用复用层和端侧小模型减少需要云端生成的次数。隐私：个人记忆库留在本地，按事授权、办完即止，发往云端的只是完成当前任务所需的最少信息。断网：固定层和复用层照常可用，即时层暂不可用并明确告知，手机不会因为没有信号而瘫痪。功耗与推理成本：大模型按需唤醒，常用界面复用而不重新生成；剩余的推理成本由 1.6 节的商业模式覆盖。

== 商业市场分析

行业与市场方面，生成式 AI 正在成为手机的标配，却还不是购买的理由。Counterpoint 预计，具备生成式 AI 能力的手机占全球出货量的比例将从 2025 年的 36% 升至 2026 年的 45% 和 2027 年的 52%#c("counterpoint")；同一预测认为 2026 年全球智能手机出货量将同比下降 13.9%，约为 10.8 亿部，生成式 AI 已是批发价 400 美元以上机型的标配，但并不是消费者换机的主要原因#c("technews")。中国市场 2026 年第二季度出货 6601 万部，同比下降 4.3%，已连续第五个季度下滑#c("jiemian1")。与此同时，应用经济的规模仍然很大，2025 年全球应用内购买和付费下载收入约 1670 亿美元#c("sensortower")。手机市场需要新的换机理由，而一种改变手机使用方式的系统有可能成为这个理由。

竞争格局可分为四层。第一层是生成式界面的协议与技术，如 A2UI 和 MCP Apps，它们是基础设施，GenUI 可以采用。第二层是消费级的生成界面产品，如 Gemini 动态视图和 Nothing Essential Apps，它们运行在现有系统之内。第三层是智能体手机：华为、小米、荣耀、vivo、OPPO 的新系统都把重点放在能跨应用执行任务的系统级 Agent 上，实质是争夺调度权#c("lanjing")；豆包、阶跃等新入局者分别走出了不同的路线#c("jiemian2")。第四层是服务方的开放：微信发布了开发者接入其 AI 生态的指引，由开发者决定小程序是否可以被 AI 推荐和调用，2026 年 3 月微信、支付宝、抖音小程序的月活跃用户分别约为 9.73 亿、6.44 亿和 2.73 亿#c("wscn")；腾讯还表示可以把小程序的代码作为 AI 的技能使用#c("jiemian3")。目前的态势是手机助手成为发出指令的入口，超级应用仍掌握执行权#c("tmt")。

GenUI 的收入来自三部分：硬件销售，售价中包含基础的推理额度；云端推理订阅，面向高频和复杂需求的用户；按完成的交易收取固定比例的服务费，服务商只在成交时付费，比例对所有服务商相同。GenUI 不出售推荐排序：当几家服务商都能做同一件事时，只按用户设定的偏好（最便宜、最快、指定某家）选择，并把理由显示出来，否则系统自己就会变成新的垄断入口。服务商愿意加入的理由有四点：不必再开发和维护多端的前端，也不必应付应用商店的审核；不必先说服用户下载，按成交付费，获客成本低；竞争回到服务本身，对中小服务商和后来者有利，它们会先加入，再带动大平台跟进；服务商仍可以在统一的设计语言内提供自己的颜色和标志，保有辨识度。

最大的风险是大平台不配合。平台的价值很大一部分来自对入口和用户注意力的占有，豆包手机第一代被主流应用限制就是前车之鉴#c("huxiu")。现实的切入点是小程序生态：小程序本身就是“轻应用加平台调用”的形态，且平台已经开始允许开发者选择是否向 AI 开放#c("wscn")；GenUI 可以先从服务型、交易型的需求切入，再逐步扩展。其他风险还包括推理成本、生成出错时的责任划分，以及与个人信息保护相关的法规要求。综合分析见@tab:swot。

#figure(
  tbl((1fr, 1fr),
    ("优势（S）", "劣势（W）"),
    [界面和选择权属于用户，体验与应用手机明显不同；生成界面让过程可见、可改，比代办更可信；端云协同与三层界面兼顾速度和可靠性], [依赖服务商开放能力；即时生成有延迟，推理有成本；全新的使用方式需要用户学习],
    table.hline(stroke: 0.55pt),
    table.cell(fill: none)[#text(font: hei)[机会（O）]], table.cell[#text(font: hei)[威胁（T）]],
    table.hline(stroke: 0.55pt),
    [手机市场需要新的换机理由；MCP、A2A、A2UI 等协议正在形成；小程序向 AI 开放，中小服务商希望降低获客成本], [手机大厂和超级应用都在争夺 Agent 入口；大平台可能拒绝接入；隐私与责任方面的监管要求可能提高],
  ),
  caption: [SWOT 分析],
) <tab:swot>

// ---------------------------------------------------------------------
= 交互设计

== 信息架构

信息架构把 GenUI 的功能分为五部分（@fig:ia）。主屏幕从上到下分为四个区：顶部的“进行中的事”，系统预测此刻需要的卡片，用户自己固定的常用的事，以及表达意图的入口。生成的界面统一由三部分构成：顶部的理解条目、中间的内容区、底部的一个主要操作。最近的事用于快速返回之前的界面；复用的界面是系统内部的机制，对用户不可见。系统固定层包括确认界面、电话与紧急呼叫、相机和系统键盘，永不生成。设置中可以查看和修改个人记忆库、授权记录、通知规则和已接入的服务。

#fig("figures/ia.png", [信息架构], w: 88%) <fig:ia>

导航只有三条规则：上滑回到主屏幕，停顿可看到最近的事；在任何界面都可以按 Agent 键；生成的界面之间不设层级菜单，需要新的界面时直接说出来。现有手机的交互是十几年沉淀下来的成熟体系，去掉的只应是和“应用”绑定的部分，保留人们已经会的东西。逐项审视的结果见@tab:keep。

#figure(
  tbl((0.9fr, 2.6fr, 3.4fr),
    ("处理", "设计", "在 GenUI 中"),
    [保留], [锁屏与生物识别；状态栏；下拉的快捷开关；返回和回到主屏幕的手势；键盘、选择文字、复制粘贴；点按、长按、滑动等基本手势；深色模式、字号与无障碍设置], [照旧。界面本来就是为个人生成的，字号、对比度这类设置更容易做好],
    [改造], [主屏幕], [从图标网格变为四个区：进行中的事、预测卡片、常用的事、意图入口],
    [], [多任务切换], [从“最近使用的应用”变为“最近的事”],
    [], [底部常驻图标], [变为用户固定的“常用的事”，如“回家”“打给妈妈”],
    [], [全局搜索与语音助手], [合并为 Agent 键和意图入口],
    [], [通知], [只来自用户自己的事有了进展和真人发来的消息，服务商不能主动推送],
    [], [权限弹窗], [从“允许某应用访问通讯录”变为“为了办这件事，允许这家服务知道你的地址”，按事授权，办完即止],
    [], [分享与账号], [分享的对象是人或一件事；账号由系统统一代表用户的身份],
    [取消], [图标网格、文件夹、应用商店、安装与更新、各应用的导航栏和菜单、图标上的红点数字、开屏广告、清理后台], [这些只为应用而存在],
  ),
  caption: [现有手机交互的保留、改造与取消],
) <tab:keep>

== 业务流程

业务流程在核心流程的基础上，写清具体业务中各角色的任务、阶段和信息流向。本节选取四个业务，分别对应一个人用、人与服务、人与人和人与人之间的事务沟通。

订票（@fig:booking）展示了“表达—理解—修改—确认”的完整循环。用户按住 Agent 键说“订明天去上海的票”，端侧把语音转成文字，并附上当前位置“北京”这一情境。云端理解为“明天、北京→上海、高铁”，查询车次后生成列表。用户点理解条目“高铁”，改为“飞机”，系统按新条件重新规划，列表就地更新。用户再轻按 Agent 键写下“只看下午三点到四点起飞的”，理解条目里多出一条“15–16 点起飞”，列表换成这个时段的三个航班，并标出最便宜的一班。用户点“订 15:30 这一班”后，固定的确认界面显示 ¥640，面容确认后服务商出票，顶部胶囊显示“明天 15:30 · 北京 → 上海 已订”。

#fig("figures/booking.png", [订票业务流程]) <fig:booking>

碰一下点餐（@fig:dine）体现了“数据不动，服务过来”。顾客的手机碰一下桌上的标签，只读到店名和桌号；餐馆发来完整的菜单，包括菜品和价格；端侧对照个人记忆库，给每道菜配一句只写给这位顾客的提示，如“猜你喜欢”“没上次的水煮牛肉辣，放心试”“偏甜，建议避雷”，口味偏好只在这部手机里使用。顾客选好两道菜下单，在确认界面看一眼即可付款 ¥126，餐馆接单并送到 6 号桌。

#fig("figures/dine.png", [碰一下点餐业务流程]) <fig:dine>

分享功能（@fig:share）回答了“没有应用商店之后，好用的功能怎样传开”。应用被拆成更细粒度的服务之后，分享反而更轻巧：用户觉得“旅行分账”好用，两部手机碰一下，系统只打包这个功能的做法，即界面图纸和所需的服务，不传数据，杭州三日四个人的账目留在用户自己的手机里。朋友的手机询问是否加入，接受后用朋友自己的行程和同伴重新生成界面，直接就能使用。

#fig("figures/share.png", [分享功能业务流程]) <fig:share>

人与人之间的事务沟通（@fig:rent）以租房为例。房东拍照并说出房子的实际情况，他的 Agent 如实记下采光、噪音、地铁和押金；租客说出自己的条件，他的 Agent 筛选可能合适的房源，并向房东的 Agent 询问，只问与条件有关的事；房东的 Agent 按记录如实回答。租客的手机按租客的条件生成界面，突出通勤时间、采光和临街的车声。租客点“约周六看房”，预约发到房东的 Agent，对照房东的日程后由房东确认时间。这里有两条规则：Agent 替人办事，不替人说话；人说的话和 Agent 说的话必须能够区分。事务性的来回传话交给 Agent，人只留下想亲自说的话。

#fig("figures/rent.png", [租房业务流程（双方 Agent 沟通）]) <fig:rent>

== 页面流程

页面流程按用户使用页面的顺序，写清每一步从哪个页面、因为什么操作跳到哪个页面，以及每个页面展现的主题（@fig:pages）。四条页面流有三个共同点：都从主屏幕或任意界面出发，由 Agent 键或碰一下进入；生成的界面在原地更新，而不是跳到一个新页面，改条目、提意见都在同一个页面内完成；凡是涉及付款的都经过同一个墨黑的确认界面，完成后回到主屏幕，由顶部胶囊继续跟进。确认界面以浮层的形式从底部升起，取消即回到原界面。

#fig("figures/pages.png", [页面流程]) <fig:pages>

== 低保真原型

低保真原型用灰色线框确定布局和信息层级，不涉及材质和颜色（@fig:lofi）。八个关键界面遵循同一套布局：左右页边距 22，理解条目固定在顶部，内容区在中间，唯一的主要操作放在底部拇指最容易够到的位置；主屏幕的意图入口和常用的事同样在底部。确认界面占据屏幕下半部，取景画面占据上方，图片位置用叉形占位。

#fig("figures/lofi.png", [低保真原型]) <fig:lofi>

== 高保真原型

高保真原型在低保真的基础上确定控件、布局、内容、操作指示、转场动画和异常情况。@fig:hifi 是订票一件事的全过程，取自演示视频所用的设计文件，与视频中的画面一致，图中半透明的圆点表示用户点按的位置。

#fig("figures/hifi.png", [高保真原型：订票的全过程]) <fig:hifi>

转场遵循“界面哪里变了，动画就只发生在哪里”。生成的界面出现和更新时使用“滑行”缓动，时长 420 毫秒；改动理解条目时，只有列表就地重排，改过的条目加上雾蓝描边；键盘升起时带一点弹性；确认界面从底部升起，背后的界面模糊变暗，时长 700 毫秒；面容确认通过后，圆环里的面容图标换成对勾。

异常情况见@fig:states。生成中：先立即显示理解条目，内容区用骨架占位，用户在等待时就能检查理解是否正确。理解不确定：不确定的条目带问号，下方给出候选，点一下即可。断网：顶部胶囊说明处于离线状态以及结果的时间，列表变淡，主要按钮不可用并写明“联网后再订”。服务失败：已售完的一班标出并划去价格，同时给出同样满足条件的替代。

#fig("figures/states.png", [异常状态]) <fig:states>

== 交互说明

交互说明站在开发者的角度，写清交互的逻辑和规则。GenUI 只有一条总规则：碰屏幕是操作内容，按 Agent 键是和系统说话。没有 Agent 键参与的操作就是正常地使用手机；Agent 键参与时，用户是在发起一件新的事、调整眼前的界面、纠正系统的理解或者设定长期偏好。它是一个专属的、全职的按键，不与关机、唤醒等功能复用。

Agent 键的操作分为两个层次（@tab:key）：三个基础操作决定怎样输入，轻按是写，按住是说，连按两下是看；点按屏幕上的元素是可以与任一基础操作叠加的“指向”，用来指明说的是哪个东西，可以同时指向多个元素。系统根据按下时屏幕上是什么来判断这一次的意图：在主屏幕、取景画面这类系统画面上按下，是提出新的需求；一个生成的界面在最前面时按下，默认是对这个界面的意见。

#figure(
  tbl((1.3fr, 2.2fr, 1.6fr, 1.4fr, 2.6fr),
    ("操作", "输入方式", "提示光", "何时结束", "典型用途"),
    [按住], [说话，光随音量起伏], [新需求：边缘流光；对界面：玻璃流光], [松开], [独处、手上有东西时；“订明天去上海的票”],
    [轻按], [底部升起输入栏和系统键盘，打字], [同上，光随按键轻跳], [发出], [公共场合；“只看下午三点到四点起飞的”],
    [连按两下], [打开摄像头，让系统看], [边缘流光，闪两下后呼吸], [点中要看的东西], [对着坏掉的水龙头、外文菜单、快递单],
    [基础操作 + 点屏幕元素], [指明对象，可指向多个], [与基础操作相同], [同基础操作], [点两个航班再说“比较一下”；拍摄后点出水口],
  ),
  caption: [Agent 键的操作],
) <tab:key>

两种提示光属于系统本身，生成的界面画不出它，所以无论屏幕上是什么，用户都能认出“Agent 在听”（@fig:cues）。光只用雾蓝和白色，都从右侧 Agent 键的位置出来。边缘流光表示提出新的需求：光从键的位置亮起，0.3 秒内沿屏幕的连续曲率边缘铺满一圈，输入期间沿边缘起伏，结束时退回键里。玻璃流光表示对眼前的界面提意见：不画边框，一圈光从键的位置扫过屏幕，只亮在玻璃上，输入期间光点沿每块玻璃的轮廓流动。两种光按用途二选一，永不叠加。设计依据是让系统的状态始终可见，并对用户的每个动作给出即时反馈#c("norman")。

#fig("figures/cues.png", [Agent 键的三种按法与两种提示光]) <fig:cues>

主要控件和手势的触发方式、反馈、时长和状态见@tab:controls，时长取自设计规范中的三档：轻点反馈 180 毫秒，界面变化 420 毫秒，场景切换 700 毫秒。

#figure(
  tbl((1.2fr, 2fr, 2.6fr, 1.1fr, 1.6fr),
    ("控件", "触发", "反馈", "时长", "状态"),
    [理解条目], [点按], [展开候选；改动后加雾蓝描边，列表就地更新], [180 / 420 ms], [默认、已改、不确定],
    [主要按钮], [点按], [按下变暗并有触感；涉及付款时进入确认界面], [180 ms], [可用、不可用],
    [确认界面], [点主要按钮后自动出现], [从底部升起，背景模糊；面容通过后圆环换成对勾], [700 ms], [等待、通过、失败],
    [顶部胶囊], [有进行中的事时自动出现；点按展开详情], [墨黑胶囊，状态变化时更新文字], [常驻至完成], [进行中、完成],
    [通知], [自己的事有进展；真人发来消息], [顶部横幅，数秒后收起], [420 ms], [——],
    [碰一下], [手机碰标签或另一部手机], [触感反馈；生成界面或询问是否接收], [420 ms], [识别中、完成],
    [系统键盘], [轻按 Agent 键], [带弹性升起，液态玻璃材质], [420 ms], [升起、输入、收起],
    [“已记住”提示], [对界面提出意见后], [底部小胶囊“用户偏好已更新”], [约 1.5 s], [——],
    [返回], [上滑或侧滑], [回到上一个界面或主屏幕], [420 ms], [——],
  ),
  caption: [主要控件与手势],
) <tab:controls>

生成的界面可能出错，系统必须在动手之前先把自己的理解摆在界面上，出错时让用户一步纠正，而且每次纠正都会被记住。各类出错情况的处理见@tab:errors。

#figure(
  tbl((1.2fr, 3fr, 3fr),
    ("情形", "系统表现", "用户怎么做"),
    [理解错了], [理解条目显示在顶部，一眼可见], [点条目改，或按 Agent 键纠正；纠正写入记忆库],
    [理解不确定], [条目带问号，下方给出候选], [点一个候选],
    [生成较慢], [先显示理解条目和骨架], [等待，或在等待时修改理解],
    [断网], [显示上一次的结果和时间，不能下单], [联网后再操作；固定层、复用层照常可用],
    [服务失败], [标出失败的项目，给出同样满足条件的替代], [选择替代，或修改条件],
    [误触付款], [固定确认界面，必须面容确认], [不确认就不会执行],
    [界面不合心意], [——], [轻按 Agent 键提意见，如“字大一点”“以后不要显示这个”],
  ),
  caption: [出错处理],
) <tab:errors>

// ---------------------------------------------------------------------
= 视觉设计

== 视觉概念稿

视觉的总原则是：扁平化做骨架，质感只用来表达含义，也就是能不能点、属于哪一层、是谁的；系统自身的视觉保持克制，把个性留给内容。据此，GenUI 用三种材质表达界面的三种来源：大模型生成的界面用折射的液态玻璃，系统本身（确认界面、主要按钮、顶部胶囊）用墨黑实体，Agent 的理解和经手的内容用雾蓝。颜色只有雾白、墨黑和一点雾蓝，雾蓝只属于 Agent。

用户提供了一张壁纸，据此制作了深色、浅色两套风格稿，在主屏幕和订票两个典型页面上比较（@fig:concept）。评审后选定浅色一套作为主方案，理由有三点：浅色底上墨黑实体与玻璃的对比更强，固定层一眼就能认出；白天和户外更易读；在演示视频中，浅色的 GenUI 手机与同样浅色的旧手机放在一起时，两者只有“有没有应用”这一处不同，对比更集中。深色一套保留给视频中朋友的手机，用来区分两部手机。

#fig("figures/concept.png", [视觉概念稿：深色与浅色]) <fig:concept>

== 视觉设计图

关键界面的视觉设计图见@fig:visual，包括主屏幕、订票、确认付款、取景、上门维修、菜单，以及分享前后两部手机上的旅行分账。

#fig("figures/visual.png", [关键界面视觉设计图]) <fig:visual>

视觉规范（@fig:spec）把上述原则落为具体的数值，所有数值都来自同一份设计变量文件，原型、视频和本文的插图都从这里取值。色彩：雾白 #raw("#F5F7F9")、墨黑 #raw("#14181D")、雾蓝 #raw("#95AEC5"),另有雾蓝的深一档 #raw("#4D6F8F") 只用于小字；雾蓝从 50 到 950 形成一个色阶，壁纸和机身的颜色都取自这个色阶。字体：大标题用宋体，与正文的苹方形成对比；金额等主数字用 New York；拉丁字母和数字用 San Francisco。圆角分为两类，不能混用：屏幕、卡片、图标、确认界面是“圆角矩形”，圆角约为短边的 37%，且不超过 38%，使四条直边始终可见；按钮、理解条目、输入栏、顶部胶囊是“胶囊”。两类都是连续曲率，曲线与直边相接处曲率为零，没有“圆弧接直线”的折痕#c("garrett")。布局：页边距 22，卡片内边距 20，块之间 14。动效：界面出现和更新用“滑行”缓动，机位移动用“缓入缓出”。

#fig("figures/spec.png", [视觉规范]) <fig:spec>

标准控件库（@fig:components）是端侧渲染图纸时使用的全部组件，大模型只能从中选择和组合，不能创造新的视觉样式。它包括理解条目、按钮、顶部胶囊、卡片、列表与条目、意图入口、系统键盘、确认界面，以及“已记住”提示和触摸圆点。

#fig("figures/components.png", [标准控件库]) <fig:components>

设备外观见@fig:device。机身采用 iPhone 16 Pro 的比例，屏幕的逻辑尺寸为 402 × 874，机身为抛光钛合金，颜色跟随壁纸取自雾蓝色阶。与现有手机相比，GenUI 手机的正面是一整块屏幕，没有开孔；右侧只有一个 Agent 键，微微凸起、透出雾蓝的光，四周不加光晕；左侧是电源键和音量键；背面靠上是横向的胶囊形摄像头模组，正中是 GenUI 的标志。

#fig("figures/device.png", [设备外观]) <fig:device>

== 标注切图

标注图（@fig:annot）标出主屏幕和订票界面的边距、间距、控件尺寸、颜色、字体、字号和字色。图中的数值不是手工填写的，而是在设计文件渲染出的界面上逐个测量得到的，因此与设计稿保持一致。

#fig("figures/annot.png", [主屏幕与订票界面的标注]) <fig:annot>

GenUI 的界面由端侧用组件库按矢量渲染，卡片、条目、按钮、玻璃材质都由代码绘制，不需要位图切图。需要切图的只有壁纸、品牌标志、系统图标等少量资源，按页面（或模块）和分辨率分文件夹存放，位图提供 1 倍、2 倍、3 倍三套，图标优先提供矢量格式。命名规则为“模块\_名称\_状态\@倍率”，例如 confirm\_face\_default\@3x.png。切图清单见@tab:slices。

#figure(
  tbl((1.6fr, 1fr, 1.2fr, 1.4fr, 2.6fr),
    ("资源", "格式", "倍率", "1 倍尺寸", "存放位置"),
    [壁纸（浅色、深色）], [PNG], [\@1x \@2x \@3x], [402 × 874], [common/wallpaper/1x、2x、3x/],
    [GenUI 标志], [SVG、PNG], [矢量；\@1x \@2x \@3x], [按使用处缩放], [common/brand/],
    [状态栏图标（信号、无线网、电量）], [SVG], [矢量], [17 × 12 等], [common/statusbar/],
    [键盘功能键（换挡、删除、回车、发送）], [SVG], [矢量], [18 × 18], [system/keyboard/],
    [确认界面图标（面容、对勾）], [SVG], [矢量], [28 × 28], [system/confirm/],
    [取景画面占位图], [JPG], [\@1x \@2x \@3x], [358 × 344], [look/placeholder/],
    [卡片、条目、按钮、玻璃、提示光], [——], [——], [——], [不切图，由组件库代码绘制],
  ),
  caption: [切图清单与文件夹结构],
) <tab:slices>

// ---------------------------------------------------------------------
= 结论

本文按照互联网产品设计流程，设计了一款没有应用、界面由大模型按需生成的手机操作系统 GenUI。需求分析部分基于公开数据和竞品资料，确定了“生成界面而非代为操作应用”的方向，整理出以意图表达、界面生成、理解可见可改和固定确认为核心的需求池，并给出了端云协同、声明式图纸、三层界面和服务声明的实现方法，以及硬件销售、推理订阅和交易服务费相结合的商业模式。交互设计部分完成了信息架构、四个业务流程、页面流程和高低保真原型，并以 Agent 键为中心写明了交互规则和出错处理。视觉设计部分建立了以颜色和材质区分界面来源的视觉规范、标准控件库和设备外观，并制作了 65 秒的演示视频。

本设计的创新点有四个。第一，界面按“事”而不是按“公司”组织，由用户自己的手机生成，用户可以随时修改。第二，用一个专属的 Agent 键区分“操作内容”和“与系统对话”，并用两种提示光区分提出新需求和修改眼前的界面。第三，系统在动手之前先把理解摆在界面上，所有敏感操作都经过不由 AI 生成的固定确认界面，把可见、可改和可信放在生成之前。第四，以服务声明取代应用商店，排序不出售，个人数据留在用户一侧，并把同一套机制延伸到人与人之间的事务沟通。

本设计也有明显的不足。它停留在概念设计阶段，演示视频展示的是设计好的界面状态，而不是实时生成的结果；用户分析没有开展访谈和问卷，用户画像有待真实用户验证；方案依赖服务商开放能力，而大平台未必愿意交出入口；即时生成的延迟和推理成本也还需要实际测量。

展望未来，当人与人之间的沟通两端都由 AI 处理时，中间的媒介本身就值得重新思考。过去是一个人通过文档、表格、菜单这类媒介把信息交给另一个人；现在常常变成一方用 AI 写出文档，另一方再用 AI 把它读成几句话，中间的文档没有人真正阅读。GenUI 对应用给出的回答是“服务商只提供能力，界面在用户一侧生成”，同样的回答可以推广到文档：发送方只传递内容，呈现形式在接收方一侧生成。双方的 Agent 直接交换内容之后，许多为了“方便人阅读”而存在的中间产物可以简化甚至取消，只需保留它作为凭证和证明来源可信的职能。

// ---------------------------------------------------------------------
#heading(numbering: none)[参考文献]
#context {
  set text(size: 小五)
  set par(first-line-indent: 0pt, justify: false, leading: 0.6em, spacing: 0.6em)
  let a = cited.final()
  grid(columns: (2.6em, 1fr), row-gutter: 0.6em,
    ..a.enumerate().map(((i, k)) => ([[#(i + 1)]], refs.at(k))).flatten())
}

// ---------------------------------------------------------------------
#pagebreak()
#heading(numbering: none)[附录 A#h(1em)演示视频说明]
#set figure(numbering: n => "A" + str(n))
#counter(figure.where(kind: image)).update(0)
#counter(figure.where(kind: table)).update(0)

演示视频是一支产品发布会风格的短片，时长 65 秒，配有背景音乐，没有旁白和人物的脸。画面中的手机界面全部由本文的设计文件渲染，与第 2、3 章的原型和规范一致。视频按字幕分为 12 段，每段先让字幕落定、读完，再开始演示，界面哪里变了，镜头就推近到哪里。各段的截图见@fig:video，展示的要点见@tab:video。

#fig("figures/video.png", [演示视频分段截图]) <fig:video>

#figure(
  tbl((0.6fr, 1.2fr, 3fr),
    ("段", "时间 / 秒", "展示的要点"),
    [S1], [0.0—6.0], [旧手机主屏幕上的应用一个个消失，提出问题],
    [S2], [6.0—10.3], [GenUI 主屏幕出现：进行中的事、预测卡片、常用的事、意图入口],
    [S3], [10.3—13.7], [右侧唯一的 Agent 键亮起],
    [S4], [13.7—17.1], [轻按 Agent 键，升起液态玻璃的系统键盘],
    [S5], [17.1—23.1], [订票界面生成；点理解条目“高铁”改为“飞机”，列表就地更新],
    [S6], [23.1—30.0], [轻按 Agent 键写“只看下午三点到四点起飞的”，玻璃流光，理解条目多出“15–16 点起飞”，列表换成这个时段的航班],
    [S7], [30.0—34.3], [按住 Agent 键说话，边缘流光，说的话逐字出现],
    [S8], [34.3—42.0], [连按两下 Agent 键看水龙头，手机背后的实拍画面透出来，点中出水口，列出上门维修的师傅],
    [S9], [42.0—48.0], [手机碰一下餐桌标签，生成的菜单给每道菜配一句为你写的提示],
    [S10], [48.0—53.1], [下单付款进入固定的确认界面，面容确认],
    [S11], [53.1—59.1], [两部手机相碰分享“旅行分账”，朋友的手机用自己的数据重新生成],
    [S12], [59.1—65.1], [产品名 GenUI 与标语“一切皆生成”],
  ),
  caption: [演示视频各段的展示要点],
) <tab:video>
