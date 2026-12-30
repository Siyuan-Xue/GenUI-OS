import GenUICore

/// 看过什么、改过什么,一步叠着一步。说"回到刚才",就拿掉最上面的一步:先退掉刚才改的,再往回是更早的事,上次打开应用时做的也在。
/// 只能往回,没有往前,也没有一页历史可以看。
struct Timeline: Equatable {
    struct Step: Equatable {
        /// 哪个界面。没有时,是什么也没要的时候。
        var screen: String?
        /// 那时候的样子。还不知道时(正在画,或者是以前做的、这次还没打开),它现在什么样就是什么样。
        var look: ScreenState?
        /// 这一步动的是哪一条(`Glance` 的编号)。
        var item: String?
        /// 动的是哪一个加减、开关、筛选。一直在按同一个,只算一步。
        var knob: String?

        /// 看着是不是一样。
        func looksLike(_ other: Step) -> Bool { screen == other.screen && look == other.look }
    }

    /// 最后一步是眼前的。总有一步。
    private(set) var steps: [Step]
    static let most = 300

    /// `things`:以前做过的事,旧的在前,一件一步。最后是现在:什么也没要。
    init(_ things: [String] = []) { steps = things.map { Step(screen: $0) } + [Step()] }

    var now: Step { steps[steps.count - 1] }
    /// 退一步是哪一步。
    var previous: Step? { steps.dropLast().last }

    /// 退一步。退掉的就没有了。
    mutating func back() { if steps.count > 1 { steps.removeLast() } }

    /// 往上叠一步。
    mutating func add(_ step: Step) {
        if step.screen == now.screen {
            // 已经在这里了。
            if step.look == nil || step.look == now.look { return }
            if now.look == nil { return keep(step.look) }
            if let knob = step.knob, knob == now.knob, steps.count > 1 {
                steps.removeLast()
                // 按来按去又回到原来的样子,就当没有按过。
                if now.looksLike(step) { return }
            }
        }
        steps.append(step)
        steps.removeFirst(max(0, steps.count - Self.most))
    }

    /// 眼前这一步是这个样子。
    mutating func keep(_ look: ScreenState?) { steps[steps.count - 1].look = look }

    /// 画好了,或者照刚说的改好了:这个界面的最后一步,现在是这个样子。人可能正在看别的。
    mutating func fill(_ screen: String, _ look: ScreenState?) {
        if let place = steps.lastIndex(where: { $0.screen == screen }) { steps[place].look = look }
    }

    /// 办好了:付过、约好、发出去以后,这个界面只剩办好的样子,退不回没办的时候。
    mutating func settle(_ screen: String, as look: ScreenState?) {
        drop([screen])
        add(Step(screen: screen, look: look))
    }

    /// 这几个界面不要了:忘掉了,没画成,或者停下了。
    mutating func drop(_ screens: Set<String>) {
        var kept: [Step] = []
        for step in steps where step.screen.map({ !screens.contains($0) }) ?? true {
            // 中间的去掉以后,挨着的两步可能看着一样,只留一步:退一步总要有变化。
            if kept.last?.looksLike(step) != true { kept.append(step) }
        }
        steps = kept.isEmpty ? [Step()] : kept
    }
}
