import GenUICore
import SwiftUI

/// 手表的整块屏幕:上面是时间和短标题,中间一列可以滚动的短内容,最下面是主要按钮。
/// 按住表冠下面的 Agent 键说话,点表冠把眼前的收起来,滚动就是转表冠。
struct WatchFace: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var home: Home
    var screen: ScreenModel?
    var confirmation: ScreenState.Confirmation?
    var isComposing = false

    var body: some View {
        OnWallpaper {
            Group {
                if isComposing { WatchComposer(text: screen?.text ?? home.text) } else if let screen { WatchScreen().showing(screen) } else { WatchHome(home: home) }
            }
            .transition(.opacity)
            .disabled(confirmation != nil)
            .accessibilityHidden(confirmation != nil)
            if let confirmation, let screen {
                WatchConfirmation(content: ConfirmationText(confirmation, screen.text), text: screen.text)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background { WatchArrows() }
    }

    /// 卡片从 42 点开始,左右各留 12。
    nonisolated static let top: CGFloat = 42
    nonisolated static let margin: CGFloat = 12
}

/// 键盘的上下键和转表冠一样。
private struct WatchArrows: View {
    var body: some View {
        KeyPress(.upArrow) { WatchList.scroll(by: -90, isAnimated: true) }
        KeyPress(.downArrow) { WatchList.scroll(by: 90, isAnimated: true) }
    }
}

/// 主屏幕:问候和日期,下面一行一件事。和手机上的是同一份。
private struct WatchHome: View {
    @Environment(\.zoom) private var zoom
    @Environment(AppModel.self) private var model
    var home: Home

    var body: some View {
        WatchPage(title: "", spots: home.entries.map(\.id)) {
            Greeting(size: 27, date: WatchText.small, isEnglish: home.isEnglish).padding(.horizontal, 8 * zoom).padding(.bottom, 3 * zoom)
            ForEach(home.entries) { entry in
                Button { model.open(entry) } label: {
                    WatchPanel(peeks: true) {
                        HStack(alignment: .firstTextBaseline, spacing: 7 * zoom) {
                            EntryMark(entry: entry)
                            VStack(alignment: .leading, spacing: 3 * zoom) {
                                Text(entry.title).type(WatchText.long).lineLimit(2).appearsWhole()
                                if let detail = entry.detail { Facts(text: detail, token: WatchText.small).appearsWhole() }
                            }
                            .multilineTextAlignment(.leading)
                        }
                    }
                }
                .buttonStyle(PressStyle())
                .id(entry.id)
            }
        }
    }
}

/// 正在说。字写在表盘上,说完就发。没有在听时还有话,是没办成还回来的,带着发送和取消。
private struct WatchComposer: View {
    @Environment(\.zoom) private var zoom
    @Environment(AppModel.self) private var model
    var text: SystemText

    var body: some View {
        let listener = model.listener, note = InputNote.current(model, text), hasDraft = !model.words.isEmpty || !model.photos.isEmpty
        WatchPage(title: "", anchor: .bottom) {
            WatchPanel {
                if !model.words.isEmpty { Text(model.words).type(Glance.weight(model.words) > 18 ? WatchText.long : WatchText.title).wrapsFully() }
                if !model.photos.isEmpty {
                    HStack(spacing: 5 * zoom) {
                        ForEach(Array(model.photos.enumerated()), id: \.element.id) { index, photo in
                            // 一张大一些;最多四张,一排放得下。
                            let size = CGSize(width: model.photos.count == 1 ? 84 : 32, height: model.photos.count == 1 ? 62 : 32)
                            Image(nsImage: photo.image).resizable().scaledToFill().frame(width: size.width * zoom, height: size.height * zoom).clipShape(SoftRect(radius: 10 * zoom))
                                .accessibilityLabel(text.photo(index + 1))
                        }
                    }
                    .padding(.top, model.words.isEmpty ? 0 : 7 * zoom)
                    .appearsWhole()
                }
                // 声音的起伏在字的下面:说完它没有了,字不会跳。
                if listener.isOn || note != nil {
                    HStack(spacing: 8 * zoom) {
                        if listener.isOn { LevelBars(level: listener.phase == .listening ? listener.level : 0, height: 16, color: Tokens.ink) }
                        if let note { Text(note.words).type(WatchText.small).monospacedDigit().wrapsFully() }
                    }
                    .padding(.top, hasDraft ? 6 * zoom : 0)
                }
            }
        } bottom: {
            HStack(spacing: 8 * zoom) {
                if !listener.isOn {
                    Button(action: model.discardDraft) {
                        Group {
                            if hasDraft { Label(text.cancel, systemImage: "xmark").labelStyle(.iconOnly).symbol(14, .semibold) } else { Text(text.fine).type(WatchText.long) }
                        }
                        .inked(Tokens.text1)
                        .frame(maxWidth: hasDraft ? 38 * zoom : .infinity).frame(height: 38 * zoom)
                        .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(PressStyle())
                    .glass(Capsule(style: .continuous))
                    .keyboardShortcut(.cancelAction)
                    if hasDraft {
                        Button(text.send, action: model.ask).buttonStyle(InkButtonStyle(height: 38)).keyboardShortcut(.defaultAction)
                    }
                }
            }
            .padding(.horizontal, WatchFace.margin * zoom)
            .padding(.top, 9 * zoom)
            .padding(.bottom, 14 * zoom)
        }
    }
}

/// 手表上的字号。
enum WatchText {
    static let title = TypeToken(size: 18, weight: .semibold, lineHeight: 1.25, face: .cn)
    /// 长一些的标题。
    static let long = TypeToken(size: 15, weight: .semibold, lineHeight: 1.28, face: .cn)
    static let small = TypeToken(size: 12, weight: .medium, lineHeight: 1.3, face: .cn)
    static let note = TypeToken(size: 11, weight: .medium, lineHeight: 1.3, face: .cn)
}

/// 手表上的一张玻璃卡片。
private struct WatchPanel<Content: View>: View {
    @Environment(\.zoom) private var zoom
    /// 第一行还放不下时,先露出一截玻璃:主屏幕上看得出下面还有。
    var peeks = false
    @ViewBuilder var content: Content

    var body: some View {
        if peeks { panel } else { panel.appearsWithFirstLine() }
    }

    private var panel: some View {
        let shape = SoftRect(radius: 30 * zoom)
        return VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, WatchPanelSize.side * zoom)
            .padding(.top, 13 * zoom)
            .padding(.bottom, 12 * zoom)
            .glass(shape)
            .contentShape(shape)
    }
}

private enum WatchPanelSize {
    static let side: CGFloat = 15
    /// 卡片里一行字有多宽。
    static let text: CGFloat = 200 - 2 * (WatchFace.margin + side)
}

/// 时间和短标题在上面,下面一列内容。
private struct WatchPage<Content: View, Bottom: View>: View {
    @Environment(\.zoom) private var zoom
    @Environment(AppModel.self) private var app
    @State private var top: String?
    var title: String
    /// 内容放不下时,先看哪一头。
    var anchor: UnitPoint
    /// 能停在哪几条上,从上到下。
    var spots: [String]
    var content: Content
    var bottom: Bottom
    private var hasButton: Bool { Bottom.self != EmptyView.self }

    init(title: String, anchor: UnitPoint = .top, spots: [String] = [], @ViewBuilder content: () -> Content, @ViewBuilder bottom: () -> Bottom = { EmptyView() }) {
        (self.title, self.anchor, self.spots, self.content, self.bottom) = (title, anchor, spots, content(), bottom())
    }

    var body: some View {
        let fade = hasButton ? 4 * zoom : 0
        ScrollView {
            VStack(alignment: .leading, spacing: 8 * zoom) { content }
                .environment(\.bottomFade, fade)
                .scrollTargetLayout()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, WatchFace.margin * zoom)
                .padding(.bottom, 14 * zoom)
        }
        .scrollIndicators(.hidden)
        .defaultScrollAnchor(anchor, for: .initialOffset)
        .defaultScrollAnchor(anchor, for: .sizeChanges)
        .scrollPosition(id: $top, anchor: .top)
        .onAppear { if let spot = app.spot, spot.screen == app.current?.id, let index = AppModel.Spot.find(spot.item, in: spots), index > 0 { top = spots[index] } }
        .onChange(of: top) { if let top, spots.contains(top) { app.look(at: top) } }
        .scrollEdgeEffectHidden(true, for: .all)
        .overlay { ScrollEdges(top: 3 * zoom, bottom: fade, isTopInside: true) }
        .safeAreaInset(edge: .top, spacing: 0) { header }
        // 没有按钮时也留一条看不见的线:空的视图会让上面的列表以为底下全被占了。
        .safeAreaInset(edge: .bottom, spacing: 0) { ZStack { Color.clear.frame(height: 0); bottom } }
    }

    /// 左边是这个界面的短名字,右边是时间。
    private var header: some View {
        HStack(spacing: 6 * zoom) {
            Text(title).type(TypeToken(size: 13, weight: .semibold, lineHeight: 1.2, face: .cn), ink(from: 24, to: 96)).lineLimit(1).minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader).accessibilityHidden(title.isEmpty)
            Spacer(minLength: 0)
            Clock().type(TypeToken(size: 16, weight: .semibold, lineHeight: 1, face: .cn), ink(from: 110, to: 160)).fixedSize()
        }
        .padding(.leading, 26 * zoom)
        .padding(.trailing, 44 * zoom)
        .padding(.top, 10 * zoom)
        .frame(height: WatchFace.top * zoom)
    }

    /// 直接写在壁纸上的字:壁纸浅就用墨黑,深就用白。
    private func ink(from left: CGFloat, to right: CGFloat) -> Color {
        Wallpaper.isDark(in: CGRect(x: left, y: 14, width: right - left, height: 24), of: DeviceTokens.watch.screen.size, crop: Device.watch.wallCrop) ? Tokens.textOnInk : Tokens.text1
    }
}

