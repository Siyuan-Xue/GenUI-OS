import Foundation

/// 界面上会跟着变的数,如 `bill * (1 + tip / 100) / people`。拖动滑块、换一个选择,写着它的地方跟着变,不用请模型。
/// 只会算,不能做别的事。
public struct Formula: Equatable, Sendable {
    public enum Value: Equatable, Sendable {
        case number(Double), text(String)

        public var number: Double {
            switch self {
            case .number(let number): number
            case .text(let text): Double(text) ?? .nan
            }
        }
        var isTrue: Bool { self == .text("") ? false : !(number == 0) }
    }

    private indirect enum Node: Equatable, Sendable {
        case value(Value), name(String), negative(Node), not(Node), pair(String, Node, Node), call(String, [Node])
    }

    public let text: String
    private let root: Node
    /// 用到的名字:别的组件的编号,或者画函数时的 `x`。
    public let names: Set<String>

    static let longest = 300
    private static let constants: [String: Double] = ["pi": .pi, "e": M_E]
    /// 名字,最少和最多几个数。
    private static let functions: [String: ClosedRange<Int>] = [
        "min": 1...20, "max": 1...20, "round": 1...2, "floor": 1...1, "ceil": 1...1, "abs": 1...1, "sqrt": 1...1, "exp": 1...1, "ln": 1...1, "log": 1...1,
        "sin": 1...1, "cos": 1...1, "tan": 1...1, "pow": 2...2, "if": 3...3,
    ]

    /// 写错了是 nil。
    public init?(_ text: String) {
        guard text.count <= Self.longest else { return nil }
        var reader = Reader(text)
        guard let root = reader.expression(0), reader.isAtEnd else { return nil }
        (self.text, self.root, names) = (text, root, reader.names)
    }

    /// 算一遍。`look`:一个名字现在是多少;不认识的是 nil,整个就算不出来。
    public func value(_ look: (String) -> Value?) -> Value? { Self.value(root, look) }

    private static func value(_ node: Node, _ look: (String) -> Value?) -> Value? {
        func flag(_ isTrue: Bool) -> Value { .number(isTrue ? 1 : 0) }
        switch node {
        case .value(let value): return value
        case .name(let name): return look(name) ?? constants[name].map(Value.number)
        case .negative(let node): return value(node, look).map { .number(-$0.number) }
        case .not(let node): return value(node, look).map { flag(!$0.isTrue) }
        case .pair(let sign, let left, let right):
            guard let a = value(left, look), let b = value(right, look) else { return nil }
            switch sign {
            case "+": return .number(a.number + b.number)
            case "-": return .number(a.number - b.number)
            case "*": return .number(a.number * b.number)
            case "/": return .number(a.number / b.number)
            case "%": return .number(a.number.truncatingRemainder(dividingBy: b.number))
            case "^": return .number(pow(a.number, b.number))
            case "<": return flag(a.number < b.number)
            case ">": return flag(a.number > b.number)
            case "<=": return flag(a.number <= b.number)
            case ">=": return flag(a.number >= b.number)
            case "&&": return flag(a.isTrue && b.isTrue)
            case "||": return flag(a.isTrue || b.isTrue)
            // 编号、选项这类文字按原样比,数字按大小比。
            case "==", "!=":
                let isSame = if case .text(let a) = a, case .text(let b) = b { a == b } else { a.number == b.number }
                return flag(isSame == (sign == "=="))
            default: return nil
            }
        case .call(let name, let nodes):
            let values = nodes.compactMap { value($0, look) }
            guard values.count == nodes.count else { return nil }
            if name == "if" { return values[0].isTrue ? values[1] : values[2] }
            let numbers = values.map(\.number), first = numbers[0]
            switch name {
            case "min": return .number(numbers.min()!)
            case "max": return .number(numbers.max()!)
            case "round":
                let scale = pow(10, numbers.count > 1 ? numbers[1].rounded() : 0)
                return .number((first * scale).rounded() / scale)
            case "floor": return .number(first.rounded(.down))
            case "ceil": return .number(first.rounded(.up))
            case "abs": return .number(abs(first))
            case "sqrt": return .number(first.squareRoot())
            case "exp": return .number(exp(first))
            case "ln": return .number(Foundation.log(first))
            case "log": return .number(log10(first))
            case "sin": return .number(sin(first))
            case "cos": return .number(cos(first))
            case "tan": return .number(tan(first))
            case "pow": return .number(Foundation.pow(first, numbers[1]))
            default: return nil
            }
        }
    }

