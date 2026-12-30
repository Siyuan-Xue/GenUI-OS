import GenUICore
import SwiftUI

// 画出来的:几何和示意图,谁连着谁,一排颜色。

extension Paint {
    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: 1) }

    /// 图纸里写的颜色。`none` 是不画。
    static func color(_ name: String?) -> Color? {
        switch name {
        case nil, "none": nil
        case "ink": Tokens.ink
        // 不透光:盖在别的颜色上也是同一种灰,同样的形状不会一处一个颜色。雾蓝留给 Agent,这里不用。
        case "soft": Color.white.mix(with: Tokens.ink, by: 0.45)
        case "faint": Tokens.ink.opacity(0.1)
        case "white": .white
        case let hex?: Paint(hex)?.color
        }
    }
}

extension Path {
    init(_ strokes: [Stroke]) {
        self.init { path in
            for stroke in strokes {
                switch stroke {
                case .move(let point): path.move(to: point)
                case .line(let point): path.addLine(to: point)
                case .curve(let first, let second, let end): path.addCurve(to: end, control1: first, control2: second)
                case .close: path.closeSubpath()
                }
            }
        }
    }
}

private extension [Stroke] {
    /// 沿着线一路取的点,用来看字有没有压在线上。
    var points: [CGPoint] {
        var here = CGPoint.zero, result: [CGPoint] = []
        func walk(_ first: CGPoint, _ second: CGPoint, _ end: CGPoint) {
            for step in 1...24 {
                let t = CGFloat(step) / 24, u = 1 - t
                func mix(_ part: (CGPoint) -> CGFloat) -> CGFloat { u * u * u * part(here) + 3 * u * u * t * part(first) + 3 * u * t * t * part(second) + t * t * t * part(end) }
                result.append(CGPoint(x: mix(\.x), y: mix(\.y)))
            }
            here = end
        }
        for stroke in self {
            switch stroke {
            case .move(let point): (here, result) = (point, result + [point])
            case .line(let end): walk(here, end, end)
            case .curve(let first, let second, let end): walk(first, second, end)
            case .close: continue
            }
        }
        return result
    }
}

struct DrawingView: View {
    @Environment(\.zoom) private var zoom
    var props: DrawingProps
    /// 再高就占了整块屏幕。
    var limit: CGFloat = 440

    var body: some View {
        Canvas { context, size in
            let scale = size.width / props.width
            var labels = Labels(size: size)
            for shape in props.shapes where shape.line != nil || shape.path != nil { labels.lines += Self.strokes(shape).points.map { CGPoint(x: $0.x * scale, y: $0.y * scale) } }
            for shape in props.shapes { draw(shape, context, scale, &labels) }
        }
        .aspectRatio(props.width / props.height, contentMode: .fit)
        .frame(maxHeight: limit)
        .frame(maxWidth: .infinity)
        .readable(GlassText.small)
        .accessibilityElement()
        .accessibilityLabel(props.alt)
        .accessibilityAddTraits(.isImage)
    }

    private func draw(_ shape: DrawingProps.Shape, _ context: GraphicsContext, _ scale: CGFloat, _ labels: inout Labels) {
        if let text = shape.text, let at = shape.at, at.count >= 2 {
            // 缩小了也还读得清。
            let natural = (shape.size ?? 16) * scale, size = max((zoom > 1 ? 10.5 : 12) * zoom, natural)
            let words = context.resolve(Text(text).font(.system(size: size, weight: .medium)).foregroundStyle(Paint.color(shape.fill) ?? Tokens.ink))
            context.draw(words, in: labels.place(words.measure(in: CGSize(width: 1000, height: 1000)), at: CGPoint(x: at[0] * scale, y: at[1] * scale), isEnlarged: size > natural * 1.3))
            return
        }
        let fill = Paint.color(shape.fill), isLine = shape.path != nil || shape.line != nil
        // 什么颜色也没写的,画一圈边。
        let stroke = shape.stroke == nil ? (shape.fill == nil || isLine && fill == nil && shape.fill != "none" ? Tokens.ink : nil) : Paint.color(shape.stroke)
        let width = (shape.width ?? 2) * scale
        let strokes = Self.strokes(shape)
        var path = Path(strokes)
        if let rect = shape.rect, rect.count >= 4 {
            let frame = CGRect(x: rect[0], y: rect[1], width: max(0, rect[2]), height: max(0, rect[3]))
            path = rect.count > 4 && rect[4] > 0 ? Path(roundedRect: frame, cornerRadius: rect[4], style: .continuous) : Path(frame)
        }
        if let circle = shape.circle, circle.count >= 3 { path = Path(ellipseIn: CGRect(x: circle[0] - circle[2], y: circle[1] - circle[2], width: circle[2] * 2, height: circle[2] * 2)) }
        path = path.applying(CGAffineTransform(scaleX: scale, y: scale))
        if let fill { context.fill(path, with: .color(fill)) }
        guard let stroke, width > 0 else { return }
        context.stroke(path, with: .color(stroke), style: StrokeStyle(lineWidth: max(0.75, width), lineCap: .round, lineJoin: .round, dash: shape.dash == true ? [max(3, width * 2.2), max(4, width * 2.4)] : []))
        if shape.arrow == true, let end = Self.end(of: strokes) { context.arrow(at: CGPoint(x: end.tip.x * scale, y: end.tip.y * scale), from: CGPoint(x: end.from.x * scale, y: end.from.y * scale), size: max(9, width * 4), stroke) }
    }

