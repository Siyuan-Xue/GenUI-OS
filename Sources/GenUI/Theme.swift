import SwiftUI

/// 一档字号。数值在 Design/Tokens.swift。
struct TypeToken {
    enum Face { case display, displayNum, cn }
    var size: CGFloat
    var weight: Font.Weight
    var lineHeight: CGFloat
    var face: Face

    /// 系统字体的数字和字母是 San Francisco,中文是苹方,正是设计系统要的搭配。
    func font(size custom: CGFloat? = nil, latin: Bool = false) -> Font {
        let size = custom ?? size
        return switch face {
        case .cn: .system(size: size, weight: weight)
        case .displayNum: .system(size: size, weight: weight, design: .serif)
        case .display: latin ? .system(size: size, weight: weight, design: .serif) : .custom("Songti SC", size: size).weight(weight)
        }
    }

    /// 行与行之间另加的距离。
    var lineSpacing: CGFloat { max(0, size * (lineHeight - 1.2)) }
}

extension View {
    func type(_ token: TypeToken, _ color: Color = Tokens.text1) -> some View {
        modifier(Typed(token: token, color: color))
    }

    /// 字的颜色。
    /// 墨黑的字会告诉下面的玻璃自己在哪里(见 Glass.swift)。`isLarge`:大标题,不用那么高的对比度。
    func inked(_ color: Color, isLarge: Bool = false) -> some View {
        let isOnInk = color == Tokens.textOnInk || color == Tokens.textOnInk2 || color == Tokens.warningOnInk, needed = isLarge ? GlassText.large : GlassText.small
        // 要留意的字比墨黑浅,底下要亮这么多倍才一样清楚。
        return foregroundStyle(color).readable(isOnInk ? 0 : color == Tokens.warning ? needed * Wallpaper.warning : needed)
    }

    /// 图标的大小。
    func symbol(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        modifier(Typed(token: TypeToken(size: size, weight: weight, lineHeight: 1, face: .cn), color: nil))
    }

    /// 要几行就占几行。不这样写,页面放不下时系统会把话截成一行。
    func wrapsFully() -> some View { fixedSize(horizontal: false, vertical: true) }
}

private struct Typed: ViewModifier {
    @Environment(\.zoom) private var zoom
    var token: TypeToken
    var color: Color?

    func body(content: Content) -> some View {
        let text = content.font(token.font(size: token.size * zoom)).lineSpacing(token.lineSpacing * zoom)
        if let color { text.inked(color, isLarge: token.size >= 24 || color == Tokens.warning && token.size * zoom >= GlassText.bold) } else { text }
    }
}

/// 圆角矩形:每个角是一段四次超椭圆,和直边相接处曲率为零;而且圆角不超过短边的 38%,四条直边一定看得见(机身放宽到一半)。
struct SoftRect: InsettableShape {
    var radius: CGFloat
    /// 下面两个角和上面不一样时。
    var below: CGFloat?
    var inset: CGFloat = 0
    var limit: CGFloat = 0.38
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(radius, below ?? radius) }
        set { (radius, below) = (newValue.first, below == nil ? nil : newValue.second) }
    }

    /// 向里、向外一圈,边要一样宽,圆角就要多变这么多倍:四次超椭圆在拐角处离顶点比圆弧近。
    static let growth: CGFloat = 1.84

    static func body(_ radius: CGFloat, below: CGFloat? = nil) -> SoftRect { SoftRect(radius: radius, below: below ?? radius, limit: 0.5) }

    static let card = SoftRect(radius: Tokens.rCard)
    static let inset = SoftRect(radius: Tokens.rInset)

    func path(in rect: CGRect) -> Path {
        let largest = limit * min(rect.width, rect.height), rect = rect.insetBy(dx: inset, dy: inset)
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let (above, below) = (max(0, min(radius, largest) - Self.growth * inset), max(0, min(below ?? radius, largest) - Self.growth * inset))
        return Path { path in
            /// 每个角两段三次曲线,在 45° 处相接;和超椭圆最多差圆角的万分之三。
            /// `corner`:没有圆角时的顶点;`from`、`to`:从顶点指向来的那条边和去的那条边。
            func turn(_ corner: CGPoint, _ from: CGVector, _ to: CGVector, _ r: CGFloat) {
                let middle = r * (1 - pow(0.5, 0.25)), near = r * (1 - 0.39), bend = r * 0.168
                func at(_ a: CGFloat, _ b: CGFloat) -> CGPoint { CGPoint(x: corner.x + from.dx * a + to.dx * b, y: corner.y + from.dy * a + to.dy * b) }
                path.addLine(to: at(r, 0))
                path.addCurve(to: at(middle, middle), control1: at(near, 0), control2: at(middle + bend, middle - bend))
                path.addCurve(to: at(0, r), control1: at(middle - bend, middle + bend), control2: at(0, near))
            }
            let (left, right, up, down) = (CGVector(dx: -1, dy: 0), CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: -1), CGVector(dx: 0, dy: 1))
            path.move(to: CGPoint(x: rect.minX + above, y: rect.minY))
            turn(CGPoint(x: rect.maxX, y: rect.minY), left, down, above)
            turn(CGPoint(x: rect.maxX, y: rect.maxY), up, left, below)
            turn(CGPoint(x: rect.minX, y: rect.maxY), right, up, below)
            turn(CGPoint(x: rect.minX, y: rect.minY), down, right, above)
            path.closeSubpath()
        }
    }

    func inset(by amount: CGFloat) -> SoftRect { SoftRect(radius: radius, below: below, inset: inset + amount, limit: limit) }
}

