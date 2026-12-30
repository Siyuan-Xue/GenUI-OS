import AppKit
import GenUIAgent
import GenUICore
import Metal
import SwiftUI
import Testing
@testable import GenUI

/// 眼镜:戴着它看到的房间,和停在里面的界面。都用假的回答。
@MainActor @Suite("戴着眼镜看")
struct WornTests {
    private let defaults = MemoryDefaults()
    private let replay = Replay([.answer(Prompt.example("pottery"))], pause: .milliseconds(5))

    private func model(store: MemoryStore = MemoryStore()) -> AppModel {
        AppModel(keys: MemoryKeyStore("replay"), fake: replay, defaults: defaults, store: store, clock: { someMonday })
    }

    private func stage(_ model: AppModel, _ size: CGSize) -> NSView {
        let view = NSHostingView(rootView: Stage(device: model.device, home: model.home, screen: model.current, confirmation: model.confirmation, isComposing: model.isComposing)
            .environment(model).frame(width: size.width, height: size.height))
        view.frame = CGRect(origin: .zero, size: size)
        view.layoutSubtreeIfNeeded()
        return view
    }

    @Test("戴上、摘下:同一个界面,选的、说的、看到哪里、开着的确认都在,也没有再请模型画")
    func keepsEverything() async throws {
        let model = model()
        try model.show(fixture: "flights")
        let screen = try #require(model.current), choice = try #require(screen.state.glances.first { $0.kind == .item && !$0.isOn })
        model.display(on: .glasses)
        screen.update(at: choice.id) { $0.pick(choice.choice!) }
        let state = screen.state, spot = model.spot
        #expect(spot?.item == choice.id)
        model.requestConfirmation()
        let confirmation = try #require(model.confirmation)
        for device in [Device.watch, .glasses, .phone, .glasses] {
            model.display(on: device)
            #expect(model.current === screen)
            #expect(screen.state == state)
            #expect(model.spot == spot)
            #expect(model.confirmation == confirmation)
        }
        #expect(await replay.requests.isEmpty)
    }

    /// 画一张,取回每个点的颜色(蓝绿红透明)。
    private func render(_ sight: Sight) throws -> (width: Int, bytes: [UInt8]) {
        let scene = try #require(RoomScene.shared), (width, height) = (Int(sight.size.width), Int(sight.size.height))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: RoomScene.format, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget]
        descriptor.storageMode = .shared
        let texture = try #require(scene.device.makeTexture(descriptor: descriptor)), buffer = try #require(scene.queue.makeCommandBuffer())
        scene.draw(sight, into: texture, buffer)
        buffer.commit()
        buffer.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        return (width, bytes)
    }

    @Test("四面八方都有房间,一处也不漏", arguments: [CGSize(width: 640, height: 500), CGSize(width: 1300, height: 900), CGSize(width: 2560, height: 1400)])
    func surrounds(size: CGSize) throws {
        for pitch in [-72.0, -40, 0, 40, 72] {
            for yaw in stride(from: -180.0, to: 180, by: 30) {
                let (width, bytes) = try render(Sight(heading: .degrees(yaw, pitch), size: size))
                let empty = stride(from: 3, to: bytes.count, by: 4).filter { bytes[$0] < 250 }
                if let first = empty.first { Issue.record("朝 \(yaw)、\(pitch) 看,有 \(empty.count) 个点是空的,第一个在 (\(first / 4 % width), \(first / 4 / width))"); return }
            }
        }
    }

