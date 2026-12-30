import Foundation

/// 图纸里的文字可以引用会变的内容,如 `订 {flights.label} 这一班`、`{understanding.date}去上海`,或者现算一个数:`每人 ¥{=bill / people|2}`。
enum Template {
    enum Piece: Equatable {
        case text(String)
        case placeholder(target: String, field: String)
        /// 竖线后面是几位小数。
        case formula(Formula, digits: Int?)
        /// 写错了的式子。
        case broken(String)
    }

    static let listFields: Set<String> = ["title", "detail", "label", "count", "total"]

    static func parse(_ text: String) -> [Piece] {
        guard text.contains("{") else { return text.isEmpty ? [] : [.text(text)] }
        return parsed(text) { split(text) }
    }
    private static let parsed = Answers<String, [Piece]>()

    private static func split(_ text: String) -> [Piece] {
        var pieces: [Piece] = []
        var rest = text[...]
        while let match = rest.firstMatch(of: /\{([^{}]*)\}/) {
            if match.range.lowerBound > rest.startIndex { pieces.append(.text(String(rest[..<match.range.lowerBound]))) }
            if match.1.first == "=" {
                pieces.append(formula(String(match.1.dropFirst())))
            } else {
                let parts = match.1.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
                pieces.append(.placeholder(target: parts.first ?? "", field: parts.count > 1 ? parts[1] : ""))
            }
            rest = rest[match.range.upperBound...]
        }
        if !rest.isEmpty { pieces.append(.text(String(rest))) }
        return pieces
    }

    private static func formula(_ text: String) -> Piece {
        let match = text.wholeMatch(of: /(.*[^|])\|\s*(\d)\s*/)
        return Formula(match.map { String($0.1) } ?? text).map { .formula($0, digits: match.flatMap { Int($0.2) }) } ?? .broken("=" + text)
    }
}
