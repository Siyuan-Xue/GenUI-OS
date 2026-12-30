import Fixtures
import Foundation
import GenUIAgent
import GenUICore
import Testing
@testable import GenUI

/// 一步一步地排、退、忘。不含界面。
@Suite("时间线")
struct TimelineTests {
    private func look(_ people: Int) -> ScreenState {
        var state = ScreenState(.blank)
        state.steppers["people"] = people
        return state
    }

    private func screens(_ line: Timeline) -> [String?] { line.steps.map(\.screen) }

    @Test("以前做过的事排在前面,从现在往回就走得到;到头了不动")
    func startsWithThings() {
        var line = Timeline(["a", "b"])
        #expect(screens(line) == ["a", "b", nil] && line.now.screen == nil && line.previous?.screen == "b")
        line.back()
        #expect(line.now.screen == "b")
        line.back()
        line.back()
        #expect(line.now.screen == "a" && line.previous == nil)
        #expect(Timeline().previous == nil)
    }

    @Test("同一个加减一直按,只算一步;按回原来的样子,就当没有按过")
    func oneKnobIsOneStep() {
        var line = Timeline()
        line.add(.init(screen: "a", look: look(1)))
        for people in 2...5 { line.add(.init(screen: "a", look: look(people), knob: "people")) }
        #expect(line.steps.count == 3 && line.now.look == look(5))
        line.add(.init(screen: "a", look: look(1), knob: "people"))
        #expect(line.steps.count == 2 && line.now.look == look(1))
        // 挑两次是两步。
        line.add(.init(screen: "a", look: look(2)))
        line.add(.init(screen: "a", look: look(3)))
        #expect(line.steps.count == 4)
    }

    @Test("要的时候还没画好,画好了补上;人在看别的也一样")
    func fillsIn() {
        var line = Timeline()
        line.add(.init(screen: "a"))
        line.add(.init())
        line.fill("a", look(1))
        #expect(line.now.screen == nil)
        #expect(line.steps.map(\.look) == [nil, look(1), nil])
        // 说完一句就去看别的了:改好的样子记在它最后的那一步上。
        line.fill("a", look(2))
        #expect(line.steps.map(\.look) == [nil, look(2), nil])
    }

    @Test("忘掉一个:它的几步都没有了;挨着的两步一样就只留一步")
    func drops() {
        var line = Timeline(["old"])
        for people in 1...2 { line.add(.init(screen: "a", look: look(people))) }
        line.add(.init())
        line.drop(["a"])
        #expect(screens(line) == ["old", nil])
        line.drop(["old"])
        #expect(screens(line) == [nil] && line.previous == nil)
    }

    @Test("办好了:几步收成一步,只剩办好的样子")
    func settles() {
        var line = Timeline()
        for people in 1...3 { line.add(.init(screen: "a", look: look(people))) }
        line.settle("a", as: look(7))
        #expect(line.steps.map(\.look) == [nil, look(7)])
    }

    @Test("再长也有个头")
    func hasAnEnd() {
        var line = Timeline()
        for people in 0..<(Timeline.most + 50) { line.add(.init(screen: "a", look: look(people))) }
        #expect(line.steps.count == Timeline.most && line.now.look == look(Timeline.most + 49))
    }
}

