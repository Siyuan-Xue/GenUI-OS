import GenUIAgent
import SwiftUI

/// 用户的原话和照片,在大标题的位置。说的时候、说完了、开始画,都是它。
struct SpokenWords: View {
    @Environment(\.isLatin) private var isLatin
    @Environment(\.screenLayout) private var layout
    var words: String
    var photos: [NSImage]
    var text: SystemText
    /// 还没发:一个字也不省,看清楚了再发。
    var isWhole = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.s4) {
            if !words.isEmpty {
                Text(words)
                    // 话长了就小一号,不把整个窗口占满。
                    .font(words.count > 40 ? Tokens.tTitle.font() : Tokens.tDisplay.font(size: layout.titleSize, latin: isLatin))
                    .inked(Tokens.text1, isLarge: words.count <= 40)
                    .lineLimit(isWhole ? nil : 4)
                    .wrapsFully()
                    .accessibilityAddTraits(.isHeader)
            }
            if !photos.isEmpty {
                HStack(spacing: Tokens.s2) {
                    ForEach(Array(photos.enumerated()), id: \.offset) { _, photo in Thumbnail(image: photo) }
                }
                .accessibilityElement()
                .accessibilityLabel(text.photoOnly(photos.count))
            }
        }
    }
}

/// 一张小图。
struct Thumbnail: View {
    var image: NSImage

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: 56, height: 56)
            .clipShape(SoftRect(radius: 15))
            .overlay { SoftRect(radius: 15).strokeBorder(Tokens.hairline, lineWidth: 1) }
    }
}

/// 还没有内容时的占位。
struct PlaceholderLines: View {
    @Environment(ScreenModel.self) private var model
    /// 几行字各占多宽。
    private let lines: [CGFloat] = [0.42, 0.88, 0.76, 0.6]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.s5) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, width in
                Capsule(style: .continuous).fill(Color.well)
                    .frame(height: 14)
                    .containerRelativeWidth(width)
            }
        }
        .breathing()
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement()
        .accessibilityLabel(model.text.working)
    }
}

private extension View {
    /// 占所在一列宽度的几分之几。
    func containerRelativeWidth(_ fraction: CGFloat) -> some View {
        frame(maxWidth: .infinity).scaleEffect(x: fraction, anchor: .leading)
    }
}

/// 没有画成。一句话说清楚,能做什么就给什么按钮。
struct ProblemView: View {
    @Environment(ScreenModel.self) private var model
    var problem: ScreenModel.Problem

    var body: some View {
        GlassCard {
            Text(model.text.explain(problem)).type(Tokens.tTitle).wrapsFully()
            RetryButton()
        }
    }
}

/// 能再试的才有。
struct RetryButton: View {
    @Environment(AppModel.self) private var app
    @Environment(ScreenModel.self) private var model

    var body: some View {
        if model.request != nil { CardButton(title: model.text.tryAgain, action: app.retry) }
    }
}
