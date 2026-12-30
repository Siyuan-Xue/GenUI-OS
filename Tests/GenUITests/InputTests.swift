import AppKit
import GenUIAgent
import Testing
@testable import GenUI

/// 说话和照片。都用假的耳朵、假的回答和当场画的图。
@MainActor @Suite("说话和照片")
struct InputTests {
    private let defaults = MemoryDefaults()

    private func model(_ turns: [Replay.Turn] = [.answer(Prompt.example("pottery"))], key: String? = "replay", pause: Duration = .milliseconds(1), ear: ScriptedEar = ScriptedEar([]), store: MemoryStore = MemoryStore()) -> (AppModel, Replay) {
        let replay = Replay(turns, pause: pause)
        return (AppModel(keys: MemoryKeyStore(key), fake: replay, ear: ear, defaults: defaults, store: store), replay)
    }

    private func wait(_ what: @escaping @MainActor () -> Bool) async throws {
        for _ in 0..<300 where !what() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(what())
    }

    private func photo(_ shade: CGFloat = 0.5) throws -> PhotoSource {
        let image = NSImage(size: CGSize(width: 40, height: 30), flipped: false) { rect in
            NSColor(white: shade, alpha: 1).setFill()
            rect.fill()
            return true
        }
        return .image(try #require(image.tiffRepresentation))
    }

    // MARK: 照片

    @Test("放四张都在,第五张说明放不下,去掉一张又能放")
    func fifthPhoto() async throws {
        let (model, _) = model()
        model.add([try photo(0.1), try photo(0.3)])
        model.add([try photo(0.5), try photo(0.7), try photo(0.9)])
        try await wait { model.photoProblem != nil }
        #expect(model.photos.count == 4)
        #expect(model.photoProblem == .tooMany)
        model.remove(model.photos[1])
        #expect(model.photos.count == 3)
        #expect(model.photoProblem == nil)
        model.add([try photo(0.2)])
        try await wait { model.photos.count == 4 }
        #expect(model.photoProblem == nil)
    }

    @Test("有一张打不开:说明原因,其他的照样放进来")
    func unreadable() async throws {
        let (model, _) = model()
        model.add([.image(Data("不是照片".utf8)), try photo()])
        try await wait { model.photos.count == 1 }
        #expect(model.photoProblem == .file(.unreadable))
    }

    @Test("只有照片也能发;照片原样到模型那里,界面记得它")
    func photosOnly() async throws {
        let (model, replay) = model()
        // 一个字也没有时,界面用平时说的语言;假的回答是中文的。
        model.listener.language = .chinese
        model.ask()
        #expect(model.current == nil)
        model.add([try photo(0.2), try photo(0.8)])
        // 照片还在读的时候就按了回车:读完再发,不会漏掉。
        model.ask()
        try await wait { model.current?.phase == .ready }
        let request = try #require(await replay.requests.first)
        #expect(await replay.requests.count == 1)
        #expect(request.messages.last?.photos.count == 2)
        #expect(request.messages.last?.photos == model.current?.request?.photos)
        #expect(model.current?.photos.count == 2)
        #expect(model.photos.isEmpty)
    }

    @Test("没画成:话和照片回到输入栏;直接再发一次,不留下没画成的那个")
    func afterFailure() async throws {
        let (model, replay) = model([.failure(.offline), .answer(Prompt.example("pottery"))])
        model.words = "这些能做什么菜"
        model.add([try photo()])
        try await wait { model.photos.count == 1 }
        let sent = model.photos[0].data
        model.ask()
        #expect(model.words.isEmpty && model.photos.isEmpty)
        try await wait { model.current?.phase == .failed(.model(.offline)) }
        #expect(model.words == "这些能做什么菜")
        #expect(model.photos.map(\.data) == [sent])
        // 不会自己再发。
        #expect(await replay.requests.count == 1)
        model.ask()
        try await wait { model.current?.phase == .ready }
        #expect(model.generated.count == 1)
        #expect(model.words.isEmpty && model.photos.isEmpty)
        #expect(await replay.requests.count == 2)
    }

    @Test("没画成以后按再试一次:输入栏收走;已经写了别的,就留着")
    func retry() async throws {
        let (model, _) = model([.failure(.busy), .failure(.busy), .answer(Prompt.example("pottery"))])
        model.words = "周末想学做陶"
        model.ask()
        try await wait { model.current?.phase == .failed(.model(.busy)) }
        model.retry()
        #expect(model.words.isEmpty)
        try await wait { model.current?.phase == .failed(.model(.busy)) }
        #expect(model.words == "周末想学做陶")
        model.words = "算了,先吃饭"
        model.retry()
        #expect(model.words == "算了,先吃饭")
        try await wait { model.current?.phase == .ready }
        #expect(model.words == "算了,先吃饭")
    }

    @Test("按停止:话和照片回到输入栏")
    func afterStop() async throws {
        let (model, _) = model(pause: .milliseconds(200))
        model.words = "这些能做什么菜"
        model.add([try photo()])
        try await wait { model.photos.count == 1 }
        model.ask()
        #expect(model.current?.isWorking == true)
        model.stop()
        #expect(model.current == nil)
        #expect(model.words == "这些能做什么菜")
        #expect(model.photos.count == 1)
    }

    @Test("第一次发照片之前说一声发给谁,发过以后不再说")
    func destination() async throws {
        let (model, _) = model([.answer(Prompt.example("pottery")), .answer(Prompt.example("pottery"))])
        model.listener.language = .chinese
        #expect(model.photoDestination == nil)
        model.add([try photo()])
        try await wait { model.photos.count == 1 }
        #expect(model.photoDestination?.name == Service.current.name)
        model.ask()
        try await wait { model.current?.phase == .ready }
        model.add([try photo()])
        try await wait { model.photos.count == 1 }
        #expect(model.photoDestination == nil)
    }

    @Test("剪贴板:照片算照片,文字还是文字")
    func paste() throws {
        let board = NSPasteboard(name: .init("com.genui.tests.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        guard case .image(let data) = try photo() else { return }
        board.clearContents()
        board.setData(data, forType: .tiff)
        #expect(PhotoSource.pasted(from: board).count == 1)
        board.setString("https://example.com/a.png", forType: .string)
        #expect(PhotoSource.pasted(from: board).count == 1)
        board.clearContents()
        board.setString("一段话", forType: .string)
        #expect(PhotoSource.pasted(from: board).isEmpty)
        board.setData(data, forType: .tiff)
        #expect(PhotoSource.pasted(from: board).isEmpty)
        board.clearContents()
        board.writeObjects([URL(filePath: "/tmp/a.heic") as NSURL, URL(filePath: "/tmp/b.png") as NSURL])
        #expect(PhotoSource.pasted(from: board).count == 2)
    }

    // MARK: 说话

    @Test("认出来的字一点一点写进输入栏;说完就发,不用再按发送")
    func speaking() async throws {
        let ear = ScriptedEar([.listening, .level(0.8), .heard("周末想", isFinal: false), .heard("周末想学做陶,", isFinal: true), .heard("两个人", isFinal: false)])
        let (model, replay) = model(ear: ear)
        model.toggleListening()
        #expect(model.listener.isOn)
        try await wait { model.words == "周末想学做陶,两个人" }
        #expect(model.listener.phase == .listening)
        #expect(model.listener.level > 0)
        model.toggleListening()
        try await wait { model.current?.phase == .ready }
        #expect(model.current?.request?.words == "周末想学做陶,两个人")
        #expect(model.words.isEmpty && !model.listener.isOn && model.listener.problem == nil)
        #expect(await replay.requests.count == 1)
    }

    @Test("不是按住说的:停一会儿就算说完了;按住的时候停多久都行;一直没开口就多等等")
    func pauses() async throws {
        for (isHeld, events, isDone) in [(false, [EarEvent.listening, .heard("喂", isFinal: false)], true), (true, [.listening, .heard("喂", isFinal: false)], false), (false, [.listening], false)] {
            let listener = Listener(ear: ScriptedEar(events), defaults: defaults, patience: .seconds(20), pause: .milliseconds(80))
            var finished = 0
            listener.start(after: "", isHeld: isHeld, write: { _ in }, finish: { finished += 1 })
            try await Task.sleep(for: .milliseconds(400))
            // 电脑忙的时候会慢一点。
            for _ in 0..<300 where isDone && finished == 0 { try await Task.sleep(for: .milliseconds(10)) }
            #expect(listener.isOn != isDone && finished == (isDone ? 1 : 0))
            listener.cancel()
        }
    }

    @Test("接在已经写好的字后面,英文之间空一格")
    func continues() async throws {
        for (before, said, result) in [("周末", "想学做陶", "周末想学做陶"), ("Find a table", "for four", "Find a table for four"), ("订 table", "for two", "订 table for two"), ("Two of us", ", near the river", "Two of us, near the river")] {
            let (model, _) = model(ear: ScriptedEar([.listening, .heard(said, isFinal: true)], waits: false))
            model.words = before
            model.listen()
            try await wait { !model.listener.isOn }
            #expect(model.current?.request?.words == result)
        }
    }

    @Test("听的时候自己打字:马上停,听到的不再写进来")
    func typingStops() async throws {
        let (model, _) = model(ear: ScriptedEar([.listening, .heard("周末", isFinal: false)]))
        model.listen()
        try await wait { model.words == "周末" }
        model.words = "周末想学做陶"
        #expect(!model.listener.isOn)
        #expect(model.listener.problem == nil)
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.words == "周末想学做陶")
    }

    @Test("听的时候按回车:发出听到的话,麦克风关掉")
    func askingStops() async throws {
        let (model, replay) = model(ear: ScriptedEar([.listening, .heard("周末想学做陶", isFinal: false)]))
        model.listen()
        try await wait { model.words == "周末想学做陶" }
        model.ask()
        #expect(!model.listener.isOn)
        #expect(model.current?.request?.words == "周末想学做陶")
        try await wait { model.current?.phase == .ready }
        #expect(model.words.isEmpty)
        #expect(await replay.requests.count == 1)
    }

    @Test("听不了的时候说明原因;再按一次就重新来", arguments: [EarError.notAllowed, .noMicrophone, .unavailable, .noDownload])
    func problems(error: EarError) async throws {
        let ear = ScriptedEar([], failure: error)
        let (model, _) = model(ear: ear)
        model.words = "已经写好的"
        model.listen()
        try await wait { !model.listener.isOn }
        #expect(model.listener.problem == .ear(error))
        #expect(model.words == "已经写好的")
        model.listen()
        #expect(model.listener.problem == nil)
        #expect(ear.starts == 2)
    }

    @Test("什么也没听到:说一声")
    func nothingHeard() async throws {
        let (model, _) = model(ear: ScriptedEar([.listening, .level(0.1)], waits: false))
        model.listen()
        try await wait { !model.listener.isOn }
        #expect(model.listener.problem == .nothingHeard)
        // 开始打字,提示就收起来。
        model.words = "周"
        #expect(model.listener.problem == nil)
    }

    @Test("第一次用一种语言:显示下载到哪里;下载时松了手,下载好以后说可以说了")
    func downloading() async throws {
        let (model, _) = model(ear: ScriptedEar([.downloading(0), .downloading(0.4)]))
        model.listen()
        try await wait { model.listener.phase == .downloading(0.4) }
        model.listener.stop()
        try await wait { !model.listener.isOn }
        #expect(model.listener.isNowReady)
        #expect(model.listener.problem == nil)
    }

    @Test("一直没有新的字:自己停下,不让麦克风一直开着")
    func givesUp() async throws {
        let listener = Listener(ear: ScriptedEar([.listening, .heard("喂", isFinal: true)]), defaults: defaults, patience: .milliseconds(120))
        listener.start(after: "") { _ in }
        try await wait { !listener.isOn }
        #expect(listener.problem == nil)
    }

    @Test("手表和眼镜:打字和说话,设备上是同一个样子,说完就发", arguments: [Device.watch, .glasses])
    func typingIsSpeaking(device: Device) async throws {
        var states: [[String]] = []
        for isTyped in [false, true] {
            let ear = ScriptedEar([.listening, .heard("周末想学做陶", isFinal: true)], waits: false), (model, replay) = model(ear: ear)
            var state: [String] = []
            func note() { state.append("\(model.words)|\(model.isComposing)|\(model.listener.phase)|\(String(describing: model.listener.problem))|\(model.listener.isNowReady)|\(model.current?.request?.words ?? "主屏幕")") }
            model.display(on: device)
            // 听不了的时候说过一句为什么:再说,或者打字,它都收走。
            ear.failure = .noMicrophone
            ear.events = []
            model.listen()
            try await wait { !model.listener.isOn }
            #expect(model.isComposing)
            (ear.failure, ear.events) = (nil, [.listening, .heard("周末想学做陶", isFinal: true)])
            if isTyped { model.hear(" 周末想学做陶\n") } else { model.listen() }
            try await wait { model.current != nil }
            note()
            try await wait { model.current?.phase == .ready }
            // 什么也没打,就什么也没说。
            if isTyped { model.hear("  ") }
            note()
            #expect(ear.starts == (isTyped ? 1 : 2))
            #expect(await replay.requests.count == 1)
            states.append(state)
        }
        #expect(states[0] == states[1])
        #expect(states[1] == Array(repeating: "|false|off|nil|false|周末想学做陶", count: 2))
    }

    @Test("正在听的时候打字,接在听到的后面;还没画好又说一句,两句连起来重新画,只留一个界面")
    func typedOnce() async throws {
        let (model, replay) = model(ear: ScriptedEar([.listening, .heard("周末", isFinal: false)]))
        model.display(on: .watch)
        model.listen()
        try await wait { model.words == "周末" }
        model.hear("想学做陶")
        #expect(!model.listener.isOn)
        #expect(model.current?.request?.words == "周末想学做陶")
        model.hear("两个人")
        #expect(model.words.isEmpty && !model.isComposing)
        #expect(model.current?.request?.words == "周末想学做陶，两个人")
        try await wait { model.current?.phase == .ready }
        #expect(model.generated.count == 1)
        #expect(await replay.requests.last?.messages.last?.text.contains("周末想学做陶，两个人") == true)
    }

    @Test("一句没发的话跟着换设备:能打字的在输入栏里,手表和眼镜上是刚说的话")
    func draftFollows() async throws {
        let (model, replay) = model()
        model.words = "周末想学做"
        model.add([try photo()])
        try await wait { model.photos.count == 1 }
        for device in Device.allCases + Device.allCases.reversed() {
            model.display(on: device)
            #expect(model.words == "周末想学做" && model.photos.count == 1)
            #expect(model.isComposing == !device.canType)
        }
        // 确认开着时先看确认,关掉以后那句话还在。
        model.display(on: .phone)
        try model.show(fixture: "flights")
        #expect(model.words == "周末想学做")
        model.requestConfirmation()
        model.display(on: .glasses)
        #expect(!model.isComposing)
        model.cancelConfirmation()
        #expect(model.isComposing)
        // 手表和眼镜上换了东西看,就是不发了。
        model.putAway()
        #expect(!model.isComposing && model.words.isEmpty && model.photos.isEmpty)
        #expect(await replay.requests.isEmpty)
    }

    @Test("手表和眼镜上没画成:先看是怎么了,再说就是新的一句;停下来的,那句话还回来", arguments: [Device.watch, .glasses])
    func failsOnGlance(device: Device) async throws {
        let (model, _) = model([.failure(.busy), .answer(Prompt.example("pottery"))], pause: .milliseconds(30))
        // 平时说的不是中文也一样。
        model.listener.language = .english
        model.display(on: device)
        model.hear("周末想学做陶")
        #expect(!model.isComposing)
        try await wait { model.current?.phase == .failed(.model(.busy)) }
        #expect(model.words == "周末想学做陶" && !model.isComposing)
        model.hear("今晚吃什么")
        #expect(model.current?.isWorking == true && model.current?.request?.words == "今晚吃什么")
        model.stop()
        #expect(model.current == nil)
        #expect(model.words == "今晚吃什么" && model.isComposing)
    }

    @Test("主屏幕上接下来的事:点一下和说了一样,马上就办", arguments: Device.allCases)
    func nextStep(device: Device) async throws {
        let (model, replay) = model(store: .week(.now))
        model.display(on: device)
        let step = try #require(model.home.entries.first { if case .ask = $0.action { true } else { false } })
        model.open(step)
        #expect(model.words.isEmpty && !model.isComposing && model.current?.isWorking == true)
        try await wait { model.current?.phase == .ready }
        #expect(await replay.requests.count == 1)
    }

    @Test("五种设备都收照片;手表和眼镜上当作刚拍的,写在设备上等着发", arguments: Device.allCases)
    func takesPhotos(device: Device) async throws {
        let (model, replay) = model()
        model.listener.language = .chinese
        model.display(on: device)
        model.add([try photo()])
        try await wait { model.photos.count == 1 }
        #expect(model.isComposing == !device.canType)
        // 接着说一句,一起发。
        if device.canType { model.words = "周末想学做陶"; model.ask() } else { model.hear("周末想学做陶") }
        try await wait { model.current?.phase == .ready }
        #expect(model.photos.isEmpty && !model.isComposing)
        #expect(await replay.requests.first?.messages.last?.photos.count == 1)
    }

    @Test("语言:照系统语言来,换过以后记住;听的时候换,前面的字留着")
    func language() async throws {
        #expect(SpokenLanguage.preferred(["en-US", "zh-Hans-US"]) == .english)
        #expect(SpokenLanguage.preferred(["fr-FR", "zh-Hans-CN", "en"]) == .chinese)
        #expect(SpokenLanguage.preferred(["fr-FR"]) == .english)
        let ear = ScriptedEar([.listening, .heard("好", isFinal: true)])
        let (model, _) = model(ear: ear)
        model.listener.language = .chinese
        model.listen()
        try await wait { model.words == "好" }
        model.listener.language = .english
        try await wait { ear.starts == 2 && model.words == "好好" }
        #expect(model.listener.isOn)
        #expect(self.model().0.listener.language == .english)
    }

    @Test("正在确认时,听的是答不答应:麦克风不自己打开,听到的不写进输入栏", arguments: Device.allCases)
    func answers(device: Device) async throws {
        let ear = ScriptedEar([.listening, .heard("好", isFinal: false)]), (model, replay) = model(ear: ear)
        model.display(on: device)
        try model.show(fixture: "flights")
        model.words = "写到一半的"
        model.requestConfirmation()
        let confirmation = try #require(model.confirmation)
        #expect(ear.starts == 0 && !model.isComposing)
        model.toggleListening()
        try await wait { model.answer == "好" }
        // 还没说完,不算。
        #expect(!model.hasPassed && model.words == "写到一半的")
        model.toggleListening()
        try await wait { model.hasPassed }
        #expect(model.confirmation == confirmation && model.answer.isEmpty && !model.canSpeak)
        try await wait { model.confirmation == nil }
        // 手表和眼镜上换了东西看,写到一半的就不要了。
        #expect(model.current == nil && model.words == (device.canType ? "写到一半的" : ""))
        #expect(await replay.requests.isEmpty)
    }

    @Test("说不,或者说收起来、回到刚才:不办了,界面还在;只说了个嗯:接着等")
    func refuses() async throws {
        let (model, replay) = model()
        try model.show(fixture: "flights")
        for words in ["先不付", "等一下", "回到刚才", "never mind"] {
            model.requestConfirmation()
            model.hear("嗯")
            #expect(model.confirmation != nil && model.answer.isEmpty)
            model.hear(words)
            #expect(model.confirmation == nil && !model.hasPassed && model.current?.id == "flights" && model.current?.state.completed == nil, "\(words)")
        }
        #expect(await replay.requests.isEmpty)
    }

    @Test("说的是要改什么:先不付,照着改", arguments: [Device.phone, .watch])
    func changesInstead(device: Device) async throws {
        let (model, replay) = model()
        model.listener.language = .chinese
        model.display(on: device)
        try model.show(fixture: "flights")
        model.requestConfirmation()
        model.hear("改到后天")
        #expect(model.confirmation == nil && !model.hasPassed)
        try await wait { model.current?.phase == .ready }
        #expect(await replay.requests.last?.messages.last?.text.contains("Now they say: 改到后天") == true)
    }

    @Test("打开和取消确认,都把正在听的停下")
    func stopsListening() async throws {
        let ear = ScriptedEar([.listening]), (model, _) = model(ear: ear)
        try model.show(fixture: "flights")
        model.listen()
        #expect(model.listener.isOn)
        model.requestConfirmation()
        #expect(!model.listener.isOn)
        model.listen()
        #expect(model.listener.isOn)
        model.cancelConfirmation()
        #expect(!model.listener.isOn && model.confirmation == nil)
    }
}
