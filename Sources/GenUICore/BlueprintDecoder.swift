import Foundation

/// 图纸被拒绝的原因。每一条都说清楚是哪里、为什么。
public enum BlueprintError: LocalizedError, Equatable {
    case tooLarge
    case notJSON
    case unsupportedVersion(Int)
    case unknownComponent(id: String, type: String)
    case systemComponent(id: String, type: String)
    case unknownField(path: String, field: String)
    case missingField(path: String, field: String)
    case badValue(path: String, reason: String)
    case duplicateID(String)
    case missingParent(id: String, parent: String)
    case notAContainer(id: String, parent: String)
    case parentLoop(String)
    case missingReference(path: String, target: String)
    case badPlaceholder(path: String, placeholder: String)
    case primaryButtonCount(Int)
    /// 眼前没有界面,或者已经办完了,却只说在上面点哪里。
    case nothingToTouch

    public var errorDescription: String? {
        switch self {
        case .tooLarge: "图纸太大"
        case .notJSON: "图纸不是有效的 JSON"
        case .unsupportedVersion(let version): "不支持的图纸版本:\(version)"
        case .unknownComponent(let id, let type): "不认识的组件“\(type)”(\(id))"
        case .systemComponent(let id, let type): "“\(type)”是系统自己的界面,图纸不能描述它(\(id))"
        case .unknownField(let path, let field): "\(path) 里有不认识的字段“\(field)”"
        case .missingField(let path, let field): "\(path) 缺少“\(field)”"
        case .badValue(let path, let reason): "\(path) 的值不对:\(reason)"
        case .duplicateID(let id): "有两个组件都叫“\(id)”"
        case .missingParent(let id, let parent): "“\(id)”要放进“\(parent)”,但没有这个组件"
        case .notAContainer(let id, let parent): "“\(id)”不能放进“\(parent)”:它不是容器"
        case .parentLoop(let id): "“\(id)”和它的上级互相包含"
        case .missingReference(let path, let target): "\(path) 指向的“\(target)”不存在,或者类型不对"
        case .badPlaceholder(let path, let placeholder): "\(path) 里的“{\(placeholder)}”没有对应的内容"
        case .primaryButtonCount(let count): "一个界面最多只有一个主要按钮,现在有 \(count) 个"
        case .nothingToTouch: "眼前没有可以操作的界面,要画一个(不能用 kind touch)"
        }
    }
}

extension Blueprint {
    public static let supportedVersion = 1

    enum Limit {
        static let bytes = 256 * 1024
        static let components = 60
        static let items = 100
        static let understanding = 6, values = 16
        static let text = 200, prose = 12_000
        static let depth = 5
        /// 界面以外的:工作区里记几笔、接下来的事几件,都最多两样;它在主屏幕上的名字多长。
        static let extras = 2, label = 24
    }

    /// 读一份图纸。先对照格式表(见 Schema.swift)检查每个字段,再解码,最后检查彼此的关系;任何一步不通过就整份拒绝。
    public static func decode(_ data: Data, hasPhoto: Bool = false) throws -> Blueprint {
        guard data.count <= Limit.bytes else { throw BlueprintError.tooLarge }
        guard let json = try? JSONSerialization.jsonObject(with: data) else { throw BlueprintError.notJSON }
        if let version = (json as? [String: Any])?["version"] as? Int, version != supportedVersion {
            throw BlueprintError.unsupportedVersion(version)
        }
        try Schema.blueprint.check(json, at: "图纸", hasPhoto: hasPhoto)
        do {
            let blueprint = try JSONDecoder().decode(Blueprint.self, from: data)
            try blueprint.validate()
            return blueprint
        } catch let error as DecodingError {
            throw BlueprintError(error)
        }
    }
}

extension BlueprintError {
    /// 理解条目空着,或者写了"待定"充数。
    static func hollow(_ id: String) -> BlueprintError { .badValue(path: "理解条目“\(id)”", reason: "不能空着,也不能写“待定”:猜一个最有可能的") }