    private static func strokes(_ shape: DrawingProps.Shape) -> [Stroke] {
        if let line = shape.line, line.count >= 4 { return [.move(CGPoint(x: line[0], y: line[1])), .line(CGPoint(x: line[2], y: line[3]))] }
        return shape.path.flatMap(Stroke.path) ?? []
    }

    /// 最后一笔停在哪里,从哪个方向来。
    private static func end(of strokes: [Stroke]) -> (tip: CGPoint, from: CGPoint)? {
        var here = CGPoint.zero, result: (tip: CGPoint, from: CGPoint)?
        for stroke in strokes {
            switch stroke {
            case .move(let point): here = point
            case .line(let point): (result, here) = ((point, here), point)
            case .curve(let first, let second, let end): (result, here) = ((end, second != end ? second : first), end)
            case .close: continue
            }
        }
        return result.flatMap { $0.tip == $0.from ? nil : $0 }
    }
}

/// 画上的字放在哪里:不伸到画的外面。画得很小、字比原来的比例大时,再往旁边让一让,不压着线,也不压着别的字。
private struct Labels {
    var size: CGSize
    var lines: [CGPoint] = []
    private var taken: [CGRect] = []

    init(size: CGSize) { self.size = size }

    mutating func place(_ room: CGSize, at point: CGPoint, isEnlarged: Bool) -> CGRect {
        func rect(_ x: CGFloat, _ y: CGFloat) -> CGRect {
            CGRect(x: min(max(0, point.x + x - room.width / 2), max(0, size.width - room.width)), y: min(max(0, point.y + y - room.height / 2), max(0, size.height - room.height)), width: room.width, height: room.height)
        }
        func hits(_ rect: CGRect) -> Int { lines.count { rect.insetBy(dx: -4, dy: -2).contains($0) } + taken.count { $0.intersects(rect) } * 20 }
        var best = rect(0, 0), least = isEnlarged ? hits(best) : 0
        for step in 1...6 where least > 0 {
            for turn in 0..<8 where least > 0 {
                let angle = CGFloat(turn) * .pi / 4, far = CGFloat(step) * room.height * 0.3, next = rect(cos(angle) * far, sin(angle) * far), count = hits(next)
                if count < least { (best, least) = (next, count) }
            }
        }
        taken.append(best)
        return best
    }
}

extension GraphicsContext {
    /// 箭头。
    func arrow(at tip: CGPoint, from: CGPoint, size: CGFloat, _ color: Color) {
        let angle = atan2(tip.y - from.y, tip.x - from.x)
        func wing(_ turn: CGFloat) -> CGPoint { CGPoint(x: tip.x - size * cos(angle + turn), y: tip.y - size * sin(angle + turn)) }
        let wings = Path { path in path.move(to: wing(0.5)); path.addLine(to: tip); path.addLine(to: wing(-0.5)) }
        stroke(wings, with: .color(color), style: StrokeStyle(lineWidth: max(1.5, size / 5), lineCap: .round, lineJoin: .round))
    }
}

/// 谁连着谁,从上到下。怎么分层由 `DiagramProps.layers` 算。
struct DiagramView: View {
    @Environment(\.isCompact) private var isCompact
    var id: String
    var props: DiagramProps

