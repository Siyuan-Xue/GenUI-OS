import SwiftUI

/// 机身、黑边和屏幕。换设备时,这几层从一种形状变成另一种。
/// 每台设备别的部分(影子、按键、表带、底座)是画好的图层,见 `DeviceArt`。
struct DeviceBody<Screen: View>: View {
    var fit: DeviceFit
    @ViewBuilder var screen: Screen

    var body: some View {
        let isLid = fit.design.isOpenBelow, gleam = fit.design.gleam
        ZStack {
            Group {
                ForEach(DeviceTokens.rim, id: \.at) { layer in
                    shape(fit.bodyRadius, isLid: isLid).inset(by: fit.metal * layer.at).fill(.vertical(layer.stops))
                }
            }
            .opacity(isLid ? 0 : 1)
            .place(fit.body)
            shape(fit.bodyRadius, isLid: isLid).fill(.horizontal(DeviceTokens.lidRim))
                .stroke(DeviceTokens.lidEdge, lineWidth: DeviceTokens.lidEdgeWidth * fit.scale)
                .opacity(isLid ? 1 : 0)
                .place(fit.body)
            ZStack {
                shape(fit.glassRadius, isLid: isLid).fill(.vertical(DeviceTokens.glass))
                shape(fit.glassRadius, isLid: isLid).fill(.vertical(DeviceTokens.lidGlass)).opacity(isLid ? 1 : 0)
                // 玻璃的边上一线很淡的光。
                shape(fit.glassRadius, isLid: isLid).strokeBorder(.white.opacity(gleam), lineWidth: 0.8 * fit.scale)
            }
            .place(fit.glass)
            // 外面套一层不变的容器:换设备时,里面的界面一个换成另一个,这块屏幕跟着机身一起变形。
            ZStack(alignment: .topLeading) { screen }.modifier(MorphingScreen(now: ScreenNow(fit)))
            // 黑边压住屏幕最外面一线:那里的像素只盖住一半,滑到状态栏后面的字会露出一条。
            shape(fit.screenRadius, isLid: false).stroke(.vertical(DeviceTokens.glass), lineWidth: 2)
                .allowsHitTesting(false)
                .place(fit.screen)
        }
    }

    /// 屏幕盖的下面两个角是直的,藏在底座后面。
    private func shape(_ radius: CGFloat, isLid: Bool) -> SoftRect { .body(radius, below: isLid ? 0 : radius) }
}

/// 屏幕这一块,换设备时一格一格地变形,每一刻都告诉里面的界面它现在在哪里、多大。
/// 不能只让系统自己补动画,也不能只挪外面的容器:正在消失的界面会留在原来的地方、原来的大小,小屏幕换大屏幕时,大机身里就有一小块旧界面。
/// 所以容器不动,一直和整个台面一样大,动的是界面自己。
private struct MorphingScreen: ViewModifier, Animatable {
    var now: ScreenNow

    nonisolated var animatableData: AnimatablePair<CGRect.AnimatableData, CGFloat> {
        get { .init(now.place.animatableData, now.radius) }
        set { (now.place.animatableData, now.radius) = (newValue.first, newValue.second) }
    }

    func body(content: Content) -> some View {
        content.environment(\.screenNow, now).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// 界面跟着屏幕一起移动、变大变小:按自己的比例缩放,总是铺满,顶边对齐,左右居中,多出来的裁掉。屏幕不在变形时原样不动。
private struct FillsScreen: ViewModifier {
    @Environment(\.screenNow) private var now
    /// 界面自己的那块屏幕。
    var own: ScreenNow

    func body(content: Content) -> some View {
        let scale = max(now.place.width / own.place.width, now.place.height / own.place.height)
        content
            .frame(width: own.place.width, height: own.place.height)
            .clipShape(Opening(width: now.place.width / scale / own.place.width, height: now.place.height / scale / own.place.height, radius: now.radius / scale))
            .scaleEffect(scale, anchor: .top)
            .position(x: now.place.midX, y: now.place.minY + own.place.height / 2)
    }

    /// 界面上这一刻露出来的一块:宽和高的几分之几,顶边对齐,左右居中。
    private struct Opening: Shape {
        var width: CGFloat
        var height: CGFloat
        var radius: CGFloat

        func path(in rect: CGRect) -> Path {
            SoftRect.body(radius).path(in: CGRect(x: rect.minX + rect.width * (1 - width) / 2, y: rect.minY, width: rect.width * width, height: rect.height * height))
        }
    }
}

/// 设备的屏幕这一刻在台面的哪里、多大、圆角多大。
private struct ScreenNow: Equatable {
    var place = CGRect.zero
    var radius: CGFloat = 0

    init() {}
    init(_ fit: DeviceFit) { (place, radius) = (fit.screen, fit.screenRadius) }
}

private struct ScreenNowKey: EnvironmentKey { static let defaultValue = ScreenNow() }

private extension EnvironmentValues {
    var screenNow: ScreenNow {
        get { self[ScreenNowKey.self] }
        set { self[ScreenNowKey.self] = newValue }
    }
}

private extension ShapeStyle where Self == LinearGradient {
    static func vertical(_ stops: [Shade]) -> LinearGradient { LinearGradient(gradient: Gradient(stops), startPoint: .top, endPoint: .bottom) }
    static func horizontal(_ stops: [Shade]) -> LinearGradient { LinearGradient(gradient: Gradient(stops), startPoint: .leading, endPoint: .trailing) }
}

extension View {
    /// 这个界面停在这台设备的屏幕上,屏幕变形时跟着它走。
    func fillsScreen(of fit: DeviceFit) -> some View { modifier(FillsScreen(own: ScreenNow(fit))) }

    /// 放在左上角为原点的坐标里。
    func place(_ rect: CGRect) -> some View {
        frame(width: rect.width, height: rect.height).position(x: rect.midX, y: rect.midY)
    }
}