    init(_ error: DecodingError) {
        func path(_ context: DecodingError.Context) -> String {
            let text = context.codingPath.map { $0.intValue.map { "第 \($0 + 1) 项" } ?? $0.stringValue }.joined(separator: " › ")
            return text.isEmpty ? "图纸" : text
        }
        switch error {
        case .keyNotFound(let key, let context): self = .missingField(path: path(context), field: key.stringValue)
        case .valueNotFound(_, let context): self = .badValue(path: path(context), reason: "不能是空的")
        case .typeMismatch(let type, let context): self = .badValue(path: path(context), reason: "应该是 \(type)")
        case .dataCorrupted(let context): self = .badValue(path: path(context), reason: "写法不对")
        @unknown default: self = .notJSON
        }
    }
}

// MARK: - 解码和存储

extension Blueprint: Codable {
    enum CodingKeys: String, CodingKey { case version, id, name, locale, title, understanding, values, components, notes, goal, next }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        version = try box.decode(Int.self, forKey: .version)
        id = try box.decode(String.self, forKey: .id)
        name = try box.decode(String.self, forKey: .name)
        locale = try box.decode(String.self, forKey: .locale)
        title = try box.decode(String.self, forKey: .title)
        understanding = try box.decode([Understanding].self, forKey: .understanding)
        values = try box.decodeIfPresent([Worked].self, forKey: .values) ?? []
        components = try box.decode([Component].self, forKey: .components)
        // 记忆用的三样写坏了就当没有,不为它们再请模型写一遍。
        notes = Note.some(in: box, .notes)
        goal = try? box.decodeIfPresent(Goal.self, forKey: .goal)
        next = ((try? box.decode(Lossy<NextStep>.self, forKey: .next))?.items ?? [])
            .filter { !$0.label.isEmpty && $0.label.count <= Limit.label && !$0.ask.isEmpty && $0.ask.count <= Limit.text }.prefix(Limit.extras).map(\.self)
    }

    public func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(version, forKey: .version)
        try box.encode(id, forKey: .id)
        try box.encode(name, forKey: .name)
        try box.encode(locale, forKey: .locale)
        try box.encode(title, forKey: .title)
        try box.encode(understanding, forKey: .understanding)
        if !values.isEmpty { try box.encode(values, forKey: .values) }
        try box.encode(components, forKey: .components)
        if !notes.isEmpty { try box.encode(notes, forKey: .notes) }
        try box.encodeIfPresent(goal, forKey: .goal)
        try box.encode(next, forKey: .next)
    }
}

extension Understanding: Codable {
    enum CodingKeys: String, CodingKey { case id, label, value, words, options, filter, changed, uncertain }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decode(String.self, forKey: .id)
        label = try box.decodeIfPresent(String.self, forKey: .label)
        value = try box.decodeIfPresent(String.self, forKey: .value) ?? ""
        words = try box.decodeIfPresent(String.self, forKey: .words)
        options = try box.decodeIfPresent([Option].self, forKey: .options)
        filter = try box.decodeIfPresent(Filter.self, forKey: .filter)
        changed = try box.decodeIfPresent(Bool.self, forKey: .changed)
        uncertain = try box.decodeIfPresent(Bool.self, forKey: .uncertain)
    }

    public func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(id, forKey: .id)
        try box.encodeIfPresent(label, forKey: .label)
        try box.encode(value, forKey: .value)
        try box.encodeIfPresent(words, forKey: .words)
        try box.encodeIfPresent(options, forKey: .options)
        try box.encodeIfPresent(filter, forKey: .filter)
        try box.encodeIfPresent(changed, forKey: .changed)
        try box.encodeIfPresent(uncertain, forKey: .uncertain)
    }
}

/// 一串东西里坏了的跳过,别的照样读。
struct Lossy<Element: Decodable>: Decodable {
    var items: [Element] = []

    private struct Skipped: Decodable {}

    init(from decoder: Decoder) throws {
        var box = try decoder.unkeyedContainer()
        while !box.isAtEnd {
            if let item = try? box.decode(Element.self) { items.append(item) } else { _ = try box.decode(Skipped.self) }
        }
    }
}

