import SwiftUI

/// 意图入口:说想要什么,或者眼前的界面哪里要改。说话是最先想到的办法,所以空着时最显眼的是麦克风,说完就发;不方便出声时打字,回车就发。照片也放在这里。它是 GenUI 自己的界面,在手机、平板、电脑的屏幕底部。
/// 手表和眼镜没有键盘,屏幕上没有它,只能说:见 WatchFace 里的 WatchComposer 和 ScreenContent 里的 ComposerCard。
struct InputBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.isWindowActive) private var isActive
    @Environment(\.host) private var host
    @FocusState private var isFocused: Bool
    /// 话太长,写成了好几行。
    @State private var isTall = false
    var text: SystemText
    /// 眼前的界面。没有时是主屏幕。
    var screen: ScreenModel?
    private var isWorking: Bool { screen?.isWorking == true }
    /// GenUI 在问,用它自己的宋体,比打进去的字大一点。
    private static let asking = TypeToken(size: 18, weight: .regular, lineHeight: 1.2, face: .display)

    var body: some View {
        @Bindable var model = model
        // 确认界面开着时,听的是"好"还是"不要",写在那上面。
        let listener = model.listener, isListening = listener.isOn && model.confirmation == nil, note = InputNote.current(model, text)
        let isEmpty = model.words.allSatisfy(\.isWhitespace) && model.photos.isEmpty
        // 正在听的那一句,写在提示的位置,说了第一个字就让开。别的说明另起一行。
        let (prompt, line) = note?.kind == .prompt ? (note?.words ?? hint, nil) : (hint, note?.words)
        let shape = BarShape(isOpen: !model.photos.isEmpty || line != nil || isTall)
        VStack(alignment: .leading, spacing: 0) {
            if !model.photos.isEmpty { PhotoStrip(text: text) }
            if let line {
                Text(line).type(Tokens.tCaption).monospacedDigit().wrapsFully().contentTransition(.opacity)
                    .padding(.horizontal, Tokens.margin)
                    .padding(.top, Tokens.s4)
                    .padding(.bottom, -2)
            }
            HStack(alignment: isTall ? .bottom : .center, spacing: Tokens.s3) {
                // Agent 的圆点:听的时候换成声音的起伏,画的时候一明一暗。都占一样宽,后面的字不会挪。
                Group {
                    if isListening { LevelBars(level: listener.phase == .listening ? listener.level : 0) } else { AgentDot(isBreathing: isWorking, hasHalo: true) }
                }
                .frame(width: 16, height: 36)
                TextField(text: $model.words, prompt: Text(verbatim: ""), axis: .vertical) { EmptyView() }
                    .textFieldStyle(.plain)
                    .lineLimit(1...6)
                    // 文字框算高度时不算另加的行距,加了最后一行会被切掉。
                    .lineSpacing(0)
                    .padding(.vertical, isTall ? 8 : 0)
                    .type(Tokens.tBody)
                    // 还没打字时只看提示那几个字的后面,不看整个框。
                    .transformPreference(GlassText.Key.self) { if isEmpty { $0 = [] } }
                    .accessibilityLabel(prompt)
                    // 系统自带的提示文字会再淡一层,压在玻璃上读不清,所以自己写。
                    .overlay(alignment: .leading) {
                        // 旁白在文字框那里已经读过。只写 accessibilityHidden 藏不住它。
                        if model.words.isEmpty { Text(verbatim: prompt).type(Self.asking).padding(.leading, 2).lineLimit(1).fixedSize(horizontal: false, vertical: true).allowsHitTesting(false).accessibilityRepresentation { EmptyView() } }
                    }
                    .modifier(TypingFirst(isFocused: $isFocused, isEmpty: model.words.isEmpty, isActive: isActive && host == model.device && model.confirmation == nil, isGenUI: true))
                    .onSubmit(model.ask)
                HStack(spacing: Tokens.s2) {
                    if isWorking {
                        RoundButton(title: text.stop, symbol: "stop.fill", action: model.stop).keyboardShortcut(.cancelAction)
                    } else {
                        // ⌘L 在"设备"菜单里,五种设备都一样。
                        HStack(spacing: 2) {
                            QuietButton(title: text.addPhotos, symbol: "photo") { model.isPickingPhotos = true }.keyboardShortcut("o")
                            if !isEmpty, !isListening { QuietButton(title: text.speak, symbol: "mic", action: model.toggleListening) }
                        }
                        // 只有这一个醒目的:说话,说完了,或者把写好的发出去。
                        if isListening { RoundButton(title: text.stopListening, symbol: "arrow.up", action: model.toggleListening) }
                        else if isEmpty { RoundButton(title: text.speak, symbol: "mic.fill", action: model.toggleListening) }
                        else { RoundButton(title: text.go, symbol: "arrow.up", action: model.ask) }
                    }
                }
            }
            .padding(.leading, Tokens.margin)
            .padding(.trailing, 9)
            .padding(.vertical, 9)
            .frame(minHeight: 54)
            .onGeometryChange(for: Bool.self) { $0.size.height > 56 } action: { isTall = $0 }
        }
        // 不听了,也不发:已经写出来的留着,可以改。
        .background { if isListening { KeyPress(.escape, action: listener.cancel) } }
        .contentShape(shape)
        .onTapGesture { isFocused = true }
        // 照片拖到了设备上面:输入栏亮起来,告诉用户会放到这里。
        .background { if model.isDropping { shape.fill(.white.opacity(0.6)).strokeBorder(Tokens.mist800, lineWidth: 2.5).transition(.opacity) } }
        .glass(shape)
        .animation(.micro, value: model.isDropping)
        .animation(.micro, value: isEmpty)
        .animation(.glide, value: line)
        .animation(.micro, value: isListening)
        // 说得很长时,一直看得到最后几个字。
        .task(id: model.words) {
            guard model.listener.isOn else { return }
            // 等新的字排好再滚;多了一行时,输入栏还要一会儿才长高,所以再滚一次。
            for wait in [60, 400] {
                guard (try? await Task.sleep(for: .milliseconds(wait))) != nil, let editor = TypingFirst.editor else { return }
                editor.moveToEndOfDocument(nil)
                editor.scrollRangeToVisible(editor.selectedRange())
            }
        }
    }
}

