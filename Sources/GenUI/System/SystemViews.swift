import GenUIAgent
import GenUICore
import SwiftUI

// 系统固定层:由应用自己画,图纸不能描述它们。

/// 只属于 Agent 的雾蓝小圆点。正在写的时候缓缓明暗。
struct AgentDot: View {
    @Environment(\.zoom) private var zoom
    var isBreathing = true
    var color = Tokens.mist800
    /// 外面一圈浅浅的光,边是虚的:实的一圈会像单选的圆。直接放在玻璃上时用:后面的壁纸也是雾蓝的,靠它才看得见。
    var hasHalo = false

    var body: some View {
        Circle().fill(color).frame(width: 9 * zoom, height: 9 * zoom)
            .background { if hasHalo { Circle().fill(.white.opacity(0.75)).padding(-3.5 * zoom).blur(radius: 2.5 * zoom) } }
            .breathing(isBreathing)
            .accessibilityHidden(true)
    }
}

/// 缓慢的一明一暗:表示正在等。系统设了"减弱动态效果"时不动。
private struct Breathing: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isOn: Bool

    func body(content: Content) -> some View {
        if isOn, !reduceMotion {
            content.phaseAnimator([1, 0.4]) { view, opacity in view.opacity(opacity) } animation: { _ in .easeInOut(duration: 1.1) }
        } else {
            content
        }
    }
}

extension View {
    func breathing(_ isOn: Bool = true) -> some View { modifier(Breathing(isOn: isOn)) }
}

/// 正在听:三条短线跟着声音轻轻起伏。系统设了"减弱动态效果"时不动。
struct LevelBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.zoom) private var zoom
    var level: Double
    /// 最高多高。
    var height: CGFloat = 20
    var color = Tokens.mist800

    var body: some View {
        HStack(spacing: height * 0.1 * zoom) {
            ForEach([0.6, 1, 0.75], id: \.self) { share in
                Capsule(style: .continuous)
                    .fill(color)
                    .frame(width: height * 0.15 * zoom, height: height * (0.25 + 0.75 * share * (reduceMotion ? 0.5 : level)) * zoom)
            }
        }
        .frame(width: height * 0.65 * zoom, height: height * zoom)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: level)
        .accessibilityHidden(true)
    }
}

/// 每个界面唯一的主要操作,打开固定的确认界面。
/// 不设回车键:回车是用来发话的,不能一不小心就去付款。
struct PrimaryButton: View {
    @Environment(AppModel.self) private var app
    @Environment(ScreenModel.self) private var model
    var height: CGFloat = 54

    var body: some View { MainButton(title: model.buttonTitle, height: height, action: app.requestConfirmation).disabled(!model.canPressButton) }
}

/// 屏幕底边的主要按钮。苹果的醒目玻璃按钮,染成墨黑。
struct MainButton: View {
    @Environment(\.zoom) private var zoom
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isWindowActive) private var isWindowActive
    var title: String
    var height: CGFloat = 54
    var action: () -> Void
    /// 系统的按钮在标签外面加的边。
    private static let edge = CGSize(width: 10, height: 5)
    /// 按钮不能按,或者窗口退到后面时,系统会收掉玻璃按钮的颜色,白字就看不清了:换成同样大的墨黑。
    private var isGlass: Bool { isWindowActive && isEnabled }

    var body: some View {
        let button = Button(action: action) { label }
        if isGlass { button.buttonStyle(.glassProminent).buttonBorderShape(.capsule).tint(Tokens.ink) } else { button.buttonStyle(InkButtonStyle(height: height)) }
    }

    @ViewBuilder
    private var label: some View {
        let text = Text(title).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.8)
        if isGlass {
            text.type(height < 54 ? Tokens.tLabel : InkButtonStyle.text, Tokens.textOnInk)
                .frame(maxWidth: .infinity)
                .frame(height: height * zoom - Self.edge.height * 2)
        } else { text }
    }
}

extension ScreenModel {
    /// 主要按钮上写什么。设备里和窗口上的按钮都用它。
    var buttonTitle: String {
        if let purpose = state.completed { return text.completed(purpose) }
        guard state.confirmation != nil, let button = state.blueprint.primaryButton else { return text.pickFirst }
        return state.resolve(button.label)
    }

    var canPressButton: Bool { state.completed == nil && state.confirmation != nil }
}

struct InkButtonStyle: ButtonStyle {
    /// 16 点,中等粗细。
    static let text = TypeToken(size: 16, weight: .medium, lineHeight: 1.2, face: .cn)

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.zoom) private var zoom
    var height: CGFloat = 54

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .type(height < 54 ? Tokens.tLabel : InkButtonStyle.text, Tokens.textOnInk)
            .padding(.horizontal, (height < 54 ? Tokens.s4 : Tokens.s5) * zoom)
            .frame(maxWidth: .infinity)
            .frame(height: height * zoom)
            .background(isEnabled ? Tokens.ink : Tokens.ink.opacity(0.62), in: Capsule(style: .continuous))
            .contentShape(Capsule(style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.micro, value: configuration.isPressed)
    }
}
