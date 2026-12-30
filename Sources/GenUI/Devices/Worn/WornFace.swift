import GenUICore
import SwiftUI

/// 整个视野就是一块屏幕,往四面都没有边:要看的东西一样一样停在房间里,围着正前方摆开,离得近,看得出是一起的。
/// 正前方是主要的那张卡片和按钮,左边是理解条目,右边是第二张卡片。位置总是这样,不看窗口多大:窗口小,只是一眼看到的少,转过头去就看见了。
struct Spread: Equatable {
    /// 三处各是单独的一块:转过头去,有一处到了身后,别的还看得见。
    enum Side: CaseIterable { case middle, leading, trailing }

    /// 平视时的左上角。
    var origin: CGPoint
    /// 平视时看得见的这么多:和窗口一样宽,从工具栏下面到打字的那一条上面。
    var size: CGSize
    /// 正对着眼睛的那一点。
    var middle: CGPoint
    /// 工具栏以下、打字的那一条以上的那一段。转头时东西会到它们后面去,在它们跟前就淡掉。
    var clear: ClosedRange<CGFloat>

    init(top: CGFloat, bottom: CGFloat, window: CGSize) {
        // 窗口很大时,界面和房间一起放大,点数按放大以前的算。
        let sight = Sight(size: window), scale = CGFloat(sight.focal / Sight.focal)
        size = CGSize(width: window.width / scale, height: max(200, (window.height - top - bottom) / scale))
        origin = CGPoint(x: (window.width - size.width) / 2, y: top)
        middle = CGPoint(x: size.width / 2, y: (sight.center.y - top) / scale)
        clear = top...max(top, window.height - bottom)
    }

    /// 正前方的一处多宽。三处的宽度都含着左右的留空。窗口第一次打开时宽 1100,三处都看得全。
    static let column: CGFloat = 460
    private static let wing: CGFloat = 320

    /// 这一处占哪一块。
    func place(of side: Side) -> CGRect {
        // 挨着的两处共用一份留空,离得近才像是一起的。
        let start = middle.x - Self.column / 2, margin = ScreenLayout.compact.margin
        let (x, width): (CGFloat, CGFloat) = switch side {
        case .middle: (start, Self.column)
        case .leading: (start + margin - Self.wing, Self.wing)
        case .trailing: (start + Self.column - margin, Self.wing)
        }
        return CGRect(x: x, y: 0, width: width, height: size.height)
    }

    /// 都停在 `heading` 那边时,这一处在房间的哪里。
    func pin(_ heading: Heading, on side: Side) -> Pin {
        let place = place(of: side)
        return Pin(heading: heading, middle: CGPoint(x: middle.x - place.minX, y: middle.y - place.minY))
    }
}

private extension Spread.Side {
    /// 这一处放界面的哪几样。
    var parts: ScreenParts {
        switch self {
        case .middle: .main
        case .leading: .understanding
        case .trailing: .more
        }
    }
}

/// 戴着眼镜时看到的其中一处。画的就是手机、平板和电脑上的那几样,所以内容、选中的东西和记忆不会有两样。
struct WornFace: View {
    var side: Spread.Side
    var spread: Spread
    var home: Home
    var screen: ScreenModel?
    var confirmation: ScreenState.Confirmation?
    var isComposing: Bool
    /// 正前方的东西摆好了,占着哪一块,以正对着眼睛的那一点为准。
    var didPlace: (CGRect) -> Void

    var body: some View {
        let isConfirming = confirmation != nil
        OnWallpaper {
            ZStack { if side == .middle { ahead } else { beside } }
                .disabled(isConfirming)
                .accessibilityHidden(isConfirming)
                // 只留下确认的那一张,别的先收起来:斜着的玻璃一虚化就是一块黑。收起来用遮罩,直接变淡玻璃也会发黑。
                .mask { Rectangle().opacity(isConfirming ? 0 : 1).ignoresSafeArea() }
            if side == .middle, let confirmation, let screen {
                ConfirmationView(confirmation: confirmation, text: screen.text).zIndex(1)
            }
        }
        .environment(\.screenLayout, .compact)
        .environment(\.isCompact, true)
        .environment(\.bottomFade, Tokens.s5)
        .environment(\.eyeLevel, spread.middle.y)
    }

    private var ahead: some View {
        let eye = spread.pin(Heading(), on: side).middle
        return AtEyeLevel(line: spread.middle.y) {
            VStack(spacing: 0) {
                ZStack {
                    LooseScroll(home: home, screen: screen, isComposing: isComposing, parts: side.parts)
                        .id(isComposing ? "composer" : screen?.id ?? "home")
                        .transition(.opacity)
                }
                ScreenActions(home: home, screen: screen, isComposing: isComposing).padding(.horizontal, ScreenLayout.compact.margin)
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WallKey.space)) } action: { didPlace($0.offsetBy(dx: -eye.x, dy: -eye.y)) }
        }
    }

    @ViewBuilder
    private var beside: some View {
        if let screen, !isComposing {
            AtEyeLevel(line: spread.middle.y) {
                if side == .leading {
                    ScreenCards(home: home, screen: screen, parts: side.parts).padding(.horizontal, ScreenLayout.compact.margin)
                } else {
                    LooseScroll(home: home, screen: screen, isComposing: false, parts: side.parts)
                }
            }
            .id(screen.id)
            .transition(.opacity)
        }
    }
}

/// 内容多高就多高。比看得见的地方还高时才滚动,上下两头也才淡出。
private struct LooseScroll: View {
    @State private var isLong = false
    var home: Home
    var screen: ScreenModel?
    var isComposing: Bool
    var parts: ScreenParts

    var body: some View {
        ScreenScroll(home: home, screen: screen, isComposing: isComposing, parts: parts)
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: Bool.self) { $0.contentSize.height > $0.containerSize.height + 1 } action: { isLong = $1 }
            .modifier(ScreenEdges(isOn: isLong))
    }
}

/// 正中对着眼睛。上面放不下时往下让;上下都放不下时占满,里面能滚动的自己滚动,不能滚动的留住下半截:按钮在那里。
struct AtEyeLevel: Layout {
    /// 眼睛在从上往下多少的地方。
    var line: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            let whole = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            let room = ProposedViewSize(width: bounds.width, height: min(whole.height, bounds.height)), size = subview.sizeThatFits(room)
            let top = min(bounds.height - size.height, max(0, line - size.height / 2))
            subview.place(at: CGPoint(x: bounds.midX - size.width / 2, y: bounds.minY + top), proposal: room)
        }
    }
}

private struct EyeLevelKey: EnvironmentKey { static let defaultValue: CGFloat? = nil }

extension EnvironmentValues {
    /// 眼睛在从上往下多少的地方。只有戴着眼镜看时有。
    var eyeLevel: CGFloat? {
        get { self[EyeLevelKey.self] }
        set { self[EyeLevelKey.self] = newValue }
    }
}