private extension InputBar {
    /// 空着时写什么。正在照刚说的改时,是刚说的那一句。
    var hint: String {
        guard let screen else { return text.ask }
        switch screen.phase {
        case .changing: return screen.saying
        case .ready where screen.state.completed == nil: return text.sayChange
        // 提醒、日程不用再问就办好了,也撤得回来。
        case .ready where screen.state.completed == .act: return text.sayBack
        default: return text.ask
        }
    }
}

/// 平时是胶囊;里面多了照片、一句说明,或者话写成了几行,就是圆角矩形。
private struct BarShape: InsettableShape {
    var isOpen: Bool
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        isOpen ? SoftRect(radius: 32, inset: inset).path(in: rect) : Capsule(style: .continuous).inset(by: inset).path(in: rect)
    }

    func inset(by amount: CGFloat) -> BarShape { BarShape(isOpen: isOpen, inset: inset + amount) }
}

/// 放进来的照片,每张都能去掉。
private struct PhotoStrip: View {
    @Environment(AppModel.self) private var model
    var text: SystemText

    var body: some View {
        HStack(spacing: Tokens.s3) {
            ForEach(Array(model.photos.enumerated()), id: \.element.id) { index, photo in
                Thumbnail(image: photo.image)
                    .accessibilityLabel(text.photo(index + 1))
                    .overlay(alignment: .topTrailing) {
                        Button { model.remove(photo) } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(Tokens.textOnInk)
                                .frame(width: 18, height: 18)
                                .background(Tokens.ink, in: Circle())
                                // 看着小,点得到的地方大一圈。
                                .padding(5)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .offset(x: 11, y: -11)
                        .accessibilityLabel(text.removePhoto(index + 1))
                    }
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .padding(.leading, Tokens.margin)
        .padding(.trailing, Tokens.margin)
        .padding(.top, Tokens.s5)
        .padding(.bottom, 2)
    }
}

private struct RoundButton: View {
    var title: String
    var symbol: String
    var action: () -> Void

    var body: some View {
        Button(title, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(RoundButtonStyle())
            .transition(.scale(scale: 0.7).combined(with: .opacity))
    }
}

private struct RoundButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Tokens.textOnInk)
            .frame(width: 36, height: 36)
            .background(Tokens.ink, in: Circle())
            .contentShape(Circle())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.micro, value: configuration.isPressed)
    }
}

/// 不抢眼的按钮:只有图标。
private struct QuietButton: View {
    var title: String
    var symbol: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Tokens.text1)
                .readable(GlassText.large)
                .frame(width: 36, height: 36)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
