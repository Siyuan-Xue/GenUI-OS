import Foundation

/// 一个界面此刻的状态:选了什么、筛选了什么、理解条目改成了什么。
/// 全部在本地计算,不联网。
public struct ScreenState: Equatable, Sendable {
    public struct UnderstandingValue: Codable, Equatable, Sendable {
        public var value: String
        public var changed: Bool
        /// 是猜的,用户没有说过。
        public var isGuess: Bool?
        /// 用户另说的,不是图纸里原来的。
        public var isFilled: Bool?
    }

    public let blueprint: Blueprint
    public private(set) var understanding: [String: UnderstandingValue]
    public private(set) var choices: [String: String]
    public private(set) var sortedByPrice: Set<String> = []
    public private(set) var selections: [String: Set<String>]
    public var toggles: [String: Bool] = [:]
    public var steppers: [String: Int] = [:]
    public var sliders: [String: Double] = [:]
    /// 点开了的几段。
    public var folds: Set<String> = []
    public var timers: [String: Clockwork] = [:]
    /// 看着这个界面又说过的话,先后不变。是样子的一部分:往回一步,那一步以后说的也就不算了。
    public var later: [String] = []
    /// 用户在哪里,附近有什么。应用问到了才有;不存。
    public var nearby = Nearby()
    /// 已经确认过的那件事。改了选择或条件之后清空,可以重新确认。
    public private(set) var completed: Purpose?

    /// `isDraft`:图纸还在写。先不替用户选,免得选中的圆圈跟着新出现的内容跳来跳去。
    public init(_ blueprint: Blueprint, isDraft: Bool = false, later: [String] = []) {
        self.blueprint = blueprint
        self.later = later
        understanding = Dictionary(uniqueKeysWithValues: blueprint.understanding.map {
            ($0.id, UnderstandingValue(value: $0.value, changed: $0.changed ?? false, isGuess: $0.uncertain == true ? true : nil))
        })
        choices = [:]
        selections = [:]
        for component in blueprint.components {
            switch component.kind {
            case .choice(let props): choices[component.id] = props.selected
            case .list(let props): selections[component.id] = Set(props.selected ?? [])
            case .toggle(let props): toggles[component.id] = props.on
            case .stepper(let props): steppers[component.id] = props.value
            case .slider(let props): sliders[component.id] = props.value
            case .fold(let props): if props.open == true { folds.insert(component.id) }
            case .timer: timers[component.id] = Clockwork()
            default: break
            }
        }
        if !isDraft { keepSelectionVisible() }
    }

    // MARK: 存起来,再接着用

    /// 用户选过的一切。和图纸放在一起,就能原样回到这个界面。
    public struct Choices: Codable, Equatable, Sendable {
        var understanding: [String: UnderstandingValue]
        var choices: [String: String]
        var sortedByPrice: Set<String>
        var selections: [String: Set<String>]
        var toggles: [String: Bool]
        var steppers: [String: Int]
        var completed: Purpose?
        var later: [String]?
        // 没有动过的不写。
        var sliders: [String: Double]?
        var folds: Set<String>?
        var timers: [String: Clockwork]?
    }

    public var saved: Choices {
        Choices(understanding: understanding, choices: choices, sortedByPrice: sortedByPrice, selections: selections, toggles: toggles, steppers: steppers, completed: completed, later: later.isEmpty ? nil : later,
                sliders: sliders.isEmpty ? nil : sliders, folds: folds.isEmpty ? nil : folds, timers: timers.isEmpty ? nil : timers)
    }

    /// 回到存下来的样子。图纸里没有的、写得不对的不要。
    public init(_ blueprint: Blueprint, restoring saved: Choices) {
        self.init(blueprint)
        for item in blueprint.understanding {
            if let old = saved.understanding[item.id], item.options?.contains(where: { $0.value == old.value }) ?? (old.isFilled == true) { understanding[item.id] = old }
        }
        for component in blueprint.components {
            let id = component.id
            switch component.kind {
            case .choice(let props): if let old = saved.choices[id], props.options.contains(where: { $0.value == old }) { choices[id] = old }
            case .list(let props): if let old = saved.selections[id] { selections[id] = old.intersection(props.items.map(\.id)) }
            case .toggle: if let old = saved.toggles[id] { toggles[id] = old }
            case .stepper(let props): if let old = saved.steppers[id], (props.min...props.max).contains(old) { steppers[id] = old }
            case .slider(let props): if let old = saved.sliders?[id], (props.min...props.max).contains(old) { sliders[id] = old }
            case .fold: if let old = saved.folds { if old.contains(id) { folds.insert(id) } else { folds.remove(id) } }
            case .timer: if let old = saved.timers?[id] { timers[id] = old }
            default: break
            }
        }
        later = saved.later ?? []
        sortedByPrice = saved.sortedByPrice
        keepSelectionVisible()
        completed = confirmation == nil ? nil : saved.completed
    }

