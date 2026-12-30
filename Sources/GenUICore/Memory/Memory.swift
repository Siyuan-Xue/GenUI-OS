import Foundation

/// 做过的一件事:用户说的话、画出来的界面,和用户在上面选了什么。再打开时不用重新请模型画。
public struct Thing: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    /// 用户的原话。只有照片时没有。
    public var words: String
    public var blueprint: Blueprint
    public var choices: ScreenState.Choices
    /// 什么时候画出来的。话里的"明天"从这天算。
    public var made: Date
    /// 最近一次选了什么或者确认了。
    public var touched: Date
    /// 在哪几天用过,每天记一次。
    public var uses: [Date]
    /// 什么时候确认的。
    public var confirmed: Date?
    /// 工作区里的哪几条是从这件事里来的。这件事忘掉时,它们也一起忘掉。
    public var taught: [String]?

    public init(id: String, words: String, state: ScreenState, made: Date) {
        (self.id, self.words, blueprint, choices) = (id, words, state.blueprint, state.saved)
        (self.made, touched, uses) = (made, made, [made])
    }

    public var name: String { blueprint.name }
    var isEnglish: Bool { blueprint.locale.hasPrefix("en") }

    /// 是哪件大事里的哪一步。
    var step: (goal: String, title: String)? { blueprint.goal.flatMap { goal in goal.current.map { (goal: goal.name, title: $0.title) } } }

    /// 说过的每一句:要它的那句,和后来对着它说的。
    var said: [String] { ([words] + (choices.later ?? [])).filter { !$0.isEmpty } }

    /// 牵涉健康、法律、安全的事:不摆在最上面,也不从里面猜出什么来记。
    public var isCareful: Bool { isPrivate || notices.contains { $0.tone == .warning } }

    /// 牵涉健康、法律的事:主屏幕上一个字也不提。
    var isPrivate: Bool {
        notices.contains { Sensitive.expert($0.text) } || blueprint.goal?.isCareful == true
            || (said + [blueprint.title, blueprint.name]).contains(where: Sensitive.isCareful)
    }

    private var notices: [NoticeProps] { blueprint.components.compactMap { if case .notice(let props) = $0.kind { props } else { nil } } }

    /// 现在再看,界面该是什么样:选过的都在,话里的日子换成今天的说法。
    public func state(now: Date, _ calendar: Calendar = .current) -> ScreenState {
        var choices = choices
        // 用户后来填上的日子也一样。
        for (id, item) in choices.understanding where item.isFilled == true {
            choices.understanding[id]?.value = Day.refresh(item.value, said: made, now: now, isEnglish: isEnglish, calendar)
        }
        var state = ScreenState(blueprint.refreshed(said: made, now: now, calendar), restoring: choices)
        // 已经过去的事可以照着再办一次。
        if confirmed != nil, !isAhead(now, calendar), confirmed.map({ !calendar.isDate($0, inSameDayAs: now) }) == true { state.reopen() }
        return state
    }

    /// 这件事发生在哪天。话里没说就没有。
    func day(_ calendar: Calendar) -> Date? {
        let state = ScreenState(blueprint, restoring: choices)
        let said = blueprint.understanding.map { state.text(ofUnderstanding: $0.id) } + [state.resolve(blueprint.title)] + picked(state).map(\.title)
        return said.lazy.compactMap { Day.find(in: $0, said: made, calendar) }.first
    }

    /// 到什么时候就算过去了:选中的那一项写着几点,就到那时;只有日子,就到那天结束;都没有,就到确认后三小时。
    func end(_ calendar: Calendar) -> Date? {
        guard let day = day(calendar) else { return confirmed.map { $0.addingTimeInterval(3 * 3600) } }
        let time = picked(ScreenState(blueprint, restoring: choices)).compactMap { Day.lastTime(in: $0.title) }.max()
        return calendar.date(byAdding: .minute, value: time ?? 24 * 60, to: day)
    }

    /// 已经确认,还没到时候。发出去的东西发完就完了。
    func isAhead(_ now: Date, _ calendar: Calendar) -> Bool {
        guard confirmed != nil, blueprint.primaryButton?.action.purpose != .send, let end = end(calendar) else { return false }
        return end > now
    }

    /// 说的那个日子已经过了。
    func hasPassed(_ now: Date, _ calendar: Calendar) -> Bool { day(calendar) != nil && end(calendar).map { $0 < now } == true }

    /// 有要办的,还没有办,日子也还没过。
    func isUnfinished(_ now: Date, _ calendar: Calendar) -> Bool { confirmed == nil && blueprint.primaryButton != nil && !hasPassed(now, calendar) }

    /// 定下来的是什么:选的那一项。选了好几项的,写头两项的名字。
    var result: String? {
        let picked = picked(ScreenState(blueprint, restoring: choices))
        let parts = (picked.count == 1 ? [picked[0].title, picked[0].detail] : picked.prefix(2).map(\.title)).compactMap(\.self).filter { !Sensitive.isSecret($0) }
        return parts.isEmpty ? nil : String(parts.joined(separator: " · ").prefix(Workspace.Line.longest))
    }

    func picked(_ state: ScreenState) -> [ListProps.Item] { blueprint.primaryButton.map { state.selectedItems($0.action.target) } ?? [] }
}

