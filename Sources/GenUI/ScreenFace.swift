import GenUIAgent
import GenUICore
import SwiftUI

/// 一整块屏幕:壁纸、界面、确认。电脑、平板、手机都用它;戴着眼镜看时没有这样一块屏幕,同样的东西直接停在房间里(见 WornFace)。
/// 屏幕上只有这台设备要用的:内容(见 ScreenContent),能打字的设备有输入栏(见 InputBar),和底边的一条短横(见 HomeHandle)。
struct ScreenFace: View {
    var home: Home
    /// 没有时是主屏幕。
    var screen: ScreenModel?
    var confirmation: ScreenState.Confirmation?
    var isComposing = false

    var body: some View {
        OnWallpaper {
            GeometryReader { proxy in
                let width = proxy.size.width, layout = ScreenLayout(width: width), isHome = screen == nil && !isComposing
                ZStack {
                    // 主屏幕上的问候往下放一点,屏幕大时靠近视线。
                    ScreenScroll(home: home, screen: screen, isComposing: isComposing, top: isHome ? (layout == .compact ? 46 : proxy.size.height * 0.16) : nil)
                        .id(isComposing ? "composer" : screen?.id ?? "home")
                        .transition(.opacity)
                }
                .frame(maxWidth: width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .modifier(ScreenEdges(isOn: true))
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    ScreenActions(home: home, screen: screen, isComposing: isComposing)
                        .padding(.horizontal, layout.margin)
                        .padding(.top, Tokens.s3)
                        // 最下面留给那条短横。
                        .padding(.bottom, HomeHandle.height + Tokens.s3)
                        .frame(maxWidth: width)
                        .frame(maxWidth: .infinity)
                }
                .environment(\.screenLayout, layout)
                .environment(\.isCompact, layout == .compact)
                .environment(\.bottomFade, Tokens.s5)
                .overlay(alignment: .bottom) { if screen != nil { HomeHandle().ignoresSafeArea().transition(.opacity) } }
            }
            .disabled(confirmation != nil)
            .accessibilityHidden(confirmation != nil)
            .blur(radius: confirmation == nil ? 0 : 10)
            if let confirmation, let screen {
                ConfirmationView(confirmation: confirmation, text: screen.text)
                    .zIndex(1)
            }
        }
    }
}

/// 比屏幕长的内容在这里滚动。
struct ScreenScroll: View {
    @Environment(\.screenLayout) private var layout
    var home: Home
    var screen: ScreenModel?
    var isComposing: Bool
    var parts = ScreenParts.all
    /// 上面空出多少。没有写就和别的界面一样。
    var top: CGFloat?
    @State private var place = ScrollPosition()

    var body: some View {
        let page = ScrollView {
            ScreenCards(home: home, screen: screen, isComposing: isComposing, parts: parts)
                .coordinateSpace(.named(PageMap.space))
                .padding(.top, top ?? layout.top)
                .padding(.bottom, Tokens.s5)
                .padding(.horizontal, layout.margin)
                .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollEdgeEffectHidden(true, for: .all)
        // 说得比一屏还长时,看得到最后几个字。
        .defaultScrollAnchor(isComposing ? .bottom : .top)
        .defaultScrollAnchor(.top, for: .alignment)
        .scrollPosition($place)
        .onChange(of: screen?.drawings) { place.scrollTo(edge: .top) }
        // 看到哪里,由主要的那张卡片记着。
        if let screen, !isComposing, parts.contains(.main) {
            page.keepsSpot(of: screen)
        } else { page }
    }
}

extension View {
    /// 设备屏幕里是 GenUI 自己的设计:总是浅色,强调色是墨黑。窗口和它的控件不归这里管(见 Window/AppPanel.swift)。
    /// 窗口退到后面时,设备的屏幕还亮着,里面的控件照旧当作在最前面。
    func genUI() -> some View { tint(Tokens.ink).environment(\.colorScheme, .light).environment(\.appearsActive, true) }

    /// 里面的组件画的是这个界面。
    func showing(_ screen: ScreenModel) -> some View {
        environment(screen)
            .environment(\.isLatin, screen.text.isEnglish)
            .environment(\.locale, Locale(identifier: screen.text.isEnglish ? "en" : "zh-Hans"))
            .id(screen.id)
    }
}

enum AppResources {
    /// 打包成应用以后,资源在 Contents/Resources 里;直接运行时用编译时的位置。
    private static let bundle = Bundle.main.url(forResource: "GenUI_GenUI", withExtension: "bundle").flatMap(Bundle.init(url:)) ?? .module

    static func image(_ name: String) -> NSImage? { url(name).flatMap(NSImage.init(contentsOf:)) }
    static func data(_ name: String) -> Data? { url(name).flatMap { try? Data(contentsOf: $0, options: .mappedIfSafe) } }
    private static func url(_ name: String) -> URL? { bundle.url(forResource: name, withExtension: nil, subdirectory: "Resources") }
}
