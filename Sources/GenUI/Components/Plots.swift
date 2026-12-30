import Charts
import GenUICore
import SwiftUI

/// 墨黑的几档深浅。雾蓝留给 Agent,所以图上只有墨黑;几条线靠深浅和虚实分开,不靠颜色。
enum Shades {
    private static let steps: [Double] = [0.92, 0.5, 0.28, 0.17, 0.1]
    static let dashes: [[CGFloat]] = [[], [7, 5], [1.5, 5], [12, 5, 1.5, 5]]
    static func color(_ index: Int) -> Color { Tokens.ink.opacity(steps[min(index, steps.count - 1)]) }
}

/// 一条线、一组柱子。
struct PlotLine<X: Plottable & Hashable>: Identifiable {
    struct Dot: Identifiable {
        var id: Int
        var x: X
        var y: Double
        /// 一段范围的另一头。
        var to: Double?
    }
    var id: Int
    var name: String
    var dots: [Dot]
}

/// 数据画成图。`isBare`:手表上只画线,不写刻度。
struct PlotView: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isCompact
    @Environment(\.locale) private var locale
    var props: PlotProps
    var isBare = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.s3) {
            if !isBare, let label = props.yLabel { Text(label).type(Tokens.tLabel).wrapsFully() }
            switch props.mark {
            case .ring: RingPlot(dots: lines { $0 }.first?.dots ?? [], unit: props.unit, isBare: isBare)
            case .surface: SurfaceView(props: props, isBare: isBare)
            default:
                switch props.axis {
                case .names:
                    let lines = lines { CalendarProps.date($0).map(day) ?? $0 }
                    if let bars = lying(lines) { BarRows(dots: bars, unit: props.unit) } else { FlatPlot(props: props, lines: lines, isBare: isBare) { $0 } }
                case .numbers: FlatPlot(props: props, lines: lines { Double($0) }, isBare: isBare) { Self.plain($0) }
                case .dates: FlatPlot(props: props, lines: lines(CalendarProps.date), isBare: isBare, ticks: days, write: day)
                }
            }
            if !isBare, props.mark != .ring, let label = props.xLabel { Text(label).type(Tokens.tCaption).frame(maxWidth: .infinity, alignment: .trailing) }
        }
    }

    /// 年份不写成 1,990。
    private static func plain(_ number: Double) -> String { number == number.rounded() && abs(number) < 1e4 ? String(Int(number)) : number.written() }

    /// 横轴上写哪几天:有数的那几天,太多时隔几天写一个,最后一天总在。
    private var days: [Date] {
        let days = Set(props.series.flatMap { $0.points ?? [] }.compactMap { CalendarProps.date($0.x) }).sorted(), most = isCompact ? 5 : 8
        return stride(from: days.count - 1, through: 0, by: -max(1, (days.count + most - 1) / most)).map { days[$0] }
    }

    private func day(_ date: Date) -> String {
        var style = Date.FormatStyle(locale: locale).month(.defaultDigits).day()
        style.timeZone = .gmt
        return date.formatted(style)
    }

    private func lines<X>(_ read: (String) -> X?) -> [PlotLine<X>] {
        props.series.enumerated().map { index, series in
            var points = (series.points ?? []).map { (x: $0.x, y: model.state.number($0.y), to: $0.to) }
            if let formula = series.formula {
                points = model.state.samples(formula, from: props.from ?? 0, until: props.until ?? 10, count: props.mark == .bar ? 10 : isBare ? 40 : 100).map { (x: String($0.x), y: $0.y, to: nil) }
            }
            let dots = points.enumerated().compactMap { offset, point in read(point.x).flatMap { x in point.y.isFinite ? PlotLine<X>.Dot(id: offset, x: x, y: point.y, to: point.to) : nil } }
            return PlotLine(id: index, name: series.name ?? "", dots: dots)
        }
    }

    /// 名字太长,竖着的柱子下面写不下时,改成一行一条。
    private func lying(_ lines: [PlotLine<String>]) -> [PlotLine<String>.Dot]? {
        guard props.mark == .bar, !isBare, lines.count == 1, let dots = lines.first?.dots, props.line == nil, dots.allSatisfy({ $0.y >= 0 && $0.to == nil }) else { return nil }
        let longest = dots.map { Glance.weight($0.x) }.max() ?? 0
        return longest * 12 + 10 > (isCompact ? 290 : 580) / Double(max(1, dots.count)) ? dots : nil
    }
}

