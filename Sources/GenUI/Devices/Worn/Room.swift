import SwiftUI
import simd

/// 戴着眼镜看到的地方:早晨,窗边的一张木桌,窗外是雾里的湖和山;背后是沙发和画,左边一排矮柜,右边是门和一棵橄榄树。
/// 一整间都立着,转到哪边都有(见 `RoomScene`)。界面停在房间里的一处,后面是什么颜色从这里问。
@MainActor
enum Room {
    /// 头转动时,界面和它后面的墙会错开一点:往左右、上下各多少。
    private static let shifts: [CGPoint] = [.zero, CGPoint(x: -22, y: 0), CGPoint(x: 22, y: 0), CGPoint(x: 0, y: -12), CGPoint(x: 0, y: 12)]

    /// 界面上的这一块,后面是什么颜色。
    static func colors(in place: CGRect, _ pin: Pin) -> [SIMD3<Float>] {
        guard let map = RoomScene.shared?.map, place.width > 0, place.height > 0 else { return [] }
        let (columns, rows) = (max(2, Int(place.width / 6)), max(2, Int(place.height / 6)))
        return (0..<rows).flatMap { row in
            (0..<columns).map { column in
                let point = pin.point(CGPoint(x: place.minX + (CGFloat(column) + 0.5) / CGFloat(columns) * place.width, y: place.minY + (CGFloat(row) + 0.5) / CGFloat(rows) * place.height))
                // 界面后面的东西大多在 3 米左右。
                return map.color(pin.heading.eye + (point - pin.heading.eye) * 2.6)
            }
        }
    }

    /// 房间会动,字不动:头往哪边转,字都要读得清,取要得最多的一种。
    static func veil(under place: CGRect, _ pin: Pin, contrast: Double) -> Double {
        shifts.map { shift in
            Wallpaper.veil(under: place, contrast: contrast) { colors(in: $0.offsetBy(dx: shift.x, dy: shift.y), pin) }
        }.max() ?? 0
    }
}

/// 镜框离眼睛太近,看不实:只在四周留下一圈虚虚的深色,四个角重一些。
struct LensRim: View {
    var body: some View {
        GeometryReader { proxy in
            let whole = CGRect(origin: .zero, size: proxy.size)
            Path { path in
                path.addRect(whole.insetBy(dx: -120, dy: -120))
                path.addPath(SoftRect(radius: proxy.size.height * 0.44, limit: 0.5).path(in: whole.insetBy(dx: -6, dy: -4)))
            }
            .fill(Tokens.ink, style: FillStyle(eoFill: true))
            .blur(radius: 24)
            .opacity(0.35)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
