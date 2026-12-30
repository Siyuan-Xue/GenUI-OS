import Foundation

/// 主屏幕上摆什么:做过的每一件事各是一张卡片,最要紧的在最上面;下面最多三个小按钮,是接下来可能要的。全部按固定的规则从记忆里挑,不请模型,也不联网。还没有几样可摆时,写几句可以说的话。
/// 五种设备上是同一份。旁边的人也看得到,所以健康和法律的事一个字也不提。
public struct Home: Equatable, Sendable {
    public struct Entry: Equatable, Sendable, Identifiable {
        /// 为什么摆出来。
        public enum Reason: Equatable, Sendable {
            case working, ahead, unfinished, usual, done, recent, next
            /// 一件还没办完的大事,办好了几成。
            case goal(Double)
        }
        public enum Action: Equatable, Sendable {
            /// 打开存着的界面,不重新画。
            case open(String)
            /// 说这一句:点了马上就办。
            case ask(NextStep)
        }

        public var id: String
        public var reason: Reason
        public var title: String
        public var detail: String?
        public var action: Action
        /// 忘掉它的时候,一起忘掉的事。
        public var things: Set<String> = []

        public init(id: String, reason: Reason, title: String, detail: String? = nil, action: Action, things: Set<String> = []) {
            (self.id, self.reason, self.title, self.detail, self.action, self.things) = (id, reason, title, detail, action, things)
        }
    }

    /// 做过的事,从最要紧的排起。
    public private(set) var cards: [Entry] = []
    /// 刚开始用时,可以说的几句话。真的事多起来就不见了。
    public private(set) var ideas: [Entry] = []
    /// 接下来可能要的。
    public private(set) var pills: [Entry] = []
    /// 问候和提示用哪种语言:跟着最近做的一件事。什么也没做过时跟着这台 Mac。
    public private(set) var isEnglish: Bool
    /// 从上到下排成一列,手表用。
    public var entries: [Entry] { cards + ideas + pills }
    /// 最上面的一张。
    public var lead: Entry? { cards.first }
    /// 眼镜上只摆这几样,不挡着眼前:最要紧的三张卡片,没有就是一句可以说的话。
    public var worn: [Entry] { cards.isEmpty ? Array(ideas.prefix(1)) : Array(cards.prefix(Self.most)) }
    public static let most = 3

    /// 做到一半的事放几天。
    private static let unfinishedDays = 3.0, nextDays = 7.0, habitDays = 30.0