/// 有横轴和竖轴的几种。指着哪里,就写出那里的数。
private struct FlatPlot<X: Plottable & Hashable>: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isCompact
    @Environment(\.zoom) private var zoom
    /// 指着第几个点。
    @State private var pointed: Int?
    var props: PlotProps
    var lines: [PlotLine<X>]
    var isBare: Bool
    /// 横轴上写哪几个,不写就由系统挑。
    var ticks: [X]?
    var write: (X) -> String

    /// 柱子不多时,数直接写在柱子上,不要竖轴。
    private var writesValues: Bool { props.mark == .bar && lines.count == 1 && (lines.first?.dots.count ?? 0) <= (isCompact ? 7 : 12) }
    private var guide: [PlotLine<X>.Dot] { lines.max { $0.dots.count < $1.dots.count }?.dots ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.s3) {
            if !isBare, lines.count > 1 { legend }
            Chart {
                ForEach(lines) { marks($0) }
                if !isBare, let line = props.line { level(line) }
                if let pointed, guide.indices.contains(pointed) { crosshair(guide[pointed]) }
            }
            .chartLegend(.hidden)
            .chartXAxis {
                if !isBare {
                    if let ticks { AxisMarks(values: ticks) { tick($0) } } else { AxisMarks(values: .automatic(desiredCount: isCompact ? 4 : 7)) { tick($0) } }
                }
            }
            .chartYAxis {
                if !isBare, !writesValues {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(Tokens.hairline)
                        AxisValueLabel { if let y = value.as(Double.self) { Text(number(y)).type(Tokens.tCaption) } }
                    }
                }
            }
            // 数和日子写在刻度正下方,两头要留出半个字的地方。
            .chartXScale(domain: .automatic(includesZero: false), range: .plotDimension(padding: isBare || X.self == String.self ? 0 : 18))
            .chartYScale(domain: .automatic(includesZero: props.mark == .bar || props.mark == .area))
            .chartOverlay { proxy in if !isBare { pointer(proxy) } }
            .frame(height: isBare ? 64 * zoom : isCompact ? 200 : 168)
            // 刻度在图的里面,告诉不了玻璃自己在哪里,所以整张图一起说。
            .readable(isBare ? GlassText.large : GlassText.small)
        }
    }

    private func tick(_ value: AxisValue) -> some AxisMark {
        AxisValueLabel(anchor: X.self == String.self ? nil : .top, collisionResolution: .greedy) { if let x = value.as(X.self) { Text(write(x)).type(Tokens.tCaption) } }
    }

    private func number(_ value: Double) -> String { ScreenState.written(value, unit: props.unit) }

    private var legend: some View {
        FlowLayout(spacing: Tokens.s4) {
            ForEach(lines) { line in
                HStack(spacing: 7) {
                    if props.mark == .bar || props.mark == .point {
                        Circle().fill(Shades.color(line.id)).frame(width: 9, height: 9)
                    } else {
                        Path { $0.move(to: CGPoint(x: 1, y: 5)); $0.addLine(to: CGPoint(x: 25, y: 5)) }.stroke(Shades.color(line.id), style: Self.pen(line.id)).frame(width: 26, height: 10)
                    }
                    Text(line.name).type(Tokens.tLabel)
                }
                .accessibilityHidden(true)
            }
        }
    }

    private static func pen(_ index: Int) -> StrokeStyle { StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round, dash: Shades.dashes[index % Shades.dashes.count]) }

    // MARK: 一笔一笔

    @ChartContentBuilder
    private func marks(_ line: PlotLine<X>) -> some ChartContent {
        switch props.mark {
        case .bar: bars(line)
        case .point: dots(line)
        case .area:
            band(line)
            stroke(line)
        default:
            if line.dots.contains(where: { $0.to != nil }) { band(line) }
            stroke(line)
            if line.dots.count <= 14, !isBare { dots(line) }
        }
    }

    private func bars(_ line: PlotLine<X>) -> some ChartContent {
        ForEach(line.dots) { dot in
            BarMark(x: .value(props.xLabel ?? "", dot.x), yStart: .value("", dot.to == nil ? 0 : dot.y), yEnd: .value(line.name, dot.to ?? dot.y), width: .fixed(barWidth))
                .position(by: .value("", String(line.id)))
                .cornerRadius(min(8, barWidth / 2))
                .foregroundStyle(Shades.color(line.id))
                .annotation(position: .top, spacing: 5) {
                    if writesValues, !isBare { Text(dot.to.map { "\(number(dot.y)) – \(number($0))" } ?? number(dot.y)).type(Tokens.tCaption).monospacedDigit() }
                }
        }
    }

    /// 柱子不多时也不画成一大块;从低到高的一段更细,像一粒胶囊。
    private var barWidth: CGFloat {
        let room = (isBare ? 150 * zoom : isCompact ? 280 : 540) / CGFloat(max(1, guide.count * lines.count)), isRange = guide.contains { $0.to != nil }
        return min(isRange ? 16 : isBare ? 14 * zoom : 34, room * 0.62)
    }

    private func dots(_ line: PlotLine<X>) -> some ChartContent {
        ForEach(line.dots) { dot in
            PointMark(x: .value(props.xLabel ?? "", dot.x), y: .value(line.name, dot.y)).symbolSize(props.mark == .point ? 60 : 34).foregroundStyle(Shades.color(line.id))
        }
    }

    private func stroke(_ line: PlotLine<X>) -> some ChartContent {
        ForEach(line.dots) { dot in
            LineMark(x: .value(props.xLabel ?? "", dot.x), y: .value(line.name, dot.y), series: .value("", line.id))
                .interpolationMethod(.monotone)
                .lineStyle(Self.pen(line.id))
                .foregroundStyle(Shades.color(line.id))
        }
    }

    private func band(_ line: PlotLine<X>) -> some ChartContent {
        ForEach(line.dots) { dot in
            AreaMark(x: .value(props.xLabel ?? "", dot.x), yStart: .value("", dot.to == nil ? 0 : dot.y), yEnd: .value(line.name, dot.to ?? dot.y), series: .value("", line.id))
                .interpolationMethod(.monotone)
                .foregroundStyle(LinearGradient(colors: [Tokens.ink.opacity(line.id == 0 ? 0.3 : 0.14), Tokens.ink.opacity(0.03)], startPoint: .top, endPoint: .bottom))
        }
    }

    private func level(_ line: PlotProps.Line) -> some ChartContent {
        RuleMark(y: .value(line.label ?? "", model.state.number(line.value)))
            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            .foregroundStyle(Tokens.ink.opacity(0.6))
            .annotation(position: .top, alignment: .leading, spacing: 3) { if let label = line.label { Text(label).type(Tokens.tCaption) } }
    }

    @ChartContentBuilder
    private func crosshair(_ dot: PlotLine<X>.Dot) -> some ChartContent {
        if props.mark != .bar { RuleMark(x: .value("", dot.x)).lineStyle(StrokeStyle(lineWidth: 1)).foregroundStyle(Tokens.ink.opacity(0.35)) }
    }

    // MARK: 指着看

    private func pointer(_ proxy: ChartProxy) -> some View {
        GeometryReader { geometry in
            let plot = proxy.plotFrame.map { geometry[$0] } ?? .zero
            Rectangle().fill(.clear).contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let place): pointed = nearest(place.x - plot.minX, proxy)
                    case .ended: pointed = nil
                    }
                }
            if !writesValues, let pointed, guide.indices.contains(pointed), let x = proxy.position(forX: guide[pointed].x) {
                bubble(guide[pointed]).modifier(Inside(x: plot.minX + x, width: geometry.size.width)).allowsHitTesting(false)
            }
        }
    }

    private func nearest(_ x: CGFloat, _ proxy: ChartProxy) -> Int? {
        guide.indices.min { abs((proxy.position(forX: guide[$0].x) ?? .infinity) - x) < abs((proxy.position(forX: guide[$1].x) ?? .infinity) - x) }
    }

    private func bubble(_ dot: PlotLine<X>.Dot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(write(dot.x)).type(Tokens.tCaption, Tokens.textOnInk2)
            ForEach(lines) { line in
                if let here = line.dots.first(where: { $0.x == dot.x }) {
                    Text((line.name.isEmpty ? "" : line.name + " ") + number(here.y) + (here.to.map { " – " + number($0) } ?? "")).type(Tokens.tLabel, Tokens.textOnInk)
                }
            }
        }
        .monospacedDigit()
        .fixedSize()
        .padding(.horizontal, Tokens.s3).padding(.vertical, 7)
        .background(Tokens.ink, in: SoftRect(radius: 12))
    }
}