extension Component: Encodable {
    public func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        func write(_ type: String, _ props: (some Encodable)?) throws {
            try box.encode(type, forKey: .type)
            try box.encodeIfPresent(props, forKey: .props)
        }
        try box.encode(id, forKey: .id)
        try box.encodeIfPresent(parent, forKey: .parent)
        try box.encode(region, forKey: .region)
        try box.encodeIfPresent(when, forKey: .when)
        switch kind {
        case .card(let props): try write("card", props)
        case .row: try write("row", nil as String?)
        case .heading(let props): try write("heading", props)
        case .text(let props): try write("text", props)
        case .list(let props): try write("list", props)
        case .button(let props): try write("button", props)
        case .choice(let props): try write("choice", props)
        case .toggle(let props): try write("toggle", props)
        case .stepper(let props): try write("stepper", props)
        case .image(let props): try write("image", props)
        case .chart(let props): try write("chart", props)
        case .map(let props): try write("map", props)
        case .calendar(let props): try write("calendar", props)
        case .steps(let props): try write("steps", props)
        case .priceSummary(let props): try write("priceSummary", props)
        case .people(let props): try write("people", props)
        case .rating(let props): try write("rating", props)
        case .notice(let props): try write("notice", props)
        case .divider: try write("divider", nil as String?)
        case .column: try write("column", nil as String?)
        case .grid(let props): try write("grid", props)
        case .fold(let props): try write("fold", props)
        case .document(let props): try write("document", props)
        case .table(let props): try write("table", props)
        case .plot(let props): try write("plot", props)
        case .facts(let props): try write("facts", props)
        case .gauge(let props): try write("gauge", props)
        case .slider(let props): try write("slider", props)
        case .timer(let props): try write("timer", props)
        case .drawing(let props): try write("drawing", props)
        case .diagram(let props): try write("diagram", props)
        case .schedule(let props): try write("schedule", props)
        case .month(let props): try write("month", props)
        case .messages(let props): try write("messages", props)
        case .colors(let props): try write("colors", props)
        }
    }
}

extension Component: Decodable {
    enum CodingKeys: String, CodingKey { case id, type, parent, region, when, props }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decode(String.self, forKey: .id)
        parent = try box.decodeIfPresent(String.self, forKey: .parent)
        region = try box.decodeIfPresent(Region.self, forKey: .region) ?? .main
        when = try box.decodeIfPresent(String.self, forKey: .when)
        func props<T: Decodable>(_ type: T.Type) throws -> T { try box.decode(T.self, forKey: .props) }
        let type = try box.decode(String.self, forKey: .type)
        kind = switch type {
        case "card": .card(try box.decodeIfPresent(CardProps.self, forKey: .props) ?? CardProps())
        case "row": .row
        case "heading": .heading(try props(HeadingProps.self))
        case "text": .text(try props(TextProps.self))
        case "list": .list(try props(ListProps.self))
        case "button": .button(try props(ButtonProps.self))
        case "choice": .choice(try props(ChoiceProps.self))
        case "toggle": .toggle(try props(ToggleProps.self))
        case "stepper": .stepper(try props(StepperProps.self))
        case "image": .image(try props(ImageProps.self))
        case "chart": .chart(try props(ChartProps.self))
        case "map": .map(try props(MapProps.self))
        case "calendar": .calendar(try props(CalendarProps.self))
        case "steps": .steps(try props(StepsProps.self))
        case "priceSummary": .priceSummary(try props(PriceSummaryProps.self))
        case "people": .people(try props(PeopleProps.self))
        case "rating": .rating(try props(RatingProps.self))
        case "notice": .notice(try props(NoticeProps.self))
        case "divider": .divider
        case "column": .column
        case "grid": .grid(try box.decodeIfPresent(GridProps.self, forKey: .props) ?? GridProps())
        case "fold": .fold(try props(FoldProps.self))
        case "document": .document(try props(DocumentProps.self))
        case "table": .table(try props(TableProps.self))
        case "plot": .plot(try props(PlotProps.self))
        case "facts": .facts(try props(FactsProps.self))
        case "gauge": .gauge(try props(GaugeProps.self))
        case "slider": .slider(try props(SliderProps.self))
        case "timer": .timer(try props(TimerProps.self))
        case "drawing": .drawing(try props(DrawingProps.self))
        case "diagram": .diagram(try props(DiagramProps.self))
        case "schedule": .schedule(try props(ScheduleProps.self))
        case "month": .month(try props(MonthProps.self))
        case "messages": .messages(try props(MessagesProps.self))
        case "colors": .colors(try props(ColorsProps.self))
        default: throw BlueprintError.unknownComponent(id: id, type: type)
        }
    }

    var isContainer: Bool {
        switch kind { case .card, .row, .column, .grid, .fold: true; default: false }
    }
}

