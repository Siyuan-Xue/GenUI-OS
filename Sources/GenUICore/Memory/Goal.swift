import Foundation

/// 一件大事:一个界面办不完的,如一次出差。想要什么、办好了什么、还差什么,写在工作区里它自己的一份文件。
/// 模型写计划(图纸里的 `goal`),付了款、约好了由应用打勾。它的界面也由应用照着文件画,所以永远是现在的样子。
public struct Goal: Codable, Equatable, Sendable, Identifiable {
    public typealias Step = StepsProps.Step
    static let mostSteps = 8

    public var name: String
    /// 想要什么,一句话。
    public var about: String?
    /// 图纸里的 `current` 是这个界面办的那一步。存着的只分办好了和没办好。
    public var steps: [Step]
    /// 最近一次动它是哪天,如 2026-12-28。
    var day: String?
    /// 用户在文件里自己写的别的话,原样留着。
    var rest: [String] = []

    private enum CodingKeys: String, CodingKey { case name, about, steps }

    init(name: String, about: String? = nil, steps: [Step], day: String? = nil) { (self.name, self.about, self.steps, self.day) = (name, about, steps, day) }

    /// 写坏的步骤跳过。
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        (name, about) = (try box.decode(String.self, forKey: .name), try? box.decode(String.self, forKey: .about))
        steps = (try? box.decode(Lossy<Step>.self, forKey: .steps))?.items ?? []
    }

    // MARK: 界面

    /// 它的界面和做过的事用同一种编号,前面多这几个字。
    private static let prefix = "goal/"
    static func id(_ name: String) -> String { prefix + name }
    public var id: String { Self.id(name) }
    public static func isGoal(_ id: String) -> Bool { id.hasPrefix(prefix) }

    public var left: [Step] { steps.filter { $0.state != .done } }
    /// 这个界面办的是哪一步。
    var current: Step? { steps.first { $0.state == .current } }

    /// 还没办完,也没有过去。放了一个月没动的不再提。
    func isOpen(_ now: Date, _ calendar: Calendar) -> Bool {
        let made = made(now, calendar)
        guard !left.isEmpty, now.timeIntervalSince(made) < 30 * 86400 else { return false }
        return about.flatMap { Day.find(in: $0, said: made, calendar) }.map { calendar.startOfDay(for: now) <= $0 } ?? true
    }

    /// 牵涉健康、法律的:主屏幕上不提。
    var isCareful: Bool { [name, about ?? ""].contains(where: Sensitive.isCareful) }

    /// 用户自己写的文件没有日子,就算今天。
    private func made(_ now: Date, _ calendar: Calendar) -> Date { day.flatMap { Day.find(in: $0, said: now, calendar) } ?? now }

    func about(now: Date, _ calendar: Calendar) -> String? {
        about.map { Day.refresh($0, said: made(now, calendar), now: now, isEnglish: isEnglish, calendar) }
    }

    var isEnglish: Bool { !name.unicodeScalars.contains { $0.properties.isIdeographic } }

    /// 应用照着文件画的那张图纸的编号。手表和眼镜照它排先后。
    static let screenID = "/goal"

    /// 想要什么,下面是一步一步:下一步在最前面,办好的在最后。五种设备上都一样。
    func screen(now: Date, _ calendar: Calendar) -> Blueprint {
        var components: [Component] = []
        if let about = about(now: now, calendar) { components.append(Component(id: "about", region: .main, kind: .text(TextProps(style: .lead, text: about)))) }
        let next = left.first?.title
        let items = (left + steps.filter { $0.state == .done }).map { step in Step(title: step.title, detail: step.detail, state: step.state == .done ? .done : step.title == next ? .current : .todo) }
        components.append(Component(id: "steps", region: .main, kind: .steps(StepsProps(items: items))))
        return Blueprint(version: Blueprint.supportedVersion, id: Self.screenID, name: name, locale: isEnglish ? "en" : "zh-Hans", title: name, understanding: [], components: components)
    }

    // MARK: 文件

    /// 文件名里不能有的字换掉。
    public var file: String { name.map { "/:\\".contains($0) ? "-" : String($0) }.joined() + ".md" }

    public var text: String {
        var rows = ["# \(name)", ""]
        if let about { rows += ["> \(about)", ""] }
        for step in steps {
            let result = step.detail.map { (isEnglish ? ": " : "：") + $0 } ?? ""
            rows.append("- [\(step.state == .done ? "x" : " ")] \(step.title)\(result)")
        }
        if !rest.isEmpty { rows += [""] + rest }
        if let day { rows += ["", "更新于 \(day)"] }
        return rows.joined(separator: "\n") + "\n"
    }

    /// 用户可以随便改:标题是名字,`>` 是想要什么,方框是一步一步,别的话留着。
    public init(parsing text: String, file: String) {
        (name, about, steps) = (file.hasSuffix(".md") ? String(file.dropLast(3)) : file, nil, [])
        var isNamed = false
        for raw in text.split(whereSeparator: \.isNewline) {
            let row = raw.trimmingCharacters(in: .whitespaces)
            if row.isEmpty { continue }
            if !isNamed, let match = row.wholeMatch(of: /#\s+(.+)/) { (name, isNamed) = (String(match.1), true) }
            else if about == nil, let match = row.wholeMatch(of: />\s*(.+)/) { about = String(match.1) }
            else if let match = row.wholeMatch(of: /更新于 (\d{4}-\d{2}-\d{2})/) { day = String(match.1) }
            else if let match = row.wholeMatch(of: /[-*]\s+\[([ xX])\]\s*(.+?)(?:(?:：|:\s)\s*(.+))?/) {
                steps.append(Step(title: String(match.2), detail: match.3.map(String.init), state: match.1 == " " ? .todo : .done))
            } else { rest.append(String(raw)) }
        }
    }

    /// 告诉模型的一行:想要什么,办好了什么,还差什么。
    var line: String {
        func list(_ steps: [Step]) -> String { steps.map { step in step.title + (step.detail.map { " (\($0))" } ?? "") }.joined(separator: ", ") }
        let done = steps.filter { $0.state == .done }
        let parts = [about, done.isEmpty ? nil : "Done: \(list(done))", left.isEmpty ? nil : "Left: \(list(left))"].compactMap(\.self)
        return "\(name): \(parts.joined(separator: ". "))." + (day.map { " (\($0))" } ?? "")
    }
}