extension Blueprint {
    /// 标题和理解条目里说的日子,换成今天的说法。
    func refreshed(said: Date, now: Date, _ calendar: Calendar) -> Blueprint {
        let isEnglish = locale.hasPrefix("en")
        func fresh(_ text: String) -> String { Day.refresh(text, said: said, now: now, isEnglish: isEnglish, calendar) }
        var copy = self
        // 标题里引用的条目自己会换。
        if !title.contains("{") { copy.title = fresh(title) }
        for index in understanding.indices {
            if let options = understanding[index].options {
                copy.understanding[index].options = options.map { Option(value: $0.value, label: fresh($0.label)) }
            } else { copy.understanding[index].value = fresh(understanding[index].value) }
        }
        return copy
    }
}

/// 个人记忆:做过的事,和 GenUI 的工作区。没有照片,没有密钥。存在哪里由应用管(见 MemoryStore)。
public struct Memory: Equatable, Sendable {
    public static let mostThings = 50, mostBefore = 8, mostRecent = 4, mostGoals = 12
    /// 新的在前。
    public internal(set) var things: [Thing] = []
    public var workspace = Workspace()

    public init() {}

    public var isEmpty: Bool { things.isEmpty && workspace == Workspace() }
    public func thing(_ id: String) -> Thing? { things.first { $0.id == id } }

    // MARK: 记下来

    /// 画好了一个界面。模型顺手记的几笔、写的计划,也在这时写进工作区。
    public mutating func add(_ thing: Thing, _ calendar: Calendar = .current) {
        var thing = thing
        let old = self.thing(thing.id), notes = thing.blueprint.notes
        // 同一件事重画过:以前哪几天用过还算数。
        if let old { thing.uses = old.uses.filter { !calendar.isDate($0, inSameDayAs: thing.made) } + thing.uses }
        thing.taught = old?.taught
        thing.blueprint.notes = []
        if let goal = thing.blueprint.goal {
            let name = plan(goal, said: thing.said, now: thing.made, calendar) ?? goal.name
            thing.blueprint.goal?.name = name
        }
        things.removeAll { $0.id == thing.id }
        things.insert(thing, at: 0)
        things = Array(things.prefix(Self.mostThings))
        learn(notes, said: thing.said, from: thing.id, now: thing.made, calendar)
        if thing.confirmed != nil { tick(thing, now: thing.touched, calendar) }
    }

