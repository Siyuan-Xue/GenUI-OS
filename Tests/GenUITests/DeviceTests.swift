import AppKit
import GenUIAgent
@testable import GenUICore
import SwiftUI
import Testing
@testable import GenUI

/// 换设备只换外壳和排法。都用假的回答。
@MainActor @Suite("换设备")
struct DeviceTests {
    private let defaults = MemoryDefaults()
    private let replay = Replay([.answer(Prompt.example("pottery"))], pause: .milliseconds(5))

    private func model(ear: ScriptedEar = ScriptedEar([]), store: MemoryStore = MemoryStore()) -> AppModel {
        AppModel(keys: MemoryKeyStore("replay"), fake: replay, ear: ear, defaults: defaults, store: store, clock: { someMonday })
    }

    @Test("第一次打开是手机,以后是上次选的")
    func remembers() {
        let first = model()
        #expect(first.device == .phone)
        first.display(on: .watch)
        #expect(model().device == .watch)
    }

    @Test("收起来:做过的事都记得,没做完的摆在最上面,再打开时不重新画;确认开着时收不了")
    func home() async throws {
        let model = model()
        for _ in 0..<3 {
            model.putAway()
            model.words = "周末想学做陶，两个人"
            model.ask()
            for _ in 0..<300 where model.current?.isWorking != false { try await Task.sleep(for: .milliseconds(10)) }
        }
        let last = try #require(model.current)
        last.update { $0.select("b", in: "classes") }
        model.putAway()
        #expect(model.current == nil)
        #expect(model.memory.things.count == 3)
        let lead = try #require(model.home.lead)
        #expect(lead.reason == .unfinished)
        #expect(lead.action == .open(last.id))
        #expect(lead.detail?.contains("拉坯体验") == true)
        model.open(lead)
        #expect(model.current?.id == last.id)
        #expect(model.current?.state.selectedItems("classes").map(\.id) == ["b"])
        #expect(await replay.requests.count == 3)
        model.requestConfirmation()
        try #require(model.confirmation != nil)
        model.putAway()
        #expect(model.current?.id == last.id)
    }

    @Test("生成到一半收起来:接着画完,主屏幕上找得到,眼镜上就摆它")
    func homeWhileWorking() async throws {
        let model = model()
        model.words = "周末想学做陶，两个人"
        model.ask()
        let screen = try #require(model.current)
        model.putAway()
        #expect(model.home.lead?.reason == .working)
        #expect(model.home.lead?.action == .open(screen.id))
        #expect(model.home.worn.first?.id == model.home.lead?.id)
        for _ in 0..<300 where screen.isWorking { try await Task.sleep(for: .milliseconds(20)) }
        #expect(screen.phase == .ready)
        #expect(model.current == nil)
        #expect(model.home.lead?.action == .open(screen.id))
        #expect(await replay.requests.count == 1)
    }

