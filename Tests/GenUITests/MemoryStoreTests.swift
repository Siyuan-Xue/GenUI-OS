import Foundation
import GenUIAgent
import GenUICore
import Testing
@testable import GenUI

/// 记忆存在哪里、主屏幕怎么跟着变。文件都是临时的,碰不到用户自己的那一份;回答都是假的。
@MainActor @Suite("记忆接到应用里")
final class MemoryStoreTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "genui-memory-\(UUID().uuidString)")
    private let defaults = MemoryDefaults()
    private var file: URL { folder.appending(path: "memory.json") }
    private let now = someMonday

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func model(_ turns: [Replay.Turn] = [.answer(Prompt.example("pottery"))]) -> (AppModel, Replay) {
        let replay = Replay(turns, pause: .milliseconds(1)), now = now
        return (AppModel(keys: MemoryKeyStore("replay"), fake: replay, defaults: defaults, store: MemoryStore(file: file), clock: { now }), replay)
    }

    /// 每次都是新的一件事,不是对着眼前的界面说。
    private func ask(_ words: String, _ model: AppModel) async throws {
        model.putAway()
        model.words = words
        model.ask()
        for _ in 0..<300 where model.current?.isWorking != false { try await Task.sleep(for: .milliseconds(10)) }
    }

    @Test("测试里的应用不碰用户自己的那一份")
    func neverTheRealOne() {
        #expect(AppModel(keys: MemoryKeyStore("replay"), defaults: defaults).memory.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test("存下来,只有本人能读;坏了的挪到旁边,不盖掉")
    func keepsBrokenFiles() throws {
        let store = MemoryStore(file: file), memory = Memory.week(now: now)
        #expect(store.load().isEmpty)
        store.save(memory)
        #expect(MemoryStore(file: file).load() == memory)
        #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o600)

        for broken in ["坏了", #"{"version":2,"things":[],"facts":[]}"#] {
            try Data(broken.utf8).write(to: file)
            // 做过的事从头记起,工作区还在。
            #expect(store.load().things.isEmpty)
            #expect(store.load().workspace == memory.workspace)
            #expect(!FileManager.default.fileExists(atPath: file.path))
            let aside = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.hasPrefix("memory-") }
            #expect(try aside.contains { try String(contentsOf: $0, encoding: .utf8) == broken })
            for url in aside { try FileManager.default.removeItem(at: url) }
        }
    }

    @Test("工作区是几个文件:画完顺手记的写在里面;在编辑器里改了,下一次就照新的来,也不会被盖掉")
    func workspaceFiles() async throws {
        let folder = folder.appending(path: "workspace")
        func text(_ page: Workspace.Page) throws -> String { try String(contentsOf: folder.appending(path: page.file), encoding: .utf8) }
        let plain = Prompt.example("pottery"), answer = plain.dropLast() + #","notes":[{"file":"MEMORY","line":"不太能吃辣","words":"我不太能吃辣"},{"file":"MEMORY","line":"爱喝汤","words":"我爱喝汤"}]}"#
        let (model, replay) = model([.answer(String(answer)), .answer(plain)])
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        try await ask("晚饭吃什么，我不太能吃辣", model)
        #expect(try text(.memory).contains("- 不太能吃辣 · "))
        // 没有说过的,写成"好像"。
        #expect(try text(.memory).contains("- 好像爱喝汤 · "))
        #expect(try text(.soul) == Workspace()[.soul])
        #expect(try FileManager.default.attributesOfItem(atPath: folder.appending(path: "MEMORY.md").path)[.posixPermissions] as? Int == 0o600)

        try Data((text(.memory) + "- 不吃香菜\n").utf8).write(to: folder.appending(path: "MEMORY.md"))
        try Data("# SOUL.md\n\n字越少越好\n".utf8).write(to: folder.appending(path: "SOUL.md"))
        model.putAway()
        try await ask("明天晚饭吃什么", model)
        let sent = try #require(await replay.requests.last?.messages.last?.text)
        #expect(sent.contains("- 字越少越好\n"))
        #expect(!sent.contains("不客套"))
        #expect(sent.contains("- 不吃香菜\n"))
        #expect(try text(.memory).hasSuffix("- 不吃香菜\n"))
        #expect(try text(.soul) == "# SOUL.md\n\n字越少越好\n")

        // 读不出来的那一份不动它。
        let broken = Data([0xFF, 0xFE, 0x00, 0xD8])
        try broken.write(to: folder.appending(path: "SOUL.md"))
        model.putAway()
        try await ask("后天晚饭吃什么", model)
        #expect(try Data(contentsOf: folder.appending(path: "SOUL.md")) == broken)

        // 清空就是清空,读不出来的也一样。
        model.forgetEverything()
        for page in Workspace.Page.allCases { #expect(try text(page) == Workspace()[page]) }
    }

    /// 图纸里多写一份计划。
    private func planning(_ example: String, _ goal: String) -> Replay.Turn { .answer(String(example.dropLast()) + #","goal":\#(goal)}"#) }

    @Test("每件大事一份文件:画的时候写下,用户改了照新的来,忘掉就删掉")
    func goalFiles() async throws {
        let url = folder.appending(path: "workspace/goals/搬家.md"), pottery = Prompt.example("pottery")
        let (model, replay) = model([planning(pottery, #"{"name":"搬家","about":"月底前搬到新家","steps":[{"title":"找房子","state":"current"},{"title":"打包","state":"todo"}]}"#), .answer(pottery)])
        try await ask("月底要搬家，先找房子", model)
        #expect(try String(contentsOf: url, encoding: .utf8).hasPrefix("# 搬家\n\n> 月底前搬到新家\n\n- [ ] 找房子\n- [ ] 打包\n"))
        #expect(MemoryStore(file: file).load() == model.memory)

        // 用户在编辑器里打了勾,又另外写了一份。
        try Data(String(contentsOf: url, encoding: .utf8).replacing("- [ ] 打包", with: "- [x] 打包\n- [ ] 叫搬家的车").utf8).write(to: url)
        try Data("- [ ] 买蛋糕\n".utf8).write(to: folder.appending(path: "workspace/goals/妈妈生日.md"))
        model.putAway()
        try await ask("还有什么没办", model)
        let sent = try #require(await replay.requests.last?.messages.last?.text)
        #expect(sent.contains("GOALS\n") && sent.contains("Done: 打包. Left: 找房子, 叫搬家的车.") && sent.contains("- 妈妈生日: Left: 买蛋糕."))
        #expect(Set(model.memory.workspace.goals.map(\.name)) == ["搬家", "妈妈生日"])

        model.forget(try #require(model.memory.workspace.goals.first { $0.name == "搬家" }))
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path) == ["妈妈生日.md"])
        model.forgetEverything()
        #expect(MemoryStore(file: file).load().isEmpty)
    }

    @Test("用户自己改过的大事文件不会丢:标题只改了大小写,或者复制了一份、标题还一样")
    func goalFilesAreNeverLost() throws {
        let goals = folder.appending(path: "workspace/goals")
        try FileManager.default.createDirectory(at: goals, withIntermediateDirectories: true)
        for (name, step) in [("trip.md", "Book a hotel"), ("搬家.md", "打包"), ("搬家 2.md", "叫车")] {
            try Data("# \(name == "trip.md" ? "Trip" : "搬家")\n\n- [ ] \(step)\n".utf8).write(to: goals.appending(path: name))
        }
        for _ in 0..<2 {
            let store = MemoryStore(file: file), memory = store.load()
            #expect(memory.workspace.goals.flatMap(\.steps).map(\.title).sorted() == ["Book a hotel", "叫车", "打包"])
            #expect(Set(memory.workspace.goals.map(\.name)) == ["Trip", "搬家", "搬家 2"])
            store.save(memory)
        }
    }

    @Test("画好了就记住;下次打开应用,主屏幕上接着,点开不用再请模型")
    func nextLaunch() async throws {
        let (first, replay) = model()
        #expect(first.home.lead == nil)
        try await ask("周末想学做陶，两个人", first)
        first.current?.update { $0.select("b", in: "classes") }
        #expect(await replay.requests.count == 1)

        let (second, silent) = model()
        let lead = try #require(second.home.lead)
        #expect(lead.title == "周末做陶")
        second.open(lead)
        #expect(second.current?.phase == .ready)
        #expect(second.current?.state.selectedItems("classes").map(\.id) == ["b"])
        #expect(second.current?.request?.words == "周末想学做陶，两个人")
        #expect(await silent.requests.isEmpty)
    }

    @Test("办好两件事,主屏幕上两件都摆着,点得开;下次打开应用也都在,每种设备上都有")
    func everythingDone() throws {
        let (first, _) = model(), done = ["flights", "menu"]
        for name in done {
            try first.show(fixture: name)
            first.requestConfirmation()
            first.finishConfirmation()
            // 办完了,界面自己收起来。
            #expect(first.current == nil)
        }
        for model in [first, model().0] {
            #expect(Set(model.home.cards.map(\.id)) == Set(done.map { "thing/\($0)" }))
            for card in model.home.cards {
                model.open(card)
                #expect(model.current.map { "thing/\($0.id)" } == card.id && model.current?.state.completed != nil)
                model.putAway()
            }
            for device in Device.allCases {
                model.display(on: device)
                #expect(Set(model.home.entries.map(\.id)).isSuperset(of: model.home.cards.map(\.id)) && model.home.cards.count == 2, "\(device)")
            }
        }
    }

    @Test("提要求时带上工作区,放在要求前面;没画成的不记")
    func sendsFacts() async throws {
        MemoryStore.week(now, file: file)
        let (model, replay) = model([.answer(Prompt.example("pottery")), .failure(.offline)])
        try await ask("晚饭吃什么", model)
        let sent = try #require(await replay.requests.first?.messages.last?.text)
        #expect(sent.contains("- 不太能吃辣\n") && sent.contains("GOALS\n- 上海出差: "))
        #expect(sent.contains("Request: 晚饭吃什么"))
        let count = model.memory.things.count
        try await ask("明天飞北京", model)
        #expect(model.memory.things.count == count)
    }

    @Test("关掉记忆:不读也不写,存着的留着;打开又回来")
    func off() async throws {
        let (model, replay) = model()
        try await ask("周末想学做陶，两个人", model)
        let saved = try Data(contentsOf: file)
        model.setRemembers(false)
        #expect(model.memory.isEmpty)
        try await ask("晚饭吃什么", model)
        #expect(await replay.requests.count == 2)
        #expect(try Data(contentsOf: file) == saved)
        #expect(self.model().0.memory.isEmpty)
        model.setRemembers(true)
        #expect(model.memory.things.count == 1)
    }

    @Test("忘掉一样,清空全部:文件里也没有了")
    func forgets() async throws {
        let (model, _) = model()
        try await ask("周末想学做陶，两个人", model)
        model.putAway()
        let lead = try #require(model.home.lead)
        model.forget(lead)
        #expect(!model.home.entries.contains { $0.id == lead.id })
        #expect(MemoryStore(file: file).load().isEmpty)
        try await ask("周末想学做陶，两个人", model)
        #expect(!model.memory.isEmpty)
        model.forgetEverything()
        #expect(model.memory.isEmpty)
        #expect(MemoryStore(file: file).load().isEmpty)
    }

    @Test("摆出来的界面不算做过;在上面选了才算")
    func samples() throws {
        let (model, _) = model()
        try model.show(fixture: "flights")
        #expect(model.memory.isEmpty)
        model.current?.update { $0.select("YF3345", in: "flights") }
        model.putAway()
        #expect(model.home.lead?.title == "明天去上海")
        #expect(model.home.lead?.detail?.contains("远帆航空 YF3345") == true)
    }

    @Test("发过的照片不存")
    func noPhotos() async throws {
        let (model, _) = model(), photo = Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data(repeating: 7, count: 4000)
        let screen = ScreenModel(request: ScreenRequest(words: "这些能做什么菜", photos: [photo]))
        await model.begin(screen).value
        #expect(model.memory.things.map(\.words) == ["这些能做什么菜"])
        #expect(try !String(contentsOf: file, encoding: .utf8).contains(photo.base64EncodedString().prefix(200)))
        #expect(try Data(contentsOf: file).range(of: photo) == nil)
    }
}
