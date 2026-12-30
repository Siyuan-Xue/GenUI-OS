import Foundation

/// 替用户在眼前的界面上点一下:选一项、换一个说法、开关、数量、排序、按主要按钮,或者改掉一条猜错的。
/// 用户说"便宜的那个""周日吧",不用重画,点一下就是。
public struct Touch: Codable, Equatable, Sendable {
    /// 组件或者理解条目的编号。
    public var id: String
    /// 点成什么:列表里的哪一项、哪个选项、on 或 off、数字、日期,或者改成的内容。按钮没有。
    public var to: String?
    /// 不要这一项了,或者不排序了。
    public var off: Bool?
    /// 用户说这件事的原话,只有改一条理解时才用得上。应用核对过,没有就是猜的。
    public var words: String?

    /// 说的是整个界面:退一步、收起来、忘掉。话和 `Order` 里的对不上时,由模型听出来。
    public static let screen = "/screen"
    public var order: Order? { id == Self.screen ? to.flatMap(Order.init(rawValue:)) : nil }

    public init(_ id: String, to: String? = nil, off: Bool? = nil, words: String? = nil) { (self.id, self.to, self.off, self.words) = (id, to, off, words) }
}

extension ScreenState {
    /// 一句话里的几下一起点,有一下点不了就都不点。返回按了主要按钮没有:确认界面由应用打开,付不付由用户点。
    public mutating func apply(_ touches: [Touch]) throws -> Bool {
        var next = self, isPressed = false
        for touch in touches { isPressed = try next.apply(touch) || isPressed }
        self = next
        return isPressed
    }

    /// 动的是哪一条(`Glance` 的编号):手表和眼镜上停到那里去看。
    public func spot(_ touches: [Touch]) -> String? {
        for touch in touches {
            switch blueprint.component(touch.id)?.kind {
            case .list: if let to = touch.to { return "\(touch.id)/\(to)" }
            case .toggle, .stepper, .slider, .timer: return touch.id
            default: continue
            }
        }
        return nil
    }

    private mutating func apply(_ touch: Touch) throws -> Bool {
        let path = "touches › \(touch.id)"
        func fail(_ reason: String) -> BlueprintError { .badValue(path: path, reason: reason) }
        func value() throws -> String {
            guard let to = touch.to?.trimmingCharacters(in: .whitespacesAndNewlines), !Blueprint.isHollow(to) else { throw BlueprintError.missingField(path: path, field: "to") }
            return to
        }
        if touch.id == Touch.screen {
            guard touch.order != nil else { throw fail("应该是 back、away 或 forget") }
            return false
        }
        if let item = blueprint.understanding.first(where: { $0.id == touch.id }) {
            let to = try value()
            if let options = item.options {
                guard let option = options.first(where: { $0.value == to }) ?? options.first(where: { $0.label == to }) else { throw fail("没有“\(to)”这个选项,换成别的要重画(kind change)") }
                if option.value != understanding[item.id]?.value { editUnderstanding(item.id, to: option.value) } else if touch.words != nil { agree(item.id) }
            } else {
                fill(item.id, with: to, isGuess: touch.words == nil)
            }
            return false
        }
        switch blueprint.component(touch.id)?.kind {
        case .list(let props):
            let to = try value()
            guard props.selection != .none else { throw fail("这个列表不能选") }
            guard props.items.contains(where: { $0.id == to }) else { throw BlueprintError.missingReference(path: path, target: to) }
            set(to, in: touch.id, isOn: touch.off != true)
        case .choice(let props):
            let to = try value()
            guard let option = props.options.first(where: { $0.value == to }) ?? props.options.first(where: { $0.label == to }) else { throw BlueprintError.missingReference(path: path, target: to) }
            choose(option.value, in: touch.id)
        case .calendar(let props):
            let to = try value()
            guard let item = props.understanding, props.days.contains(to) else { throw BlueprintError.missingReference(path: path, target: to) }
            editUnderstanding(item, to: to)
        case .toggle:
            toggles[touch.id] = touch.off != true && !["off", "false", "no"].contains(touch.to?.lowercased() ?? "on")
        case .stepper(let props):
            guard let number = Int(try value()) else { throw fail("应该是整数") }
            steppers[touch.id] = Swift.min(Swift.max(number, props.min), props.max)
        case .slider(let props):
            guard let number = Double(try value()) else { throw fail("应该是数字") }
            sliders[touch.id] = props.snapped(number)
        case .fold:
            if touch.off == true || ["off", "false", "no"].contains(touch.to?.lowercased() ?? "on") { folds.remove(touch.id) } else { folds.insert(touch.id) }
        case .timer:
            switch touch.off == true ? "pause" : touch.to?.lowercased() ?? "start" {
            case "start", "on": start(touch.id, isOn: true)
            case "pause", "stop", "off": start(touch.id, isOn: false)
            case "reset": timers[touch.id] = Clockwork()
            default: throw fail("应该是 start、pause 或 reset")
            }
        case .button(let props):
            guard props.action.type != .ask else { throw fail("它要画另一个界面,照它说的重画(kind new 或 change)") }
            guard props.action.type == .sortByPrice else { return true }
            sortByPrice(props.action.target, isOn: touch.off != true)
        default: throw BlueprintError.missingReference(path: "touches", target: touch.id)
        }
        return false
    }
}