    public init(_ memory: Memory = Memory(), now: Date, isEnglish: Bool = false, _ calendar: Calendar = .current) {
        let things = memory.things, open = things.filter { !$0.isCareful }
        self.isEnglish = things.first?.isEnglish ?? memory.workspace.goals.first?.isEnglish ?? isEnglish

        // 还没办完的大事。里面还没办的几件由它一起说,不再各摆各的;办好的照样摆出来。
        let goals = memory.workspace.goals.filter { $0.isOpen(now, calendar) && !$0.isCareful }
        func isPlanned(_ thing: Thing) -> Bool { goals.contains { $0.name == thing.blueprint.goal?.name } }

        // 接下来的事:来自最近几天的事,过去了的不提,已经办过的不提。
        var nexts: [Entry] = []
        for thing in open where !isPlanned(thing) && now.timeIntervalSince(thing.touched) < Self.nextDays * 86400 && !thing.hasPassed(now, calendar) {
            for step in thing.blueprint.next where !nexts.contains(where: { $0.title == step.label }) && !things.contains(where: { $0.words == step.ask }) && ![step.label, step.ask].contains(where: Sensitive.isCareful) {
                let ask = Day.refresh(step.ask, said: thing.made, now: now, isEnglish: thing.isEnglish, calendar)
                nexts.append(Entry(id: "next/\(step.label)", reason: .next, title: step.label, detail: ask, action: .ask(NextStep(label: step.label, ask: ask))))
            }
        }

        pills = Array(nexts.prefix(Self.most))

        // 订好了还没到的,最早的在前;还没办完的大事;做到一半的;平时这个时候做的;然后是别的,新的在前。
        let shown = things.filter { !$0.isPrivate && ($0.confirmed != nil || !isPlanned($0)) }, usual = Self.usual(open, now, calendar)?.id
        func reason(_ thing: Thing) -> Entry.Reason {
            // 要小心的事不往前排。
            if thing.isCareful { return thing.confirmed == nil ? .recent : .done }
            if thing.isAhead(now, calendar) { return .ahead }
            if thing.isUnfinished(now, calendar), now.timeIntervalSince(thing.touched) < Self.unfinishedDays * 86400 { return .unfinished }
            return thing.id == usual ? .usual : thing.confirmed == nil ? .recent : .done
        }
        let all = shown.map { (thing: $0, reason: reason($0)) }
        func cards(_ reasons: Entry.Reason...) -> [Entry] { all.filter { reasons.contains($0.reason) }.map { Self.card($0.thing, $0.reason, now, calendar) } }
        let ahead = all.filter { $0.reason == .ahead }.map(\.thing).sorted { ($0.end(calendar) ?? now) < ($1.end(calendar) ?? now) }.map { Self.card($0, .ahead, now, calendar) }
        for card in ahead + goals.map({ Self.card($0, now, calendar) }) + cards(.unfinished) + cards(.usual) + cards(.done, .recent) {
            // 看上去一模一样的只摆一张,忘掉时一起忘掉。
            if let index = self.cards.firstIndex(where: { ($0.title, $0.detail) == (card.title, card.detail) }) { self.cards[index].things.formUnion(card.things) } else { self.cards.append(card) }
        }
    }

    /// 正在画的那一件排在最前面。
    public mutating func work(on id: String, title: String) {
        cards.removeAll { $0.id == "thing/\(id)" }
        cards.insert(Entry(id: "thing/\(id)", reason: .working, title: title, action: .open(id)), at: 0)
    }

    /// 空着的地方写上几句可以说的话。说过的不再写。一屏一共不超过三样,少的时候才有。
    public mutating func offer(_ asks: [String], after memory: Memory) {
        let said = Set(memory.things.map(\.words)), room = Self.most - pills.count - cards.count
        ideas = asks.filter { !said.contains($0) }.prefix(max(0, room)).map { Entry(id: "idea/\($0)", reason: .next, title: $0, action: .ask(NextStep(label: $0, ask: $0))) }
    }

    private static func group(_ thing: Thing, _ things: [Thing]) -> Set<String> { Set(things.filter { $0.name == thing.name }.map(\.id)) }

    private static func uses(_ group: Set<String>, _ things: [Thing], since: Date) -> [Date] { things.filter { group.contains($0.id) }.flatMap(\.uses).filter { $0 >= since } }

