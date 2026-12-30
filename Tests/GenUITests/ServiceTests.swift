import Foundation
import GenUIAgent
import Testing
@testable import GenUI

/// 请谁画、什么时候发请求。都用假的回答。
@MainActor @Suite("请谁画")
struct ServiceTests {
    private let defaults = MemoryDefaults()
    private let replay = Replay([.answer(Prompt.example("pottery"))])

    private func settle(_ model: AppModel) async throws {
        for _ in 0..<800 where model.current?.isWorking != false { try await Task.sleep(for: .milliseconds(20)) }
    }

    @Test("没有密钥:话留在输入栏,由应用提示,设备上什么也不变,什么也不发")
    func noKey() async throws {
        let model = AppModel(keys: MemoryKeyStore(), fake: replay, defaults: defaults)
        #expect(!model.hasKey && model.setup == nil)
        model.words = "周末想学做陶，两个人"
        model.ask()
        #expect(model.setup == .service(.noKey))
        #expect(model.current == nil && model.generated.isEmpty && model.words == "周末想学做陶，两个人")
        #expect(await replay.requests.isEmpty)
        model.dismissSetup()
        #expect(model.setup == nil)
        // 在设置里填好以后,按一下就能发。
        try model.keys.save("replay")
        model.ask()
        try await settle(model)
        #expect(model.current?.phase == .ready)
    }

    @Test("开场的几句没有密钥也画得出来;点一下就办,办过的不再写")
    func starters() async throws {
        for number in 0..<3 {
            let model = AppModel(keys: MemoryKeyStore(), defaults: defaults), idea = model.home.ideas[number]
            #expect(model.home.ideas.count == 3)
            model.open(idea)
            #expect(model.setup == nil && model.words.isEmpty)
            try await settle(model)
            #expect(model.current?.phase == .ready)
            model.putAway()
            #expect(!model.home.ideas.contains { $0.title == idea.title })
        }
    }

    @Test("密钥不对:收起这一次,话放回输入栏,由应用提示", arguments: [ModelError.wrongKey, .keyLocked])
    func setup(error: ModelError) async throws {
        let model = AppModel(keys: MemoryKeyStore("replay"), fake: Replay([.failure(error)]), defaults: defaults)
        model.words = "周末想学做陶，两个人"
        model.ask()
        for _ in 0..<200 where model.setup == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.setup == .service(error))
        #expect(model.current == nil && model.memory.isEmpty && model.words == "周末想学做陶，两个人")
    }

    @Test("没有网这类事还是在设备上说")
    func failure() async throws {
        let model = AppModel(keys: MemoryKeyStore("replay"), fake: Replay([.failure(.offline)]), defaults: defaults)
        model.words = "周末想学做陶，两个人"
        model.ask()
        try await settle(model)
        #expect(model.current?.phase == .failed(.model(.offline)))
        #expect(model.setup == nil && model.memory.isEmpty)
    }
}
