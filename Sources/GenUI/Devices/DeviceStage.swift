import GenUICore
import SwiftUI

/// 窗口里摆着一台设备,界面在它的屏幕上运行,像 Xcode 里的模拟器。窗口多大都行,设备按比例缩放,整台都看得见。
/// GenUI 的一切都在设备上:屏幕、机身上的键。设备外面什么也不画。
struct DeviceStage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var isWindowActive
    /// 界面已经在哪种设备上了。刚换过去的那一刻,还是原来的那种。
    @State private var shownOn: Device?
    var device: Device
    var design: BodyDesign
    var home: Home
    /// 没有时是主屏幕。
    var screen: ScreenModel?
    var confirmation: ScreenState.Confirmation?
    /// 手表上正在说,或者说完了还没发出去。
    var isComposing = false

    var body: some View {
        GeometryReader { proxy in
            let fit = Self.fit(device, design, in: proxy.size)
            ZStack {
                ZStack {
                    DeviceArt(fit: fit, layers: design.shadow + design.back)
                    AgentKey(fit: fit)
                }
                .id(device)
                // 电脑的键盘从屏幕盖后面滑下来。
                .transition(.handover(from: device == .computer && !reduceMotion ? -36 : 0))
                DeviceBody(fit: fit) { face(fit) }
                    // 减弱动态效果时,机身不变形,直接淡入淡出。
                    .id(reduceMotion ? device : nil)
                    .transition(.opacity)
                DeviceArt(fit: fit, layers: design.front)
                    .id(device)
                    .transition(.handover)
                if device == .watch { Crown(fit: fit) }
                AgentKeyPress(fit: fit).id(device)
            }
        }
        .onChange(of: device, initial: true) { shownOn = device }
    }

    /// 电脑的键盘面比屏幕盖宽,占的地方最大,四周只留一点边,屏幕才够大。
    static func fit(_ device: Device, _ design: BodyDesign, in area: CGSize) -> DeviceFit {
        DeviceFit(device, design, in: CGRect(origin: .zero, size: area).insetBy(dx: device == .computer ? 12 : 28, dy: 16))
    }

    /// 屏幕上的内容按设备的点数排版。电脑、平板、手机只会缩小,整个缩放就行;
    /// 手表要放大,由它自己按倍数排版,字才清楚(见 `zoom`)。
    private func face(_ fit: DeviceFit) -> some View {
        let zoom = device == .watch ? fit.pointScale : 1
        return Group {
            if device == .watch {
                WatchFace(home: home, screen: screen, confirmation: confirmation, isComposing: isComposing)
            } else {
                ScreenFace(home: home, screen: screen, confirmation: confirmation, isComposing: isComposing).safeAreaInset(edge: .top, spacing: 0) { StatusBar(device: device, points: fit.points) }
            }
        }
        .genUI()
        .environment(\.isWindowActive, isWindowActive)
        .environment(\.zoom, zoom)
        .environment(\.host, device)
        .environment(\.isCarriedOver, shownOn != nil && shownOn != device)
        .environment(\.wallCrop, device.wallCrop)
        .frame(width: fit.points.width * zoom, height: fit.points.height * zoom)
        .scaleEffect(fit.pointScale / zoom)
        .fillsScreen(of: fit)
        .id(device)
        .transition(.cover)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(device.name)
    }
}

private extension AnyTransition {
    /// 换设备时屏幕上的界面:新的很快盖上来,两份字只重叠一小会儿;旧的等它盖住了再消失,中间不露出底下的黑玻璃。
    @MainActor static var cover: AnyTransition {
        .asymmetric(insertion: .opacity.animation(.easeOut(duration: Tokens.durMicro)), removal: .opacity.animation(.easeIn(duration: Tokens.durUi)))
    }

    /// 换设备时机身外面的部分(影子、键盘、表带):旧的先淡出,新的接着出来,和机身一起停下。
    @MainActor static var handover: AnyTransition { handover(from: 0) }

    @MainActor static func handover(from offset: CGFloat) -> AnyTransition {
        let moved = AnyTransition.opacity.combined(with: .offset(y: offset))
        return .asymmetric(insertion: moved.animation(.easeOut(duration: Tokens.durUi).delay(Tokens.durMicro)), removal: moved.animation(.easeOut(duration: Tokens.durMicro)))
    }
}

/// 顶上的时间、无线网和电量;手机多一个信号,电脑和平板不打电话,没有它。手机上让开屏幕的大圆角;电脑和平板的圆角小,靠边一些。
struct StatusBar: View {
    var device: Device
    /// 屏幕有多大(点)。
    var points: CGSize

    var body: some View {
        let isPhone = device == .phone
        let (margin, drop): (CGFloat, CGFloat) = device == .computer ? (32, 2) : device == .tablet ? (34, 6) : (30, 4)
        HStack(spacing: 6) {
            Clock().font(.system(size: isPhone ? 17 : device == .tablet ? 16 : 15, weight: .semibold))
                .inked(ink(at: margin + 20, drop))
                .frame(width: isPhone ? 126 : nil)
            Spacer()
            HStack(spacing: 6) {
                if isPhone { StatusSymbol(icon: DeviceTokens.signal, height: 12.5) }
                StatusSymbol(icon: DeviceTokens.wifi, height: 12.5)
                StatusSymbol(icon: DeviceTokens.battery, height: 13)
            }
            .foregroundStyle(ink(at: points.width - margin - 40, drop))
            .accessibilityHidden(true)
        }
        .padding(.leading, isPhone ? 0 : margin)
        .padding(.trailing, margin)
        .frame(height: isPhone ? 54 : 44)
        .offset(y: drop)
    }

    /// 壁纸在这里是深是浅,决定用墨黑还是白。
    private func ink(at x: CGFloat, _ drop: CGFloat) -> Color {
        let place = CGRect(x: x - 40, y: 14 + drop, width: 80, height: 18)
        return Wallpaper.isDark(in: place, of: points, crop: device.wallCrop) ? Tokens.textOnInk : Tokens.text1
    }
}

/// 状态栏上的一个图标。
struct StatusIcon {
    struct Part {
        /// 轮廓上的点,x、y 依次排。
        var points: String
        var opacity = 1.0
        var isLine = false
    }

    var size: CGSize
    var parts: [Part]
}

private struct StatusSymbol: View {
    var icon: StatusIcon
    var height: CGFloat

    var body: some View {
        let scale = height / icon.size.height
        Canvas { context, _ in
            context.scaleBy(x: scale, y: scale)
            for part in icon.parts {
                let values = part.points.split(separator: " ").compactMap { Double($0) }
                let path = Path { path in
                    path.addLines(stride(from: 0, to: values.count - 1, by: 2).map { CGPoint(x: values[$0], y: values[$0 + 1]) })
                    path.closeSubpath()
                }
                context.opacity = part.opacity
                if part.isLine { context.stroke(path, with: .foreground, lineWidth: 1) } else { context.fill(path, with: .foreground) }
            }
        }
        .frame(width: icon.size.width * scale, height: height)
    }
}

/// 现在几点。
struct Clock: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Text(model.now.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())).monospacedDigit()
    }
}