    @Test("平视时界面一点不变形;转过头去,它还停在房间里原来的地方")
    func staysInTheRoom() throws {
        let size = CGSize(width: 1300, height: 900), panel = CGSize(width: 460, height: 700)
        var sight = Sight(size: size)
        let pin = Pin(middle: CGPoint(x: 230, y: 300)), still = try #require(pin.transform(in: sight, size: panel))
        #expect(abs(still.m11 - 1) + abs(still.m22 - 1) + abs(still.m12) + abs(still.m13) + abs(still.m21) + abs(still.m23) < 1e-9)
        #expect(abs(still.m31 - (sight.center.x - 230)) + abs(still.m32 - (sight.center.y - 300)) < 1e-6)
        for heading in [Heading.degrees(12, 0), .degrees(-25, 10), .degrees(20, -20)] {
            sight.heading = heading
            let turned = try #require(pin.transform(in: sight, size: panel))
            for corner in [CGPoint.zero, CGPoint(x: 460, y: 0), CGPoint(x: 0, y: 700), CGPoint(x: 460, y: 700)] {
                let drawn = corner.applying(turned), real = try #require(sight.place(of: pin.point(corner)))
                #expect(abs(drawn.x - real.x) + abs(drawn.y - real.y) < 0.01)
            }
        }
        // 在身后:不画。
        sight.heading = .degrees(180, 0)
        #expect(pin.transform(in: sight, size: panel) == nil)
    }

    private func gaze() -> Gaze {
        let gaze = Gaze()
        gaze.resize(to: CGSize(width: 1300, height: 900))
        gaze.place(CGRect(x: -Spread.column / 2, y: -230, width: Spread.column, height: 460))
        return gaze
    }

    private func settle(_ gaze: Gaze) {
        for _ in 0..<600 where gaze.isMoving { gaze.step(1 / 60) }
    }

    @Test("往左拖,头往右转;能一直转下去,抬头低头有头")
    func looksAround() {
        let gaze = gaze()
        gaze.drag(by: CGSize(width: -200, height: 0))
        #expect(gaze.sight.heading.yaw > 0.15 && gaze.side == nil)
        for _ in 0..<40 { gaze.drag(by: CGSize(width: -200, height: 300)) }
        gaze.release()
        #expect(abs(gaze.sight.heading.yaw) <= .pi + 0.1)
        #expect(gaze.sight.heading.pitch == Gaze.steepest)
        // 松手就停,不再滑。
        let left = gaze.sight.heading
        settle(gaze)
        #expect(!gaze.isMoving && gaze.sight.heading == left)
        // 按一下方向键,转的角度差不多就是说好的那么多。
        gaze.look(to: Heading())
        gaze.turn(by: .degrees(18, 0))
        settle(gaze)
        #expect(abs(gaze.sight.heading.yaw - Heading.degrees(18, 0).yaw) < 0.02)
    }

    @Test("界面转出视野后,看得出它在哪一边;叫一声,它就到眼前", arguments: [(120.0, 0.0, Edge.leading), (-120, 0, .trailing), (175, 0, .leading), (0, 60, .bottom), (0, -60, .top)])
    func comesWhenCalled(yaw: Double, pitch: Double, side: Edge) {
        let gaze = gaze()
        #expect(gaze.side == nil)
        gaze.look(to: .degrees(yaw, pitch))
        #expect(gaze.side == side)
        gaze.call()
        settle(gaze)
        #expect(gaze.side == nil)
        #expect(abs(gaze.shown.heading.turn(to: gaze.sight.heading)) < 0.001)
        #expect(gaze.shown == gaze.pin)
    }

    @Test("还看得见一截时不出小按钮;有新的东西要看时,界面过来", arguments: [(32.0, 0.0), (0, 30), (0, -22)])
    func staysWhileSeen(yaw: Double, pitch: Double) {
        let gaze = gaze(), look = Heading.degrees(yaw, pitch)
        // 转开一点点:有新的界面也不动。
        gaze.look(to: .degrees(8, 4))
        gaze.call(ifBelow: 0.6)
        #expect(gaze.pin.heading == Heading())
        gaze.look(to: look)
        #expect(gaze.side == nil)
        gaze.call(ifBelow: 0.6)
        #expect(gaze.pin.heading == look)
    }

