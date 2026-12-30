import AppKit
import GenUICore
import SwiftUI

// 和时间有关的:计时,一天怎么过,一个月里的几天。

/// 走得动的计时。走到哪里了记在界面的状态里,所以换设备、收起来都还在走。
struct TimerView: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isCompact
    var id: String
    var props: TimerProps

    var body: some View {
        let clock = model.state.timers[id] ?? Clockwork()
        TimelineView(.animation(minimumInterval: 1 / 30, paused: clock.started == nil)) { context in
            let elapsed = clock.elapsed(clock.started == nil ? .now : context.date), now = props.reading(at: elapsed), isOn = clock.started != nil && !now.isDone
            let layout = isCompact || props.phases.count < 2 ? AnyLayout(VStackLayout(spacing: Tokens.s5)) : AnyLayout(HStackLayout(spacing: Tokens.s7))
            VStack(alignment: .leading, spacing: Tokens.s4) {
                if let label = props.label { SectionHeading(label) }
                layout {
                    VStack(spacing: Tokens.s4) {
                        dial(now)
                        HStack(spacing: Tokens.s2) {
                            CardButton(title: isOn ? model.text.pause : now.isDone ? model.text.again : elapsed > 0 ? model.text.goOn : model.text.go, symbol: isOn ? "pause.fill" : now.isDone ? "arrow.counterclockwise" : "play.fill", isOn: !isOn) { model.update(at: id) { $0.start(id, isOn: !isOn) } }
                            if elapsed > 0, !now.isDone { CardButton(title: model.text.reset, symbol: "arrow.counterclockwise") { model.update(at: id) { $0.timers[id] = Clockwork() } } }
                        }
                    }
                    if props.phases.count > 1 { plan(now, hasBegun: elapsed > 0) }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func dial(_ now: TimerProps.Reading) -> some View {
        let phase = props.phases.indices.contains(now.phase) ? props.phases[now.phase] : nil, clock = TimerProps.clock(now.seconds, countsUp: props.phases.isEmpty)
        return ProgressRing(fraction: props.phases.isEmpty ? 0 : now.isDone ? 1 : now.fraction, width: 9)
            .frame(width: 196, height: 196)
            .overlay {
                VStack(spacing: 3) {
                    if let title = phase?.title { Text(title).type(Tokens.tLabel).lineLimit(2).multilineTextAlignment(.center) }
                    if now.isDone { Image(systemName: "checkmark").symbol(40, .light).foregroundStyle(Tokens.ink).frame(height: 52) } else {
                        Text(clock).font(Tokens.tNumber.font(size: clock.count > 5 ? 38 : 50)).monospacedDigit().inked(Tokens.text1, isLarge: true).contentTransition(.identity)
                    }
                    if let rounds = props.rounds, rounds > 1 { Text(model.text.round(now.round, of: rounds)).type(Tokens.tCaption).monospacedDigit() }
                }
                .padding(.horizontal, 24)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)
    }

    /// 一段一段的安排。正在走的那一段是墨黑的。
    private func plan(_ now: TimerProps.Reading, hasBegun: Bool) -> some View {
        VStack(spacing: 2) {
            ForEach(Array(props.phases.enumerated()), id: \.offset) { index, phase in
                let isNow = index == now.phase && hasBegun && !now.isDone, isPast = now.isDone || index < now.phase
                HStack(spacing: Tokens.s3) {
                    Text(phase.title ?? String(index + 1)).type(Tokens.tBody, isNow ? Tokens.textOnInk : Tokens.text1).lineLimit(1)
                    Spacer(minLength: Tokens.s2)
                    if isPast { Image(systemName: "checkmark").symbol(11, .bold).foregroundStyle(Tokens.ink) } else {
                        Text(TimerProps.clock(Double(phase.seconds))).type(Tokens.tLabel, isNow ? Tokens.textOnInk : Tokens.text1).monospacedDigit()
                    }
                }
                .padding(.horizontal, Tokens.s4).frame(height: 34)
                .background { if isNow { Capsule(style: .continuous).fill(Tokens.ink) } }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: isCompact ? 300 : 220)
    }
}

/// 计时响一声。哪台设备在眼前、界面收没收起来都响。
@MainActor
final class Bell {
    static let shared = Bell()
    private var task: Task<Void, Never>?
    private var screen: String?

    /// 界面上动了一下:重新看看接下来什么时候响。
    func follow(_ model: ScreenModel) {
        guard model.state.nextBell(after: .now) != nil else {
            if screen == model.id { (screen, _) = (nil, task?.cancel()) }
            return
        }
        task?.cancel()
        screen = model.id
        task = Task { [weak model] in
            while let next = model?.state.nextBell(after: .now) {
                guard (try? await Task.sleep(for: .seconds(max(0, next.date.timeIntervalSinceNow)))) != nil, !Task.isCancelled else { return }
                NSSound(named: next.isLast ? "Glass" : "Tink")?.play()
                // 走完了的停下来,不算用户动的一步。
                if next.isLast { withAnimation(.glide) { model?.state.restTimers() } }
            }
        }
    }
}

/// 一天或者几天怎么过。新加的是墨黑的。
struct ScheduleView: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isCompact
    var id: String
    var props: ScheduleProps
    @Environment(\.screenLayout) private var layout
    /// 电脑上,一天的事比这么多就排成左右两列,从早到晚一眼看得全。平板的一屏放不下两列,分开了会看漏左边剩下的几件。
    private static let longest = 6

    var body: some View {
        let days = props.days, order = Dictionary(props.items.enumerated().map { ("\($1.day ?? "")|\($1.time)|\($1.title)", $0) }) { first, _ in first }
        VStack(alignment: .leading, spacing: Tokens.s6) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                VStack(alignment: .leading, spacing: Tokens.s3) {
                    if let date = day.day { Text(model.state.written(day: date)).type(Tokens.tTitle).appearsWhole().accessibilityAddTraits(.isHeader) }
                    let half = layout != .medium || day.items.count <= Self.longest ? day.items.count : (day.items.count + 1) / 2
                    HStack(alignment: .top, spacing: Tokens.s5) {
                        ForEach([day.items.prefix(half), day.items.dropFirst(half)].filter { !$0.isEmpty }, id: \.startIndex) { part in
                            VStack(alignment: .leading, spacing: Tokens.s3) {
                                ForEach(Array(part.enumerated()), id: \.offset) { _, item in
                                    row(item).spot("\(id)/\((order["\(item.day ?? "")|\(item.time)|\(item.title)"] ?? 0) + 1)").appearsWhole()
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                    }
                }
            }
        }
        .monospacedDigit()
    }

    private func row(_ item: ScheduleProps.Item) -> some View {
        let isNew = item.isNew == true, color = isNew ? Tokens.textOnInk : Tokens.text1
        return HStack(alignment: .top, spacing: Tokens.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.time).type(Tokens.tLabel).lineLimit(1).minimumScaleFactor(0.7)
                if let end = item.end { Text(end).type(Tokens.tCaption).lineLimit(1).minimumScaleFactor(0.7) }
            }
            .frame(width: 50, alignment: .leading)
            .padding(.top, 11)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if let symbol = Symbols.find(item.symbol) { Image(systemName: symbol).symbol(Symbols.size(symbol, 14, in: 20), .medium).foregroundStyle(isNew ? Tokens.textOnInk : Tokens.ink).frame(width: 20).accessibilityHidden(true) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title).type(Tokens.tLabel, color).wrapsFully()
                    if let detail = item.detail { Text(detail).type(Tokens.tCaption, isNew ? Tokens.textOnInk2 : Tokens.text1).wrapsFully() }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(isNew ? Tokens.ink : .white.opacity(0.5), in: SoftRect(radius: 16))
        }
        .accessibilityElement(children: .combine)
    }
}

/// 一个月。有记号的日子是墨黑的圆,记号的名字写在下面。
struct MonthView: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.locale) private var locale
    @Environment(\.isLatin) private var isLatin
    var id: String
    var props: MonthProps

    var body: some View {
        if let first = CalendarProps.date(props.month + "-01"), let count = calendar.range(of: .day, in: .month, for: first)?.count {
            // 中文的一周从周一开始,英文的从周日开始。
            let start = isLatin ? 1 : 2, blank = (calendar.component(.weekday, from: first) - start + 7) % 7, marked = Dictionary(props.marks.map { ($0.day, $0) }) { first, _ in first }
            VStack(alignment: .leading, spacing: Tokens.s4) {
                Text(format(first, .dateTime.year().month(.wide))).type(Tokens.tTitle).accessibilityAddTraits(.isHeader)
                VStack(spacing: 5) {
                    HStack(spacing: 0) { ForEach(0..<7, id: \.self) { Text(weekday(($0 + start - 1) % 7)).type(Tokens.tCaption).frame(maxWidth: .infinity) } }.accessibilityHidden(true)
                    ForEach(0..<(blank + count + 6) / 7, id: \.self) { week in
                        HStack(spacing: 0) {
                            ForEach(0..<7, id: \.self) { column in
                                let day = week * 7 + column - blank + 1
                                if (1...count).contains(day) { cell(day, marked["\(props.month)-\(day < 10 ? "0" : "")\(day)"]) } else { Color.clear.frame(maxWidth: .infinity).frame(height: 34) }
                            }
                        }
                    }
                }
                .frame(maxWidth: 420)
                ForEach(props.marks.filter { $0.label != nil }, id: \.day) { mark in
                    HStack(alignment: .firstTextBaseline, spacing: Tokens.s3) {
                        Text(model.state.written(day: mark.day)).type(Tokens.tCaption).monospacedDigit().frame(width: 104, alignment: .leading)
                        Text(mark.label ?? "").type(Tokens.tBody).wrapsFully()
                    }
                    .accessibilityElement(children: .combine)
                    .spot("\(id)/\(mark.day)")
                    .appearsWhole()
                }
            }
        }
    }

    private func cell(_ day: Int, _ mark: MonthProps.Mark?) -> some View {
        Text(String(day)).type(Tokens.tLabel, mark == nil ? Tokens.text1 : Tokens.textOnInk).monospacedDigit()
            .frame(width: 34, height: 34)
            .background { if mark != nil { Circle().fill(Tokens.ink) } }
            .frame(maxWidth: .infinity)
            .accessibilityLabel([String(day), mark?.label].compactMap(\.self).joined(separator: ", "))
            .accessibilityAddTraits(mark == nil ? [] : .isSelected)
    }

    /// 图纸里的日子不带时区,都按同一个算。
    private var calendar: Calendar { var calendar = Calendar(identifier: .gregorian); calendar.timeZone = .gmt; return calendar }

    private func weekday(_ index: Int) -> String {
        var calendar = calendar
        calendar.locale = locale
        return calendar.veryShortStandaloneWeekdaySymbols[index]
    }

    private func format(_ date: Date, _ style: Date.FormatStyle) -> String {
        var style = style.locale(locale)
        style.timeZone = .gmt
        return date.formatted(style)
    }
}
