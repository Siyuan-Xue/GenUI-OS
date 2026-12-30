import Foundation

/// 图纸:描述一个生成的界面。只有数据,没有代码。
///
/// 组件是一张平的表,每一项用 `parent` 指明自己放在谁里面;没有 `parent` 的放在界面的某个区域。
/// 付款、预约、发送的确认界面不在图纸里:图纸只能说"这个按钮需要确认",
/// 确认界面上写什么由应用按用户选中的内容自己写。
public struct Blueprint: Equatable, Sendable, Identifiable {
    public var version: Int
    public var id: String
    /// 短名字:主屏幕的小按钮和手表的顶上用。
    public var name: String
    public var locale: String
    /// 大标题。可以引用理解条目,如 `{understanding.date}去上海`。
    public var title: String
    public var understanding: [Understanding]
    /// 算一次、好几处要用的数,各有名字。只能用控件和写在前面的。
    public var values: [Worked] = []
    public var components: [Component]
    /// 模型顺手写进工作区的几笔,最多两笔(见 Workspace.swift)。
    public var notes: [Note] = []
    /// 这个界面是哪件大事里的一步,和整件事现在的计划(见 Goal.swift)。
    public var goal: Goal?
    /// 这个人接下来多半要做的事,最多两件。
    public var next: [NextStep] = []

    /// 还没有内容时的占位。
    public static let blank = Blueprint(version: supportedVersion, id: "", name: "", locale: "", title: "", understanding: [], components: [])

    /// 说的是整件大事,不是其中一步:模型只写计划,界面由应用照着画。
    public var isGoalItself: Bool { goal != nil && components.isEmpty }

    public func component(_ id: String) -> Component? { components.first { $0.id == id } }
    public func children(of id: String) -> [Component] { components.filter { $0.parent == id } }
    /// 直接放在这个区域里的组件。没有内容的卡片不画。有的组件看情况才出现,画的时候用 `ScreenState.top`。
    public func top(in region: Region) -> [Component] {
        components.filter { $0.parent == nil && $0.region == region && !$0.isPrimaryButton && !($0.isContainer && children(of: $0.id).isEmpty) }
    }
    /// 界面以一串简短的条目开头:每条一个很短的标签(什么时候、哪一方面)、一个标题,也许还有 Agent 的一句话,只看不选。
    /// 这样的界面不另写大标题:电脑和平板上第一条最大,其余并排;手机上排成一张清单。
    public var brief: Component? {
        guard let first = top(in: .main).first else { return nil }
        var candidate = first
        if case .card(let card) = first.kind {
            let inside = children(of: first.id)
            guard card.title == nil, inside.count == 1 else { return nil }
            candidate = inside[0]
        }
        guard case .list(let list) = candidate.kind, list.selection == .none, (2...5).contains(list.items.count),
              list.items.allSatisfy({ item in
                  guard let detail = item.detail, detail.unicodeScalars.reduce(0, { $0 + ($1.value > 0x2E7F ? 2 : 1) }) <= 16 else { return false }
                  return item.price == nil && item.rating == nil && item.avoid != true && item.title.count <= 24
              }) else { return nil }
        return candidate
    }
    /// 每个界面最多一个主要操作,固定放在窗口底部。只有以付款、预约或发送收尾的事才有。
    public var primaryButton: ButtonProps? {
        for component in components { if case .button(let props) = component.kind, props.style == .primary { return props } }
        return nil
    }
    public func list(_ id: String) -> ListProps? {
        if case .list(let props)? = component(id)?.kind { props } else { nil }
    }
}

/// 有名字的一个数,如每月还多少。
public struct Worked: Codable, Equatable, Sendable {
    public var id: String
    public var formula: String
}

/// 接下来多半要做的一件事:主屏幕上写短的,点了把整句话写在设备上,发不发由用户定。
public struct NextStep: Codable, Equatable, Hashable, Sendable {
    public var label: String
    public var ask: String

    public init(label: String, ask: String) { (self.label, self.ask) = (label, ask) }
}

/// 理解条目:系统对用户意图的理解。每一条不是有人说过的(`words` 是原话),就是猜的(`uncertain`)。没有空着的:不知道就猜一个,在界面上醒目地标出来。
public struct Understanding: Equatable, Sendable, Identifiable {
    public var id: String
    /// 这一条说的是什么,如"出发地"。
    public var label: String?
    public var value: String
    /// 从哪句话里知道的:原话里的几个字。应用会照着原话核对(见 Heard)。
    public var words: String?
    /// 可以换成的说法。没有时,这一条只能看。
    public var options: [Option]?
    /// 换了这一条之后,按哪个列表的哪个分类筛选。
    public var filter: Filter?
    public var changed: Bool?
    /// 是猜的。由应用判断,不由模型写。
    public var uncertain: Bool?