// MARK: - 检查彼此的关系

extension Blueprint {
    func validate() throws {
        guard !title.isEmpty else { throw BlueprintError.badValue(path: "title", reason: "不能是空的") }

        try unique(components.map(\.id))
        try unique(understanding.map(\.id))
        try unique(values.map(\.id))
        try checkParents()
        for (index, value) in values.enumerated() {
            let path = "values › \(value.id)"
            guard component(value.id) == nil, !understanding.contains(where: { $0.id == value.id }) else { throw BlueprintError.duplicateID(value.id) }
            guard let formula = Formula(value.formula) else { throw BlueprintError.badValue(path: path, reason: "“\(value.formula)”不是能算的式子") }
            // 只能用前面的:不会绕回自己。
            for name in formula.names.sorted() where !hasNumber(name, before: index) { throw BlueprintError.badPlaceholder(path: path, placeholder: name) }
        }

        let primary = components.filter(\.isPrimaryButton).count
        guard primary <= 1 else { throw BlueprintError.primaryButtonCount(primary) }

        try checkText(title, at: "title")
        for item in understanding {
            let path = "理解条目“\(item.id)”"
            guard !Self.isHollow(item.value) else { throw BlueprintError.hollow(item.id) }
            if let options = item.options { try check(options, contain: item.value, at: path) }
            if let filter = item.filter { try check(filter, at: path) }
        }
        for component in components { try check(component) }
    }

    /// 空着的,或者用一个占位的词充数的。
    static func isHollow(_ text: String) -> Bool {
        let plain = text.lowercased().filter { $0.isLetter || $0.isNumber }
        return plain.isEmpty ? !text.unicodeScalars.contains { $0.properties.isEmoji && $0.value > 0xFF } : ["tbd", "tba", "na", "unknown", "待定", "未知", "待确认", "xx", "xxx"].contains(plain)
    }

    private func unique(_ ids: [String]) throws {
        var seen = Set<String>()
        for id in ids {
            guard !id.isEmpty else { throw BlueprintError.badValue(path: "id", reason: "不能是空的") }
            guard seen.insert(id).inserted else { throw BlueprintError.duplicateID(id) }
        }
    }

    private func checkParents() throws {
        let byID = Dictionary(uniqueKeysWithValues: components.map { ($0.id, $0) })
        for component in components {
            var depth = 0
            var current = component
            while let parentID = current.parent {
                guard let parent = byID[parentID] else { throw BlueprintError.missingParent(id: current.id, parent: parentID) }
                guard parent.isContainer else { throw BlueprintError.notAContainer(id: current.id, parent: parentID) }
                depth += 1
                guard parentID != component.id, depth <= components.count else { throw BlueprintError.parentLoop(component.id) }
                current = parent
            }
            guard depth <= Limit.depth else { throw BlueprintError.badValue(path: component.id, reason: "嵌套太深") }
        }
    }

