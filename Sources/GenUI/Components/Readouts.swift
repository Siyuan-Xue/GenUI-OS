import Charts
import GenUICore
import SwiftUI

/// 钱花在哪几类上:一个环,右边或下面写着每一类。只用墨黑的深浅,雾蓝留给 Agent。
struct ChartView: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isCompact
    var id: String
    var props: ChartProps
    private static let shades: [Double] = [0.9, 0.58, 0.34, 0.18, 0.1]

    var body: some View {
        let groups = Array(model.state.groups(props).enumerated())
        let layout = isCompact ? AnyLayout(VStackLayout(spacing: Tokens.s5)) : AnyLayout(HStackLayout(spacing: Tokens.s7))
        layout {
            Chart(groups, id: \.element.id) { index, group in
                SectorMark(angle: .value("", group.amount.double), innerRadius: .ratio(0.74), angularInset: 1.5)
                    .cornerRadius(5)
                    .foregroundStyle(Tokens.ink.opacity(group.isActive ? Self.shades[min(index, 4)] : 0.06))
                    // 旁边有同样的一列字,不读两遍。
                    .accessibilityHidden(true)
            }
            .frame(width: 176, height: 176)
            .overlay {
                VStack(spacing: 2) {
                    if let label = props.totalLabel { Text(label).type(Tokens.tCaption) }
                    Text(model.state.sum(props.list)?.formatted ?? "").font(Tokens.tNumber.font(size: 28)).inked(Tokens.text1, isLarge: true)
                }
            }
            VStack(spacing: Tokens.s2) {
                ForEach(groups, id: \.element.id) { index, group in
                    HStack(spacing: Tokens.s3) {
                        Circle().fill(Tokens.ink.opacity(Self.shades[min(index, 4)])).frame(width: 9, height: 9)
                        Text(group.label)
                        Spacer()
                        Text(group.amount.formatted).monospacedDigit()
                    }
                    .type(Tokens.tBody)
                    .accessibilityElement(children: .combine)
                    .spot("\(id)/\(group.id)")
                    .appearsWhole()
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// 已选的几项和合计。数字由应用按选中的内容算。
struct PriceSummaryView: View {
    @Environment(ScreenModel.self) private var model
    var props: PriceSummaryProps

    var body: some View {
        let items = model.state.selectedItems(props.list)
        VStack(spacing: Tokens.s3) {
            if items.isEmpty {
                Text(model.text.nothingPicked).type(Tokens.tBody).frame(maxWidth: .infinity, alignment: .leading).appearsWhole()
            }
            ForEach(items) { item in
                HStack {
                    Text(item.title).wrapsFully()
                    Spacer()
                    Text(item.price?.formatted ?? "").monospacedDigit()
                }
                .type(Tokens.tBody)
                .appearsWhole()
                .transition(.opacity)
            }
            if let total = model.state.total(props.list) {
                Rectangle().fill(Tokens.hairline).frame(height: 1).appearsWhole()
                HStack(alignment: .firstTextBaseline) {
                    Text(props.totalLabel).type(Tokens.tBody)
                    Spacer()
                    Text(total.formatted).font(Tokens.tNumber.font(size: 30)).inked(Tokens.text1, isLarge: true)
                        .contentTransition(.numericText())
                }
                .appearsWhole()
            }
        }
    }
}

struct PeopleView: View {
    @Environment(\.isLatin) private var isLatin
    var id: String
    var props: PeopleProps

    var body: some View {
        VStack(spacing: Tokens.s4) {
            ForEach(props.items) { person in
                HStack(spacing: Tokens.s4) {
                    Text(person.initial(isLatin: isLatin))
                        .type(Tokens.tTitle, person.isMe == true ? Tokens.textOnInk : Tokens.text1)
                        .frame(width: 42, height: 42)
                        .background(person.isMe == true ? Tokens.ink : Color.well, in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(person.name).type(Tokens.tTitle).wrapsFully()
                        if let detail = person.detail { Text(detail).type(Tokens.tLabel).wrapsFully() }
                    }
                    Spacer()
                    if let value = person.value { Text(value).type(Tokens.tTitle) }
                }
                .monospacedDigit()
                .accessibilityElement(children: .combine)
                .spot("\(id)/\(person.id)")
                .appearsWhole()
            }
        }
    }
}

struct StepsView: View {
    @Environment(AppModel.self) private var app
    var id: String
    var props: StepsProps

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(props.items.enumerated()), id: \.offset) { index, step in
                Group {
                    // 一件大事的计划里,每一步都点得开。
                    if let act = app.act(on: step.title, step.state) {
                        Button(action: act) { row(step, index, opens: true).contentShape(Rectangle()) }.buttonStyle(.plain)
                    } else { row(step, index) }
                }
                .spot("\(id)/\(index + 1)")
                .appearsWhole()
            }
        }
    }

    private func row(_ step: StepsProps.Step, _ index: Int, opens: Bool = false) -> some View {
        HStack(alignment: .top, spacing: Tokens.s4) {
            VStack(spacing: 4) {
                marker(step, index: index)
                if index < props.items.count - 1 {
                    Rectangle().fill(Tokens.hairline).frame(width: 2).frame(minHeight: 14, maxHeight: .infinity)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(step.title).type(Tokens.tBody)
                if let detail = step.detail { Text(detail).type(Tokens.tCaption) }
            }
            .padding(.top, side / 2 - 10)
            .padding(.bottom, index < props.items.count - 1 ? Tokens.s4 : 0)
            if opens {
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").symbol(12, .semibold).foregroundStyle(Tokens.ink).frame(height: side).accessibilityHidden(true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    /// 有一步带图标时,圆都大一些。
    private var side: CGFloat { props.items.contains { Symbols.find($0.symbol) != nil } ? 32 : 22 }

    private func marker(_ step: StepsProps.Step, index: Int) -> some View {
        let isCurrent = step.state == .current, color = isCurrent ? Tokens.textOnInk : Tokens.text1
        return ZStack {
            if step.state == .done { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(color) }
            else if let symbol = Symbols.find(step.symbol) { Image(systemName: symbol).symbol(14, .medium).foregroundStyle(color) }
            else { Text(String(index + 1)).type(Tokens.tCaption, color) }
        }
        .frame(width: side, height: side)
        .background(isCurrent ? Tokens.ink : Color.well, in: Circle())
    }
}
