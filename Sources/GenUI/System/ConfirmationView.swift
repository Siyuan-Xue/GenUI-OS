import GenUICore
import SwiftUI

/// 确认界面上写什么。每种设备上都是这几样,图纸改不了。
struct ConfirmationText {
    var purpose: Purpose
    var amount: Money?
    /// "起"。
    var from: String?
    /// 付给谁、哪几项、什么时候。第一行是收款的人。
    var lines: [String]
    var hasParty: Bool
    /// 替用户猜的,确认之前再让他看一眼。
    var guesses: String?
    var action: String
    var cancel: String
    var done: String

    /// 旁白把金额连成一句读。
    var spokenAmount: String { [amount?.formatted, from].compactMap(\.self).joined(separator: " ") }

    init(_ confirmation: ScreenState.Confirmation, _ text: SystemText) {
        purpose = confirmation.purpose
        amount = confirmation.amount
        from = confirmation.isStartingPrice ? text.from : nil
        hasParty = !confirmation.parties.isEmpty
        lines = (hasParty ? [text.recipient(purpose, confirmation.parties)] : []) + confirmation.items + [confirmation.context].filter { !$0.isEmpty }
        guesses = confirmation.guesses.isEmpty ? nil : confirmation.guesses.joined(separator: " · ")
        (action, cancel, done) = (text.confirmAction(purpose), text.cancel, text.completed(purpose))
    }
}

