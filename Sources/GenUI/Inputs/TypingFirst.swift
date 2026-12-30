import SwiftUI

/// 输入栏的文字框怎么接键盘。屏幕里的输入栏和窗口角上的那一条都用它。
/// - 窗口在最前面时,打字直接进来,不用先点一下。
/// - 空着的时候,方向键、回车和空格归设备:眼镜翻页,手表滚动,发送设备上写着的话。写了字,就照常移动光标、换行、发送。Esc 总是先问设备。
struct TypingFirst: ViewModifier {
    @Environment(AppModel.self) private var model
    @FocusState.Binding var isFocused: Bool
    var isEmpty: Bool
    /// 窗口在最前面,而且现在用的就是这一条。换设备时旧的那一条还要淡出一会儿,这时光标不归它。
    var isActive: Bool
    /// 是不是 GenUI 屏幕上的那一条:光标用墨黑,选中的字垫雾蓝。应用的那一条用系统的颜色。
    var isGenUI = false

    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            // `KeyPress` 在这个应用里是画面上看不见的一个键,见 DeviceKeys。
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .return, .space, .escape], action: passOn)
            // 换了界面、放好照片、说完话、关掉确认以后也一样。
            .task(id: Cue(isActive: isActive, isFree: model.confirmation == nil, photos: model.photos.count, isListening: model.listener.isOn, screen: model.current?.id)) {
                guard isActive else { return }
                // 等画面排好再要,马上要是要不到的。换设备时,旧的那一条收完会把光标一起带走,所以后面再看一眼。
                for wait in [60, 300, 500] {
                    guard (try? await Task.sleep(for: .milliseconds(wait))) != nil else { return }
                    if isFocused, Self.editor != nil { continue }
                    isFocused = false
                    isFocused = true
                    guard (try? await Task.sleep(for: .milliseconds(20))) != nil else { return }
                    // 系统会把已有的字全选上,再打一个字就都没了:光标放到最后,接着写。
                    Self.editor?.moveToEndOfDocument(nil)
                    dye()
                }
            }
            // 用鼠标点进来时也一样。
            .task(id: isFocused) { if isFocused, (try? await Task.sleep(for: .milliseconds(20))) != nil { dye() } }
    }

    /// 两条输入栏可能共用一个编辑器,所以每次都写明白。
    private func dye() {
        Self.editor?.insertionPointColor = isGenUI ? NSColor(Tokens.ink) : .controlAccentColor
        Self.editor?.selectedTextAttributes = [.backgroundColor: isGenUI ? NSColor(Tokens.mist800.opacity(0.35)) : .selectedTextBackgroundColor]
    }

    private struct Cue: Equatable { var isActive: Bool, isFree: Bool, photos: Int, isListening: Bool, screen: String? }

    static var editor: NSTextView? { NSApp.mainScene?.firstResponder as? NSTextView }

    private func passOn(_ press: SwiftUI.KeyPress) -> SwiftUI.KeyPress.Result {
        guard isEmpty || press.key == .escape, Self.editor?.hasMarkedText() != true, let event = NSApp.currentEvent, event.type == .keyDown else { return .ignored }
        return NSApp.mainScene?.performKeyEquivalent(with: event) == true ? .handled : .ignored
    }
}