    /// 已经办过的事,照着再办一次。
    mutating func reopen() { completed = nil }

    /// 和 `old` 比,动的是哪一个加减、滑块、开关、计时、筛选或者排序。挑一项、改一条理解都不是:那是拿主意,每一次单独算。
    public func knob(since old: ScreenState) -> String? {
        if let id = steppers.first(where: { old.steppers[$0.key] != $0.value })?.key { return id }
        if let id = toggles.first(where: { old.toggles[$0.key] != $0.value })?.key { return id }
        if let id = sliders.first(where: { old.sliders[$0.key] != $0.value })?.key { return id }
        if let id = timers.first(where: { old.timers[$0.key] != $0.value })?.key { return id }
        if let id = folds.symmetricDifference(old.folds).first { return id }
        guard understanding == old.understanding else { return nil }
        if let id = choices.first(where: { old.choices[$0.key] != $0.value })?.key { return id }
        return sortedByPrice.symmetricDifference(old.sortedByPrice).first.map { "sort/\($0)" }
    }

    // MARK: 会跟着变的

    /// 一个名字现在是多少:滑块、加减、开关、选项、理解条目,还有列表里选了几项、一共多少钱。
    public func number(_ name: String) -> Formula.Value? {
        // 只会用到写在前面的,检查过,不会绕回来。
        if let value = blueprint.values.first(where: { $0.id == name }) { return Formula(value.formula)?.value(number) }
        if let value = sliders[name] { return .number(value) }
        if let value = steppers[name] { return .number(Double(value)) }
        if let isOn = toggles[name] { return .number(isOn ? 1 : 0) }
        func either(_ text: String) -> Formula.Value { Double(text).map(Formula.Value.number) ?? .text(text) }
        if let value = understanding[name]?.value { return either(value) }
        let parts = name.split(separator: ".").map(String.init)
        if parts.count == 2, blueprint.list(parts[0]) != nil {
            return .number(parts[1] == "count" ? Double(count(of: parts[0])) : total(parts[0])?.double ?? 0)
        }
        switch blueprint.component(name)?.kind {
        // 一开始什么也没选,是一段空的文字,和哪个选项都不一样。
        case .choice: return either(choices[name] ?? "")
        case .list(let props): return props.selection == .single ? .text(selections[name]?.first ?? "") : .number(Double(selections[name]?.count ?? 0))
        default: return nil
        }
    }

    /// 算不出来的不是数。
    public func number(_ amount: Amount) -> Double {
        switch amount {
        case .number(let number): number
        case .formula(let text): Formula(text)?.value(number)?.number ?? .nan
        }
    }

    /// 函数图上的点。`count`:横着取多少个。
    public func samples(_ formula: String, from: Double, until: Double, count: Int = 120) -> [(x: Double, y: Double)] {
        guard let formula = Formula(formula) else { return [] }
        let numbers = numbers(in: formula)
        return (0...count).compactMap { step in
            let x = from + (until - from) * Double(step) / Double(count)
            let y = formula.value { $0 == "x" ? .number(x) : numbers[$0] }?.number ?? .nan
            return y.isFinite ? (x, y) : nil
        }
    }

    private func numbers(in formula: Formula) -> [String: Formula.Value] { Dictionary(uniqueKeysWithValues: formula.names.compactMap { name in number(name).map { (name, $0) } }) }

    /// 两个变量的一张曲面。画的时候别的数已经定了,一起带走。
    public func surface(_ formula: String) -> (@Sendable (Double, Double) -> Double)? {
        guard let formula = Formula(formula) else { return nil }
        let numbers = numbers(in: formula)
        return { x, y in formula.value { $0 == "x" ? .number(x) : $0 == "y" ? .number(y) : numbers[$0] }?.number ?? .nan }
    }

    /// 此刻该不该出现。
    public func isShown(_ component: Component) -> Bool {
        guard let when = component.when else { return true }
        return Formula(when)?.value(number)?.isTrue ?? true
    }

    public func children(of id: String) -> [Component] { blueprint.children(of: id).filter(isWorthShowing) }
    public func top(in region: Region) -> [Component] { blueprint.top(in: region).filter(isWorthShowing) }