    var body: some View {
        let layers = props.layers, roots = Set(layers.first?.map(\.id) ?? []), depth = Dictionary(uniqueKeysWithValues: layers.enumerated().flatMap { layer, nodes in nodes.map { ($0.id, layer) } })
        let hasSides = props.links.contains { (depth[$0.to] ?? 0) - (depth[$0.from] ?? 0) != 1 }
        let gap: CGFloat = props.links.contains { $0.label != nil } ? 50 : 34, isChain = layers.count > 1 && !hasSides && layers.allSatisfy { $0.count == 1 }
        let stack = VStack(spacing: gap) {
            ForEach(Array(layers.enumerated()), id: \.offset) { _, nodes in
                HStack(alignment: .center, spacing: isCompact ? Tokens.s2 : Tokens.s4) {
                    ForEach(nodes) { node in box(node, isRoot: roots.contains(node.id) && layers.count > 1, isCrowded: isCompact && nodes.count > 2) }
                }
                .frame(maxWidth: .infinity)
            }
        }
        Group {
            if isChain {
                // 一步接一步的一串,横着放得下就横着排。
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: gap) { ForEach(layers.flatMap(\.self)) { box($0, isRoot: roots.contains($0.id), isCrowded: false, isTall: true).frame(minWidth: 112, idealWidth: 112, maxWidth: .infinity) } }.fixedSize(horizontal: false, vertical: true)
                    stack
                }
            } else { stack }
        }
        .padding(.horizontal, hasSides ? 30 : 0)
        .backgroundPreferenceValue(NodeBounds.self) { anchors in
            GeometryReader { proxy in
                let boxes = anchors.mapValues { proxy[$0] }
                Canvas { context, size in for link in props.links { draw(link, depth, boxes, context, size) } }
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
    }

    /// `isTall`:横着的一串,每一格一样高。
    private func box(_ node: DiagramProps.Node, isRoot: Bool, isCrowded: Bool, isTall: Bool = false) -> some View {
        let color = isRoot ? Tokens.textOnInk : Tokens.text1, next = props.links.filter { $0.from == node.id }.compactMap { link in props.nodes.first { $0.id == link.to }?.title }
        return VStack(spacing: 3) {
            Text(node.title).type(isCrowded ? Tokens.tCaption : Tokens.tLabel, color).wrapsFully()
            if let detail = node.detail { Text(detail).type(Tokens.tCaption, isRoot ? Tokens.textOnInk2 : Tokens.text1).wrapsFully() }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, isCrowded ? 9 : Tokens.s4).padding(.vertical, 11)
        .frame(minWidth: isCrowded ? 0 : 92, maxWidth: 250, maxHeight: isTall ? .infinity : nil)
        .background(isRoot ? Tokens.ink : .white.opacity(0.62), in: SoftRect(radius: 16))
        .overlay { if !isRoot { SoftRect(radius: 16).strokeBorder(Tokens.ink.opacity(0.2)) } }
        .anchorPreference(key: NodeBounds.self, value: .bounds) { [node.id: $0] }
        .accessibilityElement(children: .combine)
        .accessibilityHint(next.isEmpty ? "" : "→ " + next.joined(separator: ", "))
        .spot("\(id)/\(node.id)")
    }

    private func draw(_ link: DiagramProps.Link, _ depth: [String: Int], _ boxes: [String: CGRect], _ context: GraphicsContext, _ size: CGSize) {
        guard let a = boxes[link.from], let b = boxes[link.to], link.from != link.to else { return }
        let step = (depth[link.to] ?? 0) - (depth[link.from] ?? 0), ink = Tokens.ink.opacity(0.62)
        let start: CGPoint, end: CGPoint, first: CGPoint, second: CGPoint
        if step == 1, b.minX > a.maxX, b.minY < a.maxY {
            (start, end) = (CGPoint(x: a.maxX + 2, y: a.midY), CGPoint(x: b.minX - 3, y: b.midY))
            let half = (end.x - start.x) * 0.55
            (first, second) = (CGPoint(x: start.x + half, y: start.y), CGPoint(x: end.x - half, y: end.y))
        } else if step == 1 {
            (start, end) = (CGPoint(x: a.midX, y: a.maxY + 2), CGPoint(x: b.midX, y: b.minY - 3))
            let half = (end.y - start.y) * 0.55
            (first, second) = (CGPoint(x: start.x, y: start.y + half), CGPoint(x: end.x, y: end.y - half))
        } else {
            // 隔着几层的、绕回去的,从边上走。
            let isRight = (a.midX + b.midX) / 2 >= size.width / 2 - 1, edge = isRight ? size.width - 2 : 2
            (start, end) = (CGPoint(x: isRight ? a.maxX + 2 : a.minX - 2, y: a.midY), CGPoint(x: isRight ? b.maxX + 3 : b.minX - 3, y: b.midY))
            (first, second) = (CGPoint(x: edge, y: start.y), CGPoint(x: edge, y: end.y))
        }
        let path = Path { $0.move(to: start); $0.addCurve(to: end, control1: first, control2: second) }
        context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: step < 1 ? [4, 5] : []))
        context.arrow(at: end, from: second, size: 8, ink)
        guard let label = link.label else { return }
        let words = context.resolve(Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(Tokens.ink)), room = words.measure(in: size)
        let middle = CGPoint(x: (start.x + 3 * first.x + 3 * second.x + end.x) / 8, y: (start.y + 3 * first.y + 3 * second.y + end.y) / 8)
        let place = CGRect(x: min(max(0, middle.x - room.width / 2 - 8), size.width - room.width - 16), y: middle.y - room.height / 2 - 3, width: room.width + 16, height: room.height + 6)
        context.fill(Path(roundedRect: place, cornerRadius: place.height / 2, style: .continuous), with: .color(.white.opacity(0.9)))
        context.draw(words, at: CGPoint(x: place.midX, y: place.midY))
    }
}