extension ScreenState {
    /// 开始、停住。走完了再开始,就从头来。
    public mutating func start(_ timerID: String, isOn: Bool, now: Date = .now) {
        guard case .timer(let props)? = blueprint.component(timerID)?.kind, let clock = timers[timerID] else { return }
        let elapsed = clock.elapsed(now), isDone = !props.phases.isEmpty && elapsed >= props.total
        guard isOn else { timers[timerID] = Clockwork(before: isDone ? props.total : elapsed); return }
        if clock.started == nil || isDone { timers[timerID] = Clockwork(started: now, before: isDone ? 0 : elapsed) }
    }

    /// 有一个正在走。
    public func isTicking(_ now: Date = .now) -> Bool {
        blueprint.components.contains { component in
            guard case .timer(let props) = component.kind, let clock = timers[component.id], clock.started != nil else { return false }
            return props.phases.isEmpty || clock.elapsed(now) < props.total
        }
    }

    /// 正在走的里面最先该响的:什么时候,是不是走完了。
    public func nextBell(after now: Date) -> (date: Date, isLast: Bool)? {
        blueprint.components.compactMap { component -> (date: Date, isLast: Bool)? in
            guard case .timer(let props) = component.kind, let clock = timers[component.id], clock.started != nil else { return nil }
            let elapsed = clock.elapsed(now)
            return props.bell(after: elapsed).map { (now.addingTimeInterval($0 - elapsed), $0 >= props.total - 0.001) }
        }.min { $0.date < $1.date }
    }

    /// 走完了的停下来。
    public mutating func restTimers(_ now: Date = .now) {
        for component in blueprint.components {
            guard case .timer(let props) = component.kind, !props.phases.isEmpty, let clock = timers[component.id], clock.started != nil, clock.elapsed(now) >= props.total else { continue }
            timers[component.id] = Clockwork(before: props.total)
        }
    }

    /// 眼前的样子写成一份图纸:选了什么、改了什么都在里面。跟着用户的话一起发给模型,它才知道"这个""便宜的那个"是哪个。
    public var snapshot: Blueprint {
        var copy = blueprint
        (copy.notes, copy.next) = ([], [])
        for index in copy.understanding.indices {
            let id = copy.understanding[index].id
            copy.understanding[index].value = understanding[id]?.value ?? ""
            copy.understanding[index].uncertain = isGuess(id) ? true : nil
            copy.understanding[index].changed = nil
        }
        for index in copy.components.indices {
            let id = copy.components[index].id
            switch copy.components[index].kind {
            case .list(var props):
                let picked = selections[id] ?? []
                props.selected = picked.isEmpty ? nil : props.items.map(\.id).filter(picked.contains)
                copy.components[index].kind = .list(props)
            case .choice(var props):
                props.selected = choices[id] ?? props.selected
                copy.components[index].kind = .choice(props)
            case .toggle(var props):
                props.on = toggles[id] ?? props.on
                copy.components[index].kind = .toggle(props)
            case .stepper(var props):
                props.value = steppers[id] ?? props.value
                copy.components[index].kind = .stepper(props)
            case .slider(var props):
                props.value = sliders[id] ?? props.value
                copy.components[index].kind = .slider(props)
            case .fold(var props):
                props.open = folds.contains(id) ? true : nil
                copy.components[index].kind = .fold(props)
            case .calendar(var props):
                if let item = props.understanding, let day = understanding[item]?.value, props.days.contains(day) { props.selected = day }
                copy.components[index].kind = .calendar(props)
            default: break
            }
        }
        return copy
    }

    /// 屏幕上看到的先后和图纸里的不一样的几个列表:排过序,或者筛掉了几项。"第二个"要照着看到的数。
    public var reordered: [(list: String, items: [String])] {
        blueprint.components.compactMap { component in
            guard case .list(let props) = component.kind else { return nil }
            let shown = visibleItems(component.id).map(\.id)
            return shown == props.items.map(\.id) ? nil : (component.id, shown)
        }
    }
}