    /// 里面什么也没有出现的卡片、并排的几格,自己也不出现。
    private func isWorthShowing(_ component: Component) -> Bool {
        guard isShown(component) else { return false }
        if case .fold = component.kind { return true }
        return !component.isContainer || !children(of: component.id).isEmpty
    }

    /// 有别的东西跟着它变,或者还没有选:选哪个很要紧,手表和眼镜上也要能选。
    func matters(_ choiceID: String, _ props: ChoiceProps) -> Bool {
        props.filter == nil && (props.selected == nil || blueprint.values.contains { Formula($0.formula)?.names.contains(choiceID) == true } || blueprint.components.contains { component in
            ([component.when].compactMap(\.self).compactMap(Formula.init) + component.kind.formulas).contains { $0.names.contains(choiceID) }
        })
    }

    // MARK: 列表

    /// 筛选、排序之后看得见的几项。
    public func visibleItems(_ listID: String) -> [ListProps.Item] {
        guard let list = blueprint.list(listID) else { return [] }
        let filters = activeFilters(on: listID)
        let items = list.items.filter { Self.matches($0, filters) }
        guard sortedByPrice.contains(listID) else { return items }
        return items.enumerated().sorted {
            let (a, b) = ($0.element.price?.amount ?? .greatestFiniteMagnitude, $1.element.price?.amount ?? .greatestFiniteMagnitude)
            return a == b ? $0.offset < $1.offset : a < b
        }.map(\.element)
    }

    public func selectedItems(_ listID: String) -> [ListProps.Item] {
        let selected = selections[listID] ?? []
        return blueprint.list(listID)?.items.filter { selected.contains($0.id) } ?? []
    }

    /// 选了几项。只看不选的列表,是一共几项。
    private func count(of listID: String) -> Int { blueprint.list(listID)?.selection == ListProps.Selection.none ? visibleItems(listID).count : selectedItems(listID).count }

    /// 看得见的几项里最便宜的一项。只有一项,或者价格都一样时不标。
    public func lowestPriced(_ listID: String) -> String? {
        let priced = visibleItems(listID).filter { $0.price != nil }
        guard let lowest = priced.min(by: { $0.price!.amount < $1.price!.amount }),
              priced.contains(where: { $0.price!.amount > lowest.price!.amount }) else { return nil }
        return lowest.id
    }

    public func total(_ listID: String) -> Money? {
        let prices = selectedItems(listID).compactMap(\.price)
        guard let first = prices.first else { return nil }
        return Money(prices.reduce(0) { $0 + $1.amount }, first.currency)
    }

    /// 列表里全部项目加起来,不管选没选、筛没筛。
    public func sum(_ listID: String) -> Money? {
        let prices = blueprint.list(listID)?.items.compactMap(\.price) ?? []
        return prices.first.map { first in Money(prices.reduce(0) { $0 + $1.amount }, first.currency) }
    }

    /// 按分类加起来,多的在前。
    public struct Group: Equatable, Sendable, Identifiable {
        public var id: String
        public var label: String
        public var amount: Money
        /// 筛掉了的画得淡一些。
        public var isActive: Bool
    }

    public func groups(_ chart: ChartProps) -> [Group] {
        guard let list = blueprint.list(chart.list) else { return [] }
        let visible = Set(visibleItems(chart.list).map(\.id))
        // 有一组筛选用的也是这个分类时,名字取自它。
        let names = blueprint.components.lazy.compactMap { component -> [Option]? in
            if case .choice(let choice) = component.kind, choice.filter == Filter(list: chart.list, facet: chart.groupBy) { choice.options } else { nil }
        }.first ?? []
        var result: [Group] = []
        for item in list.items {
            guard let price = item.price, let key = item.facets?[chart.groupBy] else { continue }
            if let index = result.firstIndex(where: { $0.id == key }) {
                result[index].amount.amount += price.amount
                result[index].isActive = result[index].isActive || visible.contains(item.id)
            } else {
                result.append(Group(id: key, label: names.first { $0.value == key }?.label ?? key, amount: price, isActive: visible.contains(item.id)))
            }
        }
        return result.sorted { $0.amount.amount > $1.amount.amount }
    }

