import SwiftUI

/// 手表和眼镜没有键盘,只能说和拍。在 Mac 上试的时候,在这里说,或者打字代替说话,选一张照片代替拍照:交出去以后,就和设备刚听到、刚拍的一样。
/// 它是应用的,不是 GenUI 的,所以是一块 `AppPanel`,在窗口的右下角。只有一行,多高都不变;要说明的事都写在设备上。
struct RequestBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appearsActive) private var isActive
    @FocusState private var isFocused: Bool
    /// 还没交给设备的字。它不是那句还没发的话,换到能打字的设备时就不要了。
    @State private var typed = ""

    private static let size = CGSize(width: 280, height: 40)
    /// 离窗口的右边和下边。
    static let margin: CGFloat = 14
    /// 它和上下空着的地方一共多高。
    static let band = size.height + margin * 2

    /// 它在窗口的哪里。
    static func place(in window: CGSize) -> CGRect {
        CGRect(origin: CGPoint(x: window.width - margin - size.width, y: window.height - margin - size.height), size: size)
    }

    /// 底下要空出多高。平时不用空:它在角上,碰不到设备。窗口小得会碰到时才空一条。`isTaken`:窗口里的这一块有没有东西。
    static func strip(in window: CGSize, isTaken: (CGRect) -> Bool) -> CGFloat {
        isTaken(place(in: window).insetBy(dx: -margin, dy: -margin)) ? band : 0
    }

    var body: some View {
        let text = SystemText.mac, prompt = text.pick("说话，或者打字代替", "Speak, or type instead")
        let isOn = model.listener.isOn
        let (action, symbol) = hasWords ? (text.send, "arrow.up") : isOn ? (text.stopListening, "stop.fill") : (text.speak, "mic.fill")
        HStack(spacing: 9) {
            TextField(prompt, text: $typed, prompt: Text(verbatim: ""))
                .textFieldStyle(.plain)
                // 系统自带的提示文字会再淡一层,在房间前面读不清,所以自己写。
                .overlay(alignment: .leading) {
                    if typed.isEmpty { Text(prompt).padding(.leading, 2).foregroundStyle(.primary.opacity(0.65)).allowsHitTesting(false).accessibilityHidden(true) }
                }
                .accessibilityLabel(prompt)
                .modifier(TypingFirst(isFocused: $isFocused, isEmpty: typed.isEmpty, isActive: isActive && !model.device.canType))
                .onSubmit(say)
            Button { model.isPickingPhotos = true } label: { Image(systemName: "photo").foregroundStyle(.primary.opacity(model.confirmation == nil ? 0.8 : 0.3)) }
                .buttonStyle(.borderless)
                .keyboardShortcut("o")
                .help(text.pick("当作设备刚拍的照片", "Stands in for the device’s camera"))
                .accessibilityLabel(text.addPhotos)
                .disabled(model.confirmation != nil)
            // 写了字是交给设备,没写就是说话。
            Button { hasWords ? say() : model.toggleListening() } label: {
                Image(systemName: symbol).fontWeight(.semibold).foregroundStyle(.white).frame(width: 18, height: 18)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: 7))
            // 白色压在系统的强调色上不够清楚,压深一点。
            .tint(Color.accentColor.mix(with: .black, by: 0.2))
            .help(action)
            .accessibilityLabel(action)
            .disabled(!model.canSpeak)
        }
        .font(.body)
        .padding(.leading, 13)
        .padding(.trailing, 8)
        .frame(width: Self.size.width, height: Self.size.height)
        .contentShape(.rect)
        .onTapGesture { isFocused = true }
        .appPanel(radius: 12)
    }

    private var hasWords: Bool { !typed.allSatisfy(\.isWhitespace) }

    private func say() {
        guard model.canSpeak, hasWords else { return }
        model.hear(typed)
        typed = ""
    }
}
