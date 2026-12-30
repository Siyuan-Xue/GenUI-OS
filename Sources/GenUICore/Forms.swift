import Foundation

// 组件库的后半部分:什么样的回答都有合适的样子。长文、表格、图、可以拖着看的数、计时、画出来的图形和关系、日程、对话、颜色。
// 前半部分(列表、步骤、价格这些)在 Blueprint.swift。

/// 可以带走的一整篇:一封信、一段代码。旁边有拷贝的按钮。
public struct DocumentProps: Codable, Equatable, Sendable {
    public enum Style: String, Codable, CaseIterable, Sendable { case prose, code }
    public var style: Style?
    public var title: String?
    public var text: String
}

/// 几样东西一项一项对着比。第一列是名字。
public struct TableProps: Codable, Equatable, Sendable {
    public var columns: [String]
    public var rows: [[String]]
    /// 从 0 数起,要突出的那一列。
    public var strong: Int?

    /// 还在写的一行可能少几格。
    public func cell(_ row: Int, _ column: Int) -> String { rows[row].indices.contains(column) ? rows[row][column] : "" }

    /// 这一列全是数字,最多带着单位:靠右对齐。后面跟着一句话的不算。
    public func isNumeric(_ column: Int) -> Bool {
        column > 0 && rows.indices.allSatisfy { row in
            let cell = cell(row, column).trimmingCharacters(in: .whitespaces)
            return ["", "–", "—", "-"].contains(cell) || cell.count <= 12 && Glance.weight(cell.filter(\.isLetter)) <= 4 && cell.first { !"+-−~≈<>$¥€£ ".contains($0) }?.isNumber == true
        }
    }
}

/// 数据画成图。
public struct PlotProps: Codable, Equatable, Sendable {
    /// `surface`:两个变量的立体曲面。
    public enum Mark: String, Codable, CaseIterable, Sendable { case bar, line, area, point, ring, surface }
    public struct Point: Codable, Equatable, Sendable {
        /// 名字、数字,或者 `2026-11-17` 这样的日期。
        public var x: String
        public var y: Amount
        /// 从 `y` 到这里:一段范围,如最低和最高气温。
        public var to: Double?

        private enum CodingKeys: String, CodingKey { case x, y, to }

        public init(from decoder: Decoder) throws {
            let box = try decoder.container(keyedBy: CodingKeys.self)
            // 年份这类常常写成数字。
            x = try (try? box.decode(String.self, forKey: .x)) ?? { let number = try box.decode(Double.self, forKey: .x); return number == number.rounded() && abs(number) < 1e15 ? String(Int(number)) : String(number) }()
            y = try box.decode(Amount.self, forKey: .y)
            to = try box.decodeIfPresent(Double.self, forKey: .to)
        }
    }
    public struct Series: Codable, Equatable, Sendable {
        public var name: String?
        public var points: [Point]?
        /// 一条函数,变量是 `x`;曲面还有 `y`。
        public var formula: String?
    }
    public struct Line: Codable, Equatable, Sendable { public var value: Amount; public var label: String? }

    public var mark: Mark
    public var series: [Series]
    /// 函数从哪里画到哪里。
    public var from: Double?
    public var until: Double?
    public var unit: String?
    public var xLabel: String?
    public var yLabel: String?
    /// 横着的一条参考线,如目标、平均。
    public var line: Line?

    /// 横轴是哪一种。
    public enum Axis: Equatable, Sendable { case names, numbers, dates }
    public var axis: Axis {
        guard mark != .bar, mark != .ring else { return .names }
        let xs = series.flatMap { ($0.points ?? []).map(\.x) }
        if xs.allSatisfy({ Double($0) != nil }) { return .numbers }
        return xs.allSatisfy { CalendarProps.date($0) != nil } ? .dates : .names
    }
}

/// 几个要紧的数或者事实,每个带着自己的名字。只有一个时写得最大。
public struct FactsProps: Codable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Sendable {
        public var label: String
        public var value: String
        public var detail: String?
        public var symbol: String?
    }
    public var items: [Item]
}