    /// 模型写的计划,记进它自己的那份文件。返回它在工作区里的名字;不该记的没有。
    @discardableResult
    public mutating func plan(_ goal: Goal, said: [String], now: Date, _ calendar: Calendar = .current) -> String? {
        var goal = goal
        goal.about = goal.about.map { Day.fixed($0, said: now, isEnglish: goal.isEnglish, calendar) }
        return workspace.plan(goal, said: said, day: Workspace.day(now, calendar))
    }

    /// 大事里的一步办好了。
    private mutating func tick(_ thing: Thing, now: Date, _ calendar: Calendar) {
        guard let step = thing.step else { return }
        workspace.tick(step.title, of: step.goal, detail: thing.result, day: Workspace.day(now, calendar))
    }

    /// 模型顺手记的几笔,写进工作区。`said`:用户说过的每一句,引的原话要在里面找得到。
    public mutating func learn(_ notes: [Note], said: [String], from id: String, now: Date, _ calendar: Calendar = .current) {
        let index = things.firstIndex { $0.id == id }
        // 说到健康、法律、安全的时候,只记亲口说的,什么也不猜。
        let isCareful = index.map { things[$0].isCareful } == true || said.contains(where: Sensitive.isCareful)
        for note in notes {
            guard let line = workspace.take(note, said: said, guesses: !isCareful, day: Workspace.day(now, calendar)), let index else { continue }
            things[index].learned(line.text)
        }
    }

    /// 用户在界面上选了什么。
    public mutating func update(_ id: String, _ state: ScreenState, now: Date, _ calendar: Calendar = .current) {
        guard let index = things.firstIndex(where: { $0.id == id }) else { return }
        var thing = things.remove(at: index)
        thing.choices = state.saved
        thing.touched = now
        // 隔天又用,就算又做了一次,话里的日子也从今天算起。
        if !thing.uses.contains(where: { calendar.isDate($0, inSameDayAs: now) }) {
            (thing.blueprint, thing.made) = (thing.blueprint.refreshed(said: thing.made, now: now, calendar), now)
            thing.uses = Array((thing.uses + [now]).suffix(20))
        }
        if state.completed == nil { thing.confirmed = nil } else if thing.confirmed == nil {
            thing.confirmed = now
            tick(thing, now: now, calendar)
        }
        things.insert(thing, at: 0)
    }

    /// 用户往回退了一步:换成那时候画的和选的。退到了还没办的时候,就是没有办过,大事里的那一步也不再打勾。看一看不算又做了一次,次序不动。
    public mutating func restore(_ id: String, _ state: ScreenState, now: Date) {
        guard let index = things.firstIndex(where: { $0.id == id }) else { return }
        var blueprint = state.blueprint
        blueprint.notes = []
        if things[index].state(now: now).blueprint != blueprint { (things[index].blueprint, things[index].made) = (blueprint, now) }
        things[index].choices = state.saved
        guard state.completed == nil, things[index].confirmed != nil else { return }
        things[index].confirmed = nil
        if let step = things[index].step { workspace.untick(step.title, of: step.goal) }
    }

    // MARK: 忘掉

    /// 忘掉几件事,连同从它们那里记下的话。别的事也教过的那几条留着。忘掉一件大事,里面的几件也一起忘掉。返回忘掉了哪些。
    @discardableResult
    public mutating func forget(things ids: Set<String>) -> Set<String> {
        let names = workspace.goals.filter { ids.contains($0.id) }.map(\.name)
        let ids = ids.union(things.filter { thing in names.contains { $0 == thing.blueprint.goal?.name } }.map(\.id))
        workspace.goals.removeAll { names.contains($0.name) }
        let lines = Set(things.filter { ids.contains($0.id) }.flatMap { $0.taught ?? [] })
        things.removeAll { ids.contains($0.id) }
        for line in lines.subtracting(things.flatMap { $0.taught ?? [] }) { workspace.remove(line) }
        return ids
    }

    /// 忘掉工作区里的一条。
    public mutating func forget(line text: String) { workspace.remove(text) }

