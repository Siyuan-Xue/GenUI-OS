import SwiftUI

/// 机身上的一个键:样子,和它在图纸上的位置。
struct KeyDesign {
    var art: ArtLayer
    /// 键面上的雾蓝圆点。电脑键盘上的键都一样黑,靠它认出来。
    var mark: ArtLayer?
    var frame: CGRect
}

/// Agent 键,每台设备都有一颗:手机右侧,平板顶上,手表表冠下面,电脑键盘上空格键右边带圆点的那颗。正在听的时候,键按下去一点,圆点亮起来。
struct AgentKey: View {
    @Environment(AppModel.self) private var model
    var fit: DeviceFit

    var body: some View {
        let isOn = model.listener.isOn, key = fit.design.key
        ZStack {
            DeviceArt(fit: fit, layers: [key.art])
            if let mark = key.mark {
                if isOn { Ellipse().fill(Tokens.agent.opacity(0.7)).blur(radius: 4).place(fit.place(mark.path.boundingRect).insetBy(dx: -5, dy: -2)).transition(.opacity) }
                DeviceArt(fit: fit, layers: [mark])
            }
        }
        .offset(isOn ? CGSize(width: press.width * fit.scale, height: press.height * fit.scale) : .zero)
        .animation(.micro, value: isOn)
    }

    /// 按下去往哪边陷:侧面的键往里,顶上的和键盘上的往下。
    private var press: CGSize {
        switch fit.device {
        case .phone, .watch: CGSize(width: -1.6, height: 0)
        case .tablet: CGSize(width: 0, height: 1.2)
        case .computer, .glasses: CGSize(width: 0, height: 1.6)
        }
    }
}

/// 按住 Agent 键说话,松开就停。键从正面看很小,所以按得到的地方向外多留一些。
struct AgentKeyPress: View {
    @Environment(AppModel.self) private var model
    @GestureState private var isDown = false
    var fit: DeviceFit

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).updating($isDown) { _, isDown, _ in isDown = true })
            // GenUI 不在最前面时,第一下按下去也算数。
            .allowsWindowActivationEvents(true)
            // 不管手势怎么结束的,松开都会停。
            .onChange(of: isDown) { _, isDown in isDown ? model.listen(isHeld: true) : model.listener.stop() }
            .help(SystemText.mac.pick("按住 Agent 键说话", "Hold the Agent key to speak"))
            .accessibilityElement()
            .accessibilityLabel(SystemText.mac.pick("Agent 键", "Agent key"))
            .accessibilityAddTraits(.isButton)
            .accessibilityValue(model.listener.isOn ? SystemText.mac.listening : "")
            .accessibilityAction { model.toggleListening() }
            .place(area)
    }

    /// 手机和手表的往右多留,平板的往上多留,都留在设备外面,不挡屏幕。
    private var area: CGRect {
        let frame = fit.place(fit.design.key.frame)
        return switch fit.device {
        case .phone, .watch: CGRect(x: frame.minX - 2, y: frame.minY - 6, width: frame.width + 22, height: frame.height + 12)
        case .tablet: CGRect(x: frame.minX - 6, y: frame.minY - 14, width: frame.width + 12, height: frame.height + 16)
        case .computer, .glasses: frame.insetBy(dx: -6, dy: -8)
        }
    }
}

/// 手表的表冠:点一下把眼前的收起来,在上面滚动就是转它。
struct Crown: View {
    @Environment(AppModel.self) private var model
    var fit: DeviceFit

    var body: some View {
        let frame = fit.place(DeviceTokens.crown)
        ScrollCatcher(scroll: { WatchList.scroll(by: -$0.scrollingDeltaY * ($0.hasPreciseScrollingDeltas ? 1 : 12)) }, press: model.putAway)
            .help(SystemText.mac.putAway)
            .accessibilityElement()
            .accessibilityLabel(SystemText.mac.putAway)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, model.putAway)
            .place(frame.insetBy(dx: -4, dy: -4))
    }
}

/// 手表屏幕上的那一列。转表冠、按上下键时,从外面滚动它。
@MainActor
enum WatchList {
    static func scroll(by distance: CGFloat, isAnimated: Bool = false) {
        guard let list = NSApp.mainScene?.contentView.flatMap(find), let content = list.documentView else { return }
        let view = list.contentView, top = -list.contentInsets.top
        let y = max(top, min(view.bounds.origin.y + distance, content.frame.height - view.bounds.height + list.contentInsets.bottom))
        NSAnimationContext.runAnimationGroup { context in
            context.duration = isAnimated ? Tokens.durUi : 0
            view.animator().setBoundsOrigin(CGPoint(x: view.bounds.origin.x, y: y))
        }
        list.reflectScrolledClipView(view)
    }

    private static func find(_ view: NSView) -> NSScrollView? {
        if let view = view as? NSScrollView, (view.documentView?.frame.height ?? 0) > view.contentSize.height + 1 { return view }
        return view.subviews.lazy.compactMap(find).first
    }
}

/// 只接滚动,需要时也接按下。其他的事件穿过去,归下面的按钮和手势。
/// 没有说滚了做什么时,交给外面滚动的那一页:盖在自己也会滚的东西上(比如一小张地图),整页才滚得动。
struct ScrollCatcher: NSViewRepresentable {
    var scroll: ((NSEvent) -> Void)?
    var press: (() -> Void)?

    func makeNSView(context: Context) -> Catcher { Catcher() }

    func updateNSView(_ view: Catcher, context: Context) { (view.scroll, view.press) = (scroll, press) }

    final class Catcher: NSView {
        var scroll: ((NSEvent) -> Void)?
        var press: (() -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard press != nil || NSApp.currentEvent?.type == .scrollWheel else { return nil }
            return super.hitTest(point)
        }

        override func scrollWheel(with event: NSEvent) { if let scroll { scroll(event) } else { super.scrollWheel(with: event) } }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {}
        override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { press?() } }
    }
}

/// 键盘上的一个键,画面上看不见。同样的事在设备上都有看得见的做法,所以旁白不读它。
struct KeyPress: View {
    var key: KeyEquivalent
    var modifiers: EventModifiers
    var action: () -> Void

    init(_ key: KeyEquivalent, _ modifiers: EventModifiers = [], action: @escaping () -> Void) { (self.key, self.modifiers, self.action) = (key, modifiers, action) }

    var body: some View {
        Button("", action: press).buttonStyle(.plain).keyboardShortcut(key, modifiers: modifiers).opacity(0).allowsHitTesting(false).accessibilityHidden(true)
    }

    /// 方向键系统先问这里,再问文字框。写了字时让回去,光标才动得了。
    private func press() {
        if [.leftArrow, .rightArrow, .upArrow, .downArrow].contains(key), let editor = TypingFirst.editor, !editor.string.isEmpty, let event = NSApp.currentEvent, event.type == .keyDown {
            editor.keyDown(with: event)
        } else { action() }
    }
}
