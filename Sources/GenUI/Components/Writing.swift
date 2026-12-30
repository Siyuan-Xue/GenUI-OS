import AppKit
import GenUICore
import SwiftUI

// 用字说的:一段话、一句大的、一条式子、一整篇可以拷走的。

extension AttributedString {
    /// 一行里的加粗、斜体和代码。链接只留字:设备上没有别的地方可去。
    init(prose text: String) {
        var rich = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
        for range in rich.runs.filter({ $0.link != nil }).map(\.range) { rich[range].link = nil }
        self = rich
    }

    /// 替用户猜的几样,在写好的信里也换成那种颜色:发出去之前看得到哪里是猜的。拷走的是平常的字。
    @MainActor func marking(_ guesses: [String], _ color: Color) -> AttributedString {
        var marked = self
        var ranges: [Range<AttributedString.Index>] = []
        for guess in guesses where guess.count > 1 {
            var start = startIndex
            while let range = self[start..<endIndex].range(of: guess) { ranges.append(range); start = range.upperBound }
        }
        for range in ranges { marked[range].foregroundColor = color }
        return marked
    }

    private static let high = Dictionary(uniqueKeysWithValues: zip("⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁼⁽⁾ⁿⁱ", "0123456789+−=()ni"))
    private static let low = Dictionary(uniqueKeysWithValues: zip("₀₁₂₃₄₅₆₇₈₉₊₋₌₍₎ₐₑₒₓₙₘₖᵢⱼ", "0123456789+−=()aeoxnmkij"))

    /// 一条式子。上标和下标换成缩小的平常的字:系统的衬线字体里,这些小字前后空得很开。
    init(formula text: String, size: CGFloat) {
        self.init()
        for letter in text {
            let small = Self.high[letter] ?? Self.low[letter]
            var piece = AttributedString(String(small ?? letter))
            if small != nil { (piece.font, piece.baselineOffset) = (.system(size: size * 0.66, design: .serif), size * (Self.high[letter] == nil ? -0.14 : 0.36)) }
            append(piece)
        }
    }
}

/// 小屏幕上替用户写的话:照着猜的写的几个字换一种颜色,底下也跟着亮一点,才读得清。
struct GuessedText: View {
    @Environment(\.zoom) private var zoom
    var text: String
    var guesses: [String]
    var token: TypeToken
    var color = Tokens.text1

    var body: some View {
        let isMarked = guesses.contains { $0.count > 1 && text.contains($0) }, needed = token.size * zoom >= GlassText.bold ? GlassText.large : GlassText.small
        Text(isMarked ? AttributedString(text).marking(guesses, Tokens.warning) : AttributedString(text)).type(token, color).readable(isMarked ? needed * Wallpaper.warning : 0)
    }
}

struct WritingView: View {
    @Environment(\.isCompact) private var isCompact
    @Environment(\.isLatin) private var isLatin
    var id: String
    var props: TextProps

    var body: some View {
        switch props.style ?? .body {
        case .body: Paragraphs(id: id, text: props.text)
        case .lead: Paragraphs(id: id, text: props.text, token: TypeToken(size: isCompact ? 18 : 20, weight: .regular, lineHeight: 1.5, face: .cn))
        case .big: single { Text(rich).font(Tokens.tDisplay.font(size: bigSize, latin: isLatin)).inked(Tokens.text1, isLarge: true).wrapsFully() }
        case .quote:
            single {
                Text(rich).font(Tokens.tDisplay.font(size: isCompact ? 21 : 24, latin: isLatin)).lineSpacing(6).inked(Tokens.text1).wrapsFully()
                    .padding(.leading, Tokens.s5)
                    .overlay(alignment: .leading) { Capsule(style: .continuous).fill(Tokens.ink).frame(width: 3) }
            }
        case .formula:
            single {
                Text(AttributedString(formula: props.text, size: isCompact ? 21 : 25)).font(.system(size: isCompact ? 21 : 25, design: .serif)).lineSpacing(6).inked(Tokens.text1)
                    .multilineTextAlignment(.center).minimumScaleFactor(0.6).wrapsFully()
                    .accessibilityLabel(props.text)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Tokens.s2)
            }
        }
    }

    private var rich: AttributedString { AttributedString(prose: props.text) }

    /// 字越少写得越大。
    private var bigSize: CGFloat {
        let weight = Glance.weight(props.text), width: CGFloat = isCompact ? 300 : 560
        return min(isCompact ? 60 : 84, max(isCompact ? 28 : 34, width / max(1, weight)))
    }

    private func single(@ViewBuilder _ content: () -> some View) -> some View { content().spot(id).appearsWhole() }
}