/// 到了几成。
public struct GaugeProps: Codable, Equatable, Sendable {
    public enum Style: String, Codable, CaseIterable, Sendable { case ring, bar }
    public var label: String
    public var value: Amount
    public var min: Double?
    public var max: Double?
    public var unit: String?
    public var detail: String?
    public var style: Style?
}

/// 拖着改的一个数。
public struct SliderProps: Codable, Equatable, Sendable {
    public var label: String
    public var value: Double
    public var min: Double
    public var max: Double
    public var step: Double?
    public var unit: String?

    /// 放回到能停的一格上。
    public func snapped(_ value: Double) -> Double {
        let value = Swift.min(Swift.max(value, min), max)
        guard let step, step > 0 else { return value }
        // 10 的次方以内的误差去掉:0.1 走三格是 0.3,不是 0.30000000000000004。
        return Swift.min(max, ((min + ((value - min) / step).rounded() * step) * 1e9).rounded() / 1e9)
    }
    /// 写出来要几位小数。
    public var digits: Int? { step.map { $0 == $0.rounded() && min == min.rounded() ? 0 : ($0 * 10) == ($0 * 10).rounded() ? 1 : 2 } }
}

/// 计时:一段或者几段倒数,可以重复几轮。没有写段的往上数。
public struct TimerProps: Codable, Equatable, Sendable {
    public struct Phase: Codable, Equatable, Sendable { public var title: String?; public var seconds: Int }
    public var label: String?
    public var phases: [Phase]
    public var rounds: Int?

    public var total: Double { Double(phases.reduce(0) { $0 + $1.seconds } * (rounds ?? 1)) }

    public struct Reading: Equatable, Sendable {
        public var phase: Int
        /// 从 1 数起。
        public var round: Int
        /// 这一段还剩多少;往上数时是走了多少。
        public var seconds: Double
        /// 这一段走了几成。
        public var fraction: Double
        public var isDone: Bool
    }

    /// 走了这么久时,到哪里了。
    public func reading(at elapsed: Double) -> Reading {
        let elapsed = Swift.max(0, elapsed), cycle = Double(phases.reduce(0) { $0 + $1.seconds })
        guard cycle > 0 else { return Reading(phase: 0, round: 1, seconds: elapsed, fraction: 0, isDone: false) }
        guard elapsed < total else { return Reading(phase: phases.count - 1, round: rounds ?? 1, seconds: 0, fraction: 1, isDone: true) }
        let round = Int(elapsed / cycle)
        var rest = elapsed - Double(round) * cycle
        for (index, phase) in phases.enumerated() {
            let length = Double(phase.seconds)
            if rest < length { return Reading(phase: index, round: round + 1, seconds: length - rest, fraction: rest / length, isDone: false) }
            rest -= length
        }
        return Reading(phase: phases.count - 1, round: round + 1, seconds: 0, fraction: 1, isDone: false)
    }

    /// 走了这么久以后,下一次该响是走到哪里:一段走完,或者全部走完。
    func bell(after elapsed: Double) -> Double? {
        let cycle = Double(phases.reduce(0) { $0 + $1.seconds })
        guard cycle > 0, elapsed < total else { return nil }
        var end = (elapsed / cycle).rounded(.down) * cycle
        for phase in phases {
            end += Double(phase.seconds)
            if end > elapsed + 0.001 { return end }
        }
        return nil
    }

    /// 1:05,或者 1:02:05。倒数的零头进上去,最后一秒写着 1。
    public static func clock(_ seconds: Double, countsUp: Bool = false) -> String {
        let whole = Int(countsUp ? seconds.rounded(.down) : seconds.rounded(.up)), (hours, minutes) = (whole / 3600, whole / 60 % 60)
        func two(_ number: Int) -> String { number < 10 ? "0\(number)" : String(number) }
        return hours > 0 ? "\(hours):\(two(minutes)):\(two(whole % 60))" : "\(minutes):\(two(whole % 60))"
    }
}