    @Test("打字代替说话的那一条在窗口右下角:碰不到设备时不占地方,会碰到时才空出一条", arguments: [CGSize(width: 640, height: 500), CGSize(width: 800, height: 800), CGSize(width: 1100, height: 800), CGSize(width: 1700, height: 560), CGSize(width: 1700, height: 1000)])
    func barStaysClear(window: CGSize) {
        let device = Device.watch, design = DeviceTokens.watch
        func isTouched(_ area: CGSize) -> Bool {
            let fit = DeviceStage.fit(device, design, in: area), gap = RequestBar.margin
            return fit.touches(CGRect(x: window.width - 280 - gap * 2, y: window.height - 40 - gap * 2, width: 280 + gap * 2, height: 40 + gap * 2))
        }
        let strip = RequestBar.strip(in: window) { DeviceStage.fit(device, design, in: window).touches($0) }
        #expect((strip > 0) == isTouched(window))
        #expect(!isTouched(CGSize(width: window.width, height: window.height - strip)))
        // 平常大小的窗口里,设备用得上整个高度。
        if window.width == 1100 { #expect(strip == 0) }
    }

    @Test("换遍每一种设备:同一个界面,选的、改的、写的都在,也没有再请模型画")
    func keepsState() async throws {
        let model = model()
        try model.show(fixture: "menu")
        let screen = try #require(model.current)
        screen.update { state in
            if let choice = state.glances.first(where: { $0.kind == .item && !$0.isOn })?.choice { state.pick(choice) }
            state.steppers["tableware"] = 4
        }
        model.words = "再加一碗米饭"
        let state = screen.state, words = model.words
        for device in Device.allCases {
            model.display(on: device)
            #expect(model.current === screen)
            #expect(screen.state == state)
            #expect(model.words == words)
        }
        #expect(await replay.requests.isEmpty)
    }

    @Test("五种设备当一台用:主屏幕同一份,写到一半的话和照片、正在听、看到哪一条都在")
    func actsAsOne() async throws {
        let ear = ScriptedEar([.listening, .heard("周末想学做陶", isFinal: false)]), model = model(ear: ear, store: .week(someMonday))
        let home = model.home
        for device in Device.allCases {
            model.display(on: device)
            #expect(model.home == home)
        }

        model.display(on: .phone)
        let picture = NSImage(size: CGSize(width: 40, height: 30), flipped: false) { NSColor.gray.setFill(); $0.fill(); return true }
        model.add([.image(try #require(picture.tiffRepresentation))])
        for _ in 0..<300 where model.photos.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        model.listen()
        for _ in 0..<300 where model.words.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        let photos = model.photos
        try #require(photos.count == 1)
        for device in Device.allCases {
            model.display(on: device)
            #expect(model.words == "周末想学做陶")
            #expect(model.photos == photos)
            #expect(model.listener.isOn)
            #expect(model.isComposing == !device.canType)
        }
        #expect(ear.starts == 1)
        #expect(await replay.requests.isEmpty)
    }

    @Test("看到哪一条,换了设备接着看;动过哪一条也算;换了界面从头看")
    func keepsPlace() throws {
        let model = model()
        try model.show(fixture: "trip")
        let screen = try #require(model.current)
        model.look(at: "friends/liu")
        model.display(on: .watch)
        #expect(model.spot == AppModel.Spot(screen: "trip", item: "friends/liu") && screen.state.glances.contains { $0.id == "friends/liu" })

        try model.show(fixture: "menu")
        #expect(model.spot?.screen != model.current?.id)
        model.current?.update(at: "dishes/mushroom") { $0.select("mushroom", in: "dishes") }
        #expect(model.spot == AppModel.Spot(screen: "menu", item: "dishes/mushroom"))
    }

    @Test("同一条在另一种设备上排在第几:一样的编号,不然就是所在的那一块,或者里面的第一条")
    func findsPlace() {
        let ids = ["friends/me", "friends/zhou", "tip", "expenses/inn"]
        #expect(AppModel.Spot.find("friends/zhou", in: ids) == 1)
        #expect(AppModel.Spot.find("expenses", in: ids) == 3)
        #expect(AppModel.Spot.find("nothing", in: ids) == nil)
        let map = PageMap()
        map.middles = ["friends/me": 100, "friends/zhou": 180, "picture": 260, "tip": 400]
        #expect(map.nearest(to: 250, among: ids) == "friends/zhou")
        #expect(PageMap().nearest(to: 250, among: ids) == nil)
    }

    @Test("玻璃下面垫多少白:浅的地方不垫,深的地方垫到字刚好读得清,再深也不超过四成", arguments: [Device.computer, .tablet, .phone, .watch])
    func veil(device: Device) throws {
        let screen = try #require(device.design).screen.size, crop = device.wallCrop
        func veil(_ place: CGRect, _ contrast: Double = GlassText.small) -> Double { Wallpaper.veil(under: place, of: screen, crop: crop, contrast: contrast) }
        // 左上角是最浅的一块:时间、问候和第一张卡片的开头都在这里。
        #expect(veil(CGRect(x: screen.width * 0.1, y: screen.height * 0.1, width: screen.width * 0.2, height: screen.height * 0.12)) == 0)
        let all = stride(from: 0.0, to: 1, by: 0.05).flatMap { x in stride(from: 0.0, to: 1, by: 0.04).map { veil(CGRect(x: x * screen.width, y: $0 * screen.height, width: 20, height: 16)) } }
        #expect((all.max() ?? 1) > 0)
        #expect((all.max() ?? 1) <= 0.4)
        // 大标题要求低,垫得不会更多。
        let dark = CGRect(x: screen.width * 0.5, y: screen.height * 0.7, width: 60, height: 20)
        #expect(veil(dark, GlassText.large) <= veil(dark))
        // 要留意的字比墨黑浅,底下要更亮;垫得再多也还看得出是玻璃。
        #expect(Wallpaper.warning > 1 && veil(dark, GlassText.small * Wallpaper.warning) >= veil(dark))
        #expect(veil(CGRect(x: screen.width * 0.1, y: screen.height * 0.2, width: screen.width * 0.4, height: 24), GlassText.large * Wallpaper.warning) < 0.3)
    }

    @MainActor @Observable
    final class Swap {
        var device: Device
        @ObservationIgnored var places: [Device: CGRect] = [:]
        init(_ device: Device) { self.device = device }
    }

    /// 只有机身和一块空的屏幕。旧的屏幕故意留得久一些,变完形时它还在。
    private struct SwapView: View {
        var swap: Swap

        var body: some View {
            let device = swap.device, fit = DeviceStage.fit(device, device.design!, in: CGSize(width: 1100, height: 760))
            DeviceBody(fit: fit) {
                Color.white
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { swap.places[device] = $0 }
                    .fillsScreen(of: fit)
                    .id(device)
                    .transition(.opacity.animation(.linear(duration: 20)))
            }
            .frame(width: 1100, height: 760)
        }
    }

    @Test("换设备时,旧的界面跟着屏幕一起变形,正好铺满新的屏幕,大机身里不会有一小块旧界面", arguments: [Device.phone, .watch, .computer, .tablet], [Device.computer, .phone])
    func fillsTheNewScreen(old: Device, new: Device) async throws {
        guard old != new else { return }
        func screen(_ device: Device) -> CGRect { DeviceStage.fit(device, device.design!, in: CGSize(width: 1100, height: 760)).screen }
        func isClose(_ one: CGFloat, _ other: CGFloat) -> Bool { abs(one - other) < 1 }
        let swap = Swap(old)
        let window = NSWindow(contentRect: CGRect(x: -4000, y: -4000, width: 1100, height: 760), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SwapView(swap: swap))
        window.orderBack(nil)
        defer { window.close() }
        for _ in 0..<200 where swap.places[old] == nil { try await Task.sleep(for: .milliseconds(20)) }
        let start = try #require(swap.places[old])
        #expect(isClose(start.width, screen(old).width) && isClose(start.minY, screen(old).minY))
        withAnimation(.linear(duration: 0.2)) { swap.device = new }
        /// 按自己的比例铺满:一边正好,另一边不短;顶边对齐,左右居中。
        func fills() -> Bool {
            guard let place = swap.places[old] else { return false }
            let target = screen(new), scale = max(target.width / screen(old).width, target.height / screen(old).height)
            return isClose(place.width, screen(old).width * scale) && isClose(place.height, screen(old).height * scale) && isClose(place.minY, target.minY) && isClose(place.midX, target.midX)
        }
        for _ in 0..<300 where !fills() { try await Task.sleep(for: .milliseconds(20)) }
        #expect(fills(), "旧的界面停在 \(swap.places[old] ?? .zero),屏幕在 \(screen(new))")
        let arrived = try #require(swap.places[new])
        #expect(isClose(arrived.width, screen(new).width) && isClose(arrived.minY, screen(new).minY) && isClose(arrived.midX, screen(new).midX))
    }

    @Test("画到一半换设备:接着画完,只请求了一次")
    func keepsWork() async throws {
        let model = model()
        model.words = "周末想学做陶，两个人"
        model.ask()
        let screen = try #require(model.current)
        for device in Device.allCases {
            model.display(on: device)
            try await Task.sleep(for: .milliseconds(10))
        }
        for _ in 0..<300 where screen.isWorking { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.current === screen)
        #expect(screen.phase == .ready)
        #expect(await replay.requests.count == 1)
    }

    @Test("确认开着时换设备:内容不变,按下以后只算一次")
    func keepsConfirmation() async throws {
        let model = model()
        try model.show(fixture: "flights")
        model.requestConfirmation()
        let confirmation = try #require(model.confirmation)
        model.display(on: .watch)
        #expect(model.confirmation == confirmation)
        model.pass()
        model.display(on: .glasses)
        #expect(model.hasPassed)
        // 已经按下了,不能再取消,也不能再按一次。
        model.cancelConfirmation()
        model.pass()
        #expect(model.confirmation == confirmation)
        for _ in 0..<150 where model.confirmation != nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.confirmation == nil)
        #expect(!model.hasPassed)
        // 付完了,界面自己收起来;往回看得到。
        #expect(model.current == nil)
        model.back()
        #expect(model.current?.state.completed == .payment)
    }

    @Test("窗口多大都行:整台设备都在里面,屏幕不变形", arguments: [Device.computer, .tablet, .phone, .watch])
    func fits(device: Device) throws {
        let design = try #require(device.design)
        for size in [CGSize(width: 640, height: 480), CGSize(width: 1100, height: 720), CGSize(width: 1600, height: 900), CGSize(width: 700, height: 1400)] {
            let slot = CGRect(origin: .zero, size: size).insetBy(dx: 24, dy: 16), fit = DeviceFit(device, design, in: slot)
            #expect(slot.insetBy(dx: -1, dy: -1).contains(fit.outline))
            #expect(fit.outline.insetBy(dx: -1, dy: -1).contains(fit.screen))
            #expect(abs(fit.screen.width / fit.screen.height - design.screen.width / design.screen.height) < 0.001)
            #expect(abs(fit.screen.width - design.screen.width * fit.scale) < 0.01)
        }
    }

    @Test("电脑缩小以后换成“更大文字”,字一直看得清;别的设备不换")
    func keepsTextReadable() {
        let computer = DeviceTokens.computer, usual = DeviceFit(.computer, computer, in: CGRect(x: 0, y: 0, width: 1576, height: 860))
        #expect(usual.points == computer.screen.size)
        let small = DeviceFit(.computer, computer, in: CGRect(x: 0, y: 0, width: 1076, height: 700))
        #expect(small.points.width == 1024)
        #expect(abs(small.points.width / small.points.height - computer.screen.width / computer.screen.height) < 0.001)
        // 默认窗口里,正文 16 点的字不小于 12 点。
        #expect(16 * small.pointScale > 12)
        #expect(DeviceFit(.tablet, DeviceTokens.tablet, in: CGRect(x: 0, y: 0, width: 400, height: 400)).points == DeviceTokens.tablet.screen.size)
    }
}
