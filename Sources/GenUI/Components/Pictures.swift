import GenUICore
import SwiftUI

/// 用户刚给的照片。GenUI 指着的位置画一个雾蓝色的圆环。
struct PictureView: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isCompact
    var props: ImageProps

    var body: some View {
        if let image = model.photos.first {
            Color.clear
                // 宽的屏幕上放扁一些,不把整屏占满。
                .aspectRatio(isCompact ? 1.5 : 2.6, contentMode: .fit)
                .overlay {
                    GeometryReader { proxy in
                        // 铺满之后上下或左右会裁掉一些,标记按原图的位置算。
                        let scale = max(proxy.size.width / image.size.width, proxy.size.height / image.size.height)
                        let full = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                        ZStack {
                            Image(nsImage: image).resizable().frame(width: full.width, height: full.height)
                            if let marker = props.marker {
                                PointerRing().position(x: full.width * marker.x, y: full.height * marker.y)
                            }
                        }
                        .frame(width: full.width, height: full.height)
                        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                    }
                }
                .clipShape(SoftRect.inset)
                .accessibilityElement()
                .accessibilityLabel(props.alt)
                .accessibilityAddTraits(.isImage)
        }
    }
}

private struct PointerRing: View {
    var body: some View {
        Circle()
            .strokeBorder(Tokens.agent, lineWidth: 3)
            .background { Circle().fill(Tokens.agentSoft) }
            .overlay { Circle().inset(by: -1).stroke(.white.opacity(0.85), lineWidth: 1) }
            .frame(width: 54, height: 54)
    }
}
