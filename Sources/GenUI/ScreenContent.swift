import GenUICore
import SwiftUI

// 设备上显示的东西分成两半:卡片(`ScreenCards`),和这时能做的事(`ScreenActions`)。
// 屏幕上(见 ScreenFace)卡片滚动,能做的事固定在底边;房间里(见 WornFace)两样都直接停在空中。状态都在 `AppModel` 里。

/// 卡片:主屏幕上是问候和做过的事,界面上是理解条目和最多两张卡片,说话时是正在说的话。
struct ScreenCards: View {
    @Environment(\.screenLayout) private var layout
    var home: Home
    var screen: ScreenModel?
    var isComposing = false
    var parts = ScreenParts.all
    private var isBeside: Bool { layout == .medium && parts == .all && !isComposing && screen?.hasSecondCard == true }

    var body: some View {
        VStack(alignment: .leading, spacing: layout.gap) {
            if isComposing { ComposerCard(text: screen?.text ?? home.text) } else if let screen { ScreenPage(parts: parts).showing(screen) } else { HomePage(home: home) }
        }
        .frame(maxWidth: isBeside ? ScreenLayout.columnWidth + layout.gap + ScreenLayout.sideWidth : ScreenLayout.columnWidth, alignment: .leading)
    }
}

/// 屏幕底边:这时能做的一件事,能打字的设备下面还有输入栏。
/// 能做的事是界面唯一的主要按钮,或者主屏幕上几件接下来的事。没有输入栏时,说完了话是发送和不发了,正在画时是停止;有输入栏时,这些都在它里面。
/// 输入栏只有一个,主屏幕和每一个界面上都在同一处、一样大,换界面时它不动。
struct ScreenActions: View {
    @Environment(\.screenLayout) private var layout
    @Environment(\.host) private var host
    @Environment(\.scenery) private var scenery
    @Namespace private var glass
    var home: Home
    var screen: ScreenModel?
    var isComposing = false

    var body: some View {
        let canType = host?.canType == true
        GlassEffectContainer(spacing: Tokens.s2) {
            VStack(spacing: layout == .compact ? Tokens.s3 : 14) {
                if isComposing {
                    ComposerActions(text: screen?.text ?? home.text).frame(maxWidth: buttonWidth)
                } else if let screen {
                    if screen.isWorking, !canType {
                        StopButton(title: screen.text.stop, words: screen.phase == .changing ? screen.saying : nil).glassEffectID("action", in: glass)
                    } else if screen.hasButton {
                        // 正在照刚说的改时它留在原处,只是按不了,上面的内容不会跳。
                        PrimaryButton().allowsHitTesting(screen.phase == .ready).environment(screen).frame(maxWidth: buttonWidth).glassEffectID("action", in: glass)
                    }
                } else if !scenery.isRoom, !home.pills.isEmpty {
                    PillRow(pills: home.pills, glass: glass)
                }
                if canType { InputBar(text: screen?.text ?? home.text, screen: screen).glassEffectID("bar", in: glass) }
            }
        }
        .frame(maxWidth: ScreenLayout.columnWidth)
    }

    private var buttonWidth: CGFloat { layout == .compact && !scenery.isRoom ? .infinity : ScreenLayout.buttonWidth }
}

private extension ScreenModel {
    /// 这个界面有没有主要按钮。
    var hasButton: Bool { (phase == .ready || phase == .changing) && state.blueprint.primaryButton != nil }
}

// MARK: - 说话

// 只有不能打字的设备用:戴着眼镜看到的用这里的,手表放不下这一整块,有自己的排法(见 WatchFace)。

/// 正在说的话。发出去以后,这张卡片还在原来的地方,下面开始画。
private struct ComposerCard: View {
    @Environment(AppModel.self) private var model
    var text: SystemText

    var body: some View {
        let listener = model.listener, note = InputNote.current(model, text)
        GlassCard {
            if !model.words.isEmpty || !model.photos.isEmpty { SpokenWords(words: model.words, photos: model.photos.map(\.image), text: text, isWhole: true) }
            // 声音的起伏在字的下面:说完它没有了,字不会跳。
            if listener.isOn || note != nil {
                HStack(spacing: Tokens.s3) {
                    if listener.isOn { LevelBars(level: listener.phase == .listening ? listener.level : 0) }
                    if let note { Text(note.words).type(Tokens.tBody).monospacedDigit().wrapsFully() }
                }
                .frame(minHeight: 24)
            }
        }
    }
}

/// 没有在听,却还有没发的话时才有:发送,和不发了。说完的话自己就发了,这里是没办成还回来的,或者要再按一下才算的。
private struct ComposerActions: View {
    @Environment(AppModel.self) private var model
    var text: SystemText

    var body: some View {
        let hasDraft = !model.words.isEmpty || !model.photos.isEmpty
        ZStack {
            if !model.listener.isOn { buttons(hasDraft).transition(.opacity) }
        }
        .animation(.glide, value: model.listener.isOn)
    }

    private func buttons(_ hasDraft: Bool) -> some View {
        HStack(spacing: Tokens.s3) {
            Button(action: model.discardDraft) {
                Group {
                    if hasDraft { Image(systemName: "xmark").symbol(17, .semibold).accessibilityHidden(true) } else { Text(text.fine).type(InkButtonStyle.text) }
                }
                .inked(Tokens.text1)
                .frame(maxWidth: hasDraft ? 54 : .infinity).frame(height: 54)
                .contentShape(Capsule(style: .continuous))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel(hasDraft ? text.cancel : text.fine)
            // 玻璃放在最外面:放在里面,旁白会把这个按钮读两遍。
            .glass(Capsule(style: .continuous), isInteractive: true)
            if hasDraft { MainButton(title: text.send, action: model.ask).keyboardShortcut(.defaultAction) }
        }
    }
}

/// 正在画的时候,主要按钮的位置上是它。`words`:眼前的界面还留着,正在照这一句改。
private struct StopButton: View {
    @Environment(AppModel.self) private var model
    var title: String
    var words: String?

    var body: some View {
        Button(action: model.stop) {
            HStack(spacing: Tokens.s3) {
                if let words {
                    AgentDot(hasHalo: true)
                    Text(words).type(Tokens.tBody).lineLimit(1)
                }
                Text(title).type(InkButtonStyle.text).fixedSize()
            }
            .padding(.horizontal, Tokens.s6).frame(height: 54).contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .glass(Capsule(style: .continuous), isInteractive: true)
        .keyboardShortcut(.cancelAction)
    }
}
