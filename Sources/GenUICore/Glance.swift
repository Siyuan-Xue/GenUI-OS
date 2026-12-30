import Foundation

/// 一瞥:手表和眼镜上,一眼看得完的一小块内容。
/// 整个界面放不进那么小的屏幕,所以把它拆成一串短的,按重要的先后排好。内容全部来自 `ScreenState`,不另外请模型写。
public struct Glance: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable {
        /// `guess`:替用户猜的几条,合成一条。
        case guess, warning, notice, item, step(StepsProps.Step.State), person, total, rating, fact, text, timer
    }

    /// 点了会怎样。没有时只能看。
    public enum Choice: Equatable, Sendable {
        case item(String, list: String)
        case toggle(String)
        case option(String, choice: String)
        /// 点开、收起一段。
        case fold(String)
        /// 开始、停住。
        case timer(String)
        case clearFilters(list: String)
    }

    public var id: String
    public var kind: Kind
    /// 所在卡片的标题,如"买菜清单"。
    public var section: String?
    public var title: String
    public var detail: String?
    /// Agent 写给这位用户的一句话。
    public var note: String?
    /// 价格、金额、数量。
    public var value: String?
    public var badge: String?
    public var choice: Choice?
    public var isOn = false
    /// 替用户写的一封信、一句话:照着猜的写的几个字要看得出来。
    public var isWritten = false
    /// 最后一条的编号:这个界面的标题和理解条目。组件的编号里没有斜线开头的,不会重。
    public static let title = "/title"
    /// 猜的几条合成一条的编号。
    public static let guess = "/guess"
}

extension ScreenState {
    /// 先后:替用户猜的(合成一条),提醒,主要的内容,旁边的内容,更多的内容(就是图纸里三个区域的次序);合计、步骤和人跟着自己所在的区域。
    ///
    /// 手机屏幕上写着的,这里都有;标题和理解条目合成最后一条,不挡着要紧的。省掉的只有筛选和排序的按钮、图纸里的插图,和环形图的画面。
    /// 提醒一条也不省。模型有时把用药禁忌写成普通的说明,所以只要这个界面上有一条警告,所有的说明都提到最前面。
    public var glances: [Glance] {
        var result: [Glance] = []
        for region in Region.allCases {
            for component in top(in: region) { add(component, section: nil, to: &result) }
        }
        // 一件大事:先是一步一步,想要什么在最后。它的名字一直写在上面,不再占一条。
        if blueprint.id == Goal.screenID {
            func isStep(_ glance: Glance) -> Bool { if case .step = glance.kind { true } else { false } }
            return result.filter(isStep) + result.filter { !isStep($0) }
        }
        let title = resolve(blueprint.title), known = blueprint.understanding.filter { !isGuess($0.id) }.map { text(ofUnderstanding: $0.id) }.filter { !$0.isEmpty }
        // 地图的那一条已经写着同一句话时,不再占一条。
        if !title.isEmpty, !known.isEmpty || !result.contains(where: { $0.kind == .fact && $0.title == title }) { result.append(Glance(id: Glance.title, kind: .text, title: title, detail: known.isEmpty ? nil : known.joined(separator: " · "))) }
        if !guesses.isEmpty { result.insert(Glance(id: Glance.guess, kind: .guess, title: guesses.joined(separator: " · ")), at: 0) }
        let warnings = result.filter { $0.kind == .warning }
        guard !warnings.isEmpty else { return result }
        return warnings + result.filter { $0.kind == .notice } + result.filter { $0.kind != .warning && $0.kind != .notice }
    }

    /// 这一条是一张图、一幅画或者地图的开头:手表上在字的上面画出来。
    public func picture(at id: String) -> Component? {
        guard let component = blueprint.components.first(where: { $0.id == id || id.hasPrefix($0.id + "/") }) else { return nil }
        switch component.kind { case .plot, .drawing, .map: break; default: return nil }
        return glances.first { $0.id == component.id || $0.id.hasPrefix(component.id + "/") }?.id == id ? component : nil
    }

    /// 这个界面上写着的话,猜的不算。接着它办下一件事时用得上。
    public var known: [String] {
        blueprint.understanding.filter { !isGuess($0.id) }.map { text(ofUnderstanding: $0.id) }.filter { !$0.isEmpty }
            + glances.filter { $0.id != Glance.title && $0.id != Glance.guess }.flatMap { [$0.title, $0.detail, $0.note].compactMap(\.self) }
    }