    /// 选上或者去掉,不管原来选没选。筛掉了的先放宽条件,不然选了也看不见。
    mutating func set(_ itemID: String, in listID: String, isOn: Bool) {
        if isOn, !visibleItems(listID).contains(where: { $0.id == itemID }) { clearFilters(on: listID) }
        guard selections[listID]?.contains(itemID) != isOn else { return }
        if !isOn, blueprint.list(listID)?.selection == .single { (selections[listID], completed) = ([], nil) } else { select(itemID, in: listID) }
    }

    public mutating func select(_ itemID: String, in listID: String) {
        guard let list = blueprint.list(listID), list.items.contains(where: { $0.id == itemID }) else { return }
        switch list.selection {
        case .none: return
        case .single: selections[listID] = [itemID]
        case .multiple: selections[listID, default: []].formSymmetricDifference([itemID])
        }
        completed = nil
    }

    // MARK: 筛选和理解条目

    public mutating func choose(_ value: String, in choiceID: String) {
        guard case .choice(let props)? = blueprint.component(choiceID)?.kind,
              props.options.contains(where: { $0.value == value }) else { return }
        choices[choiceID] = value
        keepSelectionVisible()
    }

    /// 此刻点了会有内容的几个选择。点了必然是空的,就不摆出来。
    public func availableOptions(_ choiceID: String) -> [Option] {
        guard case .choice(let props)? = blueprint.component(choiceID)?.kind else { return [] }
        guard let filter = props.filter, let list = blueprint.list(filter.list) else { return props.options }
        let others = activeFilters(on: filter.list, except: choiceID)
        let items = list.items.filter { Self.matches($0, others) }
        return props.options.filter { option in
            option.value == Option.any || items.contains { $0.facets?[filter.facet] == option.value }
        }
    }

    public mutating func toggleSortByPrice(_ listID: String) {
        sortedByPrice.formSymmetricDifference([listID])
    }

    mutating func sortByPrice(_ listID: String, isOn: Bool) {
        if isOn { sortedByPrice.insert(listID) } else { sortedByPrice.remove(listID) }
    }

    /// 替用户猜的几条,醒目地标在界面上。猜错了,说一句就改。
    public var guesses: [String] { blueprint.understanding.map(\.id).filter(isGuess).map(text(ofUnderstanding:)) }

    /// 办成了就不再是猜的:确认的时候他都看过了。
    public func isGuess(_ id: String) -> Bool { completed == nil && understanding[id]?.isGuess == true }

    /// 用户说了,把一条改掉。没有候选可挑的才这样改。
    mutating func fill(_ id: String, with value: String, isGuess: Bool) {
        guard let item = blueprint.understanding.first(where: { $0.id == id }), item.options == nil, !value.isEmpty else { return }
        for key in understanding.keys { understanding[key]?.changed = false }
        understanding[id] = UnderstandingValue(value: value, changed: true, isGuess: isGuess ? true : nil, isFilled: true)
        completed = nil
    }

    /// 用户说猜对了:这一条从此算他说过的。
    mutating func agree(_ id: String) { understanding[id]?.isGuess = nil }

    /// 换了这一条之后,界面上有没有东西会跟着变:它筛选一个列表,写在大标题里,或者和日历连着。
    /// 其余的要请模型重新生成才有意义,现在还不能改。
    public func isAdjustable(_ item: Understanding) -> Bool {
        guard item.options != nil else { return false }
        return item.filter != nil || blueprint.title.contains("{understanding.\(item.id)}") || blueprint.components.contains {
            if case .calendar(let props) = $0.kind { props.understanding == item.id } else { false }
        }
    }

    /// 改一条理解,换成它的候选之一。
    public mutating func editUnderstanding(_ id: String, to value: String) {
        guard let item = blueprint.understanding.first(where: { $0.id == id }), value != understanding[id]?.value,
              item.options?.contains(where: { $0.value == value }) == true else { return }
        // 只有刚改的那一条带描边。
        for key in understanding.keys { understanding[key]?.changed = false }
        understanding[id] = UnderstandingValue(value: value, changed: true)
        completed = nil
        dropEmptyChoices()
        keepSelectionVisible()
    }

    /// 改了理解之后,原来的筛选可能已经没有对应的内容,这时回到"全部"。
    private mutating func dropEmptyChoices() {
        for (id, value) in choices {
            let options = availableOptions(id)
            if !options.contains(where: { $0.value == value }), let fallback = options.first { choices[id] = fallback.value }
        }
    }

    /// 要另外写出来的理解条目:猜的另有地方写,标题里已经说了、又没有别的可选的,不再说一遍。
    public var facts: [Understanding] {
        let title = resolve(blueprint.title)
        return blueprint.understanding.filter { !isGuess($0.id) && (isAdjustable($0) || !title.localizedCaseInsensitiveContains(text(ofUnderstanding: $0.id))) }
    }

