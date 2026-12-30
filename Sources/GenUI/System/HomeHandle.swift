import SwiftUI

/// 屏幕底边的一条短横:往上滑或者点一下,把眼前的界面收起来。主屏幕上没有,确认的时候也按不动。
struct HomeHandle: View {
    @Environment(AppModel.self) private var model
    @Environment(\.wall) private var wall
    @Environment(\.wallCrop) private var crop
    @Environment(\.scenery) private var scenery
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 手指往上带了多远。
    @GestureState private var lift: CGFloat = 0

    /// 横条连同下面的空,占屏幕底边多高。
    static let height: CGFloat = 13
    private static let width: CGFloat = 134

    var body: some View {
        Capsule(style: .continuous).fill(ink)
            .frame(width: Self.width, height: 5)
            .padding(.top, 9)
            .padding(.bottom, Self.height - 5)
            .padding(.horizontal, 24)
            .contentShape(Rectangle())
            .offset(y: reduceMotion ? 0 : -min(18, lift * 0.4))
            .gesture(DragGesture(minimumDistance: 0)
                .updating($lift) { value, lift, _ in lift = max(0, -value.translation.height) }
                .onEnded { value in
                    let moved = value.translation
                    if moved.height < -24 || abs(moved.height) + abs(moved.width) < 6 { model.putAway() }
                })
            // GenUI 不在最前面时,第一下也算数。
            .allowsWindowActivationEvents(true)
            .animation(.micro, value: lift)
            .accessibilityElement()
            .accessibilityLabel(SystemText.mac.putAway)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.putAway() }
    }

    /// 横条直接画在壁纸上:壁纸深就用白,浅就用墨黑。
    private var ink: Color {
        guard let wall else { return Tokens.text1 }
        let place = CGRect(x: wall.width / 2 - Self.width / 2, y: wall.height - Self.height, width: Self.width, height: 5)
        return scenery.isDark(in: place, of: wall.size, crop: crop) ? Tokens.textOnInk : Tokens.text1
    }
}