/// 跟着 `x` 走,可是不出图的边。
private struct Inside: ViewModifier {
    @State private var own: CGFloat = 0
    var x: CGFloat
    var width: CGFloat

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { own = $0 }
            .offset(x: min(max(0, x + 10 + own > width ? x - 10 - own : x + 10), max(0, width - own)))
    }
}

/// 一行一条:左边是名字,中间是长短,右边是数。
private struct BarRows: View {
    var dots: [PlotLine<String>.Dot]
    var unit: String?

    var body: some View {
        let most = max(dots.map(\.y).max() ?? 0, .ulpOfOne)
        VStack(alignment: .leading, spacing: Tokens.s4) {
            ForEach(dots) { dot in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: Tokens.s3) {
                        Text(dot.x).type(Tokens.tBody).wrapsFully()
                        Spacer(minLength: 0)
                        Text(ScreenState.written(dot.y, unit: unit)).type(Tokens.tLabel).monospacedDigit()
                    }
                    Track(fraction: dot.y / most, height: 9)
                }
                .accessibilityElement(children: .combine)
                .appearsWhole()
            }
        }
    }
}

/// 各占多少。
private struct RingPlot: View {
    @Environment(\.isCompact) private var isCompact
    @Environment(\.zoom) private var zoom
    var dots: [PlotLine<String>.Dot]
    var unit: String?
    var isBare: Bool