private struct WatchScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(ScreenModel.self) private var model
    @Environment(\.zoom) private var zoom

    var body: some View {
        if case .failed(let problem) = model.phase {
            WatchPage(title: "") {
                explain(problem)
            }
        } else if model.phase == .waiting || model.phase == .changing {
            WatchPage(title: "") {
                WatchPanel {
                    Text(model.saying).type(WatchText.long).lineLimit(5)
                    HStack(spacing: 6 * zoom) {
                        AgentDot()
                        Text(model.text.working).type(WatchText.small)
                    }
                    .padding(.top, 9 * zoom)
                    CardButton(title: model.text.stop, action: app.stop).keyboardShortcut(.cancelAction).padding(.top, 9 * zoom)
                }
            }
        } else {
            let glances = model.state.glances, isBrief = model.state.blueprint.brief != nil
            // 全都放得下才用大字,一屏里不忽大忽小。
            let isShort = glances.allSatisfy { Glance.weight($0.title) * WatchText.title.size <= WatchPanelSize.text - ($0.symbol(text: model.text) == nil ? 0 : WatchCard.symbolWidth) }
            WatchPage(title: model.state.blueprint.name, spots: glances.map(\.id)) {
                ForEach(glances) { glance in
                    let index = glances.firstIndex { $0.id == glance.id } ?? 0
                    let isNewSection = index == 0 || glances[index - 1].section != glance.section
                    WatchCard(glance: glance, label: glance.kind == .guess ? model.text.myGuess : isBrief ? glance.detail : isNewSection ? glance.section : nil, detail: isBrief ? nil : glance.detail, title: isShort ? WatchText.title : WatchText.long).id(glance.id)
                }
                .allowsHitTesting(model.phase == .ready)
            } bottom: {
                if model.phase == .ready, model.state.blueprint.primaryButton != nil {
                    PrimaryButton(height: 38)
                        .padding(.horizontal, WatchFace.margin * zoom)
                        .padding(.top, 5 * zoom)
                        .padding(.bottom, 12 * zoom)
                }
            }
        }
    }

    @ViewBuilder
    private func explain(_ problem: ScreenModel.Problem) -> some View {
        WatchPanel {
            Text(model.text.explain(problem)).type(WatchText.long).wrapsFully()
            RetryButton().padding(.top, 10 * zoom)
        }
    }
}

