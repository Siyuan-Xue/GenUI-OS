import GenUICore
import SwiftUI

/// 窗口里摆什么:一台设备,或者戴着眼镜看到的。
struct Stage: View {
    var device: Device
    var home: Home
    var screen: ScreenModel?
    var confirmation: ScreenState.Confirmation?
    var isComposing = false
    /// 设备底下要空出多高,给右下角打字的那一条。
    var strip: CGFloat = 0

    var body: some View {
        ZStack {
            if let design = device.design {
                DeviceStage(device: device, design: design, home: home, screen: screen, confirmation: confirmation, isComposing: isComposing)
                    .safeAreaPadding(.bottom, strip)
                    .transition(.opacity)
            } else {
                WornStage(home: home, screen: screen, confirmation: confirmation, isComposing: isComposing)
                    // 转头时界面会经过右下角,所以底下总是空出那一条,两样东西不叠在一起。
                    .safeAreaPadding(.bottom, RequestBar.band)
                    .transition(.opacity)
            }
        }
    }
}

/// 戴着眼镜往外看:一整间房间铺满窗口,GenUI 要给人看的东西直接停在房间里,没有一块屏幕(见 `WornFace`)。
/// 什么也没要的时候,眼前最多三张卡片。
/// 按住画面拖动,头就转过去;界面留在原地。转到看不见它时,边上有一个小按钮说它在哪一边,按一下它就到眼前。
struct WornStage: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isSpoken
    @State private var gaze = Gaze()
    @State private var isReady = RoomScene.isReady
    var home: Home
    var screen: ScreenModel?
    var confirmation: ScreenState.Confirmation?
    var isComposing = false

    var body: some View {
        GeometryReader { proxy in
            let edges = proxy.safeAreaInsets
            let whole = CGSize(width: proxy.size.width + edges.leading + edges.trailing, height: proxy.size.height + edges.top + edges.bottom)
            let spread = Spread(top: edges.top + Tokens.s2, bottom: edges.bottom, window: whole)
            ZStack(alignment: .topLeading) {
                // 房间还没读好时是一片雾,读好了从雾里显出来。
                Tokens.mist100
                if isReady {
                    WornScene(gaze: gaze, spread: spread, heading: gaze.pin.heading, home: home, screen: screen, confirmation: confirmation, isComposing: isComposing).transition(.opacity)
                }
                LensRim()
                if let title { CallButton(gaze: gaze, title: title, insets: edges).genUI() }
                LookKeys(gaze: gaze)
            }
            .ignoresSafeArea()
            .onChange(of: whole, initial: true) { gaze.resize(to: whole) }
        }
        .task {
            await RoomScene.load()
            withAnimation(.easeOut(duration: Tokens.durUi)) { isReady = true }
        }
        .onChange(of: reduceMotion, initial: true) { gaze.isCalm = reduceMotion }
        .onChange(of: isSpoken, initial: true) { gaze.staysInFront = isSpoken }
        // 换了界面、开始说话、要确认付款时,它自己到眼前来,不用去找。
        .onChange(of: screen?.id) { gaze.call(ifBelow: 0.6) }
        .onChange(of: isComposing) { gaze.call(ifBelow: 0.6) }
        // 确认的那一张要整个看得见。
        .onChange(of: confirmation == nil) { _, isClosed in if !isClosed { gaze.call(ifBelow: 0.9) } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Device.glasses.name)
        // 标题直接写在画面上,房间深浅不一,读不清;戴着的时候不写。
        .toolbar(removing: .title)
    }

    /// 停在房间里的是什么。眼前什么也没有时,也就没有要叫过来的。
    private var title: String? {
        if isComposing, !app.words.isEmpty { return app.words }
        guard let screen else { return isComposing ? home.text.speak : home.worn.first?.title }
        let title = screen.state.resolve(screen.state.blueprint.title)
        return title.isEmpty ? screen.asked : title
    }
}

/// 方向键也能转头。输入栏里写了字时,方向键归输入栏。
private struct LookKeys: View {
    var gaze: Gaze

    var body: some View {
        ZStack {
            KeyPress(.leftArrow) { gaze.turn(by: .degrees(-18, 0)) }
            KeyPress(.rightArrow) { gaze.turn(by: .degrees(18, 0)) }
            KeyPress(.upArrow) { gaze.turn(by: .degrees(0, 12)) }
            KeyPress(.downArrow) { gaze.turn(by: .degrees(0, -12)) }
        }
        .frame(width: 0, height: 0)
    }
}

/// 界面不在眼前时才有:在它的那一边,写着是什么。按一下,界面到眼前来。
private struct CallButton: View {
    var gaze: Gaze
    var title: String
    var insets: EdgeInsets

    var body: some View {
        ZStack {
            if let side = gaze.side {
                Button { gaze.call() } label: {
                    HStack(spacing: Tokens.s2) {
                        if side != .trailing { arrow(side) }
                        Text(title).type(Tokens.tLabel).lineLimit(1).frame(maxWidth: 180).fixedSize()
                        if side == .trailing { arrow(side) }
                    }
                    .padding(.horizontal, Tokens.s4)
                    .frame(height: 40)
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                // 这是 GenUI 的东西,玻璃和界面上的一样透明。它跟着头走,后面一直在变,所以垫的白不去现算,固定垫这么多:
                // 整间房间最深的地方(桌上的笔、柜子底下)也有 4.7:1。
                .glass(Capsule(style: .continuous), isInteractive: true)
                .background(.white.opacity(0.28), in: Capsule(style: .continuous))
                .help(SystemText.mac.pick("到眼前来", "Bring it here"))
                .accessibilityLabel(SystemText.mac.pick("把\(title)叫到眼前", "Bring \(title) here"))
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { gaze.callFrame = $0 }
                .onDisappear { gaze.callFrame = nil }
                .padding(Tokens.s5)
                .padding(insets)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment(side))
                .transition(.opacity)
                .id(side)
            }
        }
        .animation(.glide, value: gaze.side)
    }

    private func arrow(_ side: Edge) -> some View {
        let symbol = switch side { case .leading: "chevron.left"; case .trailing: "chevron.right"; case .top: "chevron.up"; case .bottom: "chevron.down" }
        return Image(systemName: symbol).symbol(13, .semibold).accessibilityHidden(true)
    }

    private func alignment(_ side: Edge) -> Alignment {
        switch side {
        case .leading: .leading
        case .trailing: .trailing
        case .top: .top
        case .bottom: .bottom
        }
    }
}