/// 确认界面最上面的一行:说"好"和按下去一样。点它,或者按住 Agent 键,就开始听,听到的也写在这里。
/// 麦克风从不自己打开。
struct SpokenAnswer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.zoom) private var zoom
    var purpose: Purpose
    var text: SystemText
    var token = Tokens.tLabel

    var body: some View {
        let listener = model.listener, note = InputNote.hearing(listener, text, model.answer)
        Button(action: model.toggleListening) {
            HStack(spacing: token.size * 0.5 * zoom) {
                Group {
                    if listener.isOn { LevelBars(level: listener.phase == .listening ? listener.level : 0, height: token.size, color: Tokens.agent) } else { AgentDot(isBreathing: false, color: Tokens.agent) }
                }
                .frame(width: token.size * 0.8 * zoom, height: token.size * 1.25 * zoom)
                Text(note?.words ?? (model.answer.isEmpty ? text.sayYes(purpose) : model.answer)).type(token, Tokens.textOnInk).monospacedDigit()
                    .lineLimit(1).truncationMode(.head).minimumScaleFactor(0.7)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(model.hasPassed ? 0 : 1)
        .accessibilityHidden(model.hasPassed)
    }
}

/// 固定的确认界面:付款、预约、发送都长这样。
/// 内容只来自 `ScreenState.Confirmation`,图纸没有办法改写它。
struct ConfirmationView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.eyeLevel) private var eyeLevel
    @AccessibilityFocusState private var isFocused: Bool
    /// 通过了就一直是通过了的样子:收起来时,按钮不会再露一下。
    @State private var hasPassed = false
    var confirmation: ScreenState.Confirmation
    var text: SystemText

    var body: some View {
        GeometryReader { proxy in
            let isSheet = eyeLevel == nil && proxy.size.width < 560
            ZStack(alignment: isSheet ? .bottom : .center) {
                // 房间里没有屏幕的边:压暗一块,看着就是一个灰框。
                Tokens.ink.opacity(eyeLevel == nil ? 0.18 : 0)
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .onTapGesture(perform: model.cancelConfirmation)
                    .transition(.opacity)
                    .accessibilityHidden(true)
                if let eyeLevel {
                    // 戴着眼镜看时停在正前方,不从哪条边上升起来。
                    AtEyeLevel(line: eyeLevel) { panel(isSheet: false) }
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
                } else {
                    panel(isSheet: isSheet)
                        .padding(isSheet ? Self.margin : Tokens.s6)
                        .ignoresSafeArea(edges: isSheet ? .bottom : [])
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// 手机上离屏幕边 10 点,圆角和屏幕同心;大屏幕上是居中的一张。
    private static let margin: CGFloat = 10

    private func panel(isSheet: Bool) -> some View {
        let content = ConfirmationText(confirmation, text)
        return VStack(spacing: Tokens.s6) {
            SpokenAnswer(purpose: content.purpose, text: text)
            headline(content)
            VStack(spacing: 6) {
                ForEach(Array(content.lines.enumerated()), id: \.offset) { index, line in
                    Text(line).type(Tokens.tBody, content.hasParty && index == 0 ? Tokens.textOnInk : Tokens.textOnInk2)
                }
            }
            .multilineTextAlignment(.center)
            if let guesses = content.guesses {
                VStack(spacing: 4) {
                    Text(guesses).fontWeight(.medium).type(Tokens.tBody, Tokens.warningOnInk).wrapsFully()
                    Text(text.guessNote).type(Tokens.tCaption, Tokens.textOnInk2)
                }
                .multilineTextAlignment(.center)
            }
            action(content)
        }
        .padding(.vertical, isSheet ? 34 : Tokens.s6)
        .padding(.horizontal, isSheet ? 26 : Tokens.s7)
        .frame(maxWidth: isSheet ? .infinity : 400)
        .background {
            (isSheet ? SoftRect(radius: DeviceTokens.phone.radii.screen - SoftRect.growth * Self.margin) : SoftRect.card).fill(Tokens.ink).shadow(color: Tokens.ink.opacity(0.3), radius: 40, y: 30)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityFocused($isFocused)
        .onAppear { isFocused = true }
        .onChange(of: model.hasPassed) { _, isOn in if isOn { hasPassed = true } }
    }

    @ViewBuilder
    private func headline(_ content: ConfirmationText) -> some View {
        if let amount = content.amount {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(amount.symbol).font(Tokens.tNumber.font(size: 28))
                Text(amount.number).font(Tokens.tNumber.font())
                if let from = content.from { Text(from).type(Tokens.tBody, Tokens.textOnInk2) }
            }
            .inked(Tokens.textOnInk)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(content.spokenAmount).accessibilityAddTraits(.isStaticText)
        } else {
            Image(systemName: confirmation.purpose == .send ? "paperplane" : confirmation.purpose == .act ? "checklist" : "calendar").font(.system(size: 40, weight: .light)).foregroundStyle(Tokens.textOnInk)
                .frame(height: Tokens.tNumber.size)
                .accessibilityHidden(true)
        }
    }

    /// 两种情形占同样的高度,通过时面板不跳动。
    private func action(_ content: ConfirmationText) -> some View {
        let passed = model.hasPassed || hasPassed
        return ZStack {
            VStack(spacing: Tokens.s3) {
                // 不设回车键:免得连按两下回车就付了款。
                Button(content.action, action: model.pass).buttonStyle(PaperButtonStyle())
                Button(content.cancel, action: model.cancelConfirmation)
                    .buttonStyle(QuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
            .opacity(passed ? 0 : 1)
            .disabled(passed)
            .accessibilityHidden(passed)
            if passed {
                VStack(spacing: Tokens.s3) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 26, weight: .medium))
                        .frame(width: 60, height: 60)
                        .overlay { Circle().strokeBorder(Tokens.textOnInk, lineWidth: 2) }
                        .accessibilityHidden(true)
                    Text(content.done).font(Tokens.tLabel.font())
                }
                .inked(Tokens.textOnInk)
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
    }
}

/// 墨黑界面上的白色按钮。
struct PaperButtonStyle: ButtonStyle {
    @Environment(\.zoom) private var zoom
    var height: CGFloat = 50

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .type(height < 50 ? Tokens.tLabel : InkButtonStyle.text)
            .frame(maxWidth: .infinity)
            .frame(height: height * zoom)
            .background(.white, in: Capsule(style: .continuous))
            .contentShape(Capsule(style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.micro, value: configuration.isPressed)
    }
}

private struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .type(Tokens.tLabel, configuration.isPressed ? Tokens.textOnInk2 : Tokens.textOnInk)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .contentShape(Capsule(style: .continuous))
    }
}
