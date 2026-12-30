import GenUICore
import SwiftUI

// 几样东西对着看:表格,几个要紧的数,到了几成。

extension Text {
    /// 大的数和短的词:数字用衬线;中文用宋体,跟在数后面当单位时小一些。
    static func figure(_ text: String, _ size: CGFloat) -> Text {
        let hasNumber = text.contains(where: \.isNumber), number = Tokens.tNumber.font(size: size).monospacedDigit(), word = Tokens.tDisplay.font(size: hasNumber ? size * 0.68 : size)
        var result = AttributedString()
        for character in text {
            var one = AttributedString(String(character))
            one.font = character.unicodeScalars.contains { $0.properties.isIdeographic } ? word : number
            result += one
        }
        return Text(result)
    }
}

/// 一行一样东西,一列一个方面。窄得放不下时,一样东西一段,方面写在前面。
struct TableView: View {
    @Environment(\.isCompact) private var isCompact
    var id: String
    var props: TableProps

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !isStacked {
                if props.columns.contains(where: { !$0.isEmpty }) {
                    line { column in Text(props.columns[column]).type(Tokens.tLabel).fontWeight(column == props.strong ? .bold : nil).wrapsFully() }.padding(.bottom, 10).appearsWhole()
                }
            }
            ForEach(props.rows.indices, id: \.self) { row in
                VStack(alignment: .leading, spacing: 0) {
                    if row > 0 || !isStacked { Rectangle().fill(Tokens.hairline).frame(height: 1).accessibilityHidden(true) }
                    Group { if isStacked { stack(row) } else { line { cell(row, $0) } } }.padding(.vertical, 11)
                }
                .accessibilityElement(children: .combine)
                .spot("\(id)/\(row + 1)")
                .appearsWhole()
            }
        }
        .monospacedDigit()
    }

    private func line(@ViewBuilder _ cell: @escaping (Int) -> some View) -> some View {
        ShareRow(shares: shares) {
            ForEach(props.columns.indices, id: \.self) { column in cell(column).multilineTextAlignment(props.isNumeric(column) ? .trailing : .leading).frame(maxWidth: .infinity, alignment: props.isNumeric(column) ? .trailing : .leading) }
        }
    }

    /// 数字不拆成两行:实在放不下就小一点。
    @ViewBuilder
    private func cell(_ row: Int, _ column: Int) -> some View {
        let text = Text(AttributedString(prose: props.cell(row, column))).type(column == 0 ? Tokens.tLabel : Tokens.tBody).fontWeight(column == props.strong ? .semibold : nil)
        if props.isNumeric(column) { text.lineLimit(1).minimumScaleFactor(0.7) } else { text.wrapsFully() }
    }

    private func stack(_ row: Int) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(props.cell(row, 0)).type(Tokens.tTitle).wrapsFully()
            ForEach(props.columns.indices.dropFirst(), id: \.self) { column in
                HStack(alignment: .firstTextBaseline, spacing: Tokens.s3) {
                    Text(props.columns[column]).type(Tokens.tCaption).frame(width: 84, alignment: .leading)
                    cell(row, column)
                }
            }
        }
    }

    /// 每一列最长的一格有多少字。
    private var weights: [Double] {
        props.columns.indices.map { column in ([props.columns[column]] + props.rows.indices.map { props.cell($0, column) }).map { Glance.weight($0) }.max() ?? 0 }
    }
    /// 字多的列宽一些,可是相差不太多。数字比字母宽,多分一点。
    private var shares: [Double] { weights.enumerated().map { min(13, max(3.5, $1 * (props.isNumeric($0) ? 1.3 : 1))) } }
    private var isStacked: Bool { isCompact && props.columns.count > 2 && weights.reduce(0) { $0 + min(88, $1 * 14) } + Double(props.columns.count - 1) * Tokens.s4 > 306 }
}

/// 一行里的几格,按份数分宽度。每一行的份数一样,上下就对得齐。
private struct ShareRow: Layout {
    var shares: [Double]
    var spacing: CGFloat = Tokens.s4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.map { $0.isFinite ? $0 : 0 } ?? CGFloat(shares.reduce(0, +)) * 15
        return CGSize(width: width, height: zip(subviews, widths(width)).map { $0.sizeThatFits(.init(width: $1, height: nil)).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = widths(bounds.width), proposals = widths.map { ProposedViewSize(width: $0, height: nil) }
        let baseline = zip(subviews, proposals).map { $0.dimensions(in: $1)[.firstTextBaseline] }.max() ?? 0
        var x = bounds.minX
        for (subview, proposal) in zip(subviews, proposals) {
            subview.place(at: CGPoint(x: x, y: bounds.minY + baseline - subview.dimensions(in: proposal)[.firstTextBaseline]), proposal: proposal)
            x += (proposal.width ?? 0) + spacing
        }
    }

    private func widths(_ width: CGFloat) -> [CGFloat] {
        let room = max(0, width - spacing * CGFloat(max(0, shares.count - 1))), whole = max(0.1, shares.reduce(0, +))
        return shares.map { room * $0 / whole }
    }
}

/// 几个要紧的数,每个带着自己的名字。只有一个时写得最大;写的是一句话时,一行一条。
struct FactsView: View {
    @Environment(\.isCompact) private var isCompact
    var id: String
    var props: FactsProps

