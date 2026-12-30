import Foundation
import GenUIAgent
import GenUICore
import Testing
@testable import GenUI

/// 先猜,猜错的说一句就改;对着眼前的界面说一句,界面跟着变。都用假的回答。
@MainActor @Suite("对着界面说")
final class TalkTests {
    private let defaults = MemoryDefaults()
    private let folder = FileManager.default.temporaryDirectory.appending(path: "genui-talk-\(UUID().uuidString)")
    private static let pottery = Prompt.example("pottery"), hotel = Prompt.example("hotel")

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func model(_ turns: [Replay.Turn], on device: Device = .phone, pause: Duration = .milliseconds(1)) -> (AppModel, Replay) {
        let replay = Replay(turns, pause: pause)
        let model = AppModel(keys: MemoryKeyStore("replay"), fake: replay, defaults: defaults, store: MemoryStore(file: folder.appending(path: "memory.json")))
        model.display(on: device)
        return (model, replay)
    }

    private func settle(_ model: AppModel) async throws {
        for _ in 0..<400 where model.current?.isWorking != false { try await Task.sleep(for: .milliseconds(10)) }
        try #require(model.current?.isWorking == false)
    }

    /// 说完等它办好。
    private func say(_ words: String, _ model: AppModel) async throws {
        if model.device.canType {
            model.words = words
            model.ask()
        } else { model.hear(words) }
        try await settle(model)
    }

