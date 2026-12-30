import SwiftUI

extension View {
    /// 滚动的一行字。屏幕底下放不全时整行先不出现,滚上来再淡入:停下来时,按钮上面不会有半行字,也不会有一行正在变淡的字。
    /// `share`:比看得见的地方的这么多还高的,照常滚动。
    func appearsWhole(upTo share: CGFloat = 1.0 / 3) -> some View { modifier(AppearsWhole(share: share)) }

    /// 图、画和地图。放在卡片最上面时,露出一截就算有了第一行,不用等到下面的字。
    func appearsPartly() -> some View { modifier(AppearsPartly()) }

    /// 一张玻璃卡片。它的第一行还放不下时,整张先不出现:按钮上面不会剩一块空玻璃。
    func appearsWithFirstLine() -> some View { modifier(AppearsWithFirstLine()) }
}

private struct AppearsWhole: ViewModifier {
    var share: CGFloat
    @Environment(\.bottomFade) private var fade
    @State private var isTall = false

    func body(content: Content) -> some View {
        // 比看得见的地方三分之一还高的一段字照常滚动:等它整段都进来才出现,手表上会有一屏是空的。
        let isTall = isTall, share = share
        content
            .onGeometryChange(for: Bool.self) { $0.size.height > ($0.bounds(of: .scrollView(axis: .vertical))?.height ?? .infinity) * share } action: { self.isTall = $0 }
            .scrollTransition(.animated(.micro).threshold(.visible(1).inset(by: fade)), axis: .vertical) { line, phase in
                line.opacity(phase == .bottomTrailing && !isTall ? 0 : 1)
            }
            .background {
                GeometryReader { Color.clear.preference(key: FirstLine.self, value: isTall ? nil : $0.frame(in: .named(FirstLine.space)).maxY) }
            }
    }
}

private struct AppearsPartly: ViewModifier {
    func body(content: Content) -> some View {
        content.background {
            GeometryReader { Color.clear.preference(key: FirstLine.self, value: $0.frame(in: .named(FirstLine.space)).minY + FirstLine.part) }
        }
    }
}

/// 卡片里最上面的一行到哪里为止,从卡片的上边量起。
private struct FirstLine: PreferenceKey {
    static let space = "card"
    /// 图片露出多少就算。
    static let part: CGFloat = 40
    static var defaultValue: CGFloat? { nil }
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = [value, nextValue()].compactMap(\.self).min() }
}

private struct AppearsWithFirstLine: ViewModifier {
    @Environment(\.bottomFade) private var fade
    @Environment(\.zoom) private var zoom
    @State private var firstLine: CGFloat?
    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        // 开头是图片、地图或者很长的一段时,露出这么多就算。
        let start = firstLine ?? FirstLine.part * zoom
        content
            .coordinateSpace(.named(FirstLine.space))
            .onPreferenceChange(FirstLine.self) { firstLine = $0 }
            .transformPreference(FirstLine.self) { $0 = nil }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .scrollTransition(.animated(.micro).threshold(.visible(height > 0 ? min(1, start / height) : 0).inset(by: fade)), axis: .vertical) { card, phase in
                card.opacity(phase == .bottomTrailing ? 0 : 1)
            }
    }
}

private struct BottomFadeKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }

extension EnvironmentValues {
    /// 屏幕底下的按钮上面,内容用多长一段淡进壁纸。
    var bottomFade: CGFloat {
        get { self[BottomFadeKey.self] }
        set { self[BottomFadeKey.self] = newValue }
    }
}

/// 屏幕上下两头怎么淡出。房间里没有壁纸可以盖,就把内容自己的两头淡掉:整块一起淡,玻璃不会发黑。
struct ScreenEdges: ViewModifier {
    @Environment(\.scenery) private var scenery
    var top = Tokens.s4
    var bottom = Tokens.s5
    var isOn: Bool

    func body(content: Content) -> some View {
        if scenery.isRoom {
            content.mask {
                GeometryReader { proxy in
                    let edges = proxy.safeAreaInsets, height = max(1, proxy.size.height + edges.top + edges.bottom)
                    // 只能是一条渐变:分成几块,转过去时接缝处会露出一条线。
                    LinearGradient(stops: isOn ? [
                        .init(color: .clear, location: edges.top / height), .init(color: .black, location: (edges.top + top) / height),
                        .init(color: .black, location: 1 - (edges.bottom + bottom) / height), .init(color: .clear, location: 1 - edges.bottom / height),
                    ] : [.init(color: .black, location: 0)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                }
            }
        } else {
            content.overlay { if isOn { ScrollEdges(top: top, bottom: bottom) } }
        }
    }
}

/// 滚动的内容到了上下两头就淡进壁纸,不和状态栏、按钮叠在一起。
/// 做法是在内容上面再盖一层同样的壁纸,只盖住两头。直接让内容变淡不行:玻璃变淡时会发黑。
struct ScrollEdges: View {
    /// 状态栏、按钮占着的那一段全部盖住,再用这么长淡出。
    var top: CGFloat
    var bottom: CGFloat
    /// 上面的淡出放在状态栏自己那一段里,不占内容的地方。手表用:第一张卡片紧挨着时间。
    var isTopInside = false

    var body: some View {
        GeometryReader { proxy in
            let edges = proxy.safeAreaInsets
            Backdrop()
                // 加了遮罩以后,里面那张图自己的"旁白不读"不管用了,外面再包一层。
                .accessibilityElement(children: .ignore)
                .accessibilityHidden(true)
                .mask {
                    VStack(spacing: 0) {
                        edge(isTopInside ? max(0, edges.top - top) : edges.top, fade: top, from: .top)
                        Spacer(minLength: 0)
                        edge(edges.bottom, fade: bottom, from: .bottom)
                    }
                    .ignoresSafeArea()
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func edge(_ taken: CGFloat, fade: CGFloat, from outer: UnitPoint) -> some View {
        LinearGradient(stops: [.init(color: .black, location: Self.start(taken, fade: fade)), .init(color: .clear, location: 1)], startPoint: outer, endPoint: outer == .top ? .bottom : .top)
            .frame(height: taken + fade)
    }

    /// 从哪里开始淡出,占这一段的几分之几。两样都是 0 时不能相除:算不出数的渐变,一做动画应用就会崩溃。
    nonisolated static func start(_ taken: CGFloat, fade: CGFloat) -> CGFloat { taken + fade > 0 ? taken / (taken + fade) : 0 }
}
