import GenUICore
import SwiftUI

// 要用户留意的,只改字的颜色,不垫底色:浅的地方用 `Tokens.warning`,墨黑的地方用 `Tokens.warningOnInk`。

/// 要用户留意的一句。颜色不同,字也重一些:看不出颜色的人也看得出来。
/// 粗体 19 点起算大字,下面不用垫很多白就读得清,卡片还是透明的。
struct WarningText: View {
    @Environment(\.isLatin) private var isLatin
    var text: String
    var size: CGFloat = 19

    var body: some View { Text(text).font(Tokens.tDisplay.font(size: size, latin: isLatin)).bold().inked(Tokens.warning, isLarge: true).wrapsFully() }
}

/// 替用户猜的几条。写在大标题下面,看得到,也改得了:不对,说一句就行。点它就开始听。
struct GuessNote: View {
    @Environment(AppModel.self) private var app
    @Environment(ScreenModel.self) private var model

    var body: some View {
        let guesses = model.state.guesses
        if !guesses.isEmpty {
            Button(action: app.toggleListening) {
                VStack(alignment: .leading, spacing: 4) {
                    WarningText(text: guesses.joined(separator: " · "), size: 20).contentTransition(.opacity)
                    Text(model.text.guessNote).type(Tokens.tCaption)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .transition(.opacity)
        }
    }
}

/// 墨黑的确认界面上地方小,写不下"我猜的":猜的那一行前面放一个小三角。
struct GuessMark: View {
    var size: CGFloat

    var body: some View { Image(systemName: "exclamationmark.triangle.fill").symbol(size, .medium).foregroundStyle(Tokens.warningOnInk).accessibilityHidden(true) }
}
