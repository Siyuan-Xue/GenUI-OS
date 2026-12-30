import GenUICore
import SwiftUI

/// 三种宽度。看的是设备屏幕的宽度,不是窗口的。理解条目,一张卡片,最多再加一张:手机和平板上从上到下一栏,电脑上两张并排。
enum ScreenLayout: Equatable {
    case compact, narrow, medium

    init(width: CGFloat) {
        self = width < 600 ? .compact : width < 900 ? .narrow : .medium
    }

    /// 两边至少留这么多。
    var margin: CGFloat {
        switch self {
        case .compact: Tokens.margin
        case .narrow: 34
        case .medium: Tokens.s7
        }
    }
    /// 这一栏最宽多少。电脑屏幕宽 1280,两边各留 300。
    static let columnWidth: CGFloat = 680
    /// 电脑上,第二张卡片放在第一张右边,这么宽:拖着左边的滑杆,看得到右边的数在变。
    static let sideWidth: CGFloat = 420
    var gap: CGFloat { self == .compact ? 14 : self == .narrow ? Tokens.s4 : 18 }
    var top: CGFloat { Tokens.s4 }
    /// 卡片四周和大标题。
    var padding: CGFloat { self == .compact ? Tokens.s5 : self == .narrow ? 30 : 34 }
    var titleSize: CGFloat { self == .compact ? 30 : self == .narrow ? Tokens.tDisplay.size : 46 }
    static let buttonWidth: CGFloat = 300
}

private struct LayoutKey: EnvironmentKey { static let defaultValue = ScreenLayout.medium }

extension EnvironmentValues {
    var screenLayout: ScreenLayout {
        get { self[LayoutKey.self] }
        set { self[LayoutKey.self] = newValue }
    }
}

/// 一个界面的几样东西。屏幕上是一栏,全都在里面;戴着眼镜看时分开摆(见 WornFace)。
struct ScreenParts: OptionSet {
    let rawValue: Int
    /// 理解条目。
    static let understanding = ScreenParts(rawValue: 1)
    /// 主要的那张卡片。原话、占位和没画成时的说明也算。
    static let main = ScreenParts(rawValue: 2)
    /// 第二张卡片。
    static let more = ScreenParts(rawValue: 4)
    static let all: ScreenParts = [.understanding, .main, .more]
}

/// 把一份图纸画成界面:上面是理解条目,下面是内容。
/// 还在生成的时候,先是用户的原话和占位,写好一部分就换上一部分。
struct ScreenPage: View {
    @Environment(ScreenModel.self) private var model
    var parts = ScreenParts.all

    var body: some View {
        if case .failed(let problem) = model.phase {
            if parts.contains(.main) { ProblemView(problem: problem) }
        } else if model.phase == .waiting {
            if parts.contains(.main) {
                GlassCard {
                    SpokenWords(words: model.asked, photos: model.photos, text: model.text)
                    PlaceholderLines()
                }
                .transition(.opacity)
            }
        } else {
            if parts.contains(.understanding) { UnderstandingRow(isStacked: parts == .understanding).appear(0).allowsHitTesting(model.phase == .ready) }
            // 画到一半时能看,不能点。
            Content(parts: parts).allowsHitTesting(model.phase == .ready)
        }
    }
}

/// 一屏的内容:主要的放进第一张卡片,旁边的和更多的合成第二张。不管模型分了多少块,都不会再多。
private struct Content: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.screenLayout) private var layout
    @Environment(\.isCompact) private var isCompact
    var parts: ScreenParts

    var body: some View {
        let state = model.state
        let others = state.top(in: .side) + state.top(in: .more), main = state.top(in: .main)
        let (first, second) = main.isEmpty ? (others, []) : (main, others)
        let isBeside = layout == .medium && parts == .all && !second.isEmpty
        let stack = isBeside ? AnyLayout(HStackLayout(alignment: .top, spacing: layout.gap)) : AnyLayout(VStackLayout(spacing: layout.gap))
        stack {
            if parts.contains(.main) {
                GlassCard {
                    ScreenTitle()
                    GuessNote()
                    Sections(components: first)
                    if first.isEmpty, model.isWorking { PlaceholderLines().transition(.opacity) }
                }
                .appear(1)
            }
            if parts.contains(.more), !second.isEmpty {
                GlassCard { Sections(components: second) }
                    // 窄的一栏,里面照手机那样排。
                    .environment(\.screenLayout, isBeside ? .narrow : layout)
                    .environment(\.isCompact, isBeside || isCompact)
                    .frame(width: isBeside ? ScreenLayout.sideWidth : nil)
                    .appear(2)
            }
        }
    }
}

extension ScreenModel {
    /// 有没有第二张卡片。
    var hasSecondCard: Bool { phase != .waiting && !state.top(in: .main).isEmpty && !(state.top(in: .side) + state.top(in: .more)).isEmpty }
}

private struct Sections: View {
    var components: [Component]

    var body: some View {
        ForEach(components) { ComponentView(component: $0).frame(maxWidth: .infinity, alignment: .leading).transition(.opacity) }
    }
}

/// 浮在壁纸上的一张玻璃卡片。里面什么都不再是玻璃。
struct GlassCard<Content: View>: View {
    @Environment(\.screenLayout) private var layout
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.s5) { content }
            .padding(layout.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glass(SoftRect.card)
            .appearsWithFirstLine()
    }
}

/// 卡片的开头:大标题。
private struct ScreenTitle: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.screenLayout) private var layout
    @Environment(\.isLatin) private var isLatin

    var body: some View {
        Text(model.state.resolve(model.state.blueprint.title))
            .font(Tokens.tDisplay.font(size: layout.titleSize, latin: isLatin))
            .tracking(isLatin ? 0 : layout.titleSize * 0.02)
            .inked(Tokens.text1, isLarge: true)
            .wrapsFully()
            .contentTransition(.opacity)
            .accessibilityAddTraits(.isHeader)
            .id(Glance.title)
    }
}