private struct NodeBounds: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) { value.merge(nextValue()) { _, new in new } }
}

/// 一排颜色。点一下,拷走它的编号。写了各用多少的,排成一条,宽窄就是多少。
struct ColorsView: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isCompact
    @State private var copied: Int?
    var id: String
    var props: ColorsProps

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.s4) {
            if let shares = props.shares {
                band(shares).appearsPartly()
                VStack(spacing: 2) { ForEach(props.items.indices, id: \.self) { line($0).spot("\(id)/\($0 + 1)").appearsWhole() } }
            } else {
                let columns = min(props.items.count, isCompact ? 3 : 6)
                ForEach(Array(stride(from: 0, to: props.items.count, by: max(1, columns))), id: \.self) { start in
                    HStack(alignment: .top, spacing: Tokens.s3) {
                        ForEach(start..<start + columns, id: \.self) { index in
                            if props.items.indices.contains(index) { swatch(index).spot("\(id)/\(index + 1)") } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                        }
                    }
                    .appearsWhole()
                }
            }
        }
        .task(id: copied) {
            guard copied != nil, (try? await Task.sleep(for: .seconds(1.6))) != nil else { return }
            withAnimation(.micro) { copied = nil }
        }
    }

    private func color(_ index: Int) -> Color { Paint(props.items[index].hex)?.color ?? .clear }
    private func code(_ index: Int) -> some View { Text(copied == index ? model.text.copied : props.items[index].hex.uppercased()).type(Tokens.tCaption).monospacedDigit().lineLimit(1).contentTransition(.opacity) }

    private func copy(_ index: Int) {
        CopyButton.copy(props.items[index].hex.uppercased())
        withAnimation(.micro) { copied = index }
    }

    private func band(_ shares: [Double]) -> some View {
        GeometryReader { proxy in
            HStack(spacing: 0) { ForEach(props.items.indices, id: \.self) { color($0).frame(width: proxy.size.width * shares[$0]) } }
        }
        .frame(height: isCompact ? 132 : 168)
        .clipShape(SoftRect.inset)
        .overlay { SoftRect.inset.strokeBorder(Tokens.ink.opacity(0.12)) }
        .accessibilityHidden(true)
    }

    private func line(_ index: Int) -> some View {
        Button { copy(index) } label: {
            HStack(spacing: Tokens.s3) {
                Circle().fill(color(index)).overlay { Circle().strokeBorder(Tokens.ink.opacity(0.16)) }.frame(width: 20, height: 20)
                Text(props.items[index].name).type(Tokens.tBody).lineLimit(1)
                Spacer(minLength: 0)
                code(index)
                Text(props.written(index) ?? "").type(Tokens.tBody).monospacedDigit().frame(width: 52, alignment: .trailing)
            }
            .frame(minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func swatch(_ index: Int) -> some View {
        Button { copy(index) } label: {
            VStack(alignment: .leading, spacing: 7) {
                SoftRect.inset.fill(color(index)).overlay { SoftRect.inset.strokeBorder(Tokens.ink.opacity(0.12)) }.frame(height: isCompact ? 84 : 104)
                Text(props.items[index].name).type(Tokens.tLabel).lineLimit(1).minimumScaleFactor(0.8)
                code(index)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