    var body: some View {
        // 只有一个很短的数时写得最大;一句话那么长的,照平常一行一条。
        if props.items.count == 1, let item = props.items.first, longest <= 8 {
            tile(item, size: isCompact ? 44 : 54).spot("\(id)/1").appearsWhole()
        } else if longest <= (isCompact ? 7 : 9) {
            let columns = isCompact || props.items.count == 4 ? 2 : min(3, props.items.count)
            VStack(alignment: .leading, spacing: Tokens.s5) {
                ForEach(Array(stride(from: 0, to: props.items.count, by: columns)), id: \.self) { start in
                    HStack(alignment: .top, spacing: Tokens.s4) {
                        ForEach(start..<start + columns, id: \.self) { index in
                            Group {
                                if props.items.indices.contains(index) { tile(props.items[index], size: isCompact ? 26 : 30).spot("\(id)/\(index + 1)") } else { Color.clear.frame(height: 1) }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .appearsWhole()
                }
            }
        } else {
            VStack(spacing: Tokens.s4) {
                ForEach(Array(props.items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: Tokens.s3) {
                        if let symbol = Symbols.find(item.symbol) { Image(systemName: symbol).symbol(Symbols.size(symbol, 15, in: 22), .medium).foregroundStyle(Tokens.ink).frame(width: 22).accessibilityHidden(true) }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.label).type(Tokens.tBody).wrapsFully()
                            if let detail = item.detail { Text(detail).type(Tokens.tCaption).wrapsFully() }
                        }
                        Spacer(minLength: Tokens.s3)
                        Text(item.value).type(Tokens.tTitle).monospacedDigit().multilineTextAlignment(.trailing).wrapsFully().contentTransition(.numericText())
                    }
                    .accessibilityElement(children: .combine)
                    .spot("\(id)/\(index + 1)")
                    .appearsWhole()
                }
            }
        }
    }

    private var longest: Double { props.items.map { Glance.weight($0.value) }.max() ?? 0 }

    private func tile(_ item: FactsProps.Item, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if let symbol = Symbols.find(item.symbol) { Image(systemName: symbol).symbol(13, .medium).foregroundStyle(Tokens.ink).accessibilityHidden(true) }
                Text(item.label).type(Tokens.tLabel).wrapsFully()
            }
            Text.figure(item.value, size).inked(Tokens.text1, isLarge: true).lineLimit(1).minimumScaleFactor(0.45).contentTransition(.numericText())
            if let detail = item.detail { Text(detail).type(Tokens.tCaption).monospacedDigit().wrapsFully() }
        }
        .accessibilityElement(children: .combine)
    }
}

/// 到了几成:一个环,或者一条。
struct GaugeView: View {
    @Environment(ScreenModel.self) private var model
    var props: GaugeProps

    var body: some View {
        let value = model.state.number(props.value), low = props.min ?? 0, high = props.max ?? 100
        let fraction = high > low && value.isFinite ? min(1, max(0, (value - low) / (high - low))) : 0
        let words = ScreenState.written(value, unit: props.unit ?? (props.min == nil && props.max == nil ? "%" : nil))
        Group {
            if props.style == .bar {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(alignment: .firstTextBaseline, spacing: Tokens.s3) {
                        Text(props.label).type(Tokens.tBody).wrapsFully()
                        Spacer(minLength: 0)
                        Text(words).type(Tokens.tTitle).monospacedDigit().contentTransition(.numericText())
                    }
                    Track(fraction: fraction, height: 10)
                    if let detail = props.detail { Text(detail).type(Tokens.tCaption).wrapsFully() }
                }
            } else {
                // 边上放得下就写在边上,放不下写在下面。
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Tokens.s5) { ring(fraction, words); caption.frame(minWidth: 116, idealWidth: 116, maxWidth: .infinity, alignment: .leading) }
                    VStack(alignment: .leading, spacing: Tokens.s3) { ring(fraction, words); caption }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(props.label)
        .accessibilityValue([words, props.detail].compactMap(\.self).joined(separator: ", "))
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(props.label).type(Tokens.tTitle).wrapsFully()
            if let detail = props.detail { Text(detail).type(Tokens.tCaption).wrapsFully() }
        }
    }

    private func ring(_ fraction: Double, _ words: String) -> some View {
        ProgressRing(fraction: fraction, width: 9)
            .frame(width: 96, height: 96)
            .overlay { Text.figure(words, 24).inked(Tokens.text1, isLarge: true).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText()).padding(.horizontal, 15) }
    }
}

/// 一圈走了几成,从正上方开始。
struct ProgressRing: View {
    var fraction: Double
    var width: CGFloat

    var body: some View {
        ZStack {
            Circle().inset(by: width / 2).stroke(Tokens.ink.opacity(0.12), lineWidth: width)
            Circle().inset(by: width / 2).trim(from: 0, to: fraction).stroke(Tokens.ink, style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90)).opacity(fraction > 0 ? 1 : 0)
        }
    }
}

/// 一条走了几成。
struct Track: View {
    var fraction: Double
    var height: CGFloat

    var body: some View {
        Capsule(style: .continuous).fill(Tokens.ink.opacity(0.12)).frame(height: height)
            .overlay(alignment: .leading) { GeometryReader { proxy in Capsule(style: .continuous).fill(Tokens.ink).frame(width: fraction <= 0 ? 0 : max(height, proxy.size.width * fraction)) } }
    }
}
