import Fixtures
import Foundation
import Testing
@testable import GenUICore

/// 时间都固定:2026 年 11 月 16 日是周一。
private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .gmt
    return calendar
}()
private func at(_ day: Int, _ hour: Int = 9, _ minute: Int = 41, month: Int = 11, year: Int = 2026) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)) ?? .distantPast
}
private let monday = at(16)

/// 一件做过的事,从示例来。
private func thing(_ sample: String, id: String? = nil, words: String = "", made: Date, confirmed: Bool = false, uses: [Date]? = nil, _ edit: (inout ScreenState) -> Void = { _ in }) throws -> Thing {
    var state = ScreenState(try Fixture.load(sample))
    edit(&state)
    if confirmed { state.complete(try #require(state.confirmation)) }
    var thing = Thing(id: id ?? sample, words: words, state: state, made: made)
    (thing.choices, thing.confirmed) = (state.saved, confirmed ? made : nil)
    if let uses, let last = uses.last { (thing.uses, thing.touched) = (uses, last) }
    return thing
}

private func remembering(_ things: Thing...) -> Memory {
    var memory = Memory()
    for thing in things.reversed() { memory.add(thing) }
    return memory
}

/// 只有一句话的图纸。
private func note(_ text: String, tone: String = "info", title: String = "标题", name: String = "事情", notes: [[String: String]] = [], next: [[String: String]] = []) throws -> Blueprint {
    try Blueprint.decode(JSONSerialization.data(withJSONObject: [
        "version": 1, "id": "n", "name": name, "locale": "zh-Hans", "title": title, "understanding": [["id": "a", "value": "两个人"]],
        "components": [["id": "t", "type": "notice", "props": ["text": text, "tone": tone]]], "notes": notes, "next": next,
    ]))
}

/// 用户说过的一句,记进 MEMORY。
private func said(_ line: String, _ words: String? = nil) -> [String: String] { ["file": "MEMORY", "line": line, "words": words ?? line] }

@Suite("话里的日子")
struct DayTests {
    @Test("说的是哪一天", arguments: [
        ("明天去上海", at(17, 0, 0)), ("后天下午", at(18, 0, 0)), ("大后天", at(19, 0, 0)), ("今晚修", at(16, 0, 0)), ("周六做陶", at(21, 0, 0)), ("周一早上", at(16, 0, 0)),
        ("下周三", at(25, 0, 0)), ("11 月 20 日", at(20, 0, 0)), ("1月3日", at(3, 0, 0, month: 1, year: 2027)), ("2026-11-30", at(30, 0, 0)),
        ("Dinner tomorrow", at(17, 0, 0)), ("on Friday", at(20, 0, 0)), ("Nov 28", at(28, 0, 0)),
    ])
    func finds(text: String, day: Date) { #expect(Day.find(in: text, said: monday, calendar) == day) }

    @Test("没说日子的,不乱猜", arguments: ["修水龙头", "6 号桌", "周到的服务", "13 月 40 日", "sunny place", "may I sit here", "3 天"])
    func nothing(text: String) { #expect(Day.find(in: text, said: monday, calendar) == nil) }

    @Test("过了几天,换成今天该有的说法")
    func refreshes() {
        func now(_ text: String, _ date: Date, isEnglish: Bool = false) -> String { Day.refresh(text, said: monday, now: date, isEnglish: isEnglish, calendar) }
        #expect(now("明天去上海", at(16, 23)) == "明天去上海")
        #expect(now("明天去上海", at(17)) == "今天去上海")
        #expect(now("后天去上海", at(17)) == "明天去上海")
        #expect(now("明晚吃饭", at(17)) == "今天晚上吃饭")
        #expect(now("明天去上海", at(20)) == "11 月 17 日去上海")
        // 周六还没到,仍然叫周六;过了就写日期。
        #expect(now("周六做陶", at(18)) == "周六做陶")
        #expect(now("周六做陶", at(23)) == "11 月 21 日做陶")
        #expect(now("To Shanghai tomorrow", at(17), isEnglish: true) == "To Shanghai today")
        #expect(now("没说日子", at(20)) == "没说日子")
        // 换了说法,前面的 on、this 和"这"不留;换成日子的,on 还要。
        #expect(now("Be in New York on Nov 20", at(19), isEnglish: true) == "Be in New York tomorrow")
        #expect(now("Dinner on Friday", at(20), isEnglish: true) == "Dinner today")
        #expect(now("Dinner on Friday", at(23), isEnglish: true) == "Dinner on Nov 20")
        #expect(now("On this Friday: dinner", at(20), isEnglish: true) == "Today: dinner")
        #expect(now("这周六做陶", at(21)) == "今天做陶")
    }

    @Test("记进文件的日子写成几月几日", arguments: [
        ("明天去上海见客户", "11 月 17 日去上海见客户", false), ("这周五晚上到", "11 月 20 日晚上到", false), ("Meet the client in New York this Friday", "Meet the client in New York Nov 20", true), ("搬家", "搬家", false),
    ])
    func fixes(text: String, fixed: String, isEnglish: Bool) { #expect(Day.fixed(text, said: monday, isEnglish: isEnglish, calendar) == fixed) }

    @Test("问候跟着钟点走", arguments: [(6, "早上好"), (10, "早上好"), (11, "中午好"), (14, "下午好"), (18, "晚上好"), (23, "晚上好"), (2, "晚上好")])
    func greeting(hour: Int, text: String) { #expect(Day.greeting(at(16, hour), calendar) == text) }

    @Test("英文的问候", arguments: [(6, "Good morning"), (11, "Good morning"), (12, "Good afternoon"), (17, "Good afternoon"), (18, "Good evening"), (2, "Good evening")])
    func englishGreeting(hour: Int, text: String) { #expect(Day.greeting(at(16, hour), isEnglish: true, calendar) == text) }

    @Test("日期的写法")
    func today() {
        #expect(Day.today(monday, calendar) == "11 月 16 日 周一")
        #expect(Day.today(monday, isEnglish: true, calendar) == "Monday, November 16")
    }
}

@Suite("记忆")
struct MemoryTests {
    @Test("最多五十件事,新的在前,旧的先忘;说过的话最多三十句")
    func limits() throws {
        var memory = Memory()
        for index in 0..<60 {
            memory.add(Thing(id: "\(index)", words: "我喜欢第\(index)种茶", state: ScreenState(try note("说明", notes: [said("喜欢第\(index)种茶")])), made: monday), calendar)
        }
        #expect(memory.things.count == Memory.mostThings)
        #expect(memory.things.first?.id == "59")
        #expect(memory.workspace.lines(.memory).count == Workspace.Page.memory.most)
        #expect(memory.workspace.lines(.memory).last?.text == "喜欢第59种茶")
    }

    @Test("存下来再读出来一样;有一件读不出来,别的照样留着;版本不对就不读")
    func saves() throws {
        let memory = Memory.week(now: monday, calendar), encoder = JSONEncoder(), decoder = JSONDecoder()
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
        let data = try encoder.encode(memory)
        // 工作区是单独的几个文件,不在这一份里。
        #expect(try decoder.decode(Memory.self, from: data).things == memory.things)
        #expect(try decoder.decode(Memory.self, from: data).workspace == Workspace())

        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any]), things = try #require(object["things"] as? [[String: Any]])
        things[1]["blueprint"] = ["version": 9]
        object["things"] = things
        #expect(try decoder.decode(Memory.self, from: JSONSerialization.data(withJSONObject: object)).things.map(\.id) == memory.things.map(\.id).enumerated().filter { $0.offset != 1 }.map(\.element))
        object["version"] = 2
        #expect(throws: (any Error).self) { try decoder.decode(Memory.self, from: JSONSerialization.data(withJSONObject: object)) }
    }

    @Test("记忆里没有照片")
    func noPhotos() throws {
        let data = try JSONEncoder().encode(Memory.week(now: monday, calendar))
        #expect(data.count < 60_000)
        #expect(!String(decoding: data, as: UTF8.self).contains("base64"))
    }

    @Test("选了什么、确认了没有,跟着界面变;隔天再用算又做了一次")
    func updates() throws {
        var memory = remembering(try thing("flights", made: monday)), state = ScreenState(try Fixture.load("flights"))
        state.select("YF3345", in: "flights")
        memory.update("flights", state, now: monday, calendar)
        #expect(memory.things[0].picked(memory.things[0].state(now: monday, calendar)).map(\.id) == ["YF3345"])
        #expect(memory.things[0].confirmed == nil)
        state.complete(try #require(state.confirmation))
        memory.update("flights", state, now: monday, calendar)
        #expect(memory.things[0].confirmed == monday)
        #expect(memory.things[0].uses.count == 1)
        // 改了选择,就不算确认过了。
        state.select("YC1225", in: "flights")
        memory.update("flights", state, now: at(17), calendar)
        #expect(memory.things[0].confirmed == nil)
        #expect(memory.things[0].uses.count == 2)
    }

    @Test("牵涉健康、法律、安全的事:不从里面猜出什么来记;健康和法律的,主屏幕上也没有")
    func careful() throws {
        let porridge = [["file": "MEMORY", "line": "喜欢喝粥"]]
        for (words, blueprint, isShown) in [("感冒了吃什么药", try note("说明", notes: porridge), false), ("怎么写一份租房合同纠纷的起诉书", try note("说明", notes: porridge), false),
                                            ("睡前拉伸", try note("疼就停下,一直疼要看医生", tone: "warning", notes: porridge), false), ("换灯泡", try note("先关掉电闸", tone: "warning", notes: porridge), true)] {
            let thing = Thing(id: "x", words: words, state: ScreenState(blueprint), made: monday), memory = remembering(thing), home = Home(memory, now: monday, calendar)
            #expect(thing.isCareful, "\(words)")
            #expect(memory.things.count == 1)
            #expect(memory.workspace == Workspace())
            #expect(home.cards.isEmpty != isShown && home.pills.isEmpty, "\(words)")
        }
        #expect(try !Thing(id: "x", words: "周末吃什么", state: ScreenState(note("说明")), made: monday).isCareful)
        // 要求里没有说,后来说了,也一样。
        #expect(try Thing(id: "x", words: "帮我约个时间", state: ScreenState(note("说明"), later: ["后天", "看牙疼"]), made: monday).isCareful)
    }

    @Test("亲口说的健康、法律的事记得住,每次都带着;看出来的不记,主屏幕上一个字也没有")
    func told() throws {
        func drawn(_ line: String, words: String? = nil) throws -> ScreenState {
            var row = ["file": "MEMORY", "line": line]
            row["words"] = words
            return ScreenState(try note("说明", notes: [row]))
        }
        var memory = Memory()
        memory.add(Thing(id: "a", words: "晚饭吃什么，我对花生过敏", state: try drawn("对花生过敏", words: "我对花生过敏"), made: monday), calendar)
        memory.add(Thing(id: "b", words: "I'm getting divorced this spring, plan my week", state: try drawn("Getting divorced this spring", words: "I'm getting divorced this spring"), made: monday), calendar)
        // 模型自己看出来的,不管那时候在说什么。
        memory.add(Thing(id: "c", words: "附近有什么粥店", state: try drawn("好像胃病犯了"), made: monday), calendar)
        memory.add(Thing(id: "d", words: "头疼怎么办", state: try drawn("好像睡得晚"), made: monday), calendar)
        #expect(memory.workspace.lines(.memory).map(\.text) == ["对花生过敏", "Getting divorced this spring"])
        let briefing = memory.briefing(calendar)
        #expect(briefing.stated.contains("对花生过敏") && briefing.suspected.isEmpty)
        #expect(briefing.before.contains { $0.contains("头疼怎么办") })
        let home = Home(memory, now: monday, calendar)
        #expect(home.entries.map(\.action) == [.open("c")])
        // 说不过敏了,就忘掉。
        memory.learn([Note(.memory, nil, words: "花生早就不过敏了", replaces: "对花生过敏")], said: ["花生早就不过敏了"], from: "a", now: monday, calendar)
        #expect(memory.workspace.lines(.memory).map(\.text) == ["Getting divorced this spring"])
    }

    @Test("用户改了一条理解:后面的要求看得到原来是什么,老是这样改就看得出习惯")
    func corrections() throws {
        var memory = remembering(try thing("flights", made: monday)), state = ScreenState(try Fixture.load("flights"))
        state.editUnderstanding("mode", to: "train")
        memory.update("flights", state, now: monday, calendar)
        #expect(memory.briefing(calendar).before.first?.contains("高铁 (they changed it from 飞机)") == true, "\(memory.briefing(calendar).before)")
        #expect(memory.workspace == Workspace())
    }

    @Test("忘掉一件事,从它那里记下的话也一起忘掉")
    func forgets() throws {
        var memory = Memory()
        memory.add(Thing(id: "a", words: "晚饭吃什么，我不太能吃辣", state: ScreenState(try note("说明", notes: [said("不太能吃辣")])), made: monday), calendar)
        memory.add(Thing(id: "b", words: "周末去哪玩，喜欢安静的地方", state: ScreenState(try note("说明", notes: [said("喜欢安静的地方")])), made: monday), calendar)
        memory.forget(things: ["a"])
        #expect(memory.things.map(\.id) == ["b"])
        #expect(memory.workspace.lines(.memory).map(\.text) == ["喜欢安静的地方"])
        memory.forget(line: "喜欢安静的地方")
        #expect(memory.workspace == Workspace())
    }

    @Test("画之前先看的:整个工作区,和刚才做过的几件事")
    func briefing() throws {
        var memory = Memory.week(now: monday, calendar)
        let dinner = memory.briefing(calendar)
        #expect(dinner.memory.map(\.text) == ["不太能吃辣", "坐飞机喜欢靠窗", "常和小周一起出门", "好像爱坐下午的航班"])
        #expect(dinner.stated.contains("不太能吃辣") && !dinner.stated.contains("好像爱坐下午的航班"))
        #expect(dinner.suspected == ["好像爱坐下午的航班"])
        #expect(!dinner.soul.isEmpty)
        #expect(dinner.goals == ["上海出差: 11 月 17 日去上海见客户，住一晚. Done: 订机票 (15:30 — 17:40 · 云程航空 YC1221). Left: 订酒店, 准备给客户看的. (2026-11-15)"])
        // 刚才做过的都带上,最近的在最后。
        #expect(dinner.before.count == memory.things.count)
        #expect(dinner.before.last?.hasPrefix("2026-11-15 20:05 (for 2026-11-17) “后天下午飞上海”") == true)
        #expect(dinner.before.last?.contains("picked") == true)
        #expect(dinner.before.last?.hasSuffix(" Paid.") == true)

        for index in 0..<40 { memory.workspace[.memory] += "- 喝茶要第\(index)泡\n" }
        #expect(memory.briefing(calendar).memory.count == Workspace.Page.memory.most)
        #expect(Memory().briefing(calendar).suspected.isEmpty)
    }

    @Test("下一个要求接得上前面的:老板的消息、回了他什么,都带在后面那句“订张机票”里")
    func goesOn() throws {
        func message(_ text: String, _ name: String) throws -> Blueprint {
            try Blueprint.decode(JSONSerialization.data(withJSONObject: [
                "version": 1, "id": "m", "name": name, "locale": "zh-Hans", "title": "\(name)的消息", "understanding": [["id": "from", "label": "来自", "value": name]],
                "components": [["id": "l", "type": "list", "props": ["selection": "none", "items": [["id": "1", "title": text, "detail": "电话 13800138000"], ["id": "2", "title": "到了告诉我"]]]]],
            ]))
        }
        var memory = Memory()
        memory.add(Thing(id: "boss", words: "看看老板说什么", state: ScreenState(try message("这周五去纽约见客户", "老板"), later: ["回他 copy"]), made: monday), calendar)
        let before = memory.briefing(calendar).before
        #expect(before == ["2026-11-16 9:41 “看看老板说什么”, then “回他 copy” → 老板的消息; 来自 老板; 这周五去纽约见客户; 到了告诉我."])
        // 隔了几件事也还在;再早的就不带了。
        for index in 0..<4 { memory.add(Thing(id: "\(index)", words: "晚饭吃什么", state: ScreenState(try note("第\(index)家")), made: monday), calendar) }
        #expect(memory.briefing(calendar).before.first?.contains("老板的消息") == true)
        // 眼前的那一件不说两遍。
        #expect(memory.briefing(current: "3", calendar).before.last?.contains("第2家") == true)
        for index in 4..<8 { memory.add(Thing(id: "\(index)", words: "晚饭吃什么", state: ScreenState(try note("第\(index)家")), made: monday), calendar) }
        #expect(memory.briefing(calendar).before.count == Memory.mostBefore)
        #expect(!memory.briefing(calendar).before.joined().contains("老板"))
        // 说过牙疼,再说"约个医生",接得上。
        memory.add(Thing(id: "ill", words: "牙疼怎么办", state: ScreenState(try note("说明")), made: monday), calendar)
        #expect(memory.briefing(calendar).before.last?.contains("牙疼") == true)
    }

    @Test("还没办成的,猜的不写成真的:标题里的、模型替他先选着的都不算")
    func storyWithoutGuesses() throws {
        var blueprint = try Fixture.load("flights")
        for index in blueprint.understanding.indices { blueprint.understanding[index].uncertain = true }
        let state = ScreenState(blueprint)
        var thing = Thing(id: "a", words: "book a flight", state: state, made: monday)
        var story = thing.story(calendar, most: 500)
        #expect(!story.contains("上海"), "\(story)")
        #expect(!story.contains("picked"), "\(story)")
        // 付了款,就都是真的了。
        var paid = state
        paid.complete(try #require(paid.confirmation))
        (thing.choices, thing.confirmed) = (paid.saved, monday)
        story = thing.story(calendar, most: 500)
        #expect(story.contains("上海") && story.contains("picked") && story.hasSuffix(" Paid."), "\(story)")
    }

    @Test("用户自己写进文件的证件这类话,也不发出去;健康的照用")
    func privateLines() {
        var memory = Memory()
        memory.workspace[.memory] += "- 对花生过敏\n- 护照号 E12345678\n- 喜欢喝粥\n"
        #expect(memory.briefing(calendar).memory.map(\.text) == ["对花生过敏", "喜欢喝粥"])
    }

    /// 一件大事里的一个界面。
    private func step(_ sample: String, _ title: String, id: String? = nil, words: String = "", made: Date = monday, confirmed: Bool = false, of steps: [String] = ["回老板", "订机票", "订酒店"]) throws -> Thing {
        var thing = try thing(sample, id: id, words: words, made: made, confirmed: confirmed)
        thing.blueprint.goal = Goal(name: "上海出差", about: "明天去上海见客户", steps: steps.map { Goal.Step(title: $0, state: $0 == title ? .current : .todo) })
        return thing
    }

    @Test("一件大事:画的时候记下计划,付了款就打勾,写上定下来的是什么;点开就是现在的样子")
    func goals() throws {
        var memory = Memory()
        memory.add(try step("flights", "订机票"), calendar)
        #expect(memory.workspace.goals.map(\.name) == ["上海出差"])
        #expect(memory.workspace.goals[0].about == "11 月 17 日去上海见客户")
        #expect(memory.workspace.goals[0].left.count == 3)
        #expect(memory.screen(ofGoal: "goal/上海出差", now: monday, calendar)?.title == "上海出差")
        var state = ScreenState(try Fixture.load("flights"))
        state.select("YF3345", in: "flights")
        state.complete(try #require(state.confirmation))
        memory.update("flights", state, now: monday, calendar)
        let done = try #require(memory.workspace.goals[0].steps.first)
        #expect(done.title == "订机票" && done.state == .done && done.detail?.contains("远帆航空 YF3345") == true)
        #expect(memory.workspace.goals[0].left.map(\.title) == ["回老板", "订酒店"])
        #expect(memory.thing(step: "订机票", ofGoal: "goal/上海出差")?.id == "flights")
        #expect(memory.thing(step: "订酒店", ofGoal: "goal/上海出差") == nil)

        let screen = try #require(memory.screen(ofGoal: "goal/上海出差", now: at(17), calendar)), glances = ScreenState(screen).glances
        try screen.validate()
        #expect(screen.title == "上海出差")
        // 手表和眼镜上,没办的在前面;名字一直写在上面,不再占一条。
        #expect(glances.map(\.title) == ["回老板", "订酒店", "订机票", "今天去上海见客户"])
        #expect(glances.prefix(3).map(\.kind) == [.step(.current), .step(.todo), .step(.done)])
        #expect(memory.screen(ofGoal: "goal/别的", now: monday, calendar) == nil)
    }

    @Test("忘掉一件大事,里面的几件也一起忘掉;只忘掉其中一件,计划还在")
    func forgetsGoals() throws {
        var memory = remembering(try step("flights", "订机票"), try step("menu", "吃饭"), try thing("trip", made: monday))
        #expect(memory.forget(things: ["menu"]) == ["menu"])
        #expect(memory.workspace.goals.count == 1)
        #expect(memory.forget(things: ["goal/上海出差"]) == ["goal/上海出差", "flights"])
        #expect(memory.workspace == Workspace() && memory.things.map(\.id) == ["trip"])
    }

    @Test("说过的健康大事也有计划,只是不上主屏幕;没有记下的计划照样画得出来")
    func privateGoals() throws {
        var memory = Memory()
        #expect(memory.plan(Goal(name: "看牙医", steps: [Goal.Step(title: "请假", state: .current)]), said: ["下周的安排"], now: monday, calendar) == nil)
        memory.plan(Goal(name: "住院", about: "下周三做手术", steps: [Goal.Step(title: "请假", state: .current), Goal.Step(title: "收拾东西", state: .todo)]), said: ["下周三做手术，帮我准备"], now: monday, calendar)
        memory.plan(Goal(name: "去杭州", steps: [Goal.Step(title: "买晕车药", state: .current), Goal.Step(title: "订酒店", state: .todo)]), said: ["去杭州，我晕车，要吃药"], now: monday, calendar)
        #expect(memory.workspace.goals.map(\.name) == ["去杭州", "住院"])
        #expect(memory.briefing(calendar).goals.count == 2)
        let home = Home(memory, now: monday, calendar)
        #expect(home.lead?.title == "去杭州" && home.lead?.detail == "还差订酒店" && home.entries.count == 1)
        let answer = try Blueprint.decode(Data(#"{"version":1,"id":"a","name":"搬家","locale":"zh-Hans","title":"搬家","understanding":[],"components":[],"goal":{"name":"搬家","steps":[{"title":"找房子","state":"done"},{"title":"打包","state":"todo"}]}}"#.utf8))
        #expect(answer.isGoalItself)
        let drawn = answer.drawn(now: monday, calendar)
        #expect(!drawn.isGoalItself && ScreenState(drawn).glances.map(\.title) == ["打包", "找房子"])
        #expect(try Fixture.load("menu").drawn(now: monday, calendar) == Fixture.load("menu"))
    }
}

@Suite("主屏幕摆什么")
struct HomeTests {
    private func home(_ memory: Memory, _ now: Date = monday) -> Home { Home(memory, now: now, calendar) }

    @Test("没有记忆:只有问候、日期和几句可以说的话。说过的不再写,真的事多起来就不写了")
    func empty() throws {
        var home = home(Memory())
        #expect(home.entries.isEmpty)
        home.offer(["一", "二", "三", "四"], after: Memory())
        #expect(home.ideas.map(\.title) == ["一", "二", "三"] && home.worn.map(\.title) == ["一"])
        #expect(home.ideas[0].action == .ask(NextStep(label: "一", ask: "一")))

        let memory = remembering(try thing("menu", words: "二", made: monday))
        home = self.home(memory)
        home.offer(["一", "二", "三", "四"], after: memory)
        #expect(home.lead != nil && home.ideas.map(\.title) == ["一", "三"])
        let busy = Memory.week(now: monday, calendar)
        home = self.home(busy)
        home.offer(["一"], after: busy)
        #expect(home.ideas.isEmpty)
    }

    @Test("买了一本书,订了一张机票:两件都摆着,名字一样、是同一件大事里的,也都在", arguments: [("买书", nil), ("订票", nil), ("买书", "上海出差")] as [(String, String?)])
    func everything(name: String, plan: String?) throws {
        var flight = try Fixture.load("flights"), book = try Fixture.load("menu")
        (book.name, book.title, flight.next) = (name, "买一本书", [])
        if let plan {
            flight.goal = Goal(name: plan, steps: [Goal.Step(title: "订机票", state: .current), Goal.Step(title: "订酒店", state: .todo)])
            book.goal = Goal(name: plan, steps: [Goal.Step(title: "订机票", state: .done), Goal.Step(title: "买书", state: .current), Goal.Step(title: "订酒店", state: .todo)])
        }
        var memory = Memory()
        for (id, blueprint) in [("flight", flight), ("book", book)] {
            var state = ScreenState(blueprint)
            memory.add(Thing(id: id, words: id, state: state, made: monday), calendar)
            state.complete(try #require(state.confirmation))
            memory.update(id, state, now: monday, calendar)
        }
        for now in [monday, at(16, 20), at(30)] {
            let home = home(memory, now), done = home.cards.filter { [.ahead, .done].contains($0.reason) }
            #expect(Set(done.map(\.id)) == ["thing/flight", "thing/book"], "\(now)")
            // 大事还没办完时,它也有一张,写着还差什么。
            #expect(home.cards.count == 2 + (plan == nil ? 0 : 1), "\(home.cards)")
        }
    }

    @Test("用了一周:明天的航班在最上面,然后是还没办完的出差,别的一件一张;下面是接下来的")
    func week() {
        let home = home(.week(now: monday, calendar))
        #expect(home.cards.map(\.title) == ["明天去上海", "上海出差", "山野小馆", "旅行分账", "修水龙头"])
        #expect(home.cards.map(\.detail).prefix(2) == ["15:30 — 17:40 · 云程航空 YC1221", "明天 · 还差订酒店、准备给客户看的"])
        guard case .goal(let done) = home.cards[1].reason else { Issue.record("第二张应该是一件大事"); return }
        #expect(abs(done - 1 / 3) < 0.001)
        #expect(home.cards.dropFirst(2).allSatisfy { $0.reason == .done })
        #expect(home.pills.map(\.title) == ["提醒转钱"])
        #expect(home.worn == Array(home.cards.prefix(3)))
    }

    @Test("订好了的更要紧时,大事排第二;办完了、日子过了、放了一个月的不再提")
    func goals() throws {
        var memory = remembering(try thing("flights", made: monday, confirmed: true))
        memory.plan(Goal(name: "搬家", steps: [Goal.Step(title: "找房子", state: .current), Goal.Step(title: "打包", state: .todo)]), said: [], now: monday, calendar)
        #expect(home(memory).lead?.reason == .ahead)
        #expect(home(memory).cards.map(\.title) == ["明天去上海", "搬家"])
        // 那一班飞走以后,轮到它。
        #expect(home(memory, at(20)).lead?.title == "搬家")
        #expect(home(memory, at(20)).lead?.detail == "还差找房子、打包")
        // 英文的大事,应用写的几个词也是英文。
        var trip = Memory()
        trip.plan(Goal(name: "New York trip", about: "Meet the client on Wednesday", steps: ["Reply to the boss", "Book a flight", "Book a hotel", "Pack"].map { Goal.Step(title: $0, state: .todo) }), said: [], now: monday, calendar)
        #expect(home(trip).lead?.detail == "Nov 18 · To do: Reply to the boss, Book a flight, Book a hotel and 1 more")
        #expect(home(memory, at(20, month: 12)).cards.map(\.reason) == [.done])
        memory.plan(Goal(name: "搬家", steps: [Goal.Step(title: "找房子", state: .done), Goal.Step(title: "打包", state: .done)]), said: [], now: monday, calendar)
        #expect(home(memory, at(20)).cards.map(\.reason) == [.done])
        memory.plan(Goal(name: "看展", about: "周三去看展", steps: [Goal.Step(title: "买票", state: .current)]), said: [], now: monday, calendar)
        #expect(home(memory, at(18, 21)).lead?.title == "看展")
        #expect(home(memory, at(19)).cards.map(\.reason) == [.done])
    }

    @Test("订好了还没到的,排在没做完的前面;那一班飞走以后往下排")
    func ahead() throws {
        let memory = remembering(try thing("menu", made: monday), try thing("flights", made: monday, confirmed: true))
        #expect(home(memory).lead?.reason == .ahead)
        #expect(home(memory, at(17, 14)).lead?.title == "今天去上海")
        // 17:40 落地。
        #expect(home(memory, at(17, 17, 30)).lead?.reason == .ahead)
        #expect(home(memory, at(17, 17, 50)).cards.map(\.reason) == [.unfinished, .done])
    }

    @Test("没做完的往前排三天;说清楚差哪一步")
    func unfinished() throws {
        let memory = remembering(try thing("menu", made: monday))
        #expect(home(memory).lead?.reason == .unfinished)
        #expect(home(memory).lead?.detail == "清蒸鲈鱼 · 小炒黄牛肉 · 还没付款")
        #expect(home(memory, at(19, 9, 0)).lead?.reason == .unfinished)
        #expect(home(memory, at(19, 10)).lead?.reason == .recent)
        #expect(home(memory, at(19, 10)).lead?.detail == "清蒸鲈鱼 · 小炒黄牛肉 · 还没付款")
        // 日子过了也没订的,不写选过哪一班。
        #expect(home(remembering(try thing("flights", made: monday)), at(19)).lead?.detail == nil)
    }

    @Test("平时这个时候做的事:一个月里至少三天,前后一个半小时;今天做过了就不往前排")
    func usual() throws {
        func memory(_ uses: [Date]) throws -> Memory { remembering(try thing("menu", made: at(12, 12, 20), confirmed: true, uses: uses)) }
        let three = [at(10, 12, 20), at(11, 12, 40), at(12, 12, 20)]
        #expect(home(try memory(three), at(16, 12)).lead?.reason == .usual)
        #expect(home(try memory(three), at(16, 12)).lead?.detail == "平时这个时候")
        #expect(home(try memory(three), at(16, 15)).lead?.reason == .done)
        #expect(home(try memory(Array(three.prefix(2))), at(16, 12)).lead?.reason == .done)
        #expect(home(try memory(three + [at(16, 11, 30)]), at(16, 12)).lead?.reason != .usual)
        // 每个星期这一天。
        #expect(home(try memory([at(2, 19), at(9, 20)]), at(16, 19)).lead?.reason == .usual)
    }

    @Test("接下来的事:已经问过的不再提;忘掉以后也不再提;日子跟着换")
    func next() throws {
        let step = [["label": "订晚饭", "ask": "明天做完陶，两个人吃晚饭"]]
        var memory = remembering(Thing(id: "a", words: "做陶", state: ScreenState(try note("说明", next: step)), made: monday))
        #expect(home(memory).pills.first?.action == .ask(NextStep(label: "订晚饭", ask: "明天做完陶，两个人吃晚饭")))
        #expect(home(memory, at(17)).pills.first?.action == .ask(NextStep(label: "订晚饭", ask: "今天做完陶，两个人吃晚饭")))
        #expect(home(memory, at(24)).pills.isEmpty)
        var asked = memory
        asked.add(Thing(id: "b", words: "明天做完陶，两个人吃晚饭", state: ScreenState(try note("说明", name: "晚饭")), made: monday))
        #expect(!home(asked).entries.contains { $0.title == "订晚饭" })
        memory.forget(NextStep(label: "订晚饭", ask: "明天做完陶，两个人吃晚饭"))
        #expect(!home(memory).entries.contains { $0.title == "订晚饭" })
    }

    @Test("做过的都在,最多三个小按钮,没有重复的;看上去一模一样的只摆一张,忘掉时一起忘掉")
    func limits() throws {
        var memory = Memory.week(now: monday, calendar)
        for index in 0..<10 { memory.add(Thing(id: "\(index)", words: "\(index)", state: ScreenState(try note("说明", name: "事\(index)", next: [["label": "下一步\(index)", "ask": "再说一句\(index)"]])), made: monday)) }
        let home = home(memory)
        // 十五件:五件是那一周的,十件一模一样。
        #expect(home.pills.count == Home.most && home.worn.count == Home.most)
        #expect(home.cards.count == 6)
        #expect(home.cards.contains { $0.things == Set((0..<10).map(String.init)) })
        #expect(Set(home.entries.map(\.id)).count == home.entries.count)
        #expect(Set(home.entries.map(\.title)).count == home.entries.count)
    }

    @Test("再打开:选过的都在,日子换成今天的说法;过去的事可以照着再办一次")
    func reopens() throws {
        let flight = try thing("flights", made: monday, confirmed: true) { $0.select("YF3345", in: "flights") }
        let tomorrow = flight.state(now: at(17), calendar), later = flight.state(now: at(25), calendar)
        #expect(tomorrow.selectedItems("flights").map(\.id) == ["YF3345"])
        #expect(tomorrow.resolve(tomorrow.blueprint.title) == "今天去上海")
        #expect(tomorrow.completed == .payment)
        #expect(later.completed == nil)
    }
}
