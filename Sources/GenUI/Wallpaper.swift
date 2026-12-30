import SwiftUI

/// 壁纸。原图不改颜色。每种设备都从左上角取一块,那里浅的地方多,玻璃才能最透明(放大多少见 `Device.wallCrop`)。
@MainActor
enum Wallpaper {
    static let image = AppResources.image("wallpaper.png")

    /// 图铺在屏幕上有多大:先铺满,再放大 `crop` 倍,左上角对齐,多出来的裁掉。
    static func size(on screen: CGSize, crop: CGFloat) -> CGSize {
        guard let image, image.size.width > 0 else { return screen }
        let scale = max(screen.width / image.size.width, screen.height / image.size.height) * crop
        return CGSize(width: image.size.width * scale, height: image.size.height * scale)
    }

    /// 屏幕上这一块壁纸是不是太深,压墨黑的字读不清。
    static func isDark(in place: CGRect, of screen: CGSize, crop: CGFloat) -> Bool {
        isDark(colors(in: place, of: screen, crop: crop))
    }

    /// 墨黑和白一样清楚的地方,大约是 0.18。
    static func isDark(_ colors: [SIMD3<Float>]) -> Bool {
        !colors.isEmpty && colors.reduce(0) { $0 + luminance($1) } / Double(colors.count) < 0.18
    }

    /// 字在 `place`,玻璃下面要垫多少白(0 到 1),墨黑的字才有 `contrast` 比一。
    static func veil(under place: CGRect, of screen: CGSize, crop: CGFloat, contrast: Double) -> Double {
        veil(under: place, contrast: contrast) { colors(in: $0, of: screen, crop: crop) }
    }

    /// `colors`:这一块后面的颜色。
    static func veil(under place: CGRect, contrast: Double, colors: (CGRect) -> [SIMD3<Float>]) -> Double {
        let side = min(place.width, place.height)
        guard side > 1 else { return 0 }
        // 一个字宽一段,取最不利的一段。
        return stride(from: place.minX, to: place.maxX - side / 4, by: side / 2).reduce(0) { strongest, x in
            // 每个颜色的亮度只算一次:换设备时每一格都要算,排序时反复算会让动画变卡。
            let back = colors(CGRect(x: x, y: place.minY, width: min(side, place.maxX - x), height: place.height)).map { (color: $0, light: luminance($0)) }.sorted { $0.light < $1.light }
            guard !back.isEmpty else { return strongest }
            let color = back[back.count / 10].color
            var strength = strongest
            while strength < 1, (luminance(color + (1 - color) * Float(strength) + glassLift) + 0.05) / (ink + 0.05) < contrast { strength += 0.01 }
            return strength
        }
    }

    /// 透明玻璃自己会把底下提亮这么多(在图上量的,取小的一头)。
    private static let glassLift: Float = 0.095
    /// `Tokens.ink` 的亮度。
    private static let ink = luminance(SIMD3(20, 24, 29) / 255)
    /// 要留意的字(`Tokens.warning`)要和墨黑的字一样清楚,底下得亮多少倍。
    static let warning: Double = {
        let color = Tokens.warning.resolve(in: EnvironmentValues())
        return (luminance(SIMD3(color.red, color.green, color.blue)) + 0.05) / (ink + 0.05)
    }()

    private static func luminance(_ color: SIMD3<Float>) -> Double {
        func linear(_ value: Float) -> Double { value <= 0.04045 ? Double(value) / 12.92 : pow((Double(min(value, 1)) + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(color.x) + 0.7152 * linear(color.y) + 0.0722 * linear(color.z)
    }

    private static func colors(in place: CGRect, of screen: CGSize, crop: CGFloat) -> [SIMD3<Float>] {
        map?.colors(in: place, picture: CGRect(origin: .zero, size: size(on: screen, crop: crop))) ?? []
    }

    /// 缩小的一份,只用来看深浅。
    private static let map = PictureMap(image)
}

/// 一块屏幕:底下是壁纸(戴着眼镜时是房间),上面是界面。界面里的玻璃从这里知道壁纸铺在哪里。
struct OnWallpaper<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { proxy in
            let edges = proxy.safeAreaInsets
            ZStack {
                Backdrop()
                content
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .coordinateSpace(.named(WallKey.space))
            .environment(\.wall, CGRect(x: -edges.leading, y: -edges.top, width: proxy.size.width + edges.leading + edges.trailing,
                                        height: proxy.size.height + edges.top + edges.bottom))
        }
    }
}

struct Backdrop: View {
    @Environment(\.wallCrop) private var crop
    @Environment(\.scenery) private var scenery

    var body: some View {
        GeometryReader { proxy in
            let size = Wallpaper.size(on: proxy.size, crop: crop)
            // 房间不在这里画:它铺满整个窗口,在界面的后面(见 WornStage)。
            if !scenery.isRoom, let image = Wallpaper.image { Image(nsImage: image).resizable().interpolation(.high).frame(width: size.width, height: size.height) }
        }
        .background(scenery.isRoom ? .clear : Tokens.wallBaseLight)
        .clipped()
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

extension View {
    /// 直接写在壁纸上的字:壁纸浅用墨黑,深用白。
    func onWall() -> some View { modifier(OnWall()) }
}

private struct OnWall: ViewModifier {
    @Environment(\.wall) private var wall
    @Environment(\.wallCrop) private var crop
    @Environment(\.scenery) private var scenery
    @State private var isDark = false

    func body(content: Content) -> some View {
        content.inked(isDark ? Tokens.textOnInk : Tokens.text1)
            .onGeometryChange(for: Bool.self) { [wall, crop, scenery] proxy in
                guard let wall else { return false }
                let place = proxy.frame(in: .named(WallKey.space)).offsetBy(dx: -wall.minX, dy: -wall.minY)
                return MainActor.assumeIsolated { scenery.isDark(in: place, of: wall.size, crop: crop) }
            } action: { isDark = $0 }
    }
}

struct WallKey: EnvironmentKey {
    static let defaultValue: CGRect? = nil
    static let space = "wallpaper"
}

private struct WallCropKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }

extension EnvironmentValues {
    /// 壁纸铺在哪里,以这块屏幕的内容区为准。
    var wall: CGRect? {
        get { self[WallKey.self] }
        set { self[WallKey.self] = newValue }
    }
    /// 壁纸铺满以后再放大多少倍。
    var wallCrop: CGFloat {
        get { self[WallCropKey.self] }
        set { self[WallCropKey.self] = newValue }
    }
}