    public func text(ofUnderstanding id: String) -> String {
        guard let item = blueprint.understanding.first(where: { $0.id == id }) else { return "" }
        let text = item.text(for: understanding[id]?.value ?? item.value)
        return text.contains("{\(Nearby.target).") ? resolve(text) : text
    }

    /// 能不能靠放宽条件找回内容。
    public func canClearFilters(on listID: String) -> Bool {
        var relaxed = self
        relaxed.clearFilters(on: listID)
        return relaxed.visibleItems(listID).count > visibleItems(listID).count
    }

    /// 把能放宽的条件都放宽。
    public mutating func clearFilters(on listID: String) {
        for item in blueprint.understanding where item.filter?.list == listID && item.options?.contains(where: { $0.value == Option.any }) == true {
            editUnderstanding(item.id, to: Option.any)
        }
        for component in blueprint.components {
            if case .choice(let props) = component.kind, props.filter?.list == listID, props.options.contains(where: { $0.value == Option.any }) {
                choices[component.id] = Option.any
            }
        }
        keepSelectionVisible()
    }

    private static func matches(_ item: ListProps.Item, _ filters: [(Filter, String)]) -> Bool {
        filters.allSatisfy { filter, value in value == Option.any || item.facets?[filter.facet] == value }
    }

    private func activeFilters(on listID: String, except choiceID: String? = nil) -> [(Filter, String)] {
        let fromUnderstanding = blueprint.understanding.compactMap { item -> (Filter, String)? in
            guard let filter = item.filter, filter.list == listID else { return nil }
            return (filter, understanding[item.id]?.value ?? item.value)
        }
        let fromChoices = blueprint.components.compactMap { component -> (Filter, String)? in
            guard component.id != choiceID, case .choice(let props) = component.kind,
                  let filter = props.filter, filter.list == listID else { return nil }
            return (filter, choices[component.id] ?? props.selected ?? Option.any)
        }
        return fromUnderstanding + fromChoices
    }

    /// 单选的列表:选中的那一项被筛掉之后,改选看得见的里面最合适的一项,主要按钮永远对应眼前的内容。
    /// 多选的列表(如点菜):筛选只是换一种看法,已经选好的不动。
    private mutating func keepSelectionVisible() {
        for component in blueprint.components {
            guard case .list(let props) = component.kind, props.selection == .single else { continue }
            let visible = visibleItems(component.id)
            let current = selections[component.id] ?? []
            guard !visible.contains(where: { current.contains($0.id) }) else { continue }
            let next = lowestPriced(component.id) ?? visible.first?.id
            let selection = next.map { Set([$0]) } ?? []
            if selection != current { completed = nil }
            selections[component.id] = selection
        }
    }

    // MARK: 文字

    public func resolve(_ text: String) -> String {
        Template.parse(text).map { piece in
            switch piece {
            case .text(let text): return text
            case .placeholder("understanding", let id): return self.text(ofUnderstanding: id)
            case .placeholder(Nearby.target, let field) where Nearby.fields.contains(field): return nearby.written(field, isEnglish: blueprint.locale.hasPrefix("en"))
            case .formula(let formula, let digits):
                return switch formula.value(number) {
                case .number(let number): number.written(digits)
                case .text(let text): text
                case nil: "–"
                }
            case .broken(let text): return "{\(text)}"
            // 不是引用,是文字里本来就有的大括号。
            case .placeholder(let target, let field) where blueprint.list(target) == nil: return "{\(field.isEmpty ? target : "\(target).\(field)")}"
            case .placeholder(let list, let field):
                let items = selectedItems(list)
                switch field {
                case "title": return items.first?.title ?? ""
                case "detail": return items.first?.detail ?? ""
                case "label": return items.first.map { $0.label ?? $0.title } ?? ""
                case "count": return String(count(of: list))
                case "total": return total(list)?.formatted ?? ""
                default: return ""
                }
            }
        }.joined()
    }

    /// 一个组件此刻的字:现算的数都换成了数。
    public func resolved(_ kind: Component.Kind) -> Component.Kind { kind.written.contains { $0.contains("{") } ? kind.mapped(resolve) : kind }

    // MARK: 确认

