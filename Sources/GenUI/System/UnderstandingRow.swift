import GenUICore
import SwiftUI

/// 理解条目:用户说过、标题里又没有写的几样。猜的不在这里,醒目地写在卡片的标题下面(见 GuessNote)。能改的点开,这一排就换成它的几种说法,选一个再换回来;其余的只是写明白。刚改过的一条带雾蓝描边。
/// 不用系统的弹出菜单:那是 Mac 的样子,也会盖住下面的内容。
struct UnderstandingRow: View {
    @Environment(ScreenModel.self) private var model
    /// 点开的是哪一条。
    @State private var open: String? = nil
    /// 竖着排成一列,靠右:戴着眼镜看时,它在主要的那张卡片左边。
    var isStacked = false

    var body: some View {
        let items = model.state.facts
        if !items.isEmpty { row(items) }
    }

    private func row(_ items: [Understanding]) -> some View {
        let layout = isStacked ? AnyLayout(VStackLayout(alignment: .trailing, spacing: Tokens.s3)) : AnyLayout(FlowLayout(spacing: Tokens.s2))
        return GlassEffectContainer(spacing: 0) {
            layout {
                if let item = items.first(where: { $0.id == open }), let options = item.options {
                    ForEach(options) { option in
                        OptionChip(title: option.label, isOn: model.state.understanding[item.id]?.value == option.value) {
                            open = nil
                            if model.state.understanding[item.id]?.value != option.value { model.correct(item, to: option.value) }
                        }
                    }
                } else {
                    ForEach(items) { item in UnderstandingChip(item: item) { open = item.id } }
                }
            }
        }
        .frame(maxWidth: isStacked ? .infinity : nil, alignment: .trailing)
        .animation(.glide, value: open)
        .background { if open != nil { KeyPress(.escape) { open = nil } } }
    }
}

private struct UnderstandingChip: View {
    static let height: CGFloat = 36

    @Environment(ScreenModel.self) private var model
    var item: Understanding
    var open: () -> Void

    var body: some View {
        let shape = Capsule(style: .continuous), changed = model.state.understanding[item.id]?.changed == true
        if model.state.isAdjustable(item), item.options != nil {
            Button(action: open) {
                label
                    // 描边画在玻璃上面的内容里;画在玻璃外面会被玻璃盖住。
                    .overlay { if changed { shape.strokeBorder(Tokens.mist800, lineWidth: 2) } }
                    .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityHint(model.text.change)
            .glass(shape, isInteractive: true)
        } else {
            label.glass(shape)
        }
    }

    private var label: some View {
        Text(model.state.text(ofUnderstanding: item.id))
            .type(Tokens.tLabel)
            .lineLimit(1)
            .padding(.horizontal, Tokens.s4)
            .frame(height: Self.height)
    }
}

/// 点开以后的一种说法。现在的这个是墨黑,再按它就是不改了。
private struct OptionChip: View {
    var title: String
    var isOn: Bool
    var action: () -> Void

    var body: some View {
        let shape = Capsule(style: .continuous)
        Button(action: action) {
            Text(title).type(Tokens.tLabel, isOn ? Tokens.textOnInk : Tokens.text1).lineLimit(1)
                .padding(.horizontal, Tokens.s4)
                .frame(height: UnderstandingChip.height)
                // 墨黑画在玻璃上面。不放玻璃的话,旁边几块玻璃会把它挡住,按不到。
                .background { if isOn { shape.fill(Tokens.ink) } }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .glass(shape, isInteractive: true)
    }
}

/// 一行放不下就换行。
struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = place(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: rows.map(\.maxX).max() ?? 0, height: rows.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, place(subviews, width: bounds.width)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .init(frame.size))
        }
    }

    private func place(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var origin = CGPoint.zero, rowHeight: CGFloat = 0
        return subviews.map { subview in
            var size = subview.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if origin.x > 0, origin.x + size.width > width + 0.5 {
                origin = CGPoint(x: 0, y: origin.y + rowHeight + spacing)
                rowHeight = 0
            }
            defer { origin.x += size.width + spacing; rowHeight = max(rowHeight, size.height) }
            return CGRect(origin: origin, size: size)
        }
    }
}