    /// 不再提这件接下来的事。
    public mutating func forget(_ step: NextStep) {
        for index in things.indices { things[index].blueprint.next.removeAll { $0 == step } }
    }

    // MARK: 大事

    /// 一件大事现在的样子。不请模型。
    public func screen(ofGoal id: String, now: Date, _ calendar: Calendar = .current) -> Blueprint? {
        workspace.goals.first { $0.id == id }.map { $0.screen(now: now, calendar) }
    }

    /// 这一步画过的界面,最近的那个。
    public func thing(step: String, ofGoal id: String) -> Thing? { things.first { thing in thing.step.map { Goal.id($0.goal) == id && Workspace.plain($0.title) == Workspace.plain(step) } == true } }

    // MARK: 画之前先看的

    /// 整个工作区,和刚才做过的几件事。哪些用得上由模型判断。用户说过的健康、法律的事也在里面:约医生、点菜都用得上。
    /// `current`:眼前的那一件,它整个界面都会一起发,这里不用再说。
    public func briefing(current: String? = nil, _ calendar: Calendar = .current) -> Briefing {
        // 用户自己写得再多,也只带这么多。
        func lines(_ page: Workspace.Page) -> [Workspace.Line] {
            workspace.lines(page).filter { !Sensitive.isSecret($0.text) }.suffix(page.most).map { Workspace.Line(String($0.text.prefix(Workspace.Line.longest * 2))) }
        }
        var briefing = Briefing()
        briefing.soul = lines(.soul).map(\.text)
        briefing.memory = lines(.memory)
        briefing.goals = workspace.goals.prefix(Self.mostGoals).map { String($0.line.prefix(400)) }.filter { !Sensitive.isSecret($0) }
        // 最近的几件说得细,再早的一两句。
        let earlier = things.filter { $0.id != current }.prefix(Self.mostBefore)
        briefing.before = earlier.enumerated().reversed().map { index, thing in thing.story(calendar, most: index < Self.mostRecent ? 500 : 200) }
        return briefing
    }
}

extension Thing {
    fileprivate mutating func learned(_ line: String) { if taught?.contains(line) != true { taught = (taught ?? []) + [line] } }

    /// 这件事的来龙去脉,一行写完:什么时候、说了什么、界面上有什么、选了什么、办成了没有。最多 `most` 个字。
    /// 还没办成的,猜的不写成真的:没有人说过,接着办下一件时不能当真。身份、账号、地址这类的那一小段去掉。
    func story(_ calendar: Calendar, most: Int) -> String {
        let state = ScreenState(blueprint, restoring: choices), clock = calendar.dateComponents([.hour, .minute], from: made)
        let isDone = confirmed != nil, guesses = Set(blueprint.understanding.map(\.id).filter { !isDone && state.isGuess($0) })
        let title = guesses.contains { blueprint.title.contains("{understanding.\($0)}") } ? blueprint.name : blueprint.title
        let known = blueprint.understanding.filter { !guesses.contains($0.id) }
        // 改过的写明原来是什么:老是这样改,模型就看得出习惯。
        let facts = known.map { item in
            let now = state.text(ofUnderstanding: item.id), first = item.text(for: item.value)
            return [item.label, now, now == first ? nil : "(they changed it from \(first))"].compactMap(\.self).joined(separator: " ")
        }
        let said = said.filter { !Sensitive.isSecret($0) }
        let shown = ([title] + facts + blueprint.components.flatMap { $0.kind.texts(in: state, id: $0.id, isDone: isDone) }).map(state.resolve).filter { !$0.isEmpty && !Sensitive.isSecret($0) }
        var line = "\(Workspace.day(made, calendar)) \(clock.hour ?? 0):\(String(format: "%02d", clock.minute ?? 0))"
        // 话里的"后天"到底是哪天,写清楚。
        if let day = (said + known.map { state.text(ofUnderstanding: $0.id) }).lazy.compactMap({ Day.find(in: $0, said: made, calendar) }).first { line += " (for \(Workspace.day(day, calendar)))" }
        if !said.isEmpty { line += " " + said.map { "“\($0)”" }.joined(separator: ", then ") }
        line += " → " + shown.joined(separator: "; ")
        line = line.count > most ? line.prefix(most) + "…" : line + "."
        guard isDone else { return line }
        switch blueprint.primaryButton?.action.purpose {
        case .payment: return line + " Paid."
        case .booking: return line + " Booked."
        case .send: return line + " Sent."
        case .act: return line + " Done for them."
        case nil: return line + " Done."
        }
    }
}