    private func check(_ component: Component) throws {
        let id = component.id
        func fail(_ reason: String) -> BlueprintError { .badValue(path: id, reason: reason) }
        if let when = component.when { try checkFormula(when, at: "\(id) › when") }
        // 要写在界面上的字里现算的数,用到的都要有。
        for text in component.kind.written { try checkFormulas(in: text, at: id) }
        switch component.kind {
        case .card, .row, .column, .grid, .fold, .divider, .heading, .text, .toggle, .notice, .image, .steps, .rating, .document, .facts, .messages: break
        case .table(let props):
            if let row = props.rows.firstIndex(where: { $0.count != props.columns.count }) { throw fail("第 \(row + 1) 行有 \(props.rows[row].count) 格,应该和列数一样是 \(props.columns.count) 格") }
            if let strong = props.strong, !props.columns.indices.contains(strong) { throw fail("没有第 \(strong) 列") }
        case .plot(let props):
            for series in props.series {
                guard (series.formula == nil) != (series.points == nil) else { throw fail("每一组要么写 points,要么写 formula") }
                if let formula = series.formula {
                    try checkFormula(formula, at: id, variables: props.mark == .surface ? ["x", "y"] : ["x"])
                    guard props.mark != .ring, props.mark != .bar else { throw fail("式子只能画成 line、area、point 或 surface") }
                    guard let from = props.from, let until = props.until, from < until else { throw fail("画式子要写 from 和 until,from 要小一些") }
                } else if props.mark == .surface { throw fail("surface 要写 formula") }
                for formula in (series.points ?? []).compactMap(\.y.formula) { try checkFormula(formula, at: id) }
            }
            if let formula = props.line?.value.formula { try checkFormula(formula, at: id) }
        case .gauge(let props):
            guard props.min ?? 0 < props.max ?? 100 else { throw fail("max 要比 min 大") }
            if let formula = props.value.formula { try checkFormula(formula, at: id) }
        case .slider(let props):
            guard props.min < props.max, (props.min...props.max).contains(props.value) else { throw fail("数值不在最小和最大之间") }
        case .timer(let props):
            guard props.phases.allSatisfy({ (1...86400).contains($0.seconds) }), (1...100).contains(props.rounds ?? 1) else { throw fail("每一段要有 1 秒到一天,最多 100 轮") }
        case .drawing(let props):
            for (index, shape) in props.shapes.enumerated() {
                func fail(_ reason: String) -> BlueprintError { .badValue(path: "\(id) › 第 \(index + 1) 个图形", reason: reason) }
                guard [shape.path != nil, shape.line != nil, shape.rect != nil, shape.circle != nil, shape.text != nil].count(where: { $0 }) == 1 else { throw fail("path、line、rect、circle、text 要有而且只有一样") }
                if let path = shape.path, Stroke.path(path) == nil { throw fail("path 不是有效的 SVG 路径") }
                if shape.text != nil, shape.at == nil { throw fail("文字要写 at") }
                if let paint = [shape.fill, shape.stroke].compactMap(\.self).first(where: { !Paint.isKnown($0) }) { throw fail("不认识颜色“\(paint)”") }
            }
        case .diagram(let props):
            try unique(props.nodes.map(\.id))
            let ids = Set(props.nodes.map(\.id))
            if let missing = props.links.flatMap({ [$0.from, $0.to] }).first(where: { !ids.contains($0) }) { throw fail("没有叫“\(missing)”的 node") }
        case .schedule(let props):
            if let day = props.items.compactMap(\.day).first(where: { CalendarProps.date($0) == nil }) { throw fail("“\(day)”不是日期") }
        case .month(let props):
            guard CalendarProps.date(props.month + "-01") != nil else { throw fail("“\(props.month)”不是 YYYY-MM") }
            if let mark = props.marks.first(where: { CalendarProps.date($0.day) == nil || !$0.day.hasPrefix(props.month) }) { throw fail("“\(mark.day)”不在这个月里") }
        case .colors(let props):
            if let item = props.items.first(where: { Paint($0.hex) == nil }) { throw fail("“\(item.hex)”不是 #RRGGBB") }
        case .list(let props):
            try unique(props.items.map(\.id))
            let ids = Set(props.items.map(\.id))
            for selected in props.selected ?? [] where !ids.contains(selected) {
                throw BlueprintError.missingReference(path: id, target: selected)
            }
            for item in props.items where Self.isHollow(item.title) || item.provider.map(Self.isHollow) == true { throw fail("“\(item.id)”是空的:每一项都要写全,不能留空,也不能写“待定”") }
            if props.selection == .single, (props.selected ?? []).count > 1 { throw fail("只能选一项") }
            if props.selection == .none, !(props.selected ?? []).isEmpty { throw fail("不能选的列表不能有选中的项") }
            guard Set(props.items.compactMap(\.price?.currency)).count <= 1 else { throw fail("一个列表里只能有一种货币") }
        case .button(let props):
            try checkText(props.label, at: id)
            switch props.action.type {
            case .confirm:
                guard props.style == .primary else { throw fail("需要确认的操作只能用主要按钮") }
                guard let purpose = props.action.purpose else { throw BlueprintError.missingField(path: "\(id) › action", field: "purpose") }
                if purpose == .act {
                    guard self.component(props.action.target) != nil else { throw BlueprintError.missingReference(path: id, target: props.action.target) }
                } else if purpose == .send {
                    guard case .people? = self.component(props.action.target)?.kind else {
                        throw BlueprintError.missingReference(path: id, target: props.action.target)
                    }
                } else {
                    let list = try requireList(props.action.target, at: id)
                    guard list.selection != .none else { throw fail("要确认的列表必须能选") }
                    if purpose == .payment, list.items.contains(where: { ($0.price?.amount ?? 0) <= 0 || $0.provider == nil }) {
                        throw fail("要付款的每一项都要有价格和收款方,价格不能是 0")
                    }
                }
            case .sortByPrice:
                guard props.style == .secondary else { throw fail("主要按钮要打开确认界面") }
                guard props.action.purpose == nil else { throw fail("排序不需要 purpose") }
                _ = try requireList(props.action.target, at: id)
            case .ask:
                guard props.style == .secondary else { throw fail("主要按钮要打开确认界面") }
                guard props.action.say?.isEmpty == false else { throw BlueprintError.missingField(path: "\(id) › action", field: "say") }
            }
        case .choice(let props):
            if let selected = props.selected { try check(props.options, contain: selected, at: id) } else { try unique(props.options.map(\.value)) }
            if let filter = props.filter {
                guard props.selected != nil else { throw BlueprintError.missingField(path: id, field: "selected") }
                try check(filter, at: id)
            }
        case .stepper(let props):
            guard props.min < props.max, (props.min...props.max).contains(props.value) else { throw fail("数值不在最小和最大之间") }
        case .chart(let props):
            let list = try requireList(props.list, at: id)
            guard list.items.contains(where: { $0.price != nil }) else { throw fail("列表里没有可以画的数字") }
            guard list.items.allSatisfy({ $0.facets?[props.groupBy] != nil }) else { throw BlueprintError.missingReference(path: id, target: props.groupBy) }
        case .map(let props):
            try unique(props.points.map(\.id))
            let count = props.points.count + (props.here == true ? 1 : 0)
            guard count > 0 || props.find != nil else { throw fail("points、here、find 至少要有一样") }
            if props.style != nil, count < 2 { throw fail("要画怎么走,至少要有两个地点;here 也算一个") }
            if props.find?.isEmpty == true { throw fail("find 不能是空的") }
        case .calendar(let props):
            try unique(props.days)
            for day in props.days where CalendarProps.date(day) == nil { throw fail("“\(day)”不是日期") }
            guard props.days.contains(props.selected) else { throw BlueprintError.missingReference(path: id, target: props.selected) }
            if let target = props.understanding {
                guard let item = understanding.first(where: { $0.id == target }) else {
                    throw BlueprintError.missingReference(path: id, target: target)
                }
                let values = Set(item.options?.map(\.value) ?? [])
                guard item.value == props.selected, values.isSuperset(of: props.days) else { throw fail("日期和理解条目“\(target)”对不上") }
            }
        case .priceSummary(let props):
            _ = try requireList(props.list, at: id)
        case .people(let props):
            try unique(props.items.map(\.id))
        }
    }