    private static func touch(_ touches: String) -> Replay.Turn { .answer(#"{"kind":"touch","touches":[\#(touches)]}"#) }
    /// 同一件事换了样子。
    private static func changed(_ example: String, _ old: String, _ new: String, kind: String = "change") -> Replay.Turn {
        .answer(example.replacingOccurrences(of: old, with: new).replacingOccurrences(of: #"{"version":1"#, with: #"{"kind":"\#(kind)","version":1"#))
    }

    @Test("猜一个画完,猜的标出来,这时已经能办;说哪里不对就改,说对了就不再标,各算一步", arguments: Device.allCases)
    func correctsByTalking(device: Device) async throws {
        let (model, replay) = model([.answer(Self.hotel), Self.touch(#"{"id":"place","to":"苏州","words":"苏州"}"#), Self.touch(#"{"id":"nights","to":"这周六住一晚","words":"就周六一晚"}"#)], on: device)
        try await say("帮我订个酒店，我和我妈", model)
        let screen = try #require(model.current)
        #expect(screen.state.guesses == ["杭州", "这周六住一晚"])
        #expect(screen.buttonTitle == "订湖山小筑" && screen.canPressButton)
        // 手表和眼镜先让人看猜得对不对;点它就是要说话。
        let first = try #require(screen.state.glances.first)
        #expect(first.kind == .guess && model.act(on: first) != nil)

        try await say("不是杭州，是苏州", model)
        #expect(model.current === screen && model.words.isEmpty && !model.isComposing)
        #expect(screen.state.guesses == ["这周六住一晚"] && screen.state.text(ofUnderstanding: "place") == "苏州")
        try await say("对，就周六一晚", model)
        #expect(screen.state.guesses.isEmpty && screen.state.text(ofUnderstanding: "nights") == "这周六住一晚")
        // 每一句都连着前面说过的一起发。
        let last = try #require(await replay.requests.last?.messages.last?.text)
        #expect(last.contains("帮我订个酒店，我和我妈") && last.contains("- 不是杭州，是苏州") && last.contains("Now they say: 对，就周六一晚"))
        #expect(model.memory.things.count == 1 && model.memory.thing(screen.id)?.state(now: .now).guesses.isEmpty == true)

        model.back()
        #expect(screen.state.guesses == ["这周六住一晚"] && screen.state.later == ["不是杭州，是苏州"])
        model.back()
        #expect(screen.state.guesses.count == 2 && screen.state.later.isEmpty)
        model.back()
        #expect(model.current == nil)
    }

    @Test("让它替我点:选上,打开确认界面;付不付还要用户答应一声", arguments: Device.allCases)
    func picksByTalking(device: Device) async throws {
        let (model, _) = model([.answer(Self.pottery), Self.touch(#"{"id":"classes","to":"b"},{"id":"pay"}"#)], on: device)
        try await say("周末想学做陶，两个人", model)
        try await say("就拉坯那个，订吧", model)
        #expect(model.current?.state.selections["classes"] == ["b"])
        #expect(model.confirmation != nil && model.current?.state.completed == nil && !model.hasPassed)
        #expect(model.spot?.item == "classes/b")
        // 猜的在确认界面上再写一遍。
        #expect(model.confirmation?.guesses == ["周六", "没学过"])
        model.hear("好，付款")
        for _ in 0..<200 where !model.hasPassed { try await Task.sleep(for: .milliseconds(5)) }
        #expect(model.hasPassed)
        model.finishConfirmation()
        model.back()
        #expect(model.current?.state.completed == .payment && model.current?.state.guesses == [])
    }

    @Test("明说了要办的提醒:画好就办好了;说回到刚才,是还没办的样子,再退一步才没有", arguments: Device.allCases)
    func actsAtOnce(device: Device) async throws {
        let reminder = #"{"version":1,"id":"call","name":"提醒","locale":"zh-Hans","title":"八点给妈妈打电话","understanding":[{"id":"when","value":"今晚 8 点","words":"八点"}],"components":[{"id":"what","type":"schedule","region":"main","props":{"items":[{"time":"20:00","title":"给妈妈打电话","isNew":true}]}},{"id":"set","type":"button","props":{"label":"提醒我","style":"primary","action":{"type":"confirm","purpose":"do","target":"what","now":true}}}]}"#
        let (model, _) = model([.answer(reminder), .answer(reminder.replacingOccurrences(of: #","now":true"#, with: "")), Self.touch(#"{"id":"set"}"#)], on: device)
        try await say("八点提醒我给妈妈打电话", model)
        let screen = try #require(model.current)
        #expect(screen.state.completed == .act && model.confirmation == nil && screen.buttonTitle == "办好了")
        #expect(model.memory.thing(screen.id)?.confirmed != nil)
        model.back()
        #expect(model.current === screen && screen.state.completed == nil && model.memory.thing(screen.id)?.confirmed == nil)
        // 没有明说的,等他按一下或者说一声;也不用再确认。
        model.putAway()
        try await say("晚上要不要给妈妈打电话，八点", model)
        #expect(model.current?.state.completed == nil)
        try await say("好，设上", model)
        #expect(model.current?.state.completed == .act && model.confirmation == nil)
    }

    @Test("说不在那几句里的话,模型听出来是退一步:退掉的是上一步,不是这一句;忘掉要再按一下")
    func orders() async throws {
        let (model, _) = model([.answer(Self.pottery), Self.touch(#"{"id":"/screen","to":"back"}"#), Self.touch(#"{"id":"/screen","to":"forget"}"#)])
        try await say("周末想学做陶，两个人", model)
        let screen = try #require(model.current)
        screen.update { $0.select("b", in: "classes") }
        try await say("还是前面那个好", model)
        #expect(model.current === screen && screen.state.selections["classes"] == ["a"] && screen.state.later == [])
        try await say("这个别记着", model)
        #expect(model.words == "忘掉这个" && model.memory.things.count == 1)
        model.ask()
        #expect(model.current == nil && model.memory.isEmpty)
    }

    @Test("换一个样子:还是同一件事,往回是换以前的;记忆跟着变")
    func changes() async throws {
        let (model, replay) = model([.answer(Self.pottery), Self.changed(Self.pottery, "周末做陶", "在家做陶")])
        try await say("周末想学做陶，两个人", model)
        let screen = try #require(model.current)
        screen.update { $0.select("b", in: "classes") }
        try await say("在家做行不行", model)
        #expect(model.current === screen && screen.state.blueprint.title == "在家做陶" && screen.state.later == ["在家做行不行"])
        #expect(model.memory.things.map(\.blueprint.title) == ["在家做陶"])
        #expect(await replay.requests.last?.messages.last?.text.contains("拉坯体验") == true)
        model.back()
        #expect(screen.state.blueprint.title == "周末做陶" && screen.state.selections["classes"] == ["b"])
        #expect(model.memory.things.map(\.blueprint.title) == ["周末做陶"])
    }

    @Test("说的是另一件事:另画一个,原来的不动,往回就是它")
    func startsAnother() async throws {
        let (model, _) = model([.answer(Self.pottery), Self.changed(Self.hotel, "", "", kind: "new")])
        try await say("周末想学做陶，两个人", model)
        let first = try #require(model.current), old = first.state
        try await say("帮我订个酒店", model)
        #expect(model.current !== first && model.current?.request?.words == "帮我订个酒店" && model.current?.state.later == [])
        #expect(first.state == old && first.phase == .ready)
        #expect(model.memory.things.count == 2)
        model.back()
        #expect(model.current === first)
    }

    @Test("对着办完的说:照着它另画一个,它自己不变")
    func leavesFinishedAlone() async throws {
        let (model, _) = model([Self.changed(Self.pottery, "周末做陶", "改签")])
        try model.show(fixture: "flights")
        let first = try #require(model.current)
        model.requestConfirmation()
        model.finishConfirmation()
        model.back()
        let old = first.state
        try await say("改到后天", model)
        #expect(model.current !== first && model.current?.state.blueprint.title == "改签")
        #expect(model.current?.state.later == ["改到后天"])
        #expect(first.state == old && first.phase == .ready)
    }

    @Test("没办成:界面不变,话还回来,说一声哪里不对;一改字就收走", arguments: [Device.phone, .watch])
    func fails(device: Device) async throws {
        let (model, replay) = model([.answer(Self.pottery), .failure(.offline)], on: device)
        try await say("周末想学做陶，两个人", model)
        let screen = try #require(model.current), old = screen.state
        try await say("便宜点的", model)
        #expect(model.current === screen && screen.phase == .ready && screen.state == old)
        #expect(model.words == "便宜点的" && model.talkProblem == .model(.offline))
        #expect(InputNote.current(model, screen.text)?.words == screen.text.explain(ScreenModel.Problem.model(.offline)))
        #expect(await replay.requests.count == 2)
        model.words = "便宜"
        #expect(model.talkProblem == nil)
    }

    @Test("正在办的时候:原来的样子还看得见,不能点;停下就不算,话还回来;说回到刚才也不算了")
    func stops() async throws {
        let (model, _) = model([.answer(Self.pottery), .silence])
        try await say("周末想学做陶，两个人", model)
        let screen = try #require(model.current), old = screen.state
        for isStop in [true, false] {
            model.words = "周日吧"
            model.ask()
            #expect(screen.phase == .changing && screen.saying == "周日吧" && screen.state == old)
            screen.update { $0.select("b", in: "classes") }
            #expect(screen.state == old)
            if isStop { model.stop() } else {
                model.words = "回到刚才"
                model.ask()
            }
            #expect(model.current === screen && screen.phase == .ready && screen.state == old)
            #expect(model.words == (isStop ? "周日吧" : ""))
        }
    }

    @Test("还没办好又说一句:两句一起办,只算一步")
    func joins() async throws {
        let (model, replay) = model([.answer(Self.pottery), Self.touch(#"{"id":"when","to":"sun"}"#)], pause: .milliseconds(10))
        try await say("周末想学做陶，两个人", model)
        model.words = "周日"
        model.ask()
        try await say("要便宜的", model)
        #expect(model.current?.state.understanding["when"]?.value == "sun")
        #expect(model.current?.state.later == ["周日，要便宜的"])
        #expect(await replay.requests.last?.messages.last?.text.contains("Now they say: 周日，要便宜的") == true)
        model.back()
        #expect(model.current?.state.later == [])
    }

    @Test("说完就去看别的:照样办好,不抢到眼前来;再打开是办好的样子")
    func finishesBehind() async throws {
        let (model, _) = model([.answer(Self.pottery), Self.changed(Self.pottery, "周末做陶", "在家做陶")], pause: .milliseconds(3))
        try await say("周末想学做陶，两个人", model)
        let screen = try #require(model.current)
        model.words = "在家做行不行"
        model.ask()
        model.putAway()
        for _ in 0..<400 where screen.isWorking { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.current == nil && screen.state.blueprint.title == "在家做陶")
        model.back()
        #expect(model.current === screen && screen.state.blueprint.title == "在家做陶")
    }

    // MARK: 接得上前面的

    /// 画面上写着这周五去纽约。
    private static let boss = #"{"version":1,"id":"boss","name":"老板的消息","locale":"zh-Hans","title":"老板的消息","understanding":[{"id":"from","label":"来自","value":"老板","words":"老板"}],"components":[{"id":"messages","type":"list","region":"main","props":{"selection":"none","items":[{"id":"1","title":"这周五去纽约见客户"}]}}]}"#

    @Test("前面看过的、说过的,办下一件事时都知道:不用再说一遍,也不算猜;收起来以后再说也一样", arguments: [Device.phone, .watch], [false, true])
    func goesOn(device: Device, isPutAway: Bool) async throws {
        let trip = Self.hotel.replacingOccurrences(of: #""label":"城市","value":"杭州""#, with: #""label":"城市","value":"纽约","words":"去纽约""#)
        let (model, replay) = model([.answer(Self.boss), Self.changed(Self.boss, #""title":"老板的消息""#, #""title":"已经回了""#), Self.changed(trip, #""value":"这周六住一晚""#, #""value":"周五住一晚","words":"这周五""#, kind: "new")], on: device)
        try await say("看看老板说了什么", model)
        try await say("回他 copy", model)
        let first = try #require(model.current)
        if isPutAway { model.putAway() }
        try await say("帮我订个酒店", model)
        let next = try #require(model.current)
        #expect(next !== first && model.memory.things.count == 2)
        let sent = try #require(await replay.requests.last?.messages.last?.text)
        #expect(sent.contains("这周五去纽约见客户") && sent.contains("回他 copy"))
        // 眼前的界面整个发了,就不再说一遍。
        #expect(sent.contains("BEFORE") == isPutAway && sent.contains("The screen in front of them:") != isPutAway)
        #expect(next.state.guesses == ["2 个人"])
    }

    @Test("点一下的时候也能记一笔,后面的要求就带着;全忘掉以后,再动这个界面也不会记回来")
    func learnsWhileTouching() async throws {
        let touch = #"{"kind":"touch","touches":[{"id":"when","to":"sun"}],"notes":[{"file":"MEMORY","line":"周末只有周日有空","words":"我周末只有周日有空"},{"file":"MEMORY","line":"爱喝茶","words":"我爱喝茶"}]}"#
        let (model, replay) = model([.answer(#"\#(Self.pottery.dropLast()),"notes":[{"file":"MEMORY","line":"喜欢动手做东西"}]}"#), .answer(touch), .answer(Self.hotel)])
        try await say("周末想学做陶，两个人", model)
        try await say("周日吧，我周末只有周日有空", model)
        let screen = try #require(model.current)
        // 没有说过的,写成"好像"。
        #expect(model.memory.workspace.lines(.memory).map(\.text) == ["好像喜欢动手做东西", "周末只有周日有空", "好像爱喝茶"])
        model.putAway()
        try await say("帮我订个酒店", model)
        #expect(await replay.requests.last?.messages.last?.text.contains("MEMORY\n- 好像喜欢动手做东西\n- 周末只有周日有空\n- 好像爱喝茶\n") == true)
        model.forgetEverything()
        screen.update { $0.select("b", in: "classes") }
        #expect(model.memory.things.count == 1 && model.memory.workspace == Workspace())
    }

    private static let plan = #""goal":{"name":"去纽约出差","about":"去纽约见客户","steps":[{"title":"回老板","state":"done"},{"title":"订酒店","state":"current"},{"title":"约车","state":"todo"}]}"#

    @Test("一件大事:主屏幕上摆着,点开看得到办到哪里;点一步,画过的打开,没办的马上办", arguments: Device.allCases)
    func goals(device: Device) async throws {
        let (model, replay) = model([.answer(String(Self.hotel.dropLast()) + ",\(Self.plan)}"), .answer(Self.pottery)], on: device)
        try await say("去纽约见客户，帮我订酒店，已经回过老板了", model)
        let hotel = try #require(model.current)
        model.putAway()
        let lead = try #require(model.home.lead)
        #expect(lead.title == "去纽约出差" && lead.detail == "还差订酒店、约车")
        model.open(lead)
        let goal = try #require(model.current)
        #expect(goal.state.glances.filter { if case .step = $0.kind { true } else { false } }.map(\.title) == ["订酒店", "约车", "回老板"])
        // 该办的那一步在最前面,五种设备上都一样;手表和眼镜上一次只看得到一条,就停在它那里。
        #expect(model.spot == AppModel.Spot(screen: goal.id, item: "steps/1"))
        #expect(!act(model, "回老板", .done))
        #expect(act(model, "订酒店", .current))
        #expect(model.current === hotel)
        #expect(await replay.requests.count == 1)
        // 退回去,还是现在的样子。
        model.back()
        #expect(model.current === goal)
        #expect(act(model, "约车", .todo))
        #expect(model.current !== goal || model.current?.isWorking == true)
        try await settle(model)
        #expect(await replay.requests.last?.messages.last?.text.contains("Now they say: 约车") == true)
        // 计划自己留着,新画的是另一个界面。
        #expect(model.current !== goal && model.current?.name == "陶艺课")
        #expect(!act(model, "约车", .todo))
    }

    /// 点一下计划里的一步。点不了的返回 false。
    private func act(_ model: AppModel, _ step: String, _ state: Goal.Step.State) -> Bool {
        guard let act = model.act(on: step, state) else { return false }
        act()
        return true
    }

    @Test("说的是整件大事:模型只写计划,界面照着文件画;眼前就是它时,跟着变", arguments: [Device.phone, .glasses])
    func wholeGoal(device: Device) async throws {
        func answer(_ kind: String, _ goal: String) -> Replay.Turn { .answer(#"{\#(kind)"version":1,"id":"g","name":"出差","locale":"zh-Hans","title":"出差","understanding":[],"components":[],\#(goal)}"#) }
        let dropped = Self.plan.replacingOccurrences(of: #",{"title":"约车","state":"todo"}"#, with: "")
        let (model, replay) = model([answer("", Self.plan), answer(#""kind":"change","#, dropped), answer(#""kind":"new","#, Self.plan)], on: device)
        try await say("去纽约见客户，老板那边回过了，还要订酒店和约车", model)
        #expect(model.current?.id == "goal/去纽约出差" && model.memory.things.isEmpty)
        #expect(model.home.lead?.detail == "还差订酒店、约车")
        try await say("不用约车了，客户来接", model)
        #expect(model.current?.id == "goal/去纽约出差")
        #expect(model.current?.state.glances.contains { $0.title == "约车" } == false)
        #expect(model.home.lead?.detail == "还差订酒店")
        // 看着别的界面时问起:原来的不动,打开计划。
        try model.show(fixture: "menu")
        try await say("出差还差什么", model)
        #expect(model.current?.id == "goal/去纽约出差" && model.home.lead?.detail == "还差订酒店、约车")
        #expect(await replay.requests.count == 3)
        model.back()
        #expect(model.current?.id == "menu" && model.current?.phase == .ready)
        // 忘掉它。
        model.show("goal/去纽约出差")
        model.forgetThis()
        #expect(model.memory.workspace == Workspace() && model.current == nil)
    }
}