/// 一条短内容一张卡片。能选的点一下就选上。
private struct WatchCard: View {
    @Environment(AppModel.self) private var app
    @Environment(ScreenModel.self) private var model
    @Environment(\.zoom) private var zoom
    var glance: Glance
    /// 标题上面的小字:一组的名字,或者什么时候。
    var label: String?
    var detail: String?
    var title: TypeToken

    static let symbolWidth: CGFloat = 23

    var body: some View {
        if glance.kind == .timer {
            // 走着的时候,每半秒看一眼走到哪里了。
            TimelineView(.animation(minimumInterval: 0.5, paused: !model.state.isTicking())) { _ in
                button(model.state.glances.first { $0.id == glance.id } ?? glance)
            }
        } else { button(glance) }
    }

    @ViewBuilder
    private func button(_ glance: Glance) -> some View {
        if let choice = glance.choice {
            Button { model.update(at: glance.id) { $0.pick(choice) } } label: { card(glance) }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(glance.isOn ? .isSelected : [])
        } else if let act = app.act(on: glance) {
            Button(action: act) { card(glance) }.buttonStyle(PressStyle())
        } else {
            card(glance)
        }
    }

    private func card(_ glance: Glance) -> some View {
        WatchPanel {
            if let picture = model.state.picture(at: glance.id) { WatchPicture(component: picture).appearsPartly().padding(.bottom, 8 * zoom) }
            if let paint = glance.paint {
                SoftRect(radius: 14 * zoom).fill(paint.color).overlay { SoftRect(radius: 14 * zoom).strokeBorder(Tokens.ink.opacity(0.12)) }.frame(height: 34 * zoom).appearsPartly().padding(.bottom, 8 * zoom).accessibilityHidden(true)
            }
            let symbol = glance.symbol(text: model.text), color = glance.isWarning ? Tokens.warning : Tokens.text1, guesses = glance.isWritten ? model.state.guesses : []
            VStack(alignment: .leading, spacing: 3 * zoom) {
                // 小标题和标题一起出现:只露出"推荐"两个字没有用。
                VStack(alignment: .leading, spacing: 3 * zoom) {
                    if let label { Text(label).type(WatchText.small).wrapsFully() }
                    HStack(alignment: .top, spacing: Tokens.s2 * zoom) {
                        if let symbol {
                            Image(systemName: symbol).symbol(14, .medium).frame(width: 15 * zoom, height: title.size * 1.25 * zoom).foregroundStyle(color)
                                .contentTransition(.symbolEffect(.replace))
                                .accessibilityHidden(true)
                        }
                        GuessedText(text: glance.title, guesses: guesses, token: title, color: color).wrapsFully()
                    }
                }
                .appearsWhole()
                Group {
                    if let detail { Facts(text: detail, token: WatchText.small, guesses: guesses).appearsWhole() }
                    if let note = glance.kind == .guess ? model.text.sayWrong : glance.note { Text(note).type(WatchText.note).wrapsFully().appearsWhole() }
                    if glance.shownValue != nil || glance.badge != nil {
                        HStack(spacing: 6 * zoom) {
                            if let value = glance.shownValue { Text(value).type(WatchText.long).contentTransition(.numericText()) }
                            if let badge = glance.badge {
                                Text(badge).type(WatchText.small)
                            }
                        }
                        .appearsWhole()
                    }
                }
                .padding(.leading, symbol == nil ? 0 : Self.symbolWidth * zoom)
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }
}

/// 画出来的几样在手表上也是画:只留线条,数写在下面。地图照原样,小一点。
private struct WatchPicture: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.zoom) private var zoom
    var component: Component

