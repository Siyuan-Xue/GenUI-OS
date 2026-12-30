import GenUICore
import SwiftUI

// 五种设备当一台用:在一种设备上看到哪里,换一种设备就从那里接着看。
// 看到哪里记在 `AppModel.spot`,用的是 `Glance` 的编号。手表和眼镜一条一条地翻,编号现成;
// 电脑、平板、手机是一整页,下面这几样量出每一条在页面上的位置,停下来时记住,换过来时滚到那里。

extension AppModel.Spot {
    /// 换了设备,同一条内容在这里排在第几:编号一样的,没有就找它所在的那一块,或者它里面的第一条。
    static func find(_ item: String, in ids: [String]) -> Int? {
        ids.firstIndex(of: item)
            ?? ids.indices.filter { item.hasPrefix(ids[$0] + "/") }.max { ids[$0].count < ids[$1].count }
            ?? ids.firstIndex { $0.hasPrefix(item + "/") }
    }

    /// 视线停在屏幕往下三成的地方。
    static let sight = UnitPoint(x: 0.5, y: 0.3)
}

/// 一页里每一条的位置。只在停下来时看一眼,不用观察。
@MainActor
final class PageMap {
    nonisolated static let space = "page"
    var middles: [String: CGFloat] = [:]

    /// 离 `line` 最近的一条。`ids`:手表和眼镜上也有的那些,别的不算。
    func nearest(to line: CGFloat, among ids: [String]) -> String? {
        middles.filter { AppModel.Spot.find($0.key, in: ids) != nil }.min { abs($0.value - line) < abs($1.value - line) }?.key
    }
}

private struct PageMapKey: EnvironmentKey { static let defaultValue: PageMap? = nil }

extension EnvironmentValues {
    var pageMap: PageMap? {
        get { self[PageMapKey.self] }
        set { self[PageMapKey.self] = newValue }
    }
}

extension View {
    /// 这是哪一条,编号和 `Glance` 的一样。
    func spot(_ id: String) -> some View { modifier(SpotMark(id: id)) }

    /// 整页滚动的地方:换设备时接着看,停下来时记住看到哪里。
    func keepsSpot(of screen: ScreenModel) -> some View { modifier(SpotKeeper(screen: screen)) }
}

private struct SpotMark: ViewModifier {
    @Environment(\.pageMap) private var map
    var id: String

    func body(content: Content) -> some View {
        content.id(id)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(PageMap.space)).midY } action: { map?.middles[id] = $0 }
            .onDisappear { map?.middles[id] = nil }
    }
}

private struct SpotKeeper: ViewModifier {
    @Environment(AppModel.self) private var app
    @State private var map = PageMap()
    var screen: ScreenModel

    func body(content: Content) -> some View {
        ScrollViewReader { reader in
            content
                .environment(\.pageMap, map)
                .onAppear {
                    guard let spot = app.spot, spot.screen == screen.id else { return }
                    reader.scrollTo(spot.item, anchor: AppModel.Spot.sight)
                }
                .onScrollPhaseChange { _, phase, context in
                    guard phase == .idle, screen.phase == .ready else { return }
                    let page = context.geometry, top = page.contentOffset.y + page.contentInsets.top
                    let height = page.containerSize.height - page.contentInsets.top - page.contentInsets.bottom
                    guard top > 1 else { return app.look(at: nil) }
                    guard let item = map.nearest(to: top + height * AppModel.Spot.sight.y, among: screen.state.glances.map(\.id)) else { return }
                    app.look(at: item)
                }
        }
    }
}
