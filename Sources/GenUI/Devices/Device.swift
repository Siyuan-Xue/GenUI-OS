import SwiftUI

/// 界面显示在哪种设备上,从大到小。换设备只换外壳和排法:图纸、状态、正在生成的界面都不变。
enum Device: String, CaseIterable, Identifiable {
    case computer, tablet, phone, watch, glasses

    var id: Self { self }

    var name: String {
        let text = SystemText.mac
        return switch self {
        case .computer: text.pick("电脑", "Computer")
        case .tablet: text.pick("平板", "Tablet")
        case .phone: text.pick("手机", "Phone")
        case .watch: text.pick("手表", "Watch")
        case .glasses: text.pick("眼镜", "Glasses")
        }
    }

    /// 机身的样子。眼镜没有:人就戴着它,窗口里是往外看到的房间。
    var design: BodyDesign? {
        switch self {
        case .computer: DeviceTokens.computer
        case .tablet: DeviceTokens.tablet
        case .phone: DeviceTokens.phone
        case .watch: DeviceTokens.watch
        case .glasses: nil
        }
    }

    /// 壁纸铺满以后再放大多少倍。左上角对齐:这样问候、状态栏、卡片都落在浅的地方,玻璃下面几乎不用垫东西。
    var wallCrop: CGFloat {
        switch self {
        case .computer: 1.1
        case .tablet: 1.5
        case .phone, .watch: 1.8
        case .glasses: 1
        }
    }

    /// 有键盘、能打字的,屏幕底部有 GenUI 的输入栏(见 InputBar)。手表和眼镜只能说:试的时候用窗口角上的一条代替(见 RequestBar)。
    var canType: Bool { self != .watch && self != .glasses }
}

private struct HostKey: EnvironmentKey { static let defaultValue: Device? = nil }

extension EnvironmentValues {
    /// 这块屏幕在哪种设备上。由画设备的一方给;没有给的(比如戴着眼镜看到的),就当作不能打字。
    var host: Device? {
        get { self[HostKey.self] }
        set { self[HostKey.self] = newValue }
    }
}

// MARK: - 在窗口里摆多大、摆在哪里

/// 一台设备放进一块地方:整台都看得见,包括底座、表带和按键。所有的长度都已经乘上缩放。
struct DeviceFit: Equatable {
    var device: Device
    var design: BodyDesign
    var scale: CGFloat
    /// 整台设备占的地方。
    var outline: CGRect
    /// 图纸的原点在画面上的位置。
    var origin: CGPoint
    /// 机身(手表是表壳,电脑是屏幕盖)。
    var body: CGRect
    var glass: CGRect
    var screen: CGRect
    /// 界面按多大的屏幕排版(点)。
    var points: CGSize
    var bodyRadius: CGFloat
    var glassRadius: CGFloat
    var screenRadius: CGFloat
    var metal: CGFloat

    /// 不放大超过这么多:手机、平板、电脑最多按真实的点数显示;手表本来就小,放大了才看得清。
    private static func largest(_ device: Device) -> CGFloat { device == .watch ? 1.9 : 1 }

    /// 别的都是从这几样算出来的。
    static func == (one: Self, other: Self) -> Bool { (one.device, one.scale, one.origin) == (other.device, other.scale, other.origin) }

    /// 屏幕上的一点在窗口里有多大。
    var pointScale: CGFloat { screen.width / points.width }

    /// 电脑带着键盘,占的地方大,屏幕缩得就小。小到这个倍数,换成"更大文字"那一档:
    /// 1280×832 的 MacBook 能选 1024×666,排法不变,字大四分之一。
    private static let (smallest, largerText): (CGFloat, CGFloat) = (0.72, 0.8)

    /// `slot`:能用的地方。
    init(_ device: Device, _ design: BodyDesign, in slot: CGRect) {
        let whole = design.outline
        let scale = max(0.05, min(Self.largest(device), slot.width / whole.width, slot.height / whole.height))
        let corner = CGPoint(x: (slot.midX - whole.width * scale / 2).rounded(), y: (slot.midY - whole.height * scale / 2).rounded())
        let origin = CGPoint(x: corner.x - whole.minX * scale, y: corner.y - whole.minY * scale)
        func place(_ rect: CGRect) -> CGRect { Self.place(rect, origin, scale) }
        (self.device, self.design, self.scale, self.origin) = (device, design, scale, origin)
        (outline, body, glass, screen) = (place(whole), place(design.body), place(design.glass), place(design.screen))
        (bodyRadius, glassRadius, screenRadius) = (design.radii.body * scale, design.radii.glass * scale, design.radii.screen * scale)
        metal = design.metal * scale
        let step = device == .computer && scale < Self.smallest ? Self.largerText : 1
        points = CGSize(width: design.screen.width * step, height: design.screen.height * step)
    }

    /// 图纸上的一块,在画面上的位置。
    func place(_ rect: CGRect) -> CGRect { Self.place(rect, origin, scale) }

    private static func place(_ rect: CGRect, _ origin: CGPoint, _ scale: CGFloat) -> CGRect {
        CGRect(x: origin.x + rect.minX * scale, y: origin.y + rect.minY * scale, width: rect.width * scale, height: rect.height * scale)
    }

    /// 机身有没有一处伸到这一块里。影子不算。
    @MainActor func touches(_ rect: CGRect) -> Bool {
        let place = CGPath(rect: rect.applying(transform.inverted()), transform: nil)
        return body.intersects(rect) || (design.back + design.front).contains { $0.path.cgPath.intersects(place) }
    }

    /// 从图纸到画面。
    var transform: CGAffineTransform { CGAffineTransform(scaleX: scale, y: scale).concatenating(.init(translationX: origin.x, y: origin.y)) }
}
