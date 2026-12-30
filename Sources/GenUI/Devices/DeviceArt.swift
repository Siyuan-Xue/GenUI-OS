import SwiftUI

// 设备的外形。一层一层的数据在 Design/DeviceTokens.swift,这里只管照着画。

/// 渐变上的一个颜色。
struct Shade: Equatable {
    var color: Color
    var at: CGFloat

    init(_ hex: UInt32, _ opacity: Double, _ at: CGFloat) { (color, self.at) = (Color(hex: hex).opacity(opacity), at) }
}

extension Gradient {
    init(_ stops: [Shade]) { self.init(stops: stops.map { Gradient.Stop(color: $0.color, location: $0.at) }) }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }
}

/// 金属边的一层,由上到下的渐变。
struct RimLayer: Equatable {
    /// 离外沿多远,占金属边厚度的几分之几。
    var at: CGFloat
    var stops: [Shade]

    init(at: CGFloat, _ stops: [Shade]) { (self.at, self.stops) = (at, stops) }
}

/// 一层图形。
struct ArtLayer {
    enum Outline {
        /// 四次超椭圆的圆角矩形。
        case soft(CGRect, CGFloat)
        case oval(CGRect)
        case path(String)
    }

    enum Paint {
        case solid(UInt32)
        case linear([Shade], from: CGPoint, to: CGPoint)
        /// 撑满图形所占的长方形,所以在扁的椭圆里也是扁的。
        case radial([Shade], center: UnitPoint)
    }

    var path: Path
    var paint: Paint
    var opacity: Double
    /// 只描一条线时的粗细。
    var line: CGFloat?
    var blur: CGFloat
    var drop: CGFloat

    init(_ outline: Outline, _ paint: Paint, opacity: Double = 1, line: CGFloat? = nil, blur: CGFloat = 0, drop: CGFloat = 0) {
        path = switch outline {
        case .soft(let rect, let radius): SoftRect.body(radius).path(in: rect)
        case .oval(let rect): Path(ellipseIn: rect)
        case .path(let text): Path(svg: text)
        }
        (self.paint, self.opacity, self.line, self.blur, self.drop) = (paint, opacity, line, blur, drop)
    }

    @MainActor func draw(in context: GraphicsContext, scale: CGFloat) {
        var context = context
        context.opacity = opacity
        if blur > 0 {
            context.translateBy(x: 0, y: drop)
            // 模糊按画面上的点算,不跟着坐标缩放。
            context.addFilter(.blur(radius: blur * scale))
        }
        let shading: GraphicsContext.Shading
        switch paint {
        case .solid(let hex): shading = .color(Color(hex: hex))
        case .linear(let stops, let from, let to): shading = .linearGradient(Gradient(stops), startPoint: from, endPoint: to)
        case .radial(let stops, let center):
            let box = path.boundingRect
            let unit = CGAffineTransform(scaleX: 1 / box.width, y: 1 / box.height).translatedBy(x: -box.minX, y: -box.minY)
            context.concatenate(unit.inverted())
            context.fill(path.applying(unit), with: .radialGradient(Gradient(stops), center: CGPoint(x: center.x, y: center.y), startRadius: 0, endRadius: 0.5))
            return
        }
        if let line { context.stroke(path, with: shading, lineWidth: line) } else { context.fill(path, with: shading) }
    }
}

/// 一台设备。单位是它屏幕上的点。
struct BodyDesign {
    /// 整台设备占的地方,不算影子。
    var outline: CGRect
    var body: CGRect
    var glass: CGRect
    var screen: CGRect
    var radii: (body: CGFloat, glass: CGFloat, screen: CGFloat)
    /// 金属边有多厚。
    var metal: CGFloat
    /// 黑玻璃边上那一线光有多亮。
    var gleam: Double
    /// 屏幕盖:下面两个角是直的。
    var isOpenBelow: Bool
    var shadow: [ArtLayer]
    /// 机身后面:侧面的键、表带、键盘。
    var back: [ArtLayer]
    /// 机身前面:天线断点。
    var front: [ArtLayer]
    /// 按住说话的 Agent 键。
    var key: KeyDesign
}

/// 照图纸画几层。影子会超出设备所占的地方,所以画布四周都放宽。
struct DeviceArt: View {
    var fit: DeviceFit
    var layers: [ArtLayer]
    private static let margin: CGFloat = 160

    var body: some View {
        Canvas { context, _ in
            context.translateBy(x: fit.origin.x + Self.margin, y: fit.origin.y + Self.margin)
            context.scaleBy(x: fit.scale, y: fit.scale)
            for layer in layers { layer.draw(in: context, scale: fit.scale) }
        }
        .padding(-Self.margin)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension Path {
    /// 只认 M、L、C、Z,后面都是绝对坐标。一台电脑有上百条轮廓,所以逐个字符地读,不用正则。
    init(svg: String) {
        self.init()
        var command: UInt8 = 0, numbers: [CGFloat] = []
        func add(to path: inout Path) {
            func point(_ index: Int) -> CGPoint { CGPoint(x: numbers[index * 2], y: numbers[index * 2 + 1]) }
            switch command {
            case UInt8(ascii: "M"): path.move(to: point(0))
            case UInt8(ascii: "L"): path.addLine(to: point(0))
            case UInt8(ascii: "C"): path.addCurve(to: point(2), control1: point(0), control2: point(1))
            case UInt8(ascii: "Z"): path.closeSubpath()
            default: break
            }
            numbers.removeAll(keepingCapacity: true)
        }
        svg.withCString { text in
            var place = text
            while place.pointee != 0 {
                let byte = UInt8(bitPattern: place.pointee)
                if byte == UInt8(ascii: " ") {
                    place += 1
                } else if byte >= UInt8(ascii: "A") {
                    add(to: &self)
                    command = byte
                    place += 1
                } else {
                    var end: UnsafeMutablePointer<CChar>?
                    numbers.append(strtod(place, &end))
                    guard let end, end > place else { return }
                    place = UnsafePointer(end)
                }
            }
        }
        add(to: &self)
    }
}