/// 计时走到哪里了。记的是什么时候开始的,所以收起来、换设备、存起来再打开,都还在走。
public struct Clockwork: Codable, Equatable, Sendable {
    /// 正在走时有。
    public var started: Date?
    /// 这一次开始以前已经走了多少。
    public var before: Double

    public init(started: Date? = nil, before: Double = 0) { (self.started, self.before) = (started, before) }
    public func elapsed(_ now: Date) -> Double { before + (started.map { Swift.max(0, now.timeIntervalSince($0)) } ?? 0) }
}

/// 画出来的图形:几何、示意、简单的插画。坐标从左上角量起。
public struct DrawingProps: Codable, Equatable, Sendable {
    public struct Shape: Codable, Equatable, Sendable {
        /// SVG 的写法。
        public var path: String?
        public var line: [Double]?
        public var rect: [Double]?
        public var circle: [Double]?
        public var text: String?
        /// 文字的正中。
        public var at: [Double]?
        public var size: Double?
        public var fill: String?
        public var stroke: String?
        public var width: Double?
        public var dash: Bool?
        public var arrow: Bool?
    }
    public var width: Double
    public var height: Double
    /// 画的是什么,给看不见的人。
    public var alt: String
    public var shapes: [Shape]
}

/// 谁连着谁:流程、关系、来龙去脉。怎么摆由应用算。
public struct DiagramProps: Codable, Equatable, Sendable {
    public struct Node: Codable, Equatable, Sendable, Identifiable { public var id: String; public var title: String; public var detail: String? }
    public struct Link: Codable, Equatable, Sendable { public var from: String; public var to: String; public var label: String? }
    public var nodes: [Node]
    public var links: [Link]

    /// 从上到下一层一层:每一个都在指向它的下面。绕回去的那条线不算。
    public var layers: [[Node]] {
        // 先顺着线走一遍,找出绕回到自己上面的那几条。
        var isSeen: Set<String> = [], isOpen: Set<String> = [], forward: [Link] = []
        func walk(_ id: String) {
            guard isSeen.insert(id).inserted else { return }
            isOpen.insert(id)
            for link in links where link.from == id && !isOpen.contains(link.to) { forward.append(link); walk(link.to) }
            isOpen.remove(id)
        }
        for node in nodes { walk(node.id) }
        var depth: [String: Int] = [:]
        func place(_ id: String) -> Int {
            if let known = depth[id] { return known }
            let above = forward.filter { $0.to == id }.map { place($0.from) + 1 }.max() ?? 0
            depth[id] = above
            return above
        }
        for node in nodes { _ = place(node.id) }
        let layers = Dictionary(grouping: nodes) { depth[$0.id] ?? 0 }
        var result: [[Node]] = []
        for key in layers.keys.sorted() {
            // 每个都尽量站在指向它的那几个的正下方。
            let above = Dictionary(uniqueKeysWithValues: (result.last ?? []).enumerated().map { ($0.element.id, Double($0.offset)) })
            let row = layers[key]!.enumerated().map { offset, node in
                let from = links.filter { $0.to == node.id }.compactMap { above[$0.from] }
                return (node: node, place: from.isEmpty ? Double(offset) : from.reduce(0, +) / Double(from.count), offset: offset)
            }
            result.append(row.sorted { ($0.place, $0.offset) < ($1.place, $1.offset) }.map(\.node))
        }
        return result
    }
}

/// 几天里什么时候做什么。
public struct ScheduleProps: Codable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Sendable {
        public var day: String?
        public var time: String
        public var end: String?
        public var title: String
        public var detail: String?
        public var symbol: String?
        /// 这次新加的,和原来就有的分开。
        public var isNew: Bool?
    }
    public var items: [Item]

    /// 同一天的放在一起,先后不变。
    public var days: [(day: String?, items: [Item])] {
        items.reduce(into: []) { days, item in
            if let index = days.firstIndex(where: { $0.day == item.day }) { days[index].items.append(item) } else { days.append((item.day, [item])) }
        }
    }
}