    public init(id: String, label: String? = nil, value: String, words: String? = nil, options: [Option]? = nil, filter: Filter? = nil, uncertain: Bool? = nil) {
        (self.id, self.label, self.value, self.words, self.options, self.filter, self.uncertain) = (id, label, value, words, options, filter, uncertain)
    }

    public func text(for value: String) -> String {
        options?.first { $0.value == value }?.label ?? value
    }
}

public struct Option: Codable, Equatable, Sendable, Identifiable {
    /// 表示"不筛选"的值。
    public static let any = "any"
    public var value: String
    public var label: String
    public var id: String { value }
}

public struct Filter: Codable, Equatable, Sendable {
    public var list: String
    public var facet: String
}

/// 界面的三个区域。窗口变宽变窄时,区域重新排列,而不是拉伸。
public enum Region: String, Codable, CaseIterable, Sendable { case main, side, more }

public struct Component: Equatable, Sendable, Identifiable {
    public var id: String
    public var parent: String?
    public var region: Region
    /// 什么时候才出现,如 `answer == 'b'`。没有就一直在。
    public var when: String?
    public var kind: Kind

    public var isPrimaryButton: Bool {
        if case .button(let props) = kind { props.style == .primary } else { false }
    }

    public enum Kind: Equatable, Sendable {
        case card(CardProps)
        case row
        case heading(HeadingProps)
        case text(TextProps)
        case list(ListProps)
        case button(ButtonProps)
        case choice(ChoiceProps)
        case toggle(ToggleProps)
        case stepper(StepperProps)
        case image(ImageProps)
        case chart(ChartProps)
        case map(MapProps)
        case calendar(CalendarProps)
        case steps(StepsProps)
        case priceSummary(PriceSummaryProps)
        case people(PeopleProps)
        case rating(RatingProps)
        case notice(NoticeProps)
        case divider
        case column
        case grid(GridProps)
        case fold(FoldProps)
        case document(DocumentProps)
        case table(TableProps)
        case plot(PlotProps)
        case facts(FactsProps)
        case gauge(GaugeProps)
        case slider(SliderProps)
        case timer(TimerProps)
        case drawing(DrawingProps)
        case diagram(DiagramProps)
        case schedule(ScheduleProps)
        case month(MonthProps)
        case messages(MessagesProps)
        case colors(ColorsProps)
    }
}

public struct CardProps: Codable, Equatable, Sendable { public var title: String? }
public struct HeadingProps: Codable, Equatable, Sendable { public var text: String }

public struct TextProps: Codable, Equatable, Sendable {
    public enum Tone: String, Codable, CaseIterable, Sendable { case primary, secondary }
    /// 开头一句大的,引用的话,算式,只有几个字的答案。没有就是正文。
    public enum Style: String, Codable, CaseIterable, Sendable { case body, lead, big, quote, formula }
    public var style: Style?
    public var text: String
    public var tone: Tone?
}

public struct ListProps: Codable, Equatable, Sendable {
    public enum Selection: String, Codable, CaseIterable, Sendable { case none, single, multiple }
    public var items: [Item]
    public var selection: Selection
    public var selected: [String]?
    /// 给看得见的几项里最便宜的一项加上的小字,由应用按实际价格判断。
    public var lowestBadge: String?
    /// 没有符合条件的内容时显示的话。
    public var empty: String?

    public struct Item: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var title: String
        public var symbol: String?
        public var detail: String?
        /// 图表里用的短名字。
        public var label: String?
        /// Agent 写给这位用户的一句话。
        public var note: String?
        /// 不建议选的一项,显示得淡一些。
        public var avoid: Bool?
        public var price: Money?
        public var priceSuffix: String?
        public var rating: Double?
        /// 钱付给谁、事情由谁来办。确认界面会写出来。
        public var provider: String?
        /// 班次号这类编号。确认界面会写出来。
        public var reference: String?
        public var facets: [String: String]?
    }

    /// 条目下面的那一句。由谁来办,在确认之前就要看得到:模型没写进条目里的,应用补上。
    /// 几项都是同一家时不必每一项都写,确认界面会写。
    public func detail(of item: Item) -> String? {
        let shown = [item.title, item.detail, item.note].compactMap(\.self)
        let provider = item.provider.flatMap { name in
            items.contains { $0.provider != name } && !shown.contains { $0.localizedCaseInsensitiveContains(name) } ? name : nil
        }
        let parts = [provider, item.detail].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

public struct ButtonProps: Codable, Equatable, Sendable {
    public enum Style: String, Codable, CaseIterable, Sendable { case primary, secondary }
    public var label: String
    public var style: Style
    public var action: Action

    public struct Action: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, CaseIterable, Sendable { case confirm, sortByPrice, ask }
        public var type: Kind
        /// 要确认的是哪一类事。只有这几类,界面都由应用自己画。
        public var purpose: Purpose?
        /// `ask` 没有。
        public var target: String
        /// 点了就当用户说了这句话。只有 `ask` 有。
        public var say: String?
        /// 用户已经明说要办:画好就办,不等他再按。只有 `do` 算数,付款、预约、发送总要先问一声。
        public var now: Bool?
    }
}

