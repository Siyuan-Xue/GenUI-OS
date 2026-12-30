#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// 一条 SVG 路径拆成的几笔,都换算成从左上角量起的坐标。
public enum Stroke: Equatable, Sendable {
    case move(CGPoint), line(CGPoint), curve(CGPoint, CGPoint, CGPoint), close

    /// 写错了是 nil。认识 SVG 的全部写法,大写是从左上角量起,小写是从上一笔量起。
    public static func path(_ text: String) -> [Stroke]? {
        var strokes: [Stroke] = [], rest = text[...]
        var here = CGPoint.zero, start = CGPoint.zero, command: Character?, last: (command: Character, control: CGPoint)?
        func skip() { rest = rest.drop { $0.isWhitespace || $0 == "," } }
        func number() -> Double? {
            skip()
            guard let match = rest.prefixMatch(of: /[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?/), let number = Double(match.0) else { return nil }
            rest = rest[match.range.upperBound...]
            return number
        }
        /// 圆弧的两个开关可以连着写,如 `01`。
        func flag() -> Bool? {
            skip()
            guard let first = rest.first, first == "0" || first == "1" else { return nil }
            rest = rest.dropFirst()
            return first == "1"
        }
        while true {
            skip()
            guard let next = rest.first else { break }
            if next.isLetter { command = next; rest = rest.dropFirst() } else if command == nil || command == "z" || command == "Z" { return nil }
            guard let letter = command, let kind = letter.lowercased().first else { return nil }
            let isNear = letter.isLowercase, origin = here
            func point() -> CGPoint? {
                guard let x = number(), let y = number() else { return nil }
                return CGPoint(x: isNear ? origin.x + x : x, y: isNear ? origin.y + y : y)
            }
            /// 接着上一段弯的方向。
            func mirrored(_ kinds: String) -> CGPoint {
                guard let last, kinds.contains(last.command) else { return origin }
                return CGPoint(x: 2 * origin.x - last.control.x, y: 2 * origin.y - last.control.y)
            }
            func bend(_ control: CGPoint, to end: CGPoint) {
                func mix(_ a: CGPoint) -> CGPoint { CGPoint(x: a.x + (control.x - a.x) * 2 / 3, y: a.y + (control.y - a.y) * 2 / 3) }
                strokes.append(.curve(mix(origin), mix(end), end))
            }
            var control = here
            switch kind {
            case "m":
                guard let end = point() else { return nil }
                strokes.append(.move(end))
                (here, start) = (end, end)
                // 后面接着写的坐标是直线。
                command = isNear ? "l" : "L"
            case "l":
                guard let end = point() else { return nil }
                strokes.append(.line(end)); here = end
            case "h", "v":
                guard let value = number() else { return nil }
                if kind == "h" { here.x = isNear ? here.x + value : value } else { here.y = isNear ? here.y + value : value }
                strokes.append(.line(here))
            case "c", "s":
                guard let first = kind == "s" ? mirrored("cs") : point(), let second = point(), let end = point() else { return nil }
                strokes.append(.curve(first, second, end)); (here, control) = (end, second)
            case "q", "t":
                guard let middle = kind == "t" ? mirrored("qt") : point(), let end = point() else { return nil }
                bend(middle, to: end); (here, control) = (end, middle)
            case "a":
                guard let rx = number(), let ry = number(), let turn = number(), let isLarge = flag(), let isClockwise = flag(), let end = point() else { return nil }
                strokes += arc(from: here, to: end, radii: CGSize(width: abs(rx), height: abs(ry)), turn: turn * .pi / 180, isLarge: isLarge, isClockwise: isClockwise)
                here = end
            case "z":
                strokes.append(.close); here = start
            default: return nil
            }
            guard strokes.count <= 4000, here.x.isFinite, here.y.isFinite else { return nil }
            last = (kind, control)
        }
        guard case .move? = strokes.first else { return nil }
        return strokes
    }

    /// 椭圆弧换成几段三次曲线(SVG 规范 F.6)。
    private static func arc(from a: CGPoint, to b: CGPoint, radii: CGSize, turn: Double, isLarge: Bool, isClockwise: Bool) -> [Stroke] {
        guard radii.width > 0, radii.height > 0, a != b else { return a == b ? [] : [.line(b)] }
        let (c, s) = (cos(turn), sin(turn)), half = CGPoint(x: (a.x - b.x) / 2, y: (a.y - b.y) / 2)
        let x = c * half.x + s * half.y, y = -s * half.x + c * half.y
        var (rx, ry) = (Double(radii.width), Double(radii.height))
        let reach = x * x / (rx * rx) + y * y / (ry * ry)
        if reach > 1 { rx *= reach.squareRoot(); ry *= reach.squareRoot() }
        let top = max(0, rx * rx * ry * ry - rx * rx * y * y - ry * ry * x * x), bottom = rx * rx * y * y + ry * ry * x * x
        let scale = (isLarge == isClockwise ? -1 : 1) * (top / bottom).squareRoot(), cx = scale * rx * y / ry, cy = -scale * ry * x / rx
        let middle = CGPoint(x: c * cx - s * cy + (a.x + b.x) / 2, y: s * cx + c * cy + (a.y + b.y) / 2)
        let from = atan2((y - cy) / ry, (x - cx) / rx)
        var sweep = atan2((-y - cy) / ry, (-x - cx) / rx) - from
        if isClockwise, sweep < 0 { sweep += 2 * .pi } else if !isClockwise, sweep > 0 { sweep -= 2 * .pi }
        let count = max(1, Int((abs(sweep) / (.pi / 2)).rounded(.up))), step = sweep / Double(count), pull = 4 / 3 * tan(step / 4)
        func at(_ angle: Double, _ slope: Double) -> CGPoint {
            let px = rx * (cos(angle) - slope * sin(angle)), py = ry * (sin(angle) + slope * cos(angle))
            return CGPoint(x: middle.x + c * px - s * py, y: middle.y + s * px + c * py)
        }
        return (0..<count).map { index in
            let start = from + Double(index) * step, end = start + step
            return .curve(at(start, pull), at(end, -pull), index == count - 1 ? b : at(end, 0))
        }
    }
}