    /// 打开时先看哪一条:有提醒先看提醒,有猜的先看猜得对不对,不然先看选中的那一项。
    public var firstGlance: Glance? {
        let glances = glances
        if let first = glances.first, first.kind == .warning || first.kind == .guess { return first }
        return glances.first { $0.kind == .item && $0.isOn } ?? glances.first
    }

    public mutating func pick(_ choice: Glance.Choice) {
        switch choice {
        case .item(let item, let list): select(item, in: list)
        case .toggle(let id): toggles[id]?.toggle()
        case .option(let value, let id): choose(value, in: id)
        case .fold(let id): folds.formSymmetricDifference([id])
        case .timer(let id): start(id, isOn: timers[id]?.started == nil || !isTicking())
        case .clearFilters(let list): clearFilters(on: list)
        }
    }

    private func add(_ component: Component, section: String?, to result: inout [Glance]) {
        func glance(_ kind: Glance.Kind, _ title: String, part: String? = nil, _ change: (inout Glance) -> Void = { _ in }) {
            var glance = Glance(id: [component.id, part].compactMap(\.self).joined(separator: "/"), kind: kind, section: section, title: title)
            change(&glance)
            result.append(glance)
        }
        switch resolved(component.kind) {
        case .card(let props):
            var section = props.title
            for child in children(of: component.id) {
                if case .heading(let heading) = child.kind { section = resolve(heading.text) } else { add(child, section: section, to: &result) }
            }
        case .row, .column, .grid:
            for child in children(of: component.id) { add(child, section: section, to: &result) }
        case .fold(let props):
            let isOpen = folds.contains(component.id)
            glance(.fact, props.title) { ($0.choice, $0.isOn) = (.fold(component.id), isOpen) }
            if isOpen { for child in children(of: component.id) { add(child, section: props.title, to: &result) } }
        case .notice(let props): glance(props.tone == .warning ? .warning : .notice, props.text)
        case .text(let props):
            // 一段一条。
            let blocks = Prose.blocks(props.text)
            for (index, block) in blocks.enumerated() {
                let mark = if case .item(_, let mark?, _) = block { "\(mark). " } else { "" }
                glance(.text, mark + Prose.plain(block.text), part: blocks.count == 1 ? nil : String(index + 1))
            }
        case .heading(let props): glance(.text, props.text)
        case .document(let props):
            // 一整篇在这么小的屏幕上只看个开头,要看全、要拷走,换大一点的设备。
            let whole = Prose.blocks(props.text).map { Prose.plain($0.text) }.joined(separator: " "), start = whole.count > 160 ? whole.prefix(160) + "…" : whole
            glance(.text, props.title ?? String(start)) { ($0.detail, $0.isWritten) = (props.title == nil ? nil : String(start), props.style != .code) }
        case .facts(let props):
            for (index, item) in props.items.enumerated() { glance(.fact, item.label, part: String(index + 1)) { ($0.detail, $0.value) = (item.detail, item.value) } }
        case .table(let props):
            for (index, row) in props.rows.enumerated() {
                let cells = zip(props.columns, row).dropFirst().filter { !$0.1.isEmpty }
                glance(.fact, row[0], part: String(index + 1)) { glance in
                    if props.columns.count == 2 { glance.value = row[1] } else { glance.detail = cells.map { "\($0.0) \($0.1)" }.joined(separator: " · ") }
                }
            }
        case .plot(let props): addPlot(component.id, props, section: section, to: &result)
        case .gauge(let props):
            glance(.fact, props.label) { ($0.detail, $0.value) = (props.detail, Self.join(number(props.value).written(), props.unit ?? (props.min == nil && props.max == nil ? "%" : nil))) }
        case .slider(let props): glance(.fact, props.label) { $0.value = Self.join((sliders[component.id] ?? props.value).written(props.digits), props.unit) }
        case .timer(let props):
            let elapsed = timers[component.id]?.elapsed(.now) ?? 0, now = props.reading(at: elapsed), clock = TimerProps.clock(now.seconds, countsUp: props.phases.isEmpty)
            let phase = props.phases.indices.contains(now.phase) ? props.phases[now.phase].title : nil
            glance(.timer, props.label ?? phase ?? clock) {
                ($0.detail, $0.value) = (props.label == nil ? nil : phase, props.label == nil && phase == nil ? nil : clock)
                ($0.choice, $0.isOn) = (.timer(component.id), timers[component.id]?.started != nil && !now.isDone)
            }
        case .drawing(let props): glance(.text, props.alt)
        case .diagram(let props):
            for node in props.nodes {
                let next = props.links.filter { $0.from == node.id }.compactMap { link in props.nodes.first { $0.id == link.to }.map { [link.label, $0.title].compactMap(\.self).joined(separator: " ") } }
                glance(.fact, node.title, part: node.id) { $0.detail = [node.detail, next.isEmpty ? nil : "→ " + next.joined(separator: ", ")].compactMap(\.self).joined(separator: " · "); if $0.detail == "" { $0.detail = nil } }
            }
        case .schedule(let props):
            for (index, item) in props.items.enumerated() {
                let time = [item.day.map(written(day:)), [item.time, item.end].compactMap(\.self).joined(separator: " – ")].compactMap(\.self).joined(separator: " ")
                glance(.fact, item.title, part: String(index + 1)) { $0.detail = [time, item.detail].compactMap(\.self).joined(separator: " · ") }
            }
        case .month(let props):
            for mark in props.marks { glance(.fact, mark.label ?? written(day: mark.day), part: mark.day) { $0.detail = mark.label == nil ? nil : written(day: mark.day) } }
        case .messages(let props):
            for (index, item) in props.items.enumerated() { glance(.person, item.from, part: String(index + 1)) { ($0.detail, $0.isWritten) = (Prose.plain(item.text), item.isMe == true) } }
        case .colors(let props):
            for (index, item) in props.items.enumerated() { glance(.fact, item.name, part: String(index + 1)) { ($0.value, $0.detail) = (item.hex.uppercased(), props.written(index)) } }
        case .list(let props): addItems(component.id, props, section: section, to: &result)
        case .steps(let props):
            for (index, step) in props.items.enumerated() {
                glance(.step(step.state), step.title, part: String(index + 1)) { ($0.detail, $0.value) = (step.detail, String(index + 1)) }
            }
        case .people(let props):
            for person in props.items { glance(.person, person.name, part: person.id) { ($0.detail, $0.value) = (person.detail, person.value) } }
        case .priceSummary(let props):
            if let total = total(props.list) { glance(.total, props.totalLabel) { $0.value = total.formatted } }
        case .chart(let props):
            if let sum = sum(props.list) { glance(.total, props.totalLabel ?? sum.formatted) { $0.value = props.totalLabel == nil ? nil : sum.formatted } }
            for group in groups(props) { glance(.fact, group.label, part: group.id) { $0.value = group.amount.formatted } }
        case .map(let props):
            let points = props.points.map(\.name), names = (props.here == true ? [resolve("{here.place}")] : []) + points
            let isEnglish = blueprint.locale.hasPrefix("en"), missing = blueprint.needsHere ? nearby.missing(isEnglish: isEnglish) : nil
            if let what = props.find {
                // 找到了就从最近的那一家写起;用户自己在哪条路上不写,不然像是那家店的地址。
                let found = nearby.found[component.id]
                for place in found ?? [] { glance(.fact, place.name, part: place.id) { $0.detail = place.detail } }
                if found?.isEmpty != false { glance(.fact, what) { $0.detail = missing ?? (found != nil ? Nearby.nothing(isEnglish: isEnglish) : points.isEmpty ? nil : points.joined(separator: " → ")) } }
            } else {
                // 不知道用户在哪里就说为什么;知道了,写哪条路几号。
                glance(.fact, names.joined(separator: " → ")) { $0.detail = missing ?? (names.count == 1 && props.here == true ? nearby.here?.place.detail : nil) }
            }
        case .rating(let props):
            glance(.rating, props.value.formatted(.number.precision(.fractionLength(1)))) { $0.detail = props.detail }
        case .toggle(let props):
            glance(.fact, props.label) { ($0.detail, $0.choice, $0.isOn) = (props.detail, .toggle(component.id), toggles[component.id] ?? props.on) }
        case .stepper(let props): glance(.fact, props.label) { $0.value = String(steppers[component.id] ?? props.value) }
        case .choice(let props):
            // 选了它别的会跟着变:每个选项一条,点了就选。
            if matters(component.id, props) {
                for option in props.options {
                    glance(.item, option.label, part: option.value) { ($0.section, $0.choice, $0.isOn) = (props.label ?? section, .option(option.value, choice: component.id), choices[component.id] == option.value) }
                }
                return
            }
            // 用来筛选的,列表已经照着筛过了。
            guard props.filter == nil, let option = props.options.first(where: { $0.value == choices[component.id] }) else { return }
            glance(.fact, props.label ?? option.label) { $0.value = props.label == nil ? nil : option.label }
        case .calendar(let props):
            // 和理解条目连着的,日期已经在标题里了。
            guard props.understanding == nil else { return }
            glance(.fact, written(day: props.selected))
        case .button, .image, .divider: return
        }
    }