    var body: some View {
        let layout = isCompact ? AnyLayout(VStackLayout(spacing: Tokens.s5)) : AnyLayout(HStackLayout(spacing: Tokens.s7)), side = isBare ? 84 * zoom : 168
        layout {
            Chart(dots) { dot in
                SectorMark(angle: .value(dot.x, max(0, dot.y)), innerRadius: .ratio(0.7), angularInset: 1.5).cornerRadius(5).foregroundStyle(Shades.color(dot.id)).accessibilityHidden(true)
            }
            .frame(width: side, height: side)
            if !isBare {
                VStack(spacing: 10) {
                    ForEach(dots) { dot in
                        HStack(alignment: .firstTextBaseline, spacing: Tokens.s3) {
                            Circle().fill(Shades.color(dot.id)).frame(width: 9, height: 9)
                            Text(dot.x).wrapsFully()
                            Spacer(minLength: 0)
                            Text(ScreenState.written(dot.y, unit: unit)).monospacedDigit().contentTransition(.numericText())
                        }
                        .type(Tokens.tBody)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// 两个变量的曲面,可以转着看。
private struct SurfaceView: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isCompact
    @Environment(\.zoom) private var zoom
    @State private var pose: Chart3DPose = .default
    var props: PlotProps
    var isBare: Bool

    var body: some View {
        let from = props.from ?? -5, until = props.until ?? 5, reach = isCompact && !isBare ? 0.64 : 0.8
        if let surface = props.series.first?.formula.flatMap(model.state.surface) {
            let heights = Self.heights(surface, from, until)
            Chart3D {
                SurfacePlot(x: "x", y: "z", z: "y", function: surface)
                    // 低的深,高的浅。
                    .foregroundStyle(.heightBased(Gradient(colors: [Tokens.ink, Color(white: 0.55), .white])))
            }
            // 系统画得很小,四周空着一大圈,所以撑大一些;手机上左边要留出刻度的地方。
            .chartXScale(domain: from...until, range: -reach...reach)
            .chartYScale(domain: heights, range: -reach * 0.62...reach * 0.62)
            .chartZScale(domain: from...until, range: -reach...reach)
            .chartXAxisLabel("x").chartYAxisLabel("z").chartZAxisLabel("y")
            // 手表上写不下刻度。
            .chartXAxis(isBare ? .hidden : .automatic).chartYAxis(isBare ? .hidden : .automatic).chartZAxis(isBare ? .hidden : .automatic)
            .chart3DPose($pose)
            .frame(height: isBare ? 90 * zoom : isCompact ? 280 : 340)
            .accessibilityLabel(props.yLabel ?? props.series.first?.name ?? "")
        }
    }

    /// 最低到最高。
    private static func heights(_ surface: (Double, Double) -> Double, _ from: Double, _ until: Double) -> ClosedRange<Double> {
        let steps = (0...24).map { from + (until - from) * Double($0) / 24 }
        let values = steps.flatMap { x in steps.map { surface(x, $0) } }.filter(\.isFinite)
        guard let low = values.min(), let high = values.max(), high > low else { return -1...1 }
        return low...high
    }
}