/// 几段文字,每段一条。小标题、条目和编号各有各的样子。
struct Paragraphs: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.zoom) private var zoom
    var id: String
    var text: String
    var token = Tokens.tBody
    /// 写在纸上的一封信:两行以上的一段接着往下写,不在纸上留一块空白。
    var isLetter = false

    var body: some View {
        let blocks = Prose.blocks(text)
        VStack(alignment: .leading, spacing: token.size * 0.8 * zoom) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                line(block, isFirst: index == 0)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .spot(blocks.count == 1 ? id : "\(id)/\(index + 1)")
                    .appearsWhole(upTo: isLetter ? 0.08 : 1.0 / 3)
            }
        }
    }

    @ViewBuilder
    private func line(_ block: Prose.Block, isFirst: Bool) -> some View {
        let words = Text(isLetter ? AttributedString(prose: block.text).marking(model.state.guesses, Tokens.warning) : AttributedString(prose: block.text))
        switch block {
        case .paragraph: words.type(token).wrapsFully()
        case .heading: words.type(TypeToken(size: token.size + 2, weight: .semibold, lineHeight: 1.35, face: .cn)).wrapsFully().padding(.top, isFirst ? 0 : 4 * zoom).accessibilityAddTraits(.isHeader)
        case .item(_, let mark, let level):
            HStack(alignment: .firstTextBaseline, spacing: 9 * zoom) {
                Text(mark.map { "\($0)." } ?? "•").type(TypeToken(size: token.size, weight: mark == nil ? .bold : .medium, lineHeight: token.lineHeight, face: .cn)).monospacedDigit()
                    .frame(minWidth: (mark == nil ? 8 : 18) * zoom, alignment: .leading)
                words.type(token).wrapsFully()
            }
            .padding(.leading, CGFloat(level) * 20 * zoom)
            .accessibilityElement(children: .combine)
        }
    }
}

/// 可以带走的一整篇:信写在一张白纸上,代码写在墨黑上。
struct DocumentView: View {
    @Environment(ScreenModel.self) private var model
    var id: String
    var props: DocumentProps

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.s4) {
            HStack(spacing: Tokens.s3) {
                if let title = props.title { SectionHeading(title) }
                Spacer(minLength: 0)
                // 还没写完的不能拷。
                if model.phase == .ready { CopyButton(text: props.style == .code ? props.text : Prose.letter(props.text)).transition(.opacity) }
            }
            .frame(minHeight: 34)
            .appearsWhole()
            if props.style == .code {
                CodeBlock(text: props.text).spot(id)
            } else {
                Paragraphs(id: id, text: props.text, token: TypeToken(size: 16, weight: .regular, lineHeight: 1.62, face: .cn), isLetter: true)
                    .padding(Tokens.s5)
                    .background(.white.opacity(0.56), in: SoftRect.inset)
            }
        }
    }
}

/// 长的一行不折,横着看得全。行数多的先露出开头,下面怎么用不会被它推到很远;拷贝总是整段。
private struct CodeBlock: View {
    @Environment(ScreenModel.self) private var model
    @State private var isOpen = false
    var text: String
    /// 先露出几行。只多出两三行的不值得收。
    private static let start = 14, few = 3