    var body: some View {
        switch model.state.resolved(component.kind) {
        case .plot(let props): PlotView(props: props, isBare: true)
        case .drawing(let props): DrawingView(props: props, limit: 150 * zoom)
        case .map(let props): MapView(id: component.id, props: props, isBare: true)
        default: EmptyView()
        }
    }
}

extension Glance {
    /// 前面的小图标:提醒的种类,或者选没选上。
    func symbol(text: SystemText) -> String? {
        switch (kind, choice) {
        case (.warning, _): "exclamationmark.triangle.fill"
        // 上面写着"我猜的"。
        case (.guess, _): nil
        case (.notice, _): "info.circle"
        case (.rating, _): "star.fill"
        case (_, .clearFilters): nil
        case (_, .timer): isOn ? "pause.fill" : "play.fill"
        case (_, .fold): isOn ? "chevron.up" : "chevron.down"
        case (_, .some): isOn ? "checkmark.circle.fill" : "circle"
        case (.step(.done), _): "checkmark.circle"
        case (.step(let state), _): value.map { "\($0).circle\(state == .current ? ".fill" : "")" }
        default: nil
        }
    }

    /// 要用户留意的,字换一种颜色。
    var isWarning: Bool { kind == .warning || kind == .guess }

    /// 一种颜色:写着编号的旁边,把它画出来。
    var paint: Paint? { kind == .fact && value?.first == "#" ? value.flatMap(Paint.init) : nil }