    /// 平时这个时候做的事:最近一个月里,至少有三天在这个钟点前后一个半小时做过;或者至少有两个星期的这一天、差不多的时间做过。今天做过了就不提。
    private static func usual(_ things: [Thing], _ now: Date, _ calendar: Calendar) -> Thing? {
        func minute(_ date: Date) -> Int { calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date) }
        func isNear(_ date: Date, _ range: Int) -> Bool { let gap = abs(minute(date) - minute(now)); return min(gap, 24 * 60 - gap) <= range }
        var best: (thing: Thing, group: Set<String>, count: Int)?
        for thing in things {
            let group = group(thing, things)
            guard best?.group != group else { continue }
            let dates = uses(group, things, since: now.addingTimeInterval(-habitDays * 86400))
            guard !dates.contains(where: { calendar.isDate($0, inSameDayAs: now) }) else { continue }
            let hourly = Set(dates.filter { isNear($0, 90) }.map(calendar.startOfDay)).count
            let weekly = Set(dates.filter { calendar.component(.weekday, from: $0) == calendar.component(.weekday, from: now) && isNear($0, 180) }.map(calendar.startOfDay)).count
            guard hourly >= 3 || weekly >= 2 else { continue }
            if hourly + weekly > best?.count ?? 0 { best = (thing, group, hourly + weekly) }
        }
        return best?.thing
    }

    /// 一件大事:哪天,还差什么。
    private static func card(_ goal: Goal, _ now: Date, _ calendar: Calendar) -> Entry {
        let words = Words(isEnglish: goal.isEnglish)
        var facts: [String] = []
        if let day = goal.about(now: now, calendar).flatMap({ Day.find(in: $0, said: now, calendar) }) { facts.append(words.name(day, now, calendar)) }
        let left = goal.left.map(\.title).filter { !Sensitive.isCareful($0) }
        if !left.isEmpty { facts.append(words.left(left)) }
        return Entry(id: goal.id, reason: .goal(1 - Double(goal.left.count) / Double(goal.steps.count)), title: goal.name, detail: Self.shown(facts), action: .open(goal.id), things: [goal.id])
    }

    private static func card(_ thing: Thing, _ reason: Entry.Reason, _ now: Date, _ calendar: Calendar) -> Entry {
        let state = thing.state(now: now, calendar), written = state.blueprint.title
        // 标题写的是当时在哪里,那没有存:写这个界面的短名字。
        let title = written.contains("{\(Nearby.target).") ? state.blueprint.name : state.resolve(written), picked = thing.picked(state), words = Words(isEnglish: thing.isEnglish)
        var facts: [String] = []
        // 标题里没说哪天的,写在前面。
        if reason == .ahead, let day = thing.day(calendar), Day.find(in: title, said: now, calendar) == nil { facts.append(words.name(day, now, calendar)) }
        if reason == .usual {
            facts.append(words.usual)
        } else if thing.isUnfinished(now, calendar) || thing.confirmed != nil {
            // 日子过了也没办的,不提选过什么,免得看上去像办过。
            if picked.count == 1 { facts += [picked[0].title, picked[0].detail].compactMap(\.self) } else { facts += picked.prefix(3).map(\.title) }
            if thing.confirmed == nil, let purpose = thing.blueprint.primaryButton?.action.purpose { facts.append(words.notYet(purpose)) }
        }
        return Entry(id: "thing/\(thing.id)", reason: reason, title: title, detail: Self.shown(facts), action: .open(thing.id), things: [thing.id])
    }

    /// 卡片上的小字。选中的东西里也可能写着药名。
    private static func shown(_ facts: [String]) -> String? {
        let facts = facts.filter { !Sensitive.isCareful($0) }
        return facts.isEmpty ? nil : facts.joined(separator: " · ")
    }

    /// 卡片上由应用写的几个词,跟着那件事用的语言走。
    private struct Words {
        var isEnglish: Bool

        var usual: String { isEnglish ? "Around this time" : "平时这个时候" }

        func name(_ day: Date, _ now: Date, _ calendar: Calendar) -> String {
            let name = Day.name(day, now: now, isEnglish: isEnglish, calendar)
            return name.prefix(1).uppercased() + name.dropFirst()
        }

        /// 还差哪几样。最多写三样。
        func left(_ names: [String]) -> String {
            let some = names.prefix(3), more = names.count - some.count
            if isEnglish { return "To do: " + some.joined(separator: ", ") + (more > 0 ? " and \(more) more" : "") }
            return "还差" + some.joined(separator: "、") + (more > 0 ? "等 \(names.count) 件" : "")
        }

        func notYet(_ purpose: Purpose) -> String {
            switch purpose {
            case .payment: isEnglish ? "Not paid yet" : "还没付款"
            case .booking: isEnglish ? "Not booked yet" : "还没约"
            case .send: isEnglish ? "Not sent yet" : "还没发"
            case .act: isEnglish ? "Not done yet" : "还没办"
            }
        }
    }
}