/// 一个月的日历,几天上有记号。
public struct MonthProps: Codable, Equatable, Sendable {
    public struct Mark: Codable, Equatable, Sendable { public var day: String; public var label: String? }
    /// `2026-11`。
    public var month: String
    public var marks: [Mark]
}

/// 和别人的一段对话:来的消息,准备回的话。
public struct MessagesProps: Codable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Sendable { public var from: String; public var text: String; public var time: String?; public var isMe: Bool? }
    public var items: [Item]
}

public struct ColorsProps: Codable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Sendable {
        public var name: String
        public var hex: String
        /// 各用多少。
        public var share: Double?
    }
    public var items: [Item]

    /// 每一种占全部的几成。有一种没写就不算。
    public var shares: [Double]? {
        let shares = items.compactMap(\.share), whole = shares.reduce(0, +)
        return shares.count == items.count && whole > 0 ? shares.map { $0 / whole } : nil
    }
    /// 占几成写成字。
    public func written(_ index: Int) -> String? { shares.map { ScreenState.written(($0[index] * 100).rounded(), unit: "%") } }
}

/// 并排的几格。窄的屏幕上最多两格。
public struct GridProps: Codable, Equatable, Sendable { public var columns: Int? }

/// 点开才看得见的一段:答案、细节。
public struct FoldProps: Codable, Equatable, Sendable { public var title: String; public var open: Bool? }

/// `#95AEC5` 这样的颜色。
public struct Paint: Equatable, Sendable {
    public var red: Double, green: Double, blue: Double

    public init?(_ hex: String) {
        let digits = hex.hasPrefix("#") ? hex.dropFirst() : hex[...]
        guard digits.count == 6, let number = Int(digits, radix: 16) else { return nil }
        (red, green, blue) = (Double(number >> 16 & 255) / 255, Double(number >> 8 & 255) / 255, Double(number & 255) / 255)
    }

    /// 图形能用的几种墨色。
    static let named: Set<String> = ["ink", "soft", "faint", "white", "none"]
    static func isKnown(_ text: String) -> Bool { named.contains(text) || Paint(text) != nil }
}

/// 一段文字分成几块。只认标题、条目和加粗这类最常用的写法。
public enum Prose {
    public enum Block: Equatable, Sendable {
        case paragraph(String), heading(String)
        /// `mark`:编号,没有就是一个点。`level`:缩进几层。
        case item(String, mark: String?, level: Int)
        public var text: String { switch self { case .paragraph(let text), .heading(let text), .item(let text, _, _): text } }
    }

    public static func blocks(_ text: String) -> [Block] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            let indent = line.prefix { $0 == " " || $0 == "\t" }.count, plain = line.trimmingCharacters(in: .whitespaces)
            guard !plain.isEmpty else { return nil }
            if let match = plain.wholeMatch(of: /#{1,6}\s+(.+)/) { return .heading(String(match.1)) }
            if let match = plain.wholeMatch(of: /[-*•]\s+(.+)/) { return .item(String(match.1), mark: nil, level: min(2, indent / 2)) }
            if let match = plain.wholeMatch(of: /(\d{1,3})[.)、]\s*([^\d\s].*)/) { return .item(String(match.2), mark: String(match.1), level: min(2, indent / 2)) }
            return .paragraph(plain)
        }
    }

    /// 去掉加粗、斜体这些记号,只留字。手表和眼镜上用。
    public static func plain(_ text: String) -> String {
        text.replacing(/\*\*([^*]+)\*\*/) { $0.1 }.replacing(/(^|[^\w*])\*([^*\s][^*]*)\*/) { $0.1 + $0.2 }.replacing(/`([^`]+)`/) { $0.1 }.replacing(/~~([^~]+)~~/) { $0.1 }
    }

    /// 拷走的一整篇:记号去掉,换行和条目照旧。贴到别处不会带着星号和井号。
    public static func letter(_ text: String) -> String { plain(text.replacing(/(^|\n)#{1,6}[ \t]+/) { $0.1 }) }
}