    private static func join(_ number: String, _ unit: String?) -> String {
        guard let unit, !unit.isEmpty else { return number }
        // "¥"这类写在前面,"%""°"紧跟着,词要隔开。
        if ["$", "¥", "€", "£", "₩", "₹"].contains(unit) { return unit + number }
        return number + (unit.first!.isLetter ? " " : "") + unit
    }

    /// 带单位的一个数,界面上各处写法一样。
    public static func written(_ number: Double, digits: Int? = nil, unit: String?) -> String { join(number.written(digits), unit) }

    public func written(day: String) -> String {
        guard let date = CalendarProps.date(day) else { return day }
        var style = Date.FormatStyle(locale: Locale(identifier: blueprint.locale)).month().day().weekday()
        style.timeZone = .gmt
        return date.formatted(style)
    }

    /// 图上的数:点不多就一个一个写;多了,或者是一条函数,只写两头和最高的。
    private func addPlot(_ id: String, _ props: PlotProps, section: String?, to result: inout [Glance]) {
        for (order, series) in props.series.enumerated() where props.mark != .surface {
            var points = (series.points ?? []).map { (x: written(day: $0.x), y: number($0.y), to: $0.to) }
            if let formula = series.formula, let from = props.from, let until = props.until { points = samples(formula, from: from, until: until).map { (x: $0.x.written(), y: $0.y, to: nil) } }
            guard let first = points.first, let last = points.last, let most = points.max(by: { $0.y < $1.y }) else { continue }
            if points.count > 12 { points = [first, most, last].reduce(into: []) { list, point in if !list.contains(where: { $0.x == point.x }) { list.append(point) } } }
            for point in points {
                var glance = Glance(id: "\(id)/\(order + 1).\(point.x)", kind: .fact, section: series.name ?? section, title: [series.formula == nil ? nil : props.xLabel, point.x].compactMap(\.self).joined(separator: " "))
                glance.value = Self.join([point.y.written(), point.to?.written()].compactMap(\.self).joined(separator: " – "), props.unit)
                result.append(glance)
            }
        }
        if props.mark == .surface, let label = props.yLabel ?? props.series.first?.name { result.append(Glance(id: id, kind: .text, section: section, title: label)) }
    }