extension Blueprint {
    /// 只写了计划、又没有记下来的(比如记忆关着):照着计划画一个。
    public func drawn(now: Date, _ calendar: Calendar = .current) -> Blueprint { isGoalItself ? goal?.screen(now: now, calendar) ?? self : self }
}

extension Workspace {
    /// 从文件里读出来的。最近动过的在前;同一天的,先后照旧。
    public mutating func load(_ files: [Goal]) {
        let old = goals.map(\.name)
        func key(_ goal: Goal) -> (String, Int, String) { (goal.day ?? "9999", -(old.firstIndex(of: goal.name) ?? old.count), goal.name) }
        goals = files.sorted { key($0) > key($1) }
    }

    /// 记下模型写的计划:每次都是整份。办好了的不会变回没办好,也不会不见。返回它在工作区里的名字;不该记的不记。
    /// `said`:用户说过的每一句。没有提过健康和法律的,计划里也不替他想到。
    @discardableResult
    public mutating func plan(_ goal: Goal, said: [String] = [], day: String) -> String? {
        let old = goals.first { Self.plain($0.name) == Self.plain(Self.clean(goal.name)) }, known = old.map { [$0.name, $0.about ?? ""] + $0.steps.map(\.title) } ?? []
        let isRaised = (said + known).contains(where: Sensitive.isCareful)
        func keep(_ text: String?) -> String? {
            text.map(Self.clean).flatMap { $0.isEmpty || $0.count > Line.longest || Sensitive.isSecret($0) || (!isRaised && Sensitive.isCareful($0)) ? nil : $0 }
        }
        guard let name = keep(goal.name) else { return nil }
        var plan = old ?? Goal(name: name, steps: [])
        (plan.about, plan.day) = (keep(goal.about) ?? old?.about, day)
        plan.steps.removeAll { $0.state != .done }
        for step in goal.steps {
            // 冒号后面是这一步的结果,名字里不留。
            guard let title = keep(step.title.replacing(/\s*(?:：|:\s)\s*/, with: " ")), !plan.steps.contains(where: { Self.plain($0.title) == Self.plain(title) }) else { continue }
            plan.steps.append(Goal.Step(title: title, detail: keep(step.detail), state: step.state == .done ? .done : .todo))
        }
        guard !plan.steps.isEmpty else { return nil }
        let left = plan.left.prefix(Goal.mostSteps)
        plan.steps = Array(plan.steps.filter { $0.state == .done }.suffix(Goal.mostSteps - left.count) + left)
        bring(plan)
        return plan.name
    }

    /// 办好了一步,连同定下来的是什么。
    mutating func tick(_ step: String, of name: String, detail: String?, day: String) {
        guard var goal = goals.first(where: { $0.name == name }) else { return }
        let done = Goal.Step(title: goal.steps.first { Self.plain($0.title) == Self.plain(step) }?.title ?? step, detail: detail, state: .done)
        goal.steps.removeAll { $0.title == done.title }
        goal.steps = goal.steps.filter { $0.state == .done } + [done] + goal.left
        goal.day = day
        bring(goal)
    }

    /// 办好的一步又退了回去:还是下一步要办的。
    mutating func untick(_ step: String, of name: String) {
        guard var goal = goals.first(where: { $0.name == name }), let index = goal.steps.firstIndex(where: { $0.state == .done && Self.plain($0.title) == Self.plain(step) }) else { return }
        let title = goal.steps.remove(at: index).title
        goal.steps = goal.steps.filter { $0.state == .done } + [Goal.Step(title: title, state: .todo)] + goal.left
        bring(goal)
    }

    /// 刚动过的在最前面。
    private mutating func bring(_ goal: Goal) { goals = [goal] + goals.filter { $0.name != goal.name } }
}
