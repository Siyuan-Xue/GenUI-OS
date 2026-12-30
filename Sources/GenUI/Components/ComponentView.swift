import GenUICore
import SwiftUI

/// 组件库的入口:图纸里的每一项,对应一个预先设计好的组件。它们都已经在玻璃卡片里了,自己不再垫玻璃,也不再垫卡片。
struct ComponentView: View {
    @Environment(ScreenModel.self) private var model
    var component: Component

    var body: some View {
        // 一条一条的东西各有自己的编号,里面自己记;其余的整块算一条。
        switch component.kind {
        case .card, .row, .column, .grid, .fold, .text, .document, .facts, .table, .diagram, .schedule, .month, .messages, .colors, .list, .steps, .people, .chart, .divider: content
        case .image, .map, .priceSummary, .plot, .drawing, .timer, .gauge, .slider: content.spot(component.id)
        // 要当心的事不藏:放不全也先露出开头,不留一张空卡片。
        case .notice(let props) where props.tone == .warning: content.spot(component.id)
        default: content.spot(component.id).appearsWhole()
        }
    }

    @ViewBuilder
    private var content: some View {
        // 写着现算的数的地方,换成此刻的数。
        switch model.state.resolved(component.kind) {
        case .card(let props):
            VStack(alignment: .leading, spacing: Tokens.s4) {
                if let title = props.title { SectionHeading(title).appearsWhole() }
                ForEach(model.state.children(of: component.id)) { ComponentView(component: $0).frame(maxWidth: .infinity, alignment: .leading).transition(.opacity) }
            }
        case .row: RowView(id: component.id)
        case .column: ColumnView(id: component.id)
        case .grid(let props): GridView(id: component.id, props: props)
        case .fold(let props): FoldView(id: component.id, props: props)
        case .heading(let props): SectionHeading(props.text)
        case .text(let props): WritingView(id: component.id, props: props)
        case .document(let props): DocumentView(id: component.id, props: props)
        case .messages(let props): MessagesView(id: component.id, props: props)
        case .table(let props): TableView(id: component.id, props: props)
        case .facts(let props): FactsView(id: component.id, props: props)
        case .gauge(let props): GaugeView(props: props).appearsPartly()
        case .plot(let props): PlotView(props: props).appearsPartly()
        case .drawing(let props): DrawingView(props: props).appearsPartly()
        case .diagram(let props): DiagramView(id: component.id, props: props).appearsPartly()
        case .colors(let props): ColorsView(id: component.id, props: props)
        case .slider(let props): SliderView(id: component.id, props: props)
        case .timer(let props): TimerView(id: component.id, props: props).appearsPartly()
        case .schedule(let props): ScheduleView(id: component.id, props: props)
        case .month(let props): MonthView(id: component.id, props: props).appearsPartly()
        case .list(let props): if model.state.blueprint.brief?.id == component.id { BriefList(id: component.id, items: props.items) } else { ListView(id: component.id, props: props) }
        case .button(let props): SecondaryButton(props: props)
        case .choice(let props): ChoiceView(id: component.id, props: props)
        case .toggle(let props): ToggleView(id: component.id, props: props)
        case .stepper(let props): StepperView(id: component.id, props: props)
        case .image(let props): PictureView(props: props).appearsPartly()
        case .chart(let props): ChartView(id: component.id, props: props)
        case .map(let props): MapView(id: component.id, props: props)
        case .calendar(let props): CalendarStrip(props: props)
        case .steps(let props): StepsView(id: component.id, props: props)
        case .priceSummary(let props): PriceSummaryView(props: props)
        case .people(let props): PeopleView(id: component.id, props: props)
        case .rating(let props): RatingView(value: props.value, detail: props.detail)
        case .notice(let props): NoticeView(props: props)
        case .divider: Rectangle().fill(Tokens.hairline).frame(height: 1).accessibilityHidden(true)
        }
    }
}

/// 小标题。和大标题说的一样时不写。
struct SectionHeading: View {
    @Environment(ScreenModel.self) private var model
    var text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        if !model.state.resolve(model.state.blueprint.title).contains(text) { Text(text).type(Tokens.tTitle).wrapsFully().accessibilityAddTraits(.isHeader) }
    }
}

/// 按价格排序,或者接着问:按下去和说了那一句一样。
private struct SecondaryButton: View {
    @Environment(AppModel.self) private var app
    @Environment(ScreenModel.self) private var model
    var props: ButtonProps

    var body: some View {
        if props.action.type == .ask {
            CardButton(title: model.state.resolve(props.label), symbol: "arrow.right") { app.ask(model.state.resolve(props.action.say ?? props.label)) }
        // 只剩一项或一项都没有时,没有什么可排的。
        } else if model.state.visibleItems(props.action.target).count > 1 {
            CardButton(title: model.state.resolve(props.label), isOn: model.state.sortedByPrice.contains(props.action.target)) { model.update { $0.toggleSortByPrice(props.action.target) } }
        }
    }
}

/// 卡片里的按钮:一层浅白的胶囊,不是玻璃。`isOn`:选中的那个,墨黑。
struct CardButton: View {
    @Environment(\.zoom) private var zoom
    var title: String
    var symbol: String?
    var isOn = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7 * zoom) {
                if let symbol { Image(systemName: symbol).symbol(12, .semibold).foregroundStyle(isOn ? Tokens.textOnInk : Tokens.ink).contentTransition(.symbolEffect(.replace)).accessibilityHidden(true) }
                Text(title).lineLimit(1).type(Tokens.tLabel, isOn ? Tokens.textOnInk : Tokens.text1)
            }
            .padding(.horizontal, Tokens.s4 * zoom).frame(height: 34 * zoom)
                .background(isOn ? Tokens.ink : Color.well, in: Capsule(style: .continuous))
                // 卡片很亮的地方,浅白看不出边。
                .overlay { if !isOn { Capsule(style: .continuous).strokeBorder(Tokens.ink.opacity(0.22)) } }
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .animation(.micro, value: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 提示,或者要当心的事。要当心的和替用户猜的一样,字换一种颜色。
struct NoticeView: View {
    var props: NoticeProps

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.s3) {
            if props.tone == .warning {
                Image(systemName: "exclamationmark.triangle").symbol(17, .semibold).foregroundStyle(Tokens.warning).accessibilityHidden(true)
                WarningText(text: props.text)
            } else {
                Image(systemName: "info.circle").font(.system(size: 14, weight: .medium)).accessibilityHidden(true)
                Text(props.text).wrapsFully()
            }
        }
        .type(Tokens.tBody)
    }
}