    /// 画到一半时:这个组件现在能不能放进来。指向的内容还没写到,返回 false;写错了就报错。
    func accept(_ component: Component) throws -> Bool {
        guard self.component(component.id) == nil else { throw BlueprintError.duplicateID(component.id) }
        if let parent = component.parent {
            guard let parent = self.component(parent) else { return false }
            guard parent.isContainer else { throw BlueprintError.notAContainer(id: component.id, parent: parent.id) }
        }
        if component.isPrimaryButton, components.contains(where: \.isPrimaryButton) { throw BlueprintError.primaryButtonCount(2) }
        do {
            try check(component)
            return true
        } catch let error as BlueprintError {
            switch error {
            case .missingReference, .badPlaceholder: return false
            default: throw error
            }
        }
    }

    func accepts(_ filter: Filter) -> Bool { (try? check(filter, at: "")) != nil }

    /// 标题里引用的内容都已经有了。
    var hasReadyTitle: Bool { !title.isEmpty && (try? checkText(title, at: "")) != nil }

    private func requireList(_ target: String, at path: String) throws -> ListProps {
        guard let list = list(target) else { throw BlueprintError.missingReference(path: path, target: target) }
        return list
    }

    private func check(_ options: [Option], contain value: String, at path: String) throws {
        try unique(options.map(\.value))
        guard options.contains(where: { $0.value == value }) else { throw BlueprintError.missingReference(path: path, target: value) }
    }

