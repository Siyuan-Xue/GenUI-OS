import Foundation
import GenUICore
import Testing
@testable import GenUIAgent

private let chinese = ScreenRequest(words: "周末想学做陶,两个人")
private let english = ScreenRequest(words: "10 minute stretch before bed")
private let good = Prompt.example("pottery")

/// 记下每一次画了什么。
private actor Canvas {
    private(set) var sketches: [Sketch?] = []
    var drawings: [Blueprint?] { sketches.map { $0?.blueprint } }
    func draw(_ sketch: Sketch?) { sketches.append(sketch) }
}

private func run(_ turns: [Replay.Turn], _ request: ScreenRequest = chinese) async -> (Outcome, Replay, Canvas) {
    let replay = Replay(turns), canvas = Canvas()
    let outcome = await ScreenGenerator(provider: replay).generate(request) { await canvas.draw($0) }
    return (outcome, replay, canvas)
}

@Suite("提示词")
struct PromptTests {
    @Test("例子自己就通过检查,而且不长", arguments: ["hotel", "pottery", "lightning", "birthday", "stretch"])
    func examples(name: String) throws {
        let text = Prompt.example(name)
        let blueprint = try Blueprint.decode(Data(text.utf8), hasPhoto: false)
        #expect(blueprint.locale == (["stretch", "lightning"].contains(name) ? "en" : "zh-Hans"))
        #expect(!blueprint.top(in: .main).isEmpty)
        // 按文档的换算:一个汉字约 0.6 个 token,其余一个字符约 0.3 个。
        let tokens = text.unicodeScalars.reduce(0.0) { $0 + ($1.isASCII ? 0.3 : 0.6) }
        #expect(tokens < 900, "\(name) 约 \(Int(tokens)) 个 token")
    }

    @Test("带着格式说明、例子和 json 这个词;没有拍来照片时不提它")
    func system() {
        let text = Prompt.system(hasPhoto: false)
        #expect(text.contains(BlueprintGuide.text(hasPhoto: false)))
        #expect(text.contains("json"))
        // 没有拍来照片时,不说怎么看它,也没有"photo"这张图可用。
        #expect(!text.contains(#""photo""#) && !text.contains("You see what they see"))
        #expect(Prompt.system(hasPhoto: true).contains(#""photo""#))
    }

    @Test("按哪种语言多来定", arguments: [
        ("今晚吃什么", true), ("Find me a quiet cafe", false), ("帮我 plan 一个 weekend trip", true),
        ("Book 小笼包 dinner for two people", false), ("2026", true),
    ])
    func language(words: String, isChinese: Bool) { #expect(ScreenRequest(words: words).isChinese == isChinese) }

    @Test("发出去的只有要求、时间和照片")
    func nothingPersonal() {
        // 例子是写死的,里面的英里(miles)可能正好和这台 Mac 上的用户名一样,不算。
        let examples = ["hotel", "pottery", "lightning", "birthday", "stretch"].map(Prompt.example)
        let text = examples.reduce(Prompt.messages(for: chinese, now: Date(timeIntervalSince1970: 1_800_000_000)).map(\.text).joined()) { $0.replacing($1, with: "") }
        for word in [NSUserName(), NSFullUserName(), Host.current().localizedName ?? "–", TimeZone.current.identifier, "GenUI", "/Users"] where word.count > 1 {
            #expect(!text.localizedCaseInsensitiveContains(word), "提示词里有“\(word)”")
        }
    }

    @Test("工作区放在要求前面,一份一份分开;空的那几份不写")
    func briefing() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var briefing = Briefing()
        var workspace = Workspace()
        workspace[.memory] += "- 不太能吃辣\n- 好像常和小周一起出门\n"
        briefing.memory = workspace.lines(.memory)
        briefing.before = ["2026-11-15 “后天下午飞上海”"]
        let text = try #require(Prompt.messages(for: chinese, briefing: briefing, now: now).last?.text)
        #expect(text.contains("MEMORY\n- 不太能吃辣\n- 好像常和小周一起出门\nBEFORE\n- 2026-11-15 “后天下午飞上海”\nRequest: "))
        #expect(!text.contains("GOALS"))
        #expect(!(Prompt.messages(for: chinese, now: now).last?.text.contains("Your workspace") ?? true))
        // 固定的那一段里没有,免得每次都不一样。
        #expect(Prompt.messages(for: chinese, briefing: briefing, now: now)[0].text == Prompt.messages(for: chinese, now: now)[0].text)
        // 在哪座城市也跟着要求走。
        #expect(!text.contains("They are in"))
        briefing.city = "旧金山"
        #expect(Prompt.messages(for: chinese, briefing: briefing, now: now).last?.text.contains("They are in 旧金山 now.") == true)
    }

