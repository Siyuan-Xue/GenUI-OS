import SwiftUI

/// 一张图缩小的一份,只用来看哪里深、哪里浅。
struct PictureMap {
    private let width: Int, height: Int, colors: [SIMD3<Float>]

    init?(_ picture: NSImage?) {
        guard let image = picture?.cgImage(forProposedRect: nil, context: nil, hints: nil), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let width = 280, height = width * image.height / image.width
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        (self.width, self.height) = (width, height)
        colors = stride(from: 0, to: bytes.count, by: 4).map { SIMD3(Float(bytes[$0]), Float(bytes[$0 + 1]), Float(bytes[$0 + 2])) / 255 }
    }

    /// `place` 下面的颜色。`picture`:整张图铺在哪里,和 `place` 用同一个坐标。
    func colors(in place: CGRect, picture: CGRect) -> [SIMD3<Float>] {
        guard picture.width > 0 else { return [] }
        let scale = CGFloat(width) / picture.width, place = place.offsetBy(dx: -picture.minX, dy: -picture.minY)
        let (left, right) = (max(0, Int(place.minX * scale)), min(width, Int((place.maxX * scale).rounded(.up))))
        let (top, bottom) = (max(0, Int(place.minY * scale)), min(height, Int((place.maxY * scale).rounded(.up))))
        guard left < right, top < bottom else { return [] }
        return (top..<bottom).flatMap { y in colors[(y * width + left)..<(y * width + right)] }
    }
}

/// 界面后面是什么:设备上是壁纸;戴上眼镜往外看,是房间,界面停在其中一处。
enum Scenery: Equatable {
    case wallpaper, room(Pin)

    var isRoom: Bool { self != .wallpaper }

    /// 这一块是不是太深,压墨黑的字读不清。
    @MainActor func isDark(in place: CGRect, of screen: CGSize, crop: CGFloat) -> Bool {
        switch self {
        case .wallpaper: Wallpaper.isDark(in: place, of: screen, crop: crop)
        case .room(let pin): Wallpaper.isDark(Room.colors(in: place, pin))
        }
    }

    /// 字在 `place`,玻璃下面要垫多少白。
    @MainActor func veil(under place: CGRect, of screen: CGSize, crop: CGFloat, contrast: Double) -> Double {
        switch self {
        case .wallpaper: Wallpaper.veil(under: place, of: screen, crop: crop, contrast: contrast)
        case .room(let pin): Room.veil(under: place, pin, contrast: contrast)
        }
    }
}

private struct SceneryKey: EnvironmentKey { static let defaultValue = Scenery.wallpaper }

extension EnvironmentValues {
    var scenery: Scenery {
        get { self[SceneryKey.self] }
        set { self[SceneryKey.self] = newValue }
    }
}
