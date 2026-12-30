import Foundation
import Testing
@testable import GenUICore

private func screen(_ components: String, understanding: String = "[]") throws -> ScreenState {
    ScreenState(try Blueprint.decode(Data(#"{"version":1,"id":"t","name":"测试","locale":"zh-Hans","title":"标题","understanding":\#(understanding),"components":[\#(components)]}"#.utf8)))
}

private func reason(_ components: String) -> String {
    do { _ = try screen(components); return "" } catch { return error.localizedDescription }
}

@Suite("会跟着变的数")
struct FormulaTests {
    @Test("算得对", arguments: [
        ("1 + 2 * 3", 7.0), ("(1 + 2) * 3", 9), ("2 ^ 3 ^ 2", 512), ("-2 ^ 2", -4), ("10 % 4", 2), ("7 / 2", 3.5), ("1,5", .nan), ("round(3.14159, 2)", 3.14),
        ("max(1, min(5, 3), 2)", 3), ("if(2 > 1, 10, 20)", 10), ("3 × 4 ÷ 2 − 1", 5), ("2 >= 2 && !(1 == 2)", 1), ("sqrt(16) + abs(-3)", 7), ("ln(e)", 1), ("a * 2", 42), ("pick == 'b'", 1),
        ("pick != 'b' or a = 21", 1), ("1e3 + .5", 1000.5), ("list.count", 2),
    ])
    func arithmetic(text: String, expected: Double) {
        let result = Formula(text)?.value { ["a": .number(21), "pick": .text("b"), "list.count": .number(2)][$0] }?.number
        if expected.isNaN { #expect(result == nil) } else { #expect(result.map { abs($0 - expected) < 1e-9 } == true, "\(text) 算成了 \(String(describing: result))") }
    }

    @Test("写错了的读不进来", arguments: ["", "1 +", "(1", "1 2", "foo(1)", "min()", "a b", "1 +* 2", "'a", "a.b.c", "print('x')", "a; b"])
    func broken(text: String) { #expect(Formula(text) == nil) }

    @Test("数字怎么写", arguments: [(1234567.0, nil, "1,234,567"), (0.1 + 0.2, nil, "0.3"), (57434.9117, 0, "57,435"), (2.5, 2, "2.50"), (0.0, nil, "0"), (-1e-12, nil, "0"), (.nan, nil, "–"), (.infinity, 2, "–")] as [(Double, Int?, String)])
    func written(number: Double, digits: Int?, text: String) { #expect(number.written(digits) == text) }

    @Test("拖动滑块,写着它的地方跟着变;文字里本来就有的大括号不动")
    func live() throws {
        var state = try screen(#"{"id":"bill","type":"slider","props":{"label":"账单","value":200,"min":0,"max":500,"step":10}},{"id":"people","type":"stepper","props":{"label":"几个人","value":4,"min":1,"max":9}},{"id":"each","type":"text","props":{"text":"每人 ¥{=bill / people|2},写法是 {name}"}}"#)
        #expect(state.resolve("每人 ¥{=bill / people|2},写法是 {name}") == "每人 ¥50.00,写法是 {name}")
        #expect(try state.apply([Touch("bill", to: "303"), Touch("people", to: "3")]) == false)
        #expect(state.resolve("{=bill / people}") == "100")
        #expect(state.snapshot.component("bill")?.kind == .slider(SliderProps(label: "账单", value: 300, min: 0, max: 500, step: 10)))
        #expect(state.glances.contains { $0.title.hasPrefix("每人 ¥100.00") })
    }

    @Test("指向的东西不存在,整份退回,说得出是哪一个", arguments: [
        #"{"id":"a","type":"text","props":{"text":"{=nothing * 2}"}}"#, #"{"id":"a","type":"gauge","props":{"label":"一","value":"nothing"}}"#,
        #"{"id":"a","type":"text","when":"nothing == 'x'","props":{"text":"一"}}"#,
        #"{"id":"a","type":"plot","props":{"mark":"line","from":0,"until":1,"series":[{"formula":"nothing * x"}]}}"#,
    ])
    func missing(component: String) { #expect(reason(component).contains("nothing")) }
}

@Suite("看情况出现")
struct WhenTests {
    private let quiz = #"{"id":"q","type":"choice","props":{"options":[{"value":"a","label":"甲"},{"value":"b","label":"乙"}]}},{"id":"yes","type":"notice","when":"q == 'b'","props":{"text":"对了"}},{"id":"box","type":"card","region":"side"},{"id":"no","type":"text","parent":"box","when":"q == 'a'","props":{"text":"再想想"}}"#

    @Test("哪里的字都能带着现算的数,手表上也是;代码里的大括号不动")
    func everywhere() throws {
        let state = try screen(#"""
        {"id":"n","type":"slider","props":{"label":"人数","value":4,"min":1,"max":9,"step":1}},
        {"id":"l","type":"list","props":{"selection":"none","items":[{"id":"a","title":"面粉 {=n * 100} 克"}]}},
        {"id":"s","type":"steps","props":{"items":[{"title":"揉 {=n} 个","state":"current"}]}},
        {"id":"d","type":"document","props":{"style":"code","text":"f\"{=n}\""}}
        """#)
        #expect(state.glances.map(\.title).contains("面粉 400 克"))
        #expect(state.glances.map(\.title).contains("揉 4 个"))
        #expect(state.glances.map(\.title).contains("f\"{=n}\""))
        guard case .list(let list) = state.resolved(try #require(state.blueprint.component("l")).kind) else { Issue.record("应该还是列表"); return }
        #expect(list.items[0].title == "面粉 400 克")
    }

    @Test("选了才出现;里面什么也没有的卡片也不出现;手表上每个选项都能选")
    func quizzes() throws {
        var state = try screen(quiz)
        #expect(state.choices["q"] == nil)
        #expect(state.top(in: .main).map(\.id) == ["q"])
        #expect(state.top(in: .side).isEmpty)
        let options = state.glances.filter { $0.kind == .item }
        #expect(options.map(\.title) == ["甲", "乙"])
        state.pick(try #require(options[0].choice))
        #expect(state.top(in: .side).map(\.id) == ["box"])
        _ = try state.apply([Touch("q", to: "b")])
        #expect(state.top(in: .main).map(\.id) == ["q", "yes"])
        // 收起来再打开,还是选着的。
        let again = ScreenState(state.blueprint, restoring: try JSONDecoder().decode(ScreenState.Choices.self, from: JSONEncoder().encode(state.saved)))
        #expect(again.top(in: .main).map(\.id) == ["q", "yes"])
    }

    @Test("收着的一段,手表上点开才看得到里面")
    func folds() throws {
        var state = try screen(#"{"id":"f","type":"fold","props":{"title":"答案"}},{"id":"t","type":"text","parent":"f","props":{"text":"四十二"}}"#)
        #expect(!state.glances.contains { $0.title == "四十二" })
        state.pick(try #require(state.glances.first?.choice))
        #expect(state.glances.contains { $0.title == "四十二" })
        #expect(state.knob(since: ScreenState(state.blueprint)) == "f")
    }

    @Test("以前存下的选择还读得出来")
    func oldChoices() throws {
        let old = #"{"understanding":{},"choices":{"q":"a"},"sortedByPrice":[],"selections":{},"toggles":{},"steppers":{}}"#
        #expect(ScreenState(try screen(quiz).blueprint, restoring: try JSONDecoder().decode(ScreenState.Choices.self, from: Data(old.utf8))).choices["q"] == "a")
    }
}

@Suite("计时")
struct TimerTests {
    private let props = TimerProps(label: nil, phases: [.init(title: "跑", seconds: 60), .init(title: "走", seconds: 30)], rounds: 2)

    @Test("走到哪一段、第几轮、还剩多少", arguments: [(0.0, 0, 1, 60.0, false), (59.5, 0, 1, 0.5, false), (60, 1, 1, 30, false), (95, 0, 2, 55, false), (180, 1, 2, 0, true), (999, 1, 2, 0, true)])
    func reading(elapsed: Double, phase: Int, round: Int, left: Double, isDone: Bool) {
        let now = props.reading(at: elapsed)
        #expect((now.phase, now.round, now.seconds, now.isDone) == (phase, round, left, isDone))
    }

    @Test("开始、停住、接着走、走完了再来;说一句也行")
    func clock() throws {
        var state = try screen(#"{"id":"t","type":"timer","props":{"phases":[{"seconds":100}]}}"#)
        let start = Date(timeIntervalSince1970: 1000)
        state.start("t", isOn: true, now: start)
        #expect(state.timers["t"]?.elapsed(start + 40) == 40)
        #expect(state.isTicking(start + 40) && !state.isTicking(start + 101))
        state.start("t", isOn: false, now: start + 40)
        #expect(state.timers["t"]?.elapsed(start + 500) == 40)
        state.start("t", isOn: true, now: start + 500)
        #expect(state.timers["t"]?.elapsed(start + 510) == 50)
        state.start("t", isOn: true, now: start + 700)
        #expect(state.timers["t"] == Clockwork(started: start + 700))
        _ = try state.apply([Touch("t", to: "pause")])
        #expect(state.timers["t"]?.started == nil)
        #expect(throws: BlueprintError.self) { try state.apply([Touch("t", to: "faster")]) }
    }

    @Test("下一次响在这一段的末尾;停着的、走完了的不响")
    func bells() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var state = try screen(#"{"id":"t","type":"timer","props":{"phases":[{"seconds":60},{"seconds":30}],"rounds":2}}"#)
        #expect(state.nextBell(after: start) == nil)
        state.start("t", isOn: true, now: start)
        for (elapsed, bell, isLast) in [(0.0, 60.0, false), (60, 90, false), (95, 150, false), (150, 180, true)] {
            let next = try #require(state.nextBell(after: start + elapsed))
            #expect(abs(next.date.timeIntervalSince(start) - bell) < 0.01 && next.isLast == isLast)
        }
        #expect(state.nextBell(after: start + 200) == nil)
        state.restTimers(start + 200)
        #expect(state.timers["t"] == Clockwork(before: 180))
    }

    @Test("钟面", arguments: [(65.0, "1:05"), (0.2, "0:01"), (3725, "1:02:05"), (0, "0:00")])
    func face(seconds: Double, text: String) { #expect(TimerProps.clock(seconds) == text) }
}

@Suite("图形和关系")
struct DrawingTests {
    @Test("SVG 路径:相对和绝对、省掉的命令、连着写的数")
    func paths() {
        #expect(Stroke.path("M10 10 20 10v5h-3z") == [.move(CGPoint(x: 10, y: 10)), .line(CGPoint(x: 20, y: 10)), .line(CGPoint(x: 20, y: 15)), .line(CGPoint(x: 17, y: 15)), .close])
        #expect(Stroke.path("m1,1l.5.5-1-1") == [.move(CGPoint(x: 1, y: 1)), .line(CGPoint(x: 1.5, y: 1.5)), .line(CGPoint(x: 0.5, y: 0.5))])
        #expect(Stroke.path("M0 0C1 1 2 1 3 0S5-1 6 0")?.last == .curve(CGPoint(x: 4, y: -1), CGPoint(x: 5, y: -1), CGPoint(x: 6, y: 0)))
    }

    @Test("圆弧经过该经过的地方")
    func arcs() throws {
        // 从左到右的上半圆,半径 10。
        let strokes = try #require(Stroke.path("M0 10A10 10 0 0120 10"))
        #expect(strokes.count == 3)
        guard case .curve(_, _, let top) = strokes[1], case .curve(_, _, let end) = strokes[2] else { Issue.record("应该是两段曲线"); return }
        #expect(abs(top.x - 10) < 1e-6 && abs(top.y) < 1e-6 && end == CGPoint(x: 20, y: 10))
    }

    @Test("写错了的路径", arguments: ["", "L1 1", "M1", "M1 1 Q2 2", "hello", "M0 0 A1 1 0 2 0 5 5", "M0 0z5"])
    func broken(path: String) { #expect(Stroke.path(path) == nil) }

    @Test("关系图:每一个都在指向它的下面,绕回来的线不会没完没了")
    func layers() {
        let diagram = DiagramProps(nodes: ["a", "b", "c", "d"].map { .init(id: $0, title: $0) }, links: [.init(from: "a", to: "b"), .init(from: "a", to: "c"), .init(from: "b", to: "d"), .init(from: "c", to: "d"), .init(from: "d", to: "a")])
        #expect(diagram.layers.map { $0.map(\.id) } == [["a"], ["b", "c"], ["d"]])
        let loop = DiagramProps(nodes: ["a", "b"].map { .init(id: $0, title: $0) }, links: [.init(from: "a", to: "b"), .init(from: "b", to: "a"), .init(from: "a", to: "a")])
        #expect(loop.layers.flatMap(\.self).count == 2)
    }

    @Test("图的横轴是哪一种")
    func axes() throws {
        func axis(_ mark: String, _ xs: [String]) throws -> PlotProps.Axis {
            let points = xs.map { #"{"x":\#($0),"y":1}"# }.joined(separator: ",")
            return try JSONDecoder().decode(PlotProps.self, from: Data(#"{"mark":"\#(mark)","series":[{"points":[\#(points)]}]}"#.utf8)).axis
        }
        #expect(try axis("line", ["2020", "2021"]) == .numbers)
        #expect(try axis("bar", ["2020", "2021"]) == .names)
        #expect(try axis("line", [#""2026-12-01""#, #""2026-12-02""#]) == .dates)
        #expect(try axis("line", [#""周一""#, #""周二""#]) == .names)
    }
}

@Suite("别的样子")
struct FormTests {
    @Test("写坏了的退回,说得出哪里不对", arguments: [
        (#"{"id":"a","type":"table","props":{"columns":["","一"],"rows":[["甲","1"],["乙"]]}}"#, "第 2 行"),
        (#"{"id":"a","type":"plot","props":{"mark":"line","series":[{"formula":"x"}]}}"#, "from"),
        (#"{"id":"a","type":"plot","props":{"mark":"line","series":[{"name":"空的"}]}}"#, "points"),
        (#"{"id":"a","type":"slider","props":{"label":"一","value":9,"min":0,"max":5}}"#, "最小和最大"),
        (#"{"id":"a","type":"timer","props":{"phases":[{"seconds":0}]}}"#, "1 秒"),
        (#"{"id":"a","type":"drawing","props":{"width":100,"height":100,"alt":"一","shapes":[{"path":"M0 0 X"}]}}"#, "SVG"),
        (#"{"id":"a","type":"drawing","props":{"width":100,"height":100,"alt":"一","shapes":[{"circle":[1,2,3],"fill":"reddish"}]}}"#, "reddish"),
        (#"{"id":"a","type":"diagram","props":{"nodes":[{"id":"a","title":"甲"},{"id":"b","title":"乙"}],"links":[{"from":"a","to":"z"}]}}"#, "z"),
        (#"{"id":"a","type":"month","props":{"month":"2026-02","marks":[{"day":"2026-02-30"}]}}"#, "2026-02-30"),
        (#"{"id":"a","type":"colors","props":{"items":[{"name":"红","hex":"red"}]}}"#, "red"),
        (#"{"id":"a","type":"button","props":{"label":"看","style":"secondary","action":{"type":"ask"}}}"#, "say"),
        (#"{"id":"a","type":"button","props":{"label":"看","style":"primary","action":{"type":"ask","say":"看看"}}}"#, "主要按钮"),
    ])
    func broken(component: String, word: String) { #expect(reason(component).contains(word), "\(reason(component))") }

    @Test("数和单位隔开;柱子的日期写成几月几日;带着一句话的格子不当作数字靠右")
    func written() throws {
        #expect([(30, "年"), (6, "s"), (62, "%"), (14, "°"), (100, "¥")].map { ScreenState.written($0.0, unit: $0.1) } == ["30 年", "6 s", "62%", "14°", "¥100"])
        let bars = try screen(#"{"id":"p","type":"plot","props":{"mark":"bar","series":[{"points":[{"x":"2026-12-01","y":2}]}]}}"#)
        #expect(!bars.glances.isEmpty && bars.glances.allSatisfy { !"\($0)".contains("2026-12-01") })
        let table = TableProps(columns: ["", "屏幕", "重量"], rows: [["小", "6.1 英寸,看久了会累", "170 克"], ["大", "6.9 英寸,看视频舒服", "227 克"]])
        #expect([0, 1, 2].map(table.isNumeric) == [false, false, true])
    }

    @Test("替用户办别的事:确认界面写着是哪几样,新加的才算")
    func acting() throws {
        let day = #"{"id":"d","type":"schedule","props":{"items":[{"time":"07:00","title":"跑步","isNew":true},{"time":"09:00","title":"开会"}]}},{"id":"go","type":"button","props":{"label":"加进日历","style":"primary","action":{"type":"confirm","purpose":"do","target":"d"}}}"#
        var state = try screen(day)
        let confirmation = try #require(state.confirmation)
        #expect(confirmation.items == ["07:00 跑步"])
        state.complete(confirmation)
        #expect(state.completed == .act)
        #expect(state.blueprint.primaryButton?.action.now == nil)
        let asked = try screen(day.replacing(#""purpose":"do""#, with: #""purpose":"do","now":true"#)).blueprint
        #expect(try asked.primaryButton?.action.now == true && Blueprint.decode(JSONEncoder().encode(asked)) == asked)
        let items = (1...11).map { #"{"id":"i\#($0)","title":"第 \#($0) 件"}"# }.joined(separator: ",")
        let plan = try screen(#"{"id":"p","type":"list","props":{"selection":"none","items":[\#(items)]}},{"id":"go","type":"button","props":{"label":"设 {p.count} 个提醒","style":"primary","action":{"type":"confirm","purpose":"do","target":"p"}}}"#)
        #expect(plan.resolve("设 {p.count} 个提醒") == "设 11 个提醒")
        #expect(plan.confirmation?.items.count == 8 && plan.confirmation?.items.last == "+ 4")
    }

    @Test("正文分块:标题、条目、编号;加粗的记号在手表上去掉")
    func prose() {
        #expect(Prose.blocks("# 先\n一段 **话**\n\n- 甲\n  - 乙\n2. 丙\n3.5 米") == [.heading("先"), .paragraph("一段 **话**"), .item("甲", mark: nil, level: 0), .item("乙", mark: nil, level: 1), .item("丙", mark: "2", level: 0), .paragraph("3.5 米")])
        #expect(Prose.plain("一段 **话**,*斜* 和 `码`,3 * 4 * 5") == "一段 话,斜 和 码,3 * 4 * 5")
        #expect(Prose.letter("# 函\n您好:\n\n请在 **1月4日前** 退还 ____\n- 甲\n  - 乙") == "函\n您好:\n\n请在 1月4日前 退还 ____\n- 甲\n  - 乙")
    }

    @Test("长文一边写一边看得到,断在半个字、半个转义里也不出错")
    func streaming() throws {
        let whole = #"{"version":1,"id":"t","name":"信","locale":"zh-Hans","title":"一封信","understanding":[],"components":[{"id":"d","type":"document","props":{"style":"prose","title":"给\"妈妈\"","text":"妈,\n我\u5f88好。这里已经下雪了,\"很大\"的雪,早上推开门,院子全是白的 ☃️,连信箱都埋住了一半。"}}]}"#
        var draft = BlueprintDraft(), seen: [String] = []
        for byte in whole.unicodeScalars {
            guard try draft.append(String(byte)), case .document(let props)? = draft.blueprint?.component("d")?.kind else { continue }
            seen.append(props.text)
        }
        #expect(seen.count >= 4)
        #expect(zip(seen, seen.dropFirst()).allSatisfy { $1.hasPrefix($0) })
        #expect(seen.last?.hasSuffix("一半。") == true)
        guard case .screen(let blueprint, _) = try draft.finish() else { Issue.record("应该是一个界面"); return }
        #expect(blueprint.components.count == 1)
    }

    @Test("滑块停在格子上", arguments: [(0.31, 0.3), (0.29, 0.3), (-1, 0), (99, 1)])
    func snapping(value: Double, stop: Double) { #expect(SliderProps(label: "", value: 0, min: 0, max: 1, step: 0.1).snapped(value) == stop) }

    @Test("颜色各占几成:都写了才算,加起来不是 100 也按比例")
    func shares() throws {
        func colors(_ items: String) throws -> ColorsProps {
            guard case .colors(let props) = try #require(screen(#"{"id":"c","type":"colors","props":{"items":[\#(items)]}}"#).blueprint.component("c")).kind else { throw CancellationError() }
            return props
        }
        let props = try colors(##"{"name":"墙","hex":"#EFE6DA","share":3},{"name":"沙发","hex":"#8C9196","share":1}"##)
        #expect(props.shares == [0.75, 0.25])
        #expect(props.written(0) == "75%")
        #expect(try colors(##"{"name":"墙","hex":"#EFE6DA","share":3},{"name":"沙发","hex":"#8C9196"}"##).shares == nil)
    }

    @Test("圆里写哪一个字", arguments: [("陈总", "陈"), ("小周", "周"), ("王老师", "王"), ("我", "我"), ("总", "总"), ("陈晓梅阿姨", "梅")])
    func initials(name: String, initial: String) {
        #expect(PeopleProps.Person(id: "p", name: name).initial(isLatin: false) == initial)
        #expect(PeopleProps.Person(id: "p", name: "Mia").initial(isLatin: true) == "M")
    }

    @Test("有名字的数:后面的能用前面的,拖了滑块都跟着变")
    func values() throws {
        func answer(_ values: String) -> Data {
            Data(#"{"version":1,"id":"t","name":"房贷","locale":"zh-Hans","title":"每月 {=pay|0}","understanding":[],"values":\#(values),"components":[{"id":"price","type":"slider","props":{"label":"总价","value":1000,"min":0,"max":2000,"step":100}},{"id":"g","type":"gauge","props":{"label":"月供","value":"pay","max":1000}},{"id":"p","type":"plot","props":{"mark":"line","series":[{"formula":"loan * x"}],"from":0,"until":1}}]}"#.utf8)
        }
        let good = #"[{"id":"loan","formula":"price * 0.8"},{"id":"pay","formula":"loan / 10"}]"#
        var state = ScreenState(try Blueprint.decode(answer(good)))
        #expect(state.resolve(state.blueprint.title) == "每月 80")
        state.sliders["price"] = 2000
        #expect(state.number(.formula("pay")) == 160)
        #expect(state.samples("loan * x", from: 0, until: 1, count: 1).last?.y == 1600)
        #expect(try Blueprint.decode(JSONEncoder().encode(state.blueprint)) == state.blueprint)
        // 绕回自己的、用到后面的、指不到的、和组件重名的,都不行。
        for bad in [#"[{"id":"pay","formula":"pay + 1"}]"#, #"[{"id":"pay","formula":"loan"},{"id":"loan","formula":"price"}]"#, #"[{"id":"pay","formula":"rent"}]"#, #"[{"id":"loan","formula":"1"},{"id":"pay","formula":"1"},{"id":"price","formula":"2"}]"#] {
            #expect(throws: BlueprintError.self) { try Blueprint.decode(answer(bad)) }
        }
        // 一边写一边画:等到用得上的滑块也写好了才出现,不报错。
        var draft = BlueprintDraft()
        for character in String(decoding: answer(good), as: UTF8.self) { _ = try draft.append(String(character)) }
        #expect(draft.blueprint?.components.count == 3)
    }

    @Test("信里猜的地方,用户一说就跟着改")
    func letter() throws {
        let text = #"{"id":"d","type":"document","props":{"text":"{understanding.who}您好:押金 {understanding.sum} 请退还。"}},{"id":"to","type":"people","props":{"items":[{"id":"a","name":"房东"}]}},{"id":"go","type":"button","props":{"label":"发给房东","style":"primary","action":{"type":"confirm","purpose":"send","target":"to"}}}"#
        var state = try screen(text, understanding: #"[{"id":"who","value":"王先生","words":"王先生"},{"id":"sum","label":"押金","value":"5000 元","uncertain":true}]"#)
        func letter() throws -> String {
            guard case .document(let props) = state.resolved(try #require(state.blueprint.component("d")).kind) else { return "" }
            return props.text
        }
        #expect(try letter() == "王先生您好:押金 5000 元 请退还。")
        #expect(state.confirmation?.guesses == ["5000 元"])
        #expect(try state.apply([Touch("sum", to: "6000 元", words: "6000 元")]) == false)
        #expect(try letter() == "王先生您好:押金 6000 元 请退还。")
        #expect(state.confirmation?.guesses == [] && state.confirmation?.context == "王先生 · 6000 元")
    }
}