    var body: some View {
        let all = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init), isLong = all.count > Self.start + Self.few
        // 还在写的时候也只露这么多,写完了界面不会一下子缩回去。
        let isCut = !isOpen && (isLong || model.phase != .ready && all.count > Self.start)
        VStack(alignment: .leading, spacing: Tokens.s4) {
            block(isCut ? Array(all.prefix(Self.start)) : all, isCut: isCut)
            if isLong, model.phase == .ready {
                CardButton(title: isOpen ? model.text.showLess : model.text.showLines(all.count), symbol: isOpen ? "chevron.up" : "chevron.down") { withAnimation(.glide) { isOpen.toggle() } }
            }
        }
    }

    private func block(_ lines: [String], isCut: Bool) -> some View {
        ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line.isEmpty ? " " : line).font(.system(size: 13, design: .monospaced)).inked(Self.isRemark(line) ? Tokens.textOnInk2 : Tokens.textOnInk).lineLimit(1).fixedSize().frame(height: 21)
                }
            }
            .padding(Tokens.s5)
        }
        .scrollIndicators(.hidden)
        .scrollEdgeEffectHidden(true, for: .all)
        // 最后两行淡下去,看得出后面还有。
        .overlay(alignment: .bottom) { if isCut { LinearGradient(colors: [Tokens.ink.opacity(0), Tokens.ink], startPoint: .top, endPoint: .bottom).frame(height: 62).allowsHitTesting(false) } }
        .background(Tokens.ink, in: SoftRect.inset)
        .clipShape(SoftRect.inset)
        .accessibilityElement()
        .accessibilityLabel(text)
    }

    /// 写给人看的一行。
    private static func isRemark(_ line: String) -> Bool {
        let line = line.trimmingCharacters(in: .whitespaces)
        return ["//", "# ", "-- ", "/*", "* ", "<!--"].contains { line.hasPrefix($0) }
    }
}

/// 拷走一整篇。拷好了,按钮上说一声。
struct CopyButton: View {
    @Environment(ScreenModel.self) private var model
    @State private var copies = 0
    @State private var isCopied = false
    var text: String

    var body: some View {
        CardButton(title: isCopied ? model.text.copied : model.text.copy, symbol: isCopied ? "checkmark" : "doc.on.doc") {
            Self.copy(text)
            (copies, isCopied) = (copies + 1, true)
        }
        .task(id: copies) {
            guard copies > 0, (try? await Task.sleep(for: .seconds(1.8))) != nil else { return }
            withAnimation(.micro) { isCopied = false }
        }
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// 和别人的话。别人的在左,自己的在右,墨黑。
struct MessagesView: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isCompact
    var id: String
    var props: MessagesProps

    var body: some View {
        VStack(spacing: Tokens.s4) {
            ForEach(Array(props.items.enumerated()), id: \.offset) { index, item in
                let isMe = item.isMe == true, isSame = index > 0 && props.items[index - 1].from == item.from
                VStack(alignment: isMe ? .trailing : .leading, spacing: 5) {
                    if !isSame { Text([item.from, item.time].compactMap(\.self).joined(separator: " · ")).type(Tokens.tCaption).monospacedDigit().padding(.horizontal, 6) }
                    Text(AttributedString(prose: item.text).marking(isMe ? model.state.guesses : [], Tokens.warningOnInk)).type(Tokens.tBody, isMe ? Tokens.textOnInk : Tokens.text1).wrapsFully()
                        .padding(.horizontal, Tokens.s4).padding(.vertical, 11)
                        .background(isMe ? Tokens.ink : .white.opacity(0.6), in: SoftRect(radius: 20))
                }
                .padding(isMe ? .leading : .trailing, isCompact ? 36 : 96)
                .frame(maxWidth: .infinity, alignment: isMe ? .trailing : .leading)
                .padding(.top, isSame ? -Tokens.s2 : 0)
                .accessibilityElement(children: .combine)
                .spot("\(id)/\(index + 1)")
                .appearsWhole()
            }
        }
    }
}