    /// 从左往右读,一层一层认先后。
    private struct Reader {
        private var pieces: [String] = []
        private var place = 0
        private(set) var names: Set<String> = []
        var isAtEnd: Bool { place == pieces.count }

        /// 先算的在后面。
        private static let levels: [[String]] = [["||"], ["&&"], ["==", "!=", "<=", ">=", "<", ">"], ["+", "-"], ["*", "/", "%"]]
        private static let spellings = ["×": "*", "·": "*", "÷": "/", "−": "-", "–": "-", "≤": "<=", "≥": ">=", "≠": "!=", "=": "==", "**": "^", "and": "&&", "or": "||", "not": "!"]

        init(_ text: String) {
            var rest = text[...]
            while let match = rest.prefixMatch(of: /\s*(\d+\.?\d*(?:[eE][+-]?\d+)?|\.\d+|[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_]+)?|'[^']*'|"[^"]*"|\*\*|==|!=|<=|>=|&&|\|\||[-+*\/%^()<>,!=×·÷−–≤≥≠])/) {
                let piece = String(match.1)
                pieces.append(Self.spellings[piece] ?? piece)
                rest = rest[match.range.upperBound...]
            }
            if !rest.allSatisfy(\.isWhitespace) { pieces = [""] }
        }

        private mutating func take(_ wanted: [String]) -> String? {
            guard place < pieces.count, wanted.contains(pieces[place]) else { return nil }
            place += 1
            return pieces[place - 1]
        }

        mutating func expression(_ level: Int) -> Node? {
            guard level < Self.levels.count else { return signed() }
            guard var left = expression(level + 1) else { return nil }
            while let sign = take(Self.levels[level]) {
                guard let right = expression(level + 1) else { return nil }
                left = .pair(sign, left, right)
            }
            return left
        }

        private mutating func signed() -> Node? {
            if take(["-"]) != nil { return signed().map(Node.negative) }
            if take(["+"]) != nil { return signed() }
            if take(["!"]) != nil { return signed().map(Node.not) }
            guard let base = atom() else { return nil }
            guard take(["^"]) != nil else { return base }
            return signed().map { .pair("^", base, $0) }
        }

        private mutating func atom() -> Node? {
            if take(["("]) != nil {
                guard let inside = expression(0), take([")"]) != nil else { return nil }
                return inside
            }
            guard place < pieces.count, let first = pieces[place].first else { return nil }
            let piece = pieces[place]
            place += 1
            if first == "'" || first == "\"" { return .value(.text(String(piece.dropFirst().dropLast()))) }
            if first.isNumber || first == "." { return Double(piece).map { .value(.number($0)) } }
            guard first.isLetter || first == "_" else { return nil }
            guard take(["("]) != nil else {
                if Formula.constants[piece] == nil { names.insert(piece) }
                return .name(piece)
            }
            guard let count = Formula.functions[piece] else { return nil }
            var inside: [Node] = []
            repeat {
                guard let node = expression(0) else { return nil }
                inside.append(node)
            } while take([","]) != nil
            guard take([")"]) != nil, count.contains(inside.count) else { return nil }
            return .call(piece, inside)
        }
    }
}

/// 一个数,或者一条算出它的式子。
public enum Amount: Codable, Equatable, Sendable {
    case number(Double), formula(String)

    public init(from decoder: Decoder) throws {
        let box = try decoder.singleValueContainer()
        if let number = try? box.decode(Double.self) { self = .number(number); return }
        let text = try box.decode(String.self)
        self = Double(text).map(Amount.number) ?? .formula(text)
    }

    public func encode(to encoder: Encoder) throws {
        var box = encoder.singleValueContainer()
        switch self {
        case .number(let number): try box.encode(number)
        case .formula(let text): try box.encode(text)
        }
    }

    var formula: String? { if case .formula(let text) = self { text } else { nil } }
}

extension Double {
    /// 写在界面上的数。没说几位小数时最多两位,多余的零不写;算不出来的是一条短横。
    public func written(_ digits: Int? = nil) -> String {
        guard isFinite, abs(self) < 1e15 else { return "–" }
        let style = FloatingPointFormatStyle<Double>.number.grouping(.automatic).locale(Locale(identifier: "en_US"))
        // 减到只剩误差时,不写成"-0"。
        let value = abs(self) < 1e-9 ? 0 : self
        return value.formatted(digits.map { style.precision(.fractionLength($0)) } ?? style.precision(.fractionLength(0...(abs(value) < 1 && value != 0 ? 3 : 2))))
    }
}
