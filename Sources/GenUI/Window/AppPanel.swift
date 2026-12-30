import SwiftUI

// 应用自己的样子,和 GenUI 分得开:GenUI 有壁纸、透的、圆的,标题是宋体;应用是一般的 Mac 工具,浅色、不透、紧凑、方一点,字是系统的字。
// 工具栏上的几样和窗口角上打字的那一条,后面都垫这一块。放在窗口的底色上、浮在戴着眼镜看到的房间上,都是它。

/// 一块浅色的玻璃:苹果的普通玻璃。圆角是连续的圆角矩形,不用胶囊,胶囊是 GenUI 的。
/// 在窗口的底色上玻璃不染,像微微凸起;浮在画面上时才染白(`isOverPicture`),不然暗的地方读不清黑字。
struct AppPanel: ViewModifier {
    @Environment(\.appearsActive) private var isActive
    @Environment(\.isOverPicture) private var isOverPicture
    /// 工具栏上的控件是 10,打字的那一条是 12。
    var radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .foregroundStyle(.primary)
            .glassEffect(isOverPicture ? .regular.tint(.white.opacity(0.7)) : .regular, in: shape)
            // 窗口退到后面时,系统会收掉玻璃的颜色,透出后面的画面:改在玻璃下面垫一层白,还是浅的。
            .background(.white.opacity(isOverPicture && !isActive ? 0.85 : 0), in: shape)
            .environment(\.colorScheme, .light)
    }
}

private struct IsOverPictureKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// 窗口里铺满了画面,应用的东西浮在画面上:戴着眼镜看的时候。
    var isOverPicture: Bool {
        get { self[IsOverPictureKey.self] }
        set { self[IsOverPictureKey.self] = newValue }
    }
}

extension View {
    func appPanel(radius: CGFloat = 10) -> some View { modifier(AppPanel(radius: radius)) }
}

/// 整个应用总是浅色外观,不跟着 Mac 走:窗口、工具栏、设置、提示窗都是。设备的屏幕由 `genUI()` 管。
final class AppLook: NSObject, NSApplicationDelegate {
    static var appearance: NSAppearance? { NSAppearance(named: .aqua) }

    func applicationWillFinishLaunching(_ notification: Notification) { NSApp.appearance = Self.appearance }
}
