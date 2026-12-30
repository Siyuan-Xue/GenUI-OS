import GenUICore
import SwiftUI

/// 什么也没要的时候:没有应用,也不是一个可以回去的地方,只是 GenUI 猜接下来要什么。
/// 问候和日期直接写在壁纸上,下面是做过的事,一件一张卡片,放不下就往上滑。刚开始用时,写几句可以说的话。
/// 戴着眼镜时更少:最要紧的三张卡片,没有就只写一句可以说的话。
struct HomePage: View {
    @Environment(\.screenLayout) private var layout
    @Environment(\.scenery) private var scenery
    var home: Home

    var body: some View {
        let isRoom = scenery.isRoom
        VStack(alignment: .leading, spacing: 0) {
            if !isRoom { Greeting(size: layout == .compact ? Tokens.tDisplay.size : 52, isEnglish: home.isEnglish).padding(.bottom, layout == .compact ? 26 : 34) }
            // 屏幕上能有几十张,滑到了才画;房间里要先知道一共多高,才能对着眼睛摆。
            if isRoom { VStack(spacing: Tokens.s3) { cards(home.worn) } } else { LazyVStack(spacing: Tokens.s3) { cards(home.cards) } }
            if !isRoom, !home.ideas.isEmpty { Ideas(ideas: home.ideas).padding(.top, home.cards.isEmpty ? 0 : Tokens.s5).transition(.opacity) }
        }
    }

    private func cards(_ entries: [Home.Entry]) -> some View { ForEach(entries) { HomeCard(entry: $0).transition(.opacity) } }
}

/// 几句可以说的话。点一下和说了一样,马上就办。
private struct Ideas: View {
    @Environment(AppModel.self) private var model
    var ideas: [Home.Entry]

    var body: some View {
        GlassEffectContainer(spacing: Tokens.s2) {
            VStack(alignment: .leading, spacing: Tokens.s3) {
                ForEach(ideas) { idea in
                    Button { model.open(idea) } label: {
                        Text(idea.title).type(Tokens.tBody).lineLimit(1).minimumScaleFactor(0.8)
                            .padding(.horizontal, Tokens.s5)
                            .frame(height: 46)
                            .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .glass(Capsule(style: .continuous), isInteractive: true)
                }
            }
        }
    }
}

/// 早上好,和今天的日期。直接写在壁纸上。平时说哪种语言,就用哪种。
struct Greeting: View {
    @Environment(AppModel.self) private var model
    @Environment(\.zoom) private var zoom
    var size: CGFloat
    var date = Tokens.tLabel
    var isEnglish: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.1 * zoom) {
            Text(Day.greeting(model.now, isEnglish: isEnglish)).font(Tokens.tDisplay.font(size: size * zoom, latin: isEnglish)).tracking(isEnglish ? 0 : size * 0.02 * zoom).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Text(Day.today(model.now, isEnglish: isEnglish)).font(date.font(size: date.size * zoom))
        }
        .onWall()
        .accessibilityElement(children: .combine)
    }
}

/// 做过的一件事,点一下就打开。底下放不全的那张先露出一截玻璃,看得出还有;字还是整行才出现。
private struct HomeCard: View {
    @Environment(AppModel.self) private var model
    var entry: Home.Entry

    var body: some View {
        Button { model.open(entry) } label: {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.s3) {
                EntryMark(entry: entry)
                VStack(alignment: .leading, spacing: 5) {
                    Text(entry.title).type(TypeToken(size: 20, weight: .semibold, lineHeight: 1.3, face: .cn)).wrapsFully().appearsWhole()
                    if let detail = entry.detail { TwoLines(text: detail).monospacedDigit().appearsWhole() }
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 22)
            .padding(.vertical, Tokens.s5)
            .contentShape(SoftRect.card)
        }
        .buttonStyle(.plain)
        .glass(SoftRect.card, isInteractive: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// 卡片上的那一句。一行放不下时,先在最后一个间隔号处换行:定下来的一行,还差什么另起一行,词不拆开。
private struct TwoLines: View {
    var text: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(text).type(Tokens.tLabel).lineLimit(1).fixedSize()
            Text(text.range(of: " · ", options: .backwards).map { text.replacingCharacters(in: $0, with: "\n") } ?? text).type(Tokens.tLabel).wrapsFully()
        }
    }
}

/// 前面的小记号:已经办好的打勾,一件大事画一圈办好了几成,正在画的一明一暗。其余的没有。
struct EntryMark: View {
    @Environment(\.zoom) private var zoom
    var entry: Home.Entry

    var body: some View {
        switch entry.reason {
        case .ahead, .done: Image(systemName: "checkmark.circle.fill").symbol(17, .medium).foregroundStyle(Tokens.ink).appearsWhole().accessibilityHidden(true)
        case .goal(let done):
            Circle().stroke(Tokens.ink.opacity(0.22), lineWidth: 2.5 * zoom)
                .overlay { Circle().trim(to: done).stroke(Tokens.ink, style: StrokeStyle(lineWidth: 2.5 * zoom, lineCap: .round)).rotationEffect(.degrees(-90)) }
                .frame(width: 14 * zoom, height: 14 * zoom)
                .alignmentGuide(.firstTextBaseline) { [zoom] in $0[.bottom] - 1 * zoom }
                .appearsWhole()
                .accessibilityHidden(true)
        case .working: AgentDot().appearsWhole()
        default: EmptyView()
        }
    }
}

/// 主屏幕底边的一排小按钮:接下来可能要的,最多三个。
struct PillRow: View {
    @Environment(AppModel.self) private var model
    var pills: [Home.Entry]
    var glass: Namespace.ID

    var body: some View {
        HStack(spacing: Tokens.s2) {
            ForEach(pills) { pill in
                Button { model.open(pill) } label: {
                    Text(pill.title).type(Tokens.tLabel).lineLimit(1)
                        .padding(.horizontal, Tokens.s4)
                        .frame(maxWidth: 180)
                        .frame(height: 36)
                        .fixedSize(horizontal: true, vertical: false)
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .glass(Capsule(style: .continuous), isInteractive: true)
                .glassEffectID(pill.id, in: glass)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
