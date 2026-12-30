import AppKit
import SwiftUI

/// 图纸里写的图标,都是系统自带的图标名。没有这个名字的、带着牌子的不画。
@MainActor
enum Symbols {
    private static var known: [String: Bool] = [:]
    /// 苹果的标志和产品、别家的标志。
    private static let brands = ["apple", "logo", "airpod", "homepod", "beats", "iphone", "ipad", "macbook", "imac", "macmini", "macpro", "macstudio", "visionpro", "vision.pro", "airtag", "carplay", "airplay", "facetime", "siri", "icloud"]

    static func find(_ name: String?) -> String? {
        guard let name, !name.isEmpty else { return nil }
        if let isKnown = known[name] { return isKnown ? name : nil }
        let isKnown = !brands.contains { name.lowercased().contains($0) } && NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
        known[name] = isKnown
        return isKnown ? name : nil
    }

    /// 有的图标很宽(三个人),按同样的字号会伸到格子外面:缩小到放得进 `width`。
    static func size(_ name: String, _ size: CGFloat, in width: CGFloat) -> CGFloat {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: .medium))
        return size * min(1, width / max(1, image?.size.width ?? 1))
    }
}

/// 一条内容前面的图标,放在一小块浅白的圆里。
struct SymbolMark: View {
    var name: String
    var size: CGFloat = 36
    var isInk = false

    var body: some View {
        Image(systemName: name).symbol(Symbols.size(name, size * 0.42, in: size * 0.64), .medium).foregroundStyle(isInk ? Tokens.textOnInk : Tokens.ink)
            .frame(width: size, height: size)
            .background(isInk ? Tokens.ink : .white.opacity(0.5), in: Circle())
            .accessibilityHidden(true)
    }
}