    private func addItems(_ id: String, _ props: ListProps, section: String?, to result: inout [Glance]) {
        let items = visibleItems(id).compactMap { shown in props.items.first { $0.id == shown.id } }, lowest = props.lowestBadge == nil ? nil : lowestPriced(id)
        if items.isEmpty, let empty = props.empty {
            result.append(Glance(id: "\(id)/empty", kind: .text, section: section, title: empty, choice: canClearFilters(on: id) ? .clearFilters(list: id) : nil))
        }
        for item in items {
            // 评分写在说明前面,和手机上一样。
            let score = item.rating.map { "★ " + $0.formatted(.number.precision(.fractionLength(1))) }, detail = [score, props.detail(of: item)].compactMap(\.self).joined(separator: " · ")
            var glance = Glance(id: "\(id)/\(item.id)", kind: .item, section: section, title: item.title, detail: detail.isEmpty ? nil : detail, note: item.note)
            glance.value = item.price.map { $0.formatted + (item.priceSuffix ?? "") }
            glance.badge = item.id == lowest ? props.lowestBadge : nil
            glance.choice = props.selection == .none ? nil : .item(item.id, list: id)
            glance.isOn = selections[id]?.contains(item.id) == true
            result.append(glance)
        }
    }
}

extension Glance {
    /// 占多少个汉字的宽度,拉丁字母约占半个。
    public static func weight(_ text: some StringProtocol) -> Double {
        text.unicodeScalars.reduce(0) { $0 + ($1.value < 0x2E80 ? 0.55 : 1) }
    }
}