/// 接到应用里:都用假的回答,时间固定。
@MainActor @Suite("往回、收起来")
final class StepTests {
    private let defaults = MemoryDefaults()
    private let replay = Replay([.answer(Prompt.example("pottery"))], pause: .milliseconds(5))
    private let folder = FileManager.default.temporaryDirectory.appending(path: "genui-steps-\(UUID().uuidString)")
    private var now = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 16, hour: 9, minute: 41)) ?? .now

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func model(on device: Device = .phone, store: MemoryStore? = nil) -> AppModel {
        let model = AppModel(keys: MemoryKeyStore("replay"), fake: replay, defaults: defaults, store: store ?? MemoryStore(file: folder.appending(path: "memory.json")), clock: { [unowned self] in now })
        model.display(on: device)
        return model
    }

    private func ask(_ words: String, _ model: AppModel) async throws {
        model.words = words
        model.ask()
        for _ in 0..<300 where model.current?.isWorking != false { try await Task.sleep(for: .milliseconds(10)) }
    }

    private func picked(_ model: AppModel) -> Set<String>? { model.current?.state.selections["flights"] }

    @Test("往回先退掉刚才改的,再退掉前一个,最后是什么也没要的时候;记忆跟着变", arguments: Device.allCases)
    func undoes(device: Device) throws {
        let model = model(on: device)
        try model.show(fixture: "flights")
        let screen = try #require(model.current), mode = try #require(screen.state.blueprint.understanding.first { $0.id == "mode" })
        screen.update(at: "flights/YF3345") { $0.select("YF3345", in: "flights") }
        screen.correct(mode, to: "train")
        #expect(model.memory.thing("flights")?.choices == screen.state.saved)

        model.back()
        #expect(model.current === screen && picked(model) == ["YF3345"])
        #expect(screen.state.understanding["mode"]?.value == "flight")
        #expect(model.memory.thing("flights")?.choices == screen.state.saved)
        model.back()
        #expect(picked(model) == ["YC1221"])
        // 变回去的是哪一条,就看哪一条。
        #expect(model.spot == AppModel.Spot(screen: "flights", item: "flights/YF3345"))
        #expect(model.memory.thing("flights")?.choices == screen.state.saved)
        model.back()
        #expect(model.current == nil && !model.canGoBack)
    }

    @Test("一句话改了几处:一次 update 是一步")
    func oneUpdateIsOneStep() throws {
        let model = model()
        try model.show(fixture: "menu")
        let screen = try #require(model.current), old = screen.state
        screen.update {
            $0.select("beef", in: "dishes")
            $0.toggles["mild"] = true
        }
        model.back()
        #expect(screen.state == old)
    }

    @Test("重画过的界面,往回是重画以前的那一份")
    func redrawn() throws {
        let model = model()
        try model.show(fixture: "flights")
        let screen = try #require(model.current), old = screen.state
        screen.state = ScreenState(try Fixture.load("repair"))
        screen.redrawn(from: old)
        model.back()
        #expect(screen.state == old)
    }

    @Test("付完款自己收起来;往回看得到,但是退不回没付的时候,点别的也不变", arguments: Device.allCases)
    func closesWhenPaid(device: Device) throws {
        let model = model(on: device)
        try model.show(fixture: "flights")
        let screen = try #require(model.current)
        screen.update { $0.select("YF3345", in: "flights") }
        model.requestConfirmation()
        // 确认开着时哪里也不去。
        model.back()
        model.putAway()
        #expect(model.current === screen && !model.canGoBack)
        model.finishConfirmation()
        #expect(model.current == nil)
        #expect(model.home.lead?.reason == .ahead)

        model.back()
        #expect(model.current === screen && screen.state.completed == .payment && picked(model) == ["YF3345"])
        screen.update { $0.select("G7", in: "flights") }
        #expect(screen.state.completed == .payment && picked(model) == ["YF3345"])
        model.back()
        #expect(model.current == nil && !model.canGoBack)
    }

    @Test("以前做的事也在往回的路上,下次打开应用还在,不重新画")
    func reachesEarlierThings() async throws {
        let first = model()
        try await ask("周末想学做陶，两个人", first)
        let id = try #require(first.current?.id)
        first.current?.update { $0.select("b", in: "classes") }

        let second = model()
        #expect(second.current == nil && second.canGoBack)
        second.back()
        #expect(second.current?.id == id && second.current?.state.selectedItems("classes").map(\.id) == ["b"])
        #expect(await replay.requests.count == 1)

        // 从新到旧,看一看不算又做了一次。
        let busy = model(store: .week(now)), week = busy.memory
        for thing in week.things {
            busy.back()
            #expect(busy.current?.id == thing.id)
        }
        #expect(!busy.canGoBack && busy.memory == week)
    }

    @Test("正在画的时候收起来:接着画,往回就看得到;停下来,回到提要求以前看的")
    func whileDrawing() async throws {
        let model = model()
        model.words = "周末想学做陶，两个人"
        model.ask()
        let screen = try #require(model.current)
        model.putAway()
        #expect(model.current == nil && screen.isWorking)
        model.back()
        #expect(model.current === screen)
        for _ in 0..<300 where screen.isWorking { try await Task.sleep(for: .milliseconds(10)) }
        screen.update { $0.select("b", in: "classes") }
        model.back()
        #expect(model.current === screen && screen.state.selections["classes"] != ["b"])

        try model.show(fixture: "menu")
        model.words = "晚饭吃什么"
        model.ask()
        model.stop()
        #expect(model.current?.id == "menu" && model.words == "晚饭吃什么")
    }

    @Test("说一句就照做,不请模型,也不用再按发送", arguments: [Device.watch, .glasses])
    func obeysSpeech(device: Device) async throws {
        let model = model(on: device)
        try model.show(fixture: "flights")
        model.current?.update { $0.select("YF3345", in: "flights") }
        model.hear("回到刚才")
        #expect(picked(model) == ["YC1221"] && !model.isComposing)
        model.hear("收起来吧")
        #expect(model.current == nil && model.words.isEmpty && !model.isComposing)
        model.hear("go back")
        #expect(model.current?.id == "flights")
        #expect(await replay.requests.isEmpty)
    }

    @Test("打字的设备上,这几句发出去也是照做;说的是别的事才请模型")
    func obeysTyping() async throws {
        let model = model()
        try model.show(fixture: "flights")
        model.words = "收起来"
        model.ask()
        #expect(model.current == nil && model.words.isEmpty)
        #expect(await replay.requests.isEmpty)
        try await ask("回到上海那天吃的那家店", model)
        #expect(await replay.requests.count == 1)
    }

    @Test("忘掉这个:找不回来,所以要按了发送才忘;往回也没有了")
    func forgetsThis() async throws {
        let model = model(on: .watch)
        try await ask("周末想学做陶，两个人", model)
        #expect(model.memory.things.count == 1)
        model.hear("忘掉这个")
        #expect(model.isComposing && model.memory.things.count == 1)
        model.ask()
        #expect(model.current == nil && model.memory.isEmpty && !model.canGoBack)
        #expect(await replay.requests.count == 1)
        // 没有界面的时候,忘的是最上面的那张卡片。
        let busy = self.model(store: .week(now)), lead = try #require(busy.home.lead)
        busy.forgetThis()
        #expect(busy.home.lead?.id != lead.id)
    }

    @Test("关掉记忆:以前的事退不到了,这次做的还在")
    func withoutMemory() async throws {
        try await ask("周末想学做陶，两个人", self.model())
        let model = self.model()
        try model.show(fixture: "flights")
        model.setRemembers(false)
        try model.show(fixture: "menu")
        for id in ["flights", nil] {
            model.back()
            #expect(model.current?.id == id)
        }
        #expect(!model.canGoBack)
    }

    @Test("过了一夜:每件事只留最后的样子,话里的日子换成今天的说法")
    func overnight() throws {
        let model = model()
        try model.show(fixture: "flights")
        model.current?.update { $0.select("YF3345", in: "flights") }
        model.current?.update { $0.select("YC1225", in: "flights") }
        now = now.addingTimeInterval(24 * 3600)
        model.putAway()
        #expect(model.current == nil)
        model.back()
        #expect(picked(model) == ["YC1225"])
        #expect(model.current?.state.resolve(model.current?.state.blueprint.title ?? "").contains("今天") == true)
        model.back()
        #expect(model.current == nil && !model.canGoBack)
    }
}