extension Animation {
    /// 元素出现、重排:起步快,收得稳。
    static let glide = Animation.timingCurve(Tokens.easeGlide, duration: Tokens.durUi)
    /// 按下、高亮。
    static let micro = Animation.timingCurve(Tokens.easeGlide, duration: Tokens.durMicro)
    /// 换设备:机身从一种形状变成另一种。
    static let morph = Animation.timingCurve(Tokens.easeGlide, duration: Tokens.durScene)
    /// 确认界面升起:一点回弹。
    static let rise = Animation.spring(duration: Tokens.durScene, bounce: 0.18)
}

// 不用 @Entry:它需要 Xcode 里的部件,只有命令行工具时编译不了。
private struct IsLatinKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var isLatin: Bool {
        get { self[IsLatinKey.self] }
        set { self[IsLatinKey.self] = newValue }
    }
}

/// 手机那么窄:标题小一号,一行里放不下的往下放。
private struct IsCompactKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var isCompact: Bool {
        get { self[IsCompactKey.self] }
        set { self[IsCompactKey.self] = newValue }
    }
}

/// 手表和眼镜的屏幕很小,在窗口里要放大着看。系统放大文字时是先按原大画成点阵再拉大,会发虚,
/// 所以它们的字号、间距和圆角都先乘上这个倍数,直接按最后的大小排版。其他地方是 1。
private struct ZoomKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }

extension EnvironmentValues {
    var zoom: CGFloat {
        get { self[ZoomKey.self] }
        set { self[ZoomKey.self] = newValue }
    }
}

/// GenUI 的窗口是不是在最前面。退到后面时,Mac 会收掉玻璃的染色。
private struct IsWindowActiveKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    var isWindowActive: Bool {
        get { self[IsWindowActiveKey.self] }
        set { self[IsWindowActiveKey.self] = newValue }
    }
}

// MARK: - 出现

/// 界面是不是从别的设备上接过来的。
private struct IsCarriedOverKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var isCarriedOver: Bool {
        get { self[IsCarriedOverKey.self] }
        set { self[IsCarriedOverKey.self] = newValue }
    }
}

/// 从下方升起,同时由淡到实;一组元素依次出现。换设备时界面已经在了,跟着屏幕一起变形,不再升起一次。
private struct Appear: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isCarriedOver) private var isCarriedOver
    @State private var shown = false
    var order: Int

    func body(content: Content) -> some View {
        let shown = shown || isCarriedOver
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 16)
            .scaleEffect(shown || reduceMotion ? 1 : 0.96)
            .onAppear { if isCarriedOver { self.shown = true } else { withAnimation(.glide.delay(Double(order) * 0.07)) { self.shown = true } } }
    }
}

extension View {
    func appear(_ order: Int) -> some View { modifier(Appear(order: order)) }
}