extension Component.Kind {
    /// 界面上写着的字。用户选过的列表只写选了哪几项,没选的多半用不上;还是模型替他先选着的,不算选过。
    fileprivate func texts(in state: ScreenState, id: String, isDone: Bool) -> [String] {
        // 一项里有电话、地址,只去掉那一段。
        func line(_ parts: [String?]) -> String { parts.compactMap(\.self).filter { !Sensitive.isSecret($0) }.joined(separator: ", ") }
        switch self {
        case .card(let props): return [props.title].compactMap(\.self)
        case .heading(let props): return [props.text]
        case .text(let props): return [Prose.plain(props.text)]
        case .notice(let props): return [props.text]
        case .list(let props):
            let isPicked = isDone || state.selections[id] != ScreenState(state.blueprint).selections[id], picked = isPicked ? state.selectedItems(id) : []
            if picked.isEmpty { return props.items.map { props.selection == .none ? line([$0.title, $0.detail]) : "offered \($0.title)" } }
            return picked.map { item in
                let text = line([item.title, item.detail])
                return "picked " + (item.provider.map { text.contains($0) } ?? true ? text : line([text, item.provider]))
            }
        case .people(let props): return props.items.map { line([$0.name, $0.detail, $0.value]) }
        case .steps(let props): return props.items.map(\.title)
        case .map(let props): return ([props.find.map { "looked for \($0) nearby" }] + props.points.map(\.name)).compactMap(\.self)
        case .image(let props): return [props.alt]
        case .calendar(let props): return [props.understanding.flatMap { state.understanding[$0]?.value } ?? props.selected]
        case .toggle(let props): return state.toggles[id] ?? props.on ? [props.label] : []
        case .stepper(let props): return ["\(props.label) \(state.steppers[id] ?? props.value)"]
        case .choice(let props):
            guard let value = state.choices[id] ?? props.selected else { return [] }
            return value == Option.any ? [] : [props.options.first { $0.value == value }?.label ?? value]
        case .fold(let props): return [props.title]
        case .document(let props): return [props.title, Prose.plain(props.text)].compactMap(\.self)
        case .facts(let props): return props.items.map { line([$0.label, $0.value]) }
        case .table(let props): return props.rows.compactMap(\.first)
        case .slider(let props): return ["\(props.label) \(ScreenState.written(state.sliders[id] ?? props.value, digits: props.digits, unit: props.unit))"]
        case .timer(let props): return [props.label].compactMap(\.self)
        case .drawing(let props): return [props.alt]
        case .diagram(let props): return props.nodes.map(\.title)
        case .schedule(let props): return props.items.map { line([$0.day, $0.time, $0.title]) }
        case .month(let props): return props.marks.map { line([$0.day, $0.label]) }
        case .messages(let props): return props.items.map { "\($0.from): \($0.text)" }
        case .colors(let props): return props.items.map(\.name)
        case .row, .column, .grid, .button, .chart, .priceSummary, .rating, .divider, .plot, .gauge: return []
        }
    }
}