    /// 固定确认界面上的内容。只能由应用按用户选中的内容拼出来,图纸没有办法改写它。
    public struct Confirmation: Equatable, Sendable, Identifiable {
        public let purpose: Purpose
        public let amount: Money?
        /// 金额是起步价时为真。
        public let isStartingPrice: Bool
        /// 付给谁、由谁来做,或者发给谁。
        public let parties: [String]
        public let items: [String]
        /// 用户说过的:什么时候、哪里。
        public let context: String
        /// 替用户猜的。确认之前要让他看见。
        public let guesses: [String]
        public var id: String { ([purpose.rawValue, amount?.formatted ?? "", context] + parties + items + guesses).joined(separator: "|") }

        fileprivate init(purpose: Purpose, amount: Money? = nil, isStartingPrice: Bool = false, parties: [String] = [], items: [String], context: String, guesses: [String]) {
            self.purpose = purpose
            self.amount = amount
            self.isStartingPrice = isStartingPrice
            self.parties = parties
            self.items = items
            self.context = context
            self.guesses = guesses
        }
    }

    /// 猜的另外写,让用户在确认之前看到。
    public var confirmation: Confirmation? {
        guard let action = blueprint.primaryButton?.action, action.type == .confirm, let purpose = action.purpose else { return nil }
        // 说过的条目里,用来筛选的已经体现在选中的内容里,不再重复。
        let guesses = guesses, facts = blueprint.understanding.filter { $0.filter == nil && !isGuess($0.id) }.map { text(ofUnderstanding: $0.id) }.joined(separator: " · ")
        // 单独成一行,英文第一个字母大写。
        let context = facts.prefix(1).uppercased() + facts.dropFirst()
        if purpose == .send {
            guard case .people(let props)? = blueprint.component(action.target)?.kind else { return nil }
            let others = props.items.filter { $0.isMe != true }
            guard !others.isEmpty else { return nil }
            return Confirmation(purpose: purpose, parties: others.map(\.name), items: others.compactMap { person in person.value.map { "\(person.name) \($0)" } }, context: context, guesses: guesses)
        }
        let items = selectedItems(action.target)
        // 要办的不是一张可以选的列表,就把它写着的都列出来。
        if purpose == .act, blueprint.list(action.target).map({ $0.selection == .none }) ?? true {
            guard let target = blueprint.component(action.target) else { return nil }
            return Confirmation(purpose: purpose, items: Self.brief(target.kind.titles(in: blueprint)), context: context, guesses: guesses)
        }
        guard !items.isEmpty else { return nil }
        var parties: [String] = []
        for provider in items.compactMap(\.provider) where !parties.contains(provider) { parties.append(provider) }
        return Confirmation(purpose: purpose, amount: total(action.target), isStartingPrice: items.contains { $0.priceSuffix != nil },
                            parties: parties,
                            // 收款的就是它自己时(比如订一家酒店),名字只写一遍。
                            items: items.map { item in [item.reference, resolve(item.title)].compactMap(\.self).joined(separator: " · ") }.filter { !parties.contains($0) }, context: context, guesses: guesses)
    }

    /// 太多了就写前七样,最后说还有几样。
    private static func brief(_ items: [String]) -> [String] { items.count > 8 ? items.prefix(7) + ["+ \(items.count - 7)"] : items }

    /// 用户在固定确认界面上点了确认。这一步只是演示,不会真的执行。
    public mutating func complete(_ confirmation: Confirmation) {
        guard confirmation == self.confirmation else { return }
        completed = confirmation.purpose
    }
}

extension Component.Kind {
    /// 里面用到的式子。
    var formulas: [Formula] {
        let texts = written.flatMap(Template.parse).compactMap { if case .formula(let formula, _) = $0 { formula } else { nil } }
        let amounts: [String?] = switch self {
        case .plot(let props): props.series.flatMap { [$0.formula] + ($0.points ?? []).map(\.y.formula) } + [props.line?.value.formula]
        case .gauge(let props): [props.value.formula]
        default: []
        }
        return texts + amounts.compactMap(\.self).compactMap(Formula.init)
    }

    /// 要替用户办的是哪几样。
    func titles(in blueprint: Blueprint) -> [String] {
        switch self {
        case .list(let props): props.items.map(\.title)
        case .schedule(let props): (props.items.contains { $0.isNew == true } ? props.items.filter { $0.isNew == true } : props.items).map { "\($0.time) \($0.title)" }
        case .steps(let props): props.items.map(\.title)
        case .facts(let props): props.items.map { "\($0.label) \($0.value)" }
        case .document(let props): [props.title ?? blueprint.name]
        case .toggle(let props): [props.label]
        default: [blueprint.name]
        }
    }
}