    @Test("太长的要求截短")
    func longRequest() { #expect(ScreenRequest(words: String(repeating: "长", count: 900)).words.count == ScreenRequest.longest) }
}

@Suite("生成一个界面")
struct GeneratorTests {
    @Test("一次写对:边写边画")
    func success() async throws {
        let (outcome, replay, canvas) = await run([.answer(good)])
        let expected = Heard(said: [chinese.words]).mark(try Blueprint.decode(Data(good.utf8), hasPhoto: false))
        #expect(outcome.blueprint == expected)
        let drawings = await canvas.drawings
        #expect(drawings.count > 5)
        #expect(drawings.allSatisfy { $0 != nil })
        // 接下来的事不画出来,写完才读。
        var whole = expected
        (whole.next, whole.notes) = ([], [])
        #expect(drawings.last == whole)
        #expect(outcome.blueprint?.next.map(\.label) == ["附近晚饭"])
        #expect(await replay.requests.count == 1)
    }

    @Test("回答不能用:说明原因再请一次,第二次对了就画", arguments: [
        ("   \n ", "空白"),
        ("", "空白"),
        ("好的,这是你要的界面", "JSON"),
        (String(good.dropLast(40)), "JSON"),
        (good.replacing(#""type":"notice""#, with: #""type":"hologram""#), "hologram"),
        (good.replacing(#""target":"classes""#, with: #""target":"nothing""#), "nothing"),
        (good.replacing(#""locale":"zh-Hans""#, with: #""locale":"en""#), "locale"),
    ])
    func retry(bad: String, reason: String) async throws {
        let (outcome, replay, canvas) = await run([.answer(bad), .answer(good)])
        #expect(outcome.blueprint != nil)
        // 画了一半的要先收起来。
        #expect(await canvas.drawings.contains { $0 == nil })
        let second = await replay.requests[1].messages.map(\.text).joined()
        #expect(second.contains(reason))
    }

    @Test("记下的话和接下来的事写坏了,只丢掉坏的,界面照样能用,不重新请", arguments: [
        (#","notes":"不是一串"}"#, [String](), 1),
        (#","notes":[{"file":"MEMORY","line":"不太能吃辣"},3,{"file":"没有这一份","line":"一"}]}"#, ["不太能吃辣"], 1),
        (#","notes":[{"file":"MEMORY","line":"一"},{"file":"MEMORY","line":"二"},{"file":"SOUL","line":"三"},{"file":"MEMORY","line":"四"}]}"#, ["一", "二"], 1),
    ])
    func forgiving(tail: String, lines: [String], next: Int) async {
        let (outcome, replay, _) = await run([.answer(String(good.dropLast()) + tail)])
        #expect(outcome.blueprint?.notes.map(\.line) == lines as [String?])
        #expect(outcome.blueprint?.next.count == next)
        #expect(await replay.requests.count == 1)
    }

    @Test("不合格的部分从来没有画出来过")
    func neverDrawsRejected() async {
        let bad = good.replacing(#""type":"notice""#, with: #""type":"hologram""#)
        let (outcome, replay, canvas) = await run([.answer(bad)])
        guard case .unusable(let reason) = outcome else { Issue.record("应该是不能用"); return }
        #expect(reason.contains("hologram"))
        #expect(await replay.requests.count == 2)
        let drawings = await canvas.drawings
        #expect(drawings.last == .some(nil))
        #expect(drawings.allSatisfy { $0?.component("tip") == nil })
    }

    @Test("写到上限被截断,也算不能用")
    func cut() async {
        let (outcome, replay, _) = await run([.answer(String(good.dropLast(300)), cut: true), .answer(good)])
        #expect(outcome.blueprint != nil)
        #expect(await replay.requests[1].messages.map(\.text).joined().contains("太长"))
    }

    @Test("网络、密钥、余额的问题不重试,如实说出来", arguments: [
        ModelError.offline, .timeout, .wrongKey, .noCredit, .busy, .tooManyRequests, .refused, .interrupted, .noKey, .keyLocked,
    ])
    func failures(error: ModelError) async {
        let (outcome, replay, canvas) = await run([.failure(error)])
        guard case .failed(error) = outcome else { Issue.record("应该是 \(error),实际是 \(outcome)"); return }
        #expect(await replay.requests.count == 1)
        #expect(await canvas.drawings.last == .some(nil))
    }

    @Test("说到一半断了:已经画的收起来")
    func interrupted() async {
        let (outcome, _, canvas) = await run([.failure(.interrupted, after: String(good.prefix(900)))])
        guard case .failed(.interrupted) = outcome else { Issue.record("应该是中断"); return }
        #expect(await canvas.drawings.count > 1)
        #expect(await canvas.drawings.last == .some(nil))
    }

    @Test("用户点了停止")
    func cancel() async {
        let task = Task { await run([.silence]).0 }
        try? await Task.sleep(for: .milliseconds(50))
        task.cancel()
        guard case .cancelled = await task.value else { Issue.record("应该是取消"); return }
    }

    @Test("照片:只有附了照片时才能放照片")
    func photo() async {
        let withPhoto = Prompt.example("stretch").replacing(#"{"id":"care""#, with: #"{"id":"p","type":"image","region":"side","props":{"asset":"photo","alt":"Photo"}},{"id":"care""#)
        let yes = await run([.answer(withPhoto)], ScreenRequest(words: english.words, photos: [Data([0xFF, 0xD8])])).0
        #expect(yes.blueprint != nil)
        let no = await run([.answer(withPhoto)], english).0
        #expect(no.blueprint == nil)
    }
}

@Suite("先猜,再听用户说")
struct GuessingTests {
    private let hotel = Prompt.example("hotel")
    private let words = "帮我和我妈订酒店"
    private func front(_ answer: String = good, _ words: String = chinese.words) throws -> ScreenState {
        ScreenState(Heard(said: [words]).mark(try Blueprint.decode(Data(answer.utf8), hasPhoto: false)))
    }

    @Test("例子里写的原话都是那句话里的;猜的没有写原话", arguments: [("hotel", "帮我和我妈订酒店", 2), ("pottery", "周末想学做陶，两个人", 2), ("stretch", "10 minute stretch before bed", 0), ("lightning", "how far away was that lightning", 0), ("birthday", "小周约我周六去她的生日，帮我答应", 0)])
    func examples(name: String, words: String, guesses: Int) throws {
        let blueprint = try Blueprint.decode(Data(Prompt.example(name).utf8), hasPhoto: false), heard = Heard(said: [words])
        for item in blueprint.understanding { if let quote = item.words { #expect(heard.source(of: quote) == .said, "\(quote)") } }
        let marked = heard.mark(blueprint)
        #expect(ScreenState(marked).guesses.count == guesses)
        #expect(Prompt.system(hasPhoto: false).contains("# Example: \(words)\n"))
    }

    @Test("缺东西也直接画完,猜的标出来,不问")
    func guesses() async {
        let (outcome, replay, canvas) = await run([.answer(hotel)], ScreenRequest(words: words))
        #expect(outcome.blueprint.map { ScreenState($0).guesses } == ["杭州", "这周六住一晚"])
        #expect(outcome.blueprint.flatMap { ScreenState($0).confirmation }?.guesses == ["杭州", "这周六住一晚"])
        #expect(await canvas.drawings.last??.understanding.count == 3)
        #expect(await replay.requests.count == 1)
        // 收款的就是这家酒店:名字只写一遍,不再当作买的东西又写一行。
        let confirmation = outcome.blueprint.map { ScreenState($0) }?.confirmation
        #expect(confirmation?.parties == ["湖山小筑"] && confirmation?.items == [])
    }

    @Test("空着一条不猜:说明原因,再请一次")
    func blank() async {
        let bad = hotel.replacing(#""label":"城市","value":"杭州""#, with: #""label":"城市""#)
        let (outcome, replay, _) = await run([.answer(bad), .answer(hotel)], ScreenRequest(words: words))
        #expect(outcome.blueprint != nil)
        #expect(await replay.requests[1].messages.map(\.text).joined().contains("value"))
    }

    @Test("提示词:不编“示例数据”,不留空,只在用户问起时说这是演示")
    func rules() {
        let system = Prompt.system(hasPhoto: false)
        for gone in ["data at sample", "data known", "stays off the screen", "open fact", "\"data\""] { #expect(!system.contains(gone), "\(gone)") }
        #expect(system.contains("this is a demo, and nothing is really paid, booked or sent"))
    }

    @Test("没有人说过却写成说过的:不重来,标成猜的,画到一半时就标上")
    func inventedFact() async {
        let (outcome, replay, canvas) = await run([.answer(good)], ScreenRequest(words: "周末想学做陶"))
        #expect(outcome.blueprint?.understanding.first { $0.id == "people" }?.uncertain == true)
        #expect(await canvas.drawings.first??.understanding.first { $0.id == "people" }?.uncertain == true)
        #expect(await replay.requests.count == 1)
    }

    @Test("记忆里的一句也算数")
    func remembered() async {
        func remembering(_ line: String) -> Briefing {
            var memory = Memory()
            memory.workspace[.memory] += "- \(line)\n"
            return memory.briefing()
        }
        var briefing = remembering("常常两个人一起出门")
        let known = await ScreenGenerator(provider: Replay([.answer(good)])).generate(ScreenRequest(words: "周末想学做陶"), briefing: briefing) { _ in }
        #expect(known.blueprint?.understanding.first { $0.id == "people" }?.uncertain == nil)
        // 写着"好像"的,还是标成猜的。
        briefing = remembering("好像常常两个人一起出门")
        let guessed = await ScreenGenerator(provider: Replay([.answer(good)])).generate(ScreenRequest(words: "周末想学做陶"), briefing: briefing) { _ in }
        #expect(guessed.blueprint?.understanding.first { $0.id == "people" }?.uncertain == true)
        #expect(guessed.blueprint?.understanding.first { $0.id == "people" }?.words == "两个人")
        // 刚才那件事里说过的,接着说时不用再说一遍。
        briefing = Briefing()
        briefing.before = ["2026-11-15 9:41 “周末和小周两个人出去玩” → 周末去哪"]
        let continued = await ScreenGenerator(provider: Replay([.answer(good)])).generate(ScreenRequest(words: "学做陶"), briefing: briefing) { _ in }
        #expect(continued.blueprint?.understanding.first { $0.id == "people" }?.uncertain == nil)
    }

    @Test("对着界面说一句:眼前的样子、以前说过的、正看着哪一条都一起发")
    func followUp() async throws {
        var state = try front()
        state.select("b", in: "classes")
        state.toggleSortByPrice("classes")
        state.later = ["要便宜的"]
        let request = chinese.saying(ScreenRequest(words: "就这个吧"), to: state, looking: "classes/b")
        #expect(request.later == ["要便宜的", "就这个吧"])
        let text = try #require(Prompt.messages(for: request, now: .now).last?.text)
        #expect(text.contains("Request: 周末想学做陶,两个人\nThen they said, oldest first:\n- 要便宜的\n"))
        #expect(text.contains(#""selected":["b"]"#))
        #expect(text.contains("classes now shows, in this order: a, b"))
        #expect(text.contains("They are looking at: classes/b"))
        #expect(text.hasSuffix("Now they say: 就这个吧"))
        #expect(!Prompt.messages(for: chinese, now: .now).map(\.text).joined().contains("The screen in front of them:"))
        // 固定的那一段不变,才能重复利用。
        #expect(Prompt.messages(for: request, now: .now)[0].text == Prompt.messages(for: chinese, now: .now)[0].text)
    }

    @Test("在界面上点几下就行的,不重画;没有人说过的填上去也是猜的")
    func touches() async throws {
        let request = chinese.saying(ScreenRequest(words: "周日的，带上小周"), to: try front())
        let (outcome, _, canvas) = await run([.answer(#"{"kind":"touch","touches":[{"id":"when","to":"sun"},{"id":"people","to":"3 个人","words":"带上小周"},{"id":"level","to":"学过一次","words":"上次学过"}]}"#)], request)
        guard case .touches(let touches, _) = outcome else { Issue.record("应该是点几下:\(outcome)"); return }
        #expect(touches.map(\.words) == ["sun", "带上小周", nil] || touches.map(\.words) == [nil, "带上小周", nil])
        #expect(await canvas.sketches.isEmpty)
        var state = try front()
        _ = try state.apply(touches)
        #expect(state.isGuess("level"))
        #expect(!state.isGuess("people"))
    }

    @Test("点不了的说明原因再请一次;眼前没有界面、已经办完的,不能只点几下", arguments: [0, 1, 2])
    func badTouches(_ kind: Int) async throws {
        var state = try front()
        if kind == 1 { state.complete(try #require(state.confirmation)) }
        let request = kind == 0 ? chinese : chinese.saying(ScreenRequest(words: "周日吧"), to: state)
        let (outcome, replay, _) = await run([.answer(#"{"kind":"touch","touches":[{"id":"when","to":"\#(kind == 2 ? "mon" : "sun")"}]}"#), .answer(good)], request)
        #expect(outcome.blueprint != nil)
        #expect(await replay.requests[1].messages.map(\.text).joined().contains(kind == 2 ? "没有“mon”这个选项" : "眼前没有可以操作的界面"))
    }

    @Test("说的是整个界面:退一步、收起来、忘掉;办完的也可以")
    func wholeScreen() async throws {
        var done = try front()
        done.complete(try #require(done.confirmation))
        for state in [try front(), done] {
            let (outcome, _, _) = await run([.answer(#"{"kind":"touch","touches":[{"id":"/screen","to":"back"}]}"#)], chinese.saying(ScreenRequest(words: "还是前面那个好"), to: state))
            guard case .touches(let touches, _) = outcome else { Issue.record("应该是退一步:\(outcome)"); return }
            #expect(touches.map(\.order) == [.back])
        }
        #expect(throws: BlueprintError.self) { var state = try front(); _ = try state.apply([Touch(Touch.screen, to: "home")]) }
    }

    @Test("说的是另一件事:画的时候就知道是新界面;语言可以跟着刚说的话")
    func somethingNew() async throws {
        let stretch = Prompt.example("stretch").replacing(#"{"version""#, with: #"{"kind":"new","version""#)
        let (outcome, _, canvas) = await run([.answer(stretch)], chinese.saying(ScreenRequest(words: english.words), to: try front()))
        guard case .screen(_, true) = outcome else { Issue.record("应该是新界面:\(outcome)"); return }
        #expect(await canvas.sketches.allSatisfy { $0?.isNew == true })
        // 眼前没有界面时,写了也不算。
        guard case .screen(_, false) = await run([.answer(stretch)], english).0 else { Issue.record("没有旧的,就没有另一件"); return }
    }

    @Test("接着眼前的界面办下一件事:从那里抄来的不算猜;同一件事重画时,编出来的内容还是不算说过")
    func followsOn() async throws {
        let request = chinese.saying(ScreenRequest(words: "帮我叫辆车过去"), to: try front())
        func answer(_ kind: String) -> Replay.Turn {
            .answer(good.replacing(#"{"version""#, with: #"{"kind":"\#(kind)","version""#).replacing(#""value":"没学过""#, with: #""value":"到泥月工坊","words":"泥月工坊""#))
        }
        for (kind, isGuess) in [("new", nil), ("change", true)] as [(String, Bool?)] {
            let blueprint = try #require(await run([answer(kind)], request).0.blueprint)
            #expect(blueprint.understanding.first { $0.id == "level" }?.uncertain == isGuess)
        }
    }

    @Test("还没办好又说了一句:连成一句;说的是另一件事,只看那一句")
    func joins() throws {
        let request = ScreenRequest(words: "book me a flight").adding(ScreenRequest(words: "to Tokyo"))
        #expect(request.words == "book me a flight to Tokyo")
        #expect(ScreenRequest(words: "订机票").adding(ScreenRequest(words: "去东京")).words == "订机票，去东京")
        let photo = Data([1]), next = chinese.saying(ScreenRequest(words: "这个多少钱", photos: [photo]), to: try front())
        #expect(next.fresh == ScreenRequest(words: "这个多少钱", photos: [photo]))
        #expect(next.photos == [photo])
        #expect(chinese.saying(ScreenRequest(words: "周日吧"), to: try front()).fresh.photos.isEmpty)
    }

    @Test("只有照片:照片就是要求,看到的算说过的")
    func photoOnly() async throws {
        let photo = ScreenRequest(words: "", photos: [Data([0xFF, 0xD8])], speaksChinese: false)
        let messages = Prompt.messages(for: photo, now: .now)
        #expect(messages[0].text.contains("A photo is a request of its own"))
        #expect(messages[1].text.contains("Screen language: English"))
        #expect(messages[1].text.contains("Request: (no words, only the photo)"))
        let seen = Prompt.example("stretch").replacing(#""words":"10 minute""#, with: #""words":"photo""#)
        let (outcome, _, _) = await run([.answer(seen)], photo)
        #expect(outcome.blueprint?.understanding.map(\.uncertain) == [nil, true])
    }
}

@Suite("开场的几句")
struct StarterTests {
    @Test("不用密钥:每一句都有写好的回答,一次就通过检查;猜的只有从哪里出发", arguments: Starter.english + Starter.chinese)
    func answers(starter: Starter) async throws {
        let request = ScreenRequest(words: starter.ask), provider = try #require(Starter.provider(for: request)), canvas = Canvas()
        let outcome = await ScreenGenerator(provider: provider).generate(request) { await canvas.draw($0) }
        let blueprint = try #require(outcome.blueprint, "\(outcome)")
        #expect(await canvas.drawings.allSatisfy { $0 != nil })
        #expect(ScreenState(blueprint).guesses.count == (starter.file.hasPrefix("flight") ? 1 : 0))
        #expect((ScreenState(blueprint).confirmation != nil) == starter.file.hasPrefix("flight"))
    }

    @Test("只认这几句:大小写和标点不管,对着别的界面说也行;说的是别的、带着照片,就要请真的模型")
    func matches() throws {
        #expect(Starter.provider(for: ScreenRequest(words: "where am i")) != nil)
        #expect(Starter.provider(for: ScreenRequest(words: "Where am I going?")) == nil)
        #expect(Starter.provider(for: ScreenRequest(words: "Where am I?", photos: [Data([1])])) == nil)
        let front = ScreenState(try Blueprint.decode(Data(good.utf8)))
        #expect(Starter.provider(for: chinese.saying(ScreenRequest(words: "我在哪儿"), to: front)) != nil)
        #expect(Starter.provider(for: chinese.saying(ScreenRequest(words: "周日吧"), to: front)) == nil)
    }
}