extension Memory: Codable {
    private enum CodingKeys: String, CodingKey { case version, things }
    private static let version = 1

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        guard try box.decode(Int.self, forKey: .version) == Self.version else { throw DecodingError.dataCorruptedError(forKey: .version, in: box, debugDescription: "version") }
        // 有一件读不出来(比如界面的格式改过了),别的照样留着。
        things = try box.decode(Lossy<Thing>.self, forKey: .things).items.filter { (try? $0.blueprint.validate()) != nil }
    }

    /// 只写做过的事。工作区是单独的几个文件。
    public func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(Self.version, forKey: .version)
        try box.encode(things, forKey: .things)
    }
}

/// 要小心的内容,分两类:`isCareful` 的(健康、法律)用户说了才记,从来不猜,也不上主屏幕;`isSecret` 的不记也不发。宁可多拦,不可漏。
enum Sensitive {
    static func health(_ text: String) -> Bool {
        text.contains(/病|药|症|炎|癌|过敏|感冒|发烧|咳嗽|怀孕|孕妇|孕期|抑郁|焦虑|失眠|血压|血糖|糖尿|手术|医院|医生|牙医|中医|就医|疫苗|体检|嗓子疼|头疼|头痛|胃疼|肚子疼|牙疼|疼痛/)
            || text.contains(/(?i)\b(sick|ill|illness|disease|medicine|medication|medical|pill|drug|allerg\w*|asthma|diabet\w*|cancer|pregnan\w*|depress\w*|anxiety|insomnia|surgery|hospital|doctor|dentist|therap\w*|prescription|vaccin\w*|symptom\w*|clinic|fever|cough|flu|pain|headache|sore|injur\w*)\b/)
    }

    /// 问病、问官司。
    static func isCareful(_ text: String) -> Bool { careful(text) { health(text) || legal(text) } }
    private static let careful = Answers<String, Bool>()

    /// 网球场(court)、叫 Sue 的朋友不算。
    static func legal(_ text: String) -> Bool {
        text.contains(/律师|起诉|诉讼|官司|离婚|仲裁|法院|报警|拘留/) || text.contains(/(?i)\b(lawyer|attorney|lawsuit|sued|suing|courthouse|(in|to|appear in|small claims) court|court (case|date|hearing|order|summons)|divorc\w*|arrest\w*|police|visa status)\b/)
            || text.contains(/\b(I|to|can|could|should|will|would|may|might)\s+sue\b/)
    }

    /// 提醒里叫人去问专业的人。
    static func expert(_ text: String) -> Bool {
        isCareful(text) || text.contains(/药师|急救|专业人士|咨询专业/) || text.contains(/(?i)\b(professional|emergency|pharmacist|ambulance)\b/)
    }

    /// 证件和账号、详细地址、宗教和政治。
    static func isSecret(_ text: String) -> Bool {
        text.contains("@")
            // 一长串的是号码;15000 的预算、300-500 元不是。
            || text.contains(/\d{7,}|\d{3,4}[ -]\d{3,4}[ -]\d{4}|\d{3}-\d{2}-\d{4}/)
            || text.contains(/身份证|护照|银行卡|卡号|账号|帐号|密码|手机号|电话号/) || text.contains(/(?i)\b(passport|password|ssn|account number|card number|phone number|license)\b/)
            || text.contains(/\d+\s*(号楼|单元|室|弄|栋|号院)|[路街巷道]\s*\d+\s*号/) || text.contains(/(?i)\b\d+\s+\w+\s+(street|st|road|rd|avenue|ave|lane|drive)\b|\b(apt|apartment)\s*\d+/)
            || text.contains(/信佛|信教|佛教|道教|基督|天主|伊斯兰|穆斯林|清真|教会|礼拜堂|党员|入党|政治|选举|投票|政党/)
            || text.contains(/(?i)\b(christian|catholic|muslim|islam\w*|jewish|judaism|hindu\w*|buddhis\w*|halal|kosher|church|mosque|temple member|religio\w*|politic\w*|democrat\w*|republican\w*|election|vote[sd]?|voting)\b/)
    }
}