    private func check(_ filter: Filter, at path: String) throws {
        let list = try requireList(filter.list, at: path)
        guard list.items.contains(where: { $0.facets?[filter.facet] != nil }) else {
            throw BlueprintError.missingReference(path: path, target: filter.facet)
        }
    }

    private func checkText(_ text: String, at path: String) throws {
        try checkFormulas(in: text, at: path)
        for piece in Template.parse(text) {
            guard case .placeholder(let target, let field) = piece else { continue }
            let known = if target == "understanding" {
                understanding.contains { $0.id == field }
            } else if target == Nearby.target {
                Nearby.fields.contains(field)
            } else {
                list(target) != nil && Template.listFields.contains(field)
            }
            guard known else { throw BlueprintError.badPlaceholder(path: path, placeholder: "\(target).\(field)") }
        }
    }
}

extension Blueprint {
    /// 文字里现算的数。别的大括号原样写着,不算错:讲代码、讲格式时会用到。
    private func checkFormulas(in text: String, at path: String) throws {
        for piece in Template.parse(text) {
            switch piece {
            case .broken(let formula): throw BlueprintError.badValue(path: path, reason: "“{\(formula)}”不是能算的式子")
            case .formula(let formula, _): try checkNames(formula, at: path)
            case .text, .placeholder: continue
            }
        }
    }

    private func checkFormula(_ text: String, at path: String, variables: Set<String> = []) throws {
        guard let formula = Formula(text) else { throw BlueprintError.badValue(path: path, reason: "“\(text)”不是能算的式子") }
        try checkNames(formula, at: path, variables: variables)
    }

    /// 式子里的每个名字都要指得到一个会变的东西。
    private func checkNames(_ formula: Formula, at path: String, variables: Set<String> = []) throws {
        for name in formula.names.sorted() where !variables.contains(name) && !hasNumber(name) { throw BlueprintError.badPlaceholder(path: path, placeholder: name) }
    }

    /// `before`:只看前几个有名字的数。
    private func hasNumber(_ name: String, before: Int = .max) -> Bool {
        if let index = values.firstIndex(where: { $0.id == name }) {
            return index < before && Formula(values[index].formula)?.names.allSatisfy { hasNumber($0, before: index) } == true
        }
        if understanding.contains(where: { $0.id == name }) { return true }
        let parts = name.split(separator: ".").map(String.init)
        if parts.count == 2 { return list(parts[0]) != nil && ["count", "total"].contains(parts[1]) }
        return switch component(name)?.kind { case .slider, .stepper, .toggle, .choice, .list: true; default: false }
    }
}

extension Component.Kind {
    /// 屏幕上看得见的字,都可以带着现算的数。
    var written: [String] {
        var texts: [String] = []
        _ = mapped { texts.append($0); return $0 }
        return texts
    }

