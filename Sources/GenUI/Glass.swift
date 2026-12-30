import SwiftUI

// 设备屏幕上的玻璃只有这一种:苹果最透明的液态玻璃(Glass.clear)。
// 苹果的说明要求在它下面垫一层东西,字才读得清。这里垫的是白色,每块玻璃各算各的:
// 看它上面每个字后面的壁纸有多深,够清楚就完全不垫,不够才垫刚好够的那么多。

extension View {
    /// 浮在壁纸上的一块玻璃。窗口退到后面、降低透明度、加强对比度时的样子由系统管。
    func glass(_ shape: some Shape, isInteractive: Bool = false) -> some View { modifier(ClearGlass(shape: shape, isInteractive: isInteractive)) }

    /// 这里有字,或者有意思的图标:下面的玻璃要保证它读得清。`contrast`:至少几比一。
    func readable(_ contrast: Double) -> some View {
        transformAnchorPreference(key: GlassText.Key.self, value: .bounds) { $0.append(GlassText(bounds: $1, contrast: contrast)) }
    }
}

private struct ClearGlass<S: Shape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var isOpaque
    @Environment(\.colorSchemeContrast) private var contrast
    var shape: S
    var isInteractive: Bool

    func body(content: Content) -> some View {
        // 用户在系统设置里打开"降低透明度"或"加强对比度"时,系统把最透明的这种画成深灰,墨黑的字看不清;普通的那种画成浅色。
        content.glassEffect((isOpaque || contrast == .increased ? Glass.regular : .clear).interactive(isInteractive), in: shape)
            .backgroundPreferenceValue(GlassText.Key.self) { Veil(shape: shape, texts: $0) }
            .transformPreference(GlassText.Key.self) { $0 = [] }
    }
}

extension Color {
    /// 卡片里的小按钮、头像、序号下面垫的一层。比玻璃浅,字更清楚,也不是第二层玻璃。
    static let well = Color.white.opacity(0.32)
}

/// 用间隔号连起来的一句,如"15:30 — 17:40 · 云程航空 YC1221"。小屏幕上一行放不下时,在间隔号处换行,不把名字拆开。
struct Facts: View {
    var text: String
    var token: TypeToken
    /// 替用户写的话里,照着猜的写的几个字。
    var guesses: [String] = []

    var body: some View {
        ViewThatFits(in: .horizontal) {
            GuessedText(text: text, guesses: guesses, token: token).lineLimit(1).fixedSize()
            GuessedText(text: text.replacingOccurrences(of: " · ", with: "\n"), guesses: guesses, token: token).wrapsFully()
        }
    }
}

struct GlassText {
    /// 小字 4.5:1,大标题和图标 3:1。多留一点,抗锯齿会让细的笔画淡一些。
    static let small = 4.75, large = 3.2
    /// 粗的字,画出来从这么大起也算大字。
    static let bold: CGFloat = 19
    var bounds: Anchor<CGRect>
    var contrast: Double

    struct Key: PreferenceKey {
        static var defaultValue: [GlassText] { [] }
        static func reduce(value: inout [GlassText], nextValue: () -> [GlassText]) { value += nextValue() }
    }
}

/// 玻璃下面的一层白。
private struct Veil<S: Shape>: View {
    @Environment(\.wall) private var wall
    @Environment(\.wallCrop) private var crop
    @Environment(\.scenery) private var scenery
    var shape: S
    var texts: [GlassText]

    var body: some View {
        GeometryReader { proxy in
            let strength = strength(proxy)
            shape.fill(.white.opacity(strength)).animation(.glide, value: strength)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func strength(_ proxy: GeometryProxy) -> Double {
        guard let wall else { return 0 }
        let origin = proxy.frame(in: .named(WallKey.space)).origin
        return texts.reduce(0) { strongest, text in
            let place = proxy[text.bounds].offsetBy(dx: origin.x - wall.minX, dy: origin.y - wall.minY)
            return max(strongest, scenery.veil(under: place, of: wall.size, crop: crop, contrast: text.contrast))
        }
    }
}
