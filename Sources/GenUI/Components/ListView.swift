import GenUICore
import SwiftUI

struct ListView: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isCompact
    var id: String
    var props: ListProps

    var body: some View {
        let state = model.state
        // 看得见的是哪几项由状态算,写着的字用换好了数的这一份。
        let items = state.visibleItems(id).compactMap { shown in props.items.first { $0.id == shown.id } }
        // 每一项的图标都一样时,图标什么也没说,不画。
        // 手机上一行里有勾又有价钱时,再加图标,字只剩一半宽,也不画。
        let isTight = isCompact && props.selection != .none && props.items.contains { $0.price != nil }
        let hasSymbols = !isTight && (Set(props.items.map(\.symbol)).count > 1 || props.items.count == 1)
        let lowest = props.lowestBadge == nil ? nil : state.lowestPriced(id)
        VStack(spacing: Tokens.s3) {
            ForEach(items) { item in
                let isSelected = state.selections[id]?.contains(item.id) == true
                let row = ItemRow(item: item, detail: props.detail(of: item), selection: props.selection, isSelected: isSelected,
                                  badge: item.id == lowest ? props.lowestBadge : nil, hasSymbol: hasSymbols)
                Group {
                    if props.selection == .none {
                        row
                    } else {
                        Button { model.update(at: "\(id)/\(item.id)") { $0.select(item.id, in: id) } } label: { row.padding(.vertical, 6).contentShape(Rectangle()) }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .spot("\(id)/\(item.id)")
                .appearsWhole()
                .transition(.opacity)
            }
            if items.isEmpty { empty(state) }
        }
    }

    private func empty(_ state: ScreenState) -> some View {
        VStack(spacing: Tokens.s4) {
            Text(props.empty ?? "—").type(Tokens.tBody).wrapsFully()
            if state.canClearFilters(on: id) {
                CardButton(title: model.text.showAll) { model.update { $0.clearFilters(on: id) } }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Tokens.s5)
        .transition(.opacity)
    }
}

/// 简短的一串条目:什么时候写得最大,下面是做什么和 Agent 的一句话。
struct BriefList: View {
    var id: String
    var items: [ListProps.Item]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.s5) {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.detail ?? "").font(.system(size: 21, weight: .medium)).inked(Tokens.text1)
                    Text(item.title).type(Tokens.tTitle)
                    if let note = item.note { Text(note).type(Tokens.tCaption) }
                }
                .wrapsFully()
                .monospacedDigit()
                .accessibilityElement(children: .combine)
                .spot("\(id)/\(item.id)")
                .appearsWhole()
            }
        }
    }
}

private struct ItemRow: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isPhone
    var item: ListProps.Item
    var detail: String?
    var selection: ListProps.Selection
    var isSelected: Bool
    var badge: String?
    var hasSymbol = true

    private var isCompact: Bool { selection == .none }

    var body: some View {
        HStack(spacing: Tokens.s4) {
            if !isCompact {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(Tokens.ink)
                    .readable(GlassText.large)
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
            }
            if hasSymbol, let symbol = Symbols.find(item.symbol) { SymbolMark(name: symbol) }
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).wrapsFully()
                    .font(isCompact ? Tokens.tBody.font().weight(.medium) : Tokens.tTitle.font())
                    .inked(Tokens.text1)
                if item.rating != nil || detail != nil {
                    subtitle.type(isCompact ? Tokens.tCaption : Tokens.tBody).wrapsFully()
                }
                if let note = item.note { Text(note).type(Tokens.tLabel).wrapsFully() }
            }
            // 文字占满价格左边的地方,中间只隔一个间距:手机上英文的一句本来就长。
            .frame(maxWidth: .infinity, alignment: .leading)
            // 手机上标签放在价格下面,标题才不会被挤成好几行。
            let layout = isPhone ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 5)) : AnyLayout(HStackLayout(spacing: Tokens.s4))
            layout {
                if !isPhone, let badge { mark(badge) }
                if let price = item.price {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(price.formatted).font(isCompact ? Tokens.tBody.font() : Tokens.tTitle.font())
                        if let suffix = item.priceSuffix { Text(suffix).type(Tokens.tCaption) }
                    }
                    .inked(Tokens.text1)
                    .fixedSize()
                }
                if isPhone, let badge { mark(badge) }
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    /// 评分和说明写成一句,长了一起换行。
    private var subtitle: Text {
        let detail = self.detail ?? ""
        guard let rating = item.rating else { return Text(detail) }
        let star = Text(Image(systemName: "star.fill")).font(.system(size: 11)), score = rating.formatted(.number.precision(.fractionLength(1)))
        return Text("\(star) \(score)\(detail.isEmpty ? "" : " · \(detail)")")
    }

    private func mark(_ badge: String) -> some View { Text(badge).type(Tokens.tCaption).fixedSize() }
}

/// 评分:一颗星、一个数,后面可以跟一句。
struct RatingView: View {
    var value: Double
    var detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "star.fill").font(.system(size: 16)).accessibilityHidden(true)
            Text(value.formatted(.number.precision(.fractionLength(1)))).font(Tokens.tNumber.font(size: 28))
            if let detail { Text(detail).type(Tokens.tBody).wrapsFully().padding(.leading, Tokens.s2) }
        }
        .inked(Tokens.text1)
        .accessibilityElement(children: .combine)
    }
}