    /// 把看得见的字换一遍。代码不换:里面的大括号就是大括号。
    func mapped(_ change: (String) -> String) -> Component.Kind {
        func each<Item>(_ items: [Item], _ edit: (inout Item) -> Void) -> [Item] { items.map { var item = $0; edit(&item); return item } }
        switch self {
        case .card(var props): props.title = props.title.map(change); return .card(props)
        case .heading(var props): props.text = change(props.text); return .heading(props)
        case .text(var props): props.text = change(props.text); return .text(props)
        case .notice(var props): props.text = change(props.text); return .notice(props)
        case .rating(var props): props.detail = props.detail.map(change); return .rating(props)
        case .fold(var props): props.title = change(props.title); return .fold(props)
        case .toggle(var props): (props.label, props.detail) = (change(props.label), props.detail.map(change)); return .toggle(props)
        case .stepper(var props): props.label = change(props.label); return .stepper(props)
        case .slider(var props): props.label = change(props.label); return .slider(props)
        case .timer(var props): props.label = props.label.map(change); return .timer(props)
        case .gauge(var props): (props.label, props.detail) = (change(props.label), props.detail.map(change)); return .gauge(props)
        case .choice(var props):
            props.label = props.label.map(change)
            props.options = each(props.options) { $0.label = change($0.label) }
            return .choice(props)
        case .facts(var props):
            props.items = each(props.items) { ($0.label, $0.value, $0.detail) = (change($0.label), change($0.value), $0.detail.map(change)) }
            return .facts(props)
        case .table(var props): (props.columns, props.rows) = (props.columns.map(change), props.rows.map { $0.map(change) }); return .table(props)
        case .list(var props):
            props.items = each(props.items) { ($0.title, $0.detail, $0.note) = (change($0.title), $0.detail.map(change), $0.note.map(change)) }
            return .list(props)
        case .steps(var props): props.items = each(props.items) { ($0.title, $0.detail) = (change($0.title), $0.detail.map(change)) }; return .steps(props)
        case .people(var props): props.items = each(props.items) { ($0.detail, $0.value) = ($0.detail.map(change), $0.value.map(change)) }; return .people(props)
        case .schedule(var props): props.items = each(props.items) { ($0.title, $0.detail) = (change($0.title), $0.detail.map(change)) }; return .schedule(props)
        case .messages(var props): props.items = each(props.items) { $0.text = change($0.text) }; return .messages(props)
        case .diagram(var props): props.nodes = each(props.nodes) { ($0.title, $0.detail) = (change($0.title), $0.detail.map(change)) }; return .diagram(props)
        case .drawing(var props): props.shapes = each(props.shapes) { $0.text = $0.text.map(change) }; return .drawing(props)
        case .plot(var props): if let label = props.line?.label { props.line?.label = change(label) }; return .plot(props)
        case .document(var props):
            if props.style != .code { (props.title, props.text) = (props.title.map(change), change(props.text)) }
            return .document(props)
        case .row, .column, .grid, .button, .image, .chart, .map, .calendar, .priceSummary, .divider, .month, .colors: return self
        }
    }
}

extension ButtonProps.Action {
    private enum CodingKeys: String, CodingKey { case type, purpose, target, say, now }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init(type: try box.decode(Kind.self, forKey: .type), purpose: try box.decodeIfPresent(Purpose.self, forKey: .purpose),
                  target: try box.decodeIfPresent(String.self, forKey: .target) ?? "", say: try box.decodeIfPresent(String.self, forKey: .say), now: try box.decodeIfPresent(Bool.self, forKey: .now))
    }

    public func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(type, forKey: .type)
        try box.encodeIfPresent(purpose, forKey: .purpose)
        if !target.isEmpty { try box.encode(target, forKey: .target) }
        try box.encodeIfPresent(say, forKey: .say)
        try box.encodeIfPresent(now, forKey: .now)
    }
}

extension CalendarProps {
    /// 不带时区的日期,统一按 UTC 处理,免得换个时区就差一天。
    public static func date(_ text: String) -> Date? {
        guard text.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil else { return nil }
        let style = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
        // 系统会把 2 月 31 日悄悄顺延成 3 月 3 日,所以写回去再对一遍。
        guard let date = try? Date(text, strategy: style), date.formatted(style) == text else { return nil }
        return date
    }
}