    /// 整个视野就是一块没有边的屏幕:东西各停各的,离得近,一眼看得出是一起的。
    @Test("三处挨着摆开,不重叠;窗口刚打开那么大时都看得全", arguments: [CGSize(width: 640, height: 500), CGSize(width: 1100, height: 800), CGSize(width: 1300, height: 900), CGSize(width: 2560, height: 1400)])
    func spreadsOut(window: CGSize) {
        let spread = Spread(top: 60, bottom: RequestBar.band, window: window), places = Spread.Side.allCases.map { spread.place(of: $0).insetBy(dx: ScreenLayout.compact.margin, dy: 0) }
        for (index, place) in places.enumerated() {
            #expect(places[(index + 1)...].allSatisfy { !$0.insetBy(dx: 0.5, dy: 0).intersects(place) })
            if window.width >= 1100 { #expect(CGRect(origin: .zero, size: spread.size).insetBy(dx: -0.5, dy: -0.5).contains(place)) }
        }
        // 正前方的一处总是对着眼睛。
        #expect(abs(spread.place(of: .middle).midX - spread.middle.x) < 0.001)
    }

    @Test("头转到哪里,看得见的那一处都不会忽然不见", arguments: [CGSize(width: 640, height: 500), CGSize(width: 1100, height: 800), CGSize(width: 1300, height: 900)])
    func staysVisible(window: CGSize) {
        let spread = Spread(top: 60, bottom: RequestBar.band, window: window)
        for side in Spread.Side.allCases {
            let pin = spread.pin(Heading(), on: side), size = spread.place(of: side).size
            for (yaw, pitch) in stride(from: -90.0, through: 90, by: 6).flatMap({ yaw in [-40.0, -20, 0, 20, 40].map { (yaw, $0) } }) {
                let sight = Sight(heading: .degrees(yaw, pitch), size: window)
                guard pin.transform(in: sight, size: size) == nil else { continue }
                // 四个角是空的,看中间摆东西的那一块。
                for x in stride(from: 0.05, through: 0.95, by: 0.1) {
                    for y in stride(from: 0.1, through: 0.9, by: 0.1) {
                        guard let place = sight.place(of: pin.point(CGPoint(x: size.width * x, y: size.height * y))) else { continue }
                        if CGRect(origin: .zero, size: window).contains(place) { Issue.record("朝 \(yaw)、\(pitch) 看,\(side) 还看得见,却没有画"); return }
                    }
                }
            }
        }
    }

    @Test("正前方的东西对着眼睛;窗口再小、内容再长,按钮也看得见", arguments: [CGSize(width: 640, height: 500), CGSize(width: 1100, height: 800), CGSize(width: 1300, height: 900)])
    func sitsAtEyeLevel(window: CGSize) async throws {
        let spread = Spread(top: 60, bottom: RequestBar.band, window: window), size = spread.place(of: .middle).size, line = spread.middle.y
        for name in [nil, "flights", "menu", "trip", "repair"] {
            // 什么也没要的时候,眼前最多三张卡片。
            let model = model(store: .week(someMonday))
            if let name { try model.show(fixture: name) }
            var placed: CGRect?
            let view = NSHostingView(rootView: WornFace(side: .middle, spread: spread, home: model.home, screen: model.current, confirmation: nil, isComposing: false) { placed = $0 }
                .genUI().environment(model).environment(\.scenery, .room(spread.pin(Heading(), on: .middle))).frame(width: size.width, height: size.height))
            view.frame = CGRect(origin: .zero, size: size)
            view.layoutSubtreeIfNeeded()
            for _ in 0..<50 where placed == nil { try await Task.sleep(for: .milliseconds(10)) }
            let content = try #require(placed)
            #expect(content.minY + line >= -0.5 && content.maxY + line <= size.height + 0.5, "\(name ?? "home")")
            if content.height <= 2 * min(line, size.height - line) { #expect(abs(content.midY) < 1, "\(name ?? "home")") }
        }
    }

    @Test("停在房间里的界面上没有打字的地方")
    func noFields() throws {
        #expect(RoomScene.shared != nil)
        func fields(_ view: NSView) -> Int { (view is NSTextField || view is NSTextView ? 1 : 0) + view.subviews.reduce(0) { $0 + fields($1) } }
        let model = model()
        model.display(on: .glasses)
        for screen in [nil, "flights", "menu", "trip", "repair"] {
            if let screen { try model.show(fixture: screen) }
            let view = stage(model, CGSize(width: 1100, height: 760))
            #expect(view.firstView(of: WornSceneView.self) != nil)
            #expect(fields(view) == 0)
        }
    }

    @Test("确认开着时,在房间里点一下就取消;拖着转头不算")
    func cancelsFromTheRoom() throws {
        #expect(RoomScene.shared != nil)
        let model = model()
        model.display(on: .glasses)
        try model.show(fixture: "flights")
        let whole = stage(model, CGSize(width: 1100, height: 760)), view = try #require(whole.firstView(of: WornSceneView.self))
        func send(_ type: NSEvent.EventType, across: Double = 0) throws {
            let event = try #require(NSEvent.mouseEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)?.cgEvent)
            event.setDoubleValueField(.mouseEventDeltaX, value: across)
            let next = try #require(NSEvent(cgEvent: event))
            switch type { case .leftMouseDown: view.mouseDown(with: next); case .leftMouseDragged: view.mouseDragged(with: next); default: view.mouseUp(with: next) }
        }
        model.requestConfirmation()
        #expect(model.confirmation != nil)
        for (type, across) in [(NSEvent.EventType.leftMouseDown, 0.0), (.leftMouseDragged, 60), (.leftMouseUp, 0)] { try send(type, across: across) }
        #expect(model.confirmation != nil)
        // 点的时候手抖了一点点,还是点一下,头也不动。
        let still = view.gaze.sight.heading
        for (type, across) in [(NSEvent.EventType.leftMouseDown, 0.0), (.leftMouseDragged, 2), (.leftMouseUp, 0)] { try send(type, across: across) }
        #expect(model.confirmation == nil && view.gaze.sight.heading == still)
        withExtendedLifetime(whole) {}
    }

    /// 一个从哪里开始按的地方,从窗口左下角量起。`click`:在这里点一下,该发生什么。
    struct Start: CustomTestStringConvertible, Sendable {
        var name: String
        var place: CGPoint
        var click: @MainActor @Sendable (AppModel) -> Bool
        var testDescription: String { name }

        static let all = [
            Start(name: "标题", place: CGPoint(x: 550, y: 560)) { $0.current?.state.selections["flights"] == ["YC1221"] },
            Start(name: "航班的一行", place: CGPoint(x: 550, y: 520)) { $0.current?.state.selections["flights"] == ["YF3345"] },
            Start(name: "理解条目", place: CGPoint(x: 290, y: 530)) { $0.current != nil && $0.confirmation == nil },
            Start(name: "理解条目的最右头", place: CGPoint(x: 314, y: 530)) { $0.current != nil && $0.confirmation == nil },
            Start(name: "主要按钮", place: CGPoint(x: 600, y: 293)) { $0.confirmation != nil },
            Start(name: "房间", place: CGPoint(x: 550, y: 30)) { $0.current != nil && $0.confirmation == nil },
        ]
    }

    /// 总说自己在最前面的窗口:不在最前面时,系统不把点的第一下交给界面。它放在屏幕外面,看不见。
    private final class FrontWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }

    private func window(_ model: AppModel) throws -> (NSWindow, WornSceneView) {
        #expect(RoomScene.shared != nil)
        let size = CGSize(width: 1100, height: 760)
        let window = FrontWindow(contentRect: CGRect(x: -4000, y: -4000, width: size.width, height: size.height), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = stage(model, size)
        window.orderBack(nil)
        let view = try #require(window.contentView?.firstView(of: WornSceneView.self))
        settle(view.gaze)
        return (window, view)
    }

    /// 有了鼠标的事件,系统会叫主循环停一下;测试进程的主循环一停就算正常退出,后面的测试都不跑,看着却像通过了。所以停了就接着转。
    private static let keepsRunning = Task { @MainActor in
        await withCheckedContinuation { ready in
            CFRunLoopPerformBlock(CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue) {
                ready.resume()
                while true { CFRunLoopRun() }
            }
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
    }

    /// 按下、一步一步拖、松手,像真的鼠标那样排进队列,由应用一个一个取出来发:界面自己开着小循环等事件时,也是从队列里取。
    private func play(in window: NSWindow, from place: CGPoint, steps: [CGFloat] = [], before release: () -> Void = {}) throws {
        func post(_ type: NSEvent.EventType, _ place: CGPoint, across: CGFloat = 0) throws {
            let event = try #require(NSEvent.mouseEvent(with: type, location: place, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            guard type == .leftMouseDragged else { return NSApp.postEvent(event, atStart: false) }
            // 真的鼠标还会说这一下动了多少,和是哪个窗口。
            let moved = try #require(event.cgEvent)
            moved.setDoubleValueField(.mouseEventDeltaX, value: across)
            for field in [CGEventField.mouseEventWindowUnderMousePointer, .mouseEventWindowUnderMousePointerThatCanHandleThisEvent] { moved.setIntegerValueField(field, value: Int64(window.windowNumber)) }
            NSApp.postEvent(try #require(NSEvent(cgEvent: moved)), atStart: false)
        }
        func send() throws {
            // 最后排一个记号,取到它就是前面的都送到了。
            let mark = try #require(NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, subtype: 7, data1: 0, data2: 0))
            NSApp.postEvent(mark, atStart: false)
            for _ in 0..<200 {
                guard let event = NSApp.nextEvent(matching: .any, until: Date(timeIntervalSinceNow: 0.05), inMode: .default, dequeue: true) else {
                    // 界面自己等事件的小循环可能把记号也取走了。
                    NSApp.postEvent(mark, atStart: false)
                    continue
                }
                if event.type == .applicationDefined, event.subtype.rawValue == 7 { return }
                NSApp.sendEvent(event)
            }
            Issue.record("排好的鼠标事件没有送完")
        }
        var place = place
        try post(.leftMouseDown, place)
        for step in steps {
            place.x += step
            try post(.leftMouseDragged, place, across: step)
        }
        if !steps.isEmpty {
            try send()
            release()
        }
        try post(.leftMouseUp, place)
        try send()
    }

    /// 整个视野都是界面,从哪里拖都要转得动。
    @Test("从哪里开始拖都能转头,拖着不会按到界面;点一下还是点一下,头不动", arguments: Start.all)
    func dragsFromAnywhere(start: Start) async throws {
        _ = NSApplication.shared
        await Self.keepsRunning.value
        let model = model()
        model.display(on: .glasses)
        try model.show(fixture: "flights")
        let (window, view) = try window(model), gaze = view.gaze, screen = try #require(model.current), state = screen.state
        var turned = 0.0
        try play(in: window, from: start.place, steps: [-1, -1, -1, -2, -5, -20, -20, -20, -20]) { turned = gaze.sight.heading.yaw }
        // 开头的几点用来分清是点还是拖,之后拖多少就转多少。
        #expect(turned > 80 / gaze.sight.focal && turned < 90 / gaze.sight.focal)
        settle(gaze)
        #expect(gaze.sight.heading.yaw == turned)
        #expect(model.current === screen && screen.state == state && model.confirmation == nil)
        // 头转过去以后在原来的那样东西上点一下,手抖了一点点。
        gaze.look(to: Heading())
        settle(gaze)
        try play(in: window, from: start.place, steps: [1, -1])
        #expect(gaze.sight.heading == Heading())
        #expect(start.click(model))
        window.close()
    }

    @Test("理解条目紧挨着正前方那一处,最右头也点得开、改得了")
    func opensAtTheEdge() async throws {
        _ = NSApplication.shared
        await Self.keepsRunning.value
        let model = model()
        model.display(on: .glasses)
        try model.show(fixture: "flights")
        let (window, _) = try window(model)
        #expect(model.current?.state.understanding["date"]?.value == "tomorrow")
        // 小标签到 320 为止,正前方那一处从 320 开始。刚出来时这一列还在往上挪,停稳了再点。
        try await Task.sleep(for: .seconds(1))
        try play(in: window, from: CGPoint(x: 318, y: 540))
        // 点开以后这一列换成三种说法,"后天"在最下面。
        try await Task.sleep(for: .seconds(1))
        try play(in: window, from: CGPoint(x: 318, y: 420))
        #expect(model.current?.state.understanding["date"]?.value == "after")
        window.close()
    }

    @Test("说界面在哪一边的小按钮上也能拖着转头;点一下,界面到眼前来")
    func dragsFromTheCallButton() async throws {
        _ = NSApplication.shared
        await Self.keepsRunning.value
        let model = model()
        model.display(on: .glasses)
        try model.show(fixture: "flights")
        let (window, view) = try window(model), gaze = view.gaze
        let away = Heading(yaw: 2, pitch: 0)
        gaze.look(to: away)
        settle(gaze)
        window.contentView?.layoutSubtreeIfNeeded()
        let frame = try #require(gaze.callFrame), button = CGPoint(x: frame.midX, y: 760 - frame.midY)
        var turned = 0.0
        try play(in: window, from: button, steps: [-1, -1, -1, -2, -5, -20, -20]) { turned = gaze.sight.heading.yaw - away.yaw }
        #expect(turned > 40 / gaze.sight.focal && turned < 50 / gaze.sight.focal)
        settle(gaze)
        #expect(gaze.side != nil && gaze.sight.heading.yaw == away.yaw + turned)
        try play(in: window, from: button)
        settle(gaze)
        #expect(gaze.side == nil)
        window.close()
    }

    @Test("按在确认那一张上、界面没有用上的一下,不能当成点在房间里;点房间才取消,点付款就付款")
    func keepsPaying() async throws {
        _ = NSApplication.shared
        await Self.keepsRunning.value
        let model = model()
        model.display(on: .glasses)
        try model.show(fixture: "flights")
        model.requestConfirmation()
        let (window, view) = try window(model), pay = CGPoint(x: 550, y: 372)
        // 窗口在后面时点的第一下,界面不理它,事件会一层层传给房间。
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(NSEvent.mouseEvent(with: type, location: pay, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            _ = view.route(event)
            type == .leftMouseDown ? view.mouseDown(with: event) : view.mouseUp(with: event)
        }
        #expect(model.confirmation != nil && !model.hasPassed)
        try play(in: window, from: CGPoint(x: 100, y: 400))
        #expect(model.confirmation == nil)
        model.requestConfirmation()
        settle(view.gaze)
        try play(in: window, from: pay)
        #expect(model.hasPassed)
        window.close()
    }

    @Test("指针在窗口里移来移去,头一动不动")
    func holdsStill() throws {
        #expect(RoomScene.shared != nil)
        let model = model(), size = CGSize(width: 1100, height: 760)
        model.display(on: .glasses)
        let window = NSWindow(contentRect: CGRect(x: -4000, y: -4000, width: size.width, height: size.height), styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = stage(model, size)
        let view = try #require(window.contentView?.firstView(of: WornSceneView.self)), gaze = view.gaze
        settle(gaze)
        let still = gaze.sight
        for place in [CGPoint(x: 5, y: 5), CGPoint(x: 1090, y: 750), CGPoint(x: 550, y: 380)] {
            view.mouseMoved(with: try #require(NSEvent.mouseEvent(with: .mouseMoved, location: place, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)))
            settle(gaze)
            #expect(gaze.sight == still)
        }
        window.close()
    }

    /// 房间四面都是浅的,玻璃只要垫一点点白。头转动时也一样。
    @Test("界面停在房间的哪一边,上面的字都读得清,最多垫四成白", arguments: stride(from: -180.0, to: 180, by: 20).map { $0 })
    func readable(yaw: Double) throws {
        #expect(RoomScene.shared != nil)
        let spread = Spread(top: 60, bottom: RequestBar.band, window: CGSize(width: 1300, height: 900))
        for (side, pitch) in Spread.Side.allCases.flatMap({ side in [0.0, -15].map { (side, $0) } }) {
            let pin = spread.pin(.degrees(yaw, pitch), on: side), size = spread.place(of: side).size
            for y in stride(from: 10.0, to: size.height - 80, by: 40) {
                for x in stride(from: 40.0, to: size.width - 80, by: 40) {
                    let veil = Room.veil(under: CGRect(x: x, y: y, width: 60, height: 16), pin, contrast: GlassText.small)
                    if veil > 0.4 { Issue.record("停在 \(yaw)、\(pitch),\(side) (\(x), \(y)) 要垫 \(veil)"); return }
                }
            }
        }
    }
}

private extension NSView {
    func firstView<Kind: NSView>(of type: Kind.Type) -> Kind? { self as? Kind ?? subviews.lazy.compactMap { $0.firstView(of: type) }.first }
}