public enum Purpose: String, Codable, CaseIterable, Sendable {
    case payment, booking, send
    /// 别的替用户做的事:加进日历、提醒、关灯。
    case act = "do"
}

public struct ChoiceProps: Codable, Equatable, Sendable {
    public var label: String?
    public var options: [Option]
    /// 一开始什么也没选时没有,如一道题。
    public var selected: String?
    public var filter: Filter?
}

public struct ToggleProps: Codable, Equatable, Sendable {
    public var label: String
    public var detail: String?
    public var on: Bool
}

public struct StepperProps: Codable, Equatable, Sendable {
    public var label: String
    public var value: Int
    public var min: Int
    public var max: Int
}

public struct ImageProps: Codable, Equatable, Sendable {
    /// 只能用用户自己附的照片,不能写网址或文件路径。
    public enum Asset: String, Codable, CaseIterable, Sendable { case photo }
    public struct Marker: Codable, Equatable, Sendable { public var x: Double; public var y: Double }
    public var asset: Asset
    public var alt: String
    /// Agent 指着的位置,相对图片的宽高(0 到 1)。
    public var marker: Marker?
}

/// 钱花在哪几类上:一个环,每类一段。每一项的价格列表里已经有了,所以只画合计。
public struct ChartProps: Codable, Equatable, Sendable {
    /// 画哪个列表里的价格。
    public var list: String
    /// 按哪个分类合计。
    public var groupBy: String
    public var totalLabel: String?
}

/// 苹果的地图,原样放进来:地名、街道、拖动和缩放都是它自己的。
public struct MapProps: Codable, Equatable, Sendable {
    /// 两个地点中间怎么画:一条航线,或者真的走得通的路。
    public enum Style: String, Codable, CaseIterable, Sendable { case route, streets }
    public struct Point: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var latitude: Double
        public var longitude: Double
    }
    public var style: Style?
    /// 第一个是起点,最后一个是终点。
    public var points: [Point]
    /// 标出用户现在在哪里。有别的地点时,从这里出发。
    public var here: Bool?
    /// 在附近找真的地方,如"咖啡"。
    public var find: String?

    private enum CodingKeys: String, CodingKey { case style, points, here, find }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        style = try box.decodeIfPresent(Style.self, forKey: .style)
        points = try box.decodeIfPresent([Point].self, forKey: .points) ?? []
        here = try box.decodeIfPresent(Bool.self, forKey: .here)
        find = try box.decodeIfPresent(String.self, forKey: .find)
    }
}

public struct CalendarProps: Codable, Equatable, Sendable {
    /// `2026-11-17` 这样的日期。
    public var days: [String]
    public var selected: String
    /// 选了日期之后改哪一条理解。
    public var understanding: String?
}

public struct StepsProps: Codable, Equatable, Sendable {
    public struct Step: Codable, Equatable, Sendable {
        public enum State: String, Codable, CaseIterable, Sendable { case done, current, todo }
        public var title: String
        public var symbol: String?
        public var detail: String?
        public var state: State
    }
    public var items: [Step]
}

public struct PriceSummaryProps: Codable, Equatable, Sendable {
    public var list: String
    public var totalLabel: String
}

public struct PeopleProps: Codable, Equatable, Sendable {
    public struct Person: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var detail: String?
        public var value: String?
        public var isMe: Bool?

        /// 圆里写的一个字:英文取首字母,中文取名字的最后一个字,称呼不算("陈总"是"陈")。
        public func initial(isLatin: Bool) -> String {
            if isLatin { return String(name.prefix(1)) }
            let title = ["老师", "医生", "师傅", "经理", "阿姨", "叔叔", "先生", "女士", "总", "工", "姐", "哥", "叔", "姨"].first { name.hasSuffix($0) && name.count > $0.count }
            return String(name.dropLast(title?.count ?? 0).suffix(1))
        }
    }
    public var items: [Person]
}

public struct RatingProps: Codable, Equatable, Sendable {
    public var value: Double
    public var detail: String?
}

public struct NoticeProps: Codable, Equatable, Sendable {
    public enum Tone: String, Codable, CaseIterable, Sendable { case info, warning }
    public var text: String
    public var tone: Tone?
}