    /// 步骤的序号已经画成图标了。
    var shownValue: String? {
        if case .step = kind { return nil }
        return value
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1).scaleEffect(configuration.isPressed ? 0.98 : 1).animation(.micro, value: configuration.isPressed)
    }
}

/// 手表上的确认:墨黑铺满整块屏幕。
private struct WatchConfirmation: View {
    @Environment(AppModel.self) private var model
    @Environment(\.zoom) private var zoom
    var content: ConfirmationText
    var text: SystemText

    var body: some View {
        ZStack {
            Tokens.ink.ignoresSafeArea()
            if model.hasPassed {
                VStack(spacing: Tokens.s2 * zoom) {
                    Image(systemName: "checkmark").symbol(26, .medium).frame(width: 60 * zoom, height: 60 * zoom)
                        .overlay { Circle().strokeBorder(Tokens.textOnInk, lineWidth: 2 * zoom) }
                        .accessibilityHidden(true)
                    Text(content.done).type(WatchText.long, Tokens.textOnInk)
                }
                .inked(Tokens.textOnInk)
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            } else {
                ScrollView {
                    VStack(spacing: 5 * zoom) {
                        SpokenAnswer(purpose: content.purpose, text: text, token: WatchText.small)
                        if let amount = content.amount {
                            HStack(alignment: .firstTextBaseline, spacing: 2 * zoom) {
                                Text(amount.symbol).font(Tokens.tNumber.font(size: 18 * zoom))
                                Text(amount.number).font(Tokens.tNumber.font(size: 34 * zoom))
                                if let from = content.from { Text(from).type(WatchText.small, Tokens.textOnInk2) }
                            }
                            .inked(Tokens.textOnInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(content.spokenAmount).accessibilityAddTraits(.isStaticText)
                        }
                        ForEach(Array(content.lines.enumerated()), id: \.offset) { index, line in
                            Text(line).type(WatchText.small, content.hasParty && index == 0 ? Tokens.textOnInk : Tokens.textOnInk2).wrapsFully()
                        }
                        if let guesses = content.guesses {
                            HStack(alignment: .firstTextBaseline, spacing: 5 * zoom) {
                                GuessMark(size: 11)
                                Text(guesses).type(WatchText.small, Tokens.warningOnInk).wrapsFully()
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(text.myGuess) \(guesses)")
                        }
                        VStack(spacing: 2 * zoom) {
                            Button(content.action, action: model.pass).buttonStyle(PaperButtonStyle(height: 40))
                            Button(content.cancel, action: model.cancelConfirmation)
                                .buttonStyle(.plain)
                                .type(WatchText.long, Tokens.textOnInk)
                                .frame(height: 32 * zoom)
                                .keyboardShortcut(.cancelAction)
                        }
                        .padding(.top, 6 * zoom)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16 * zoom)
                    .padding(.top, 18 * zoom)
                    .padding(.bottom, 14 * zoom)
                }
                .scrollIndicators(.hidden)
                .scrollEdgeEffectHidden(true, for: .all)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}
