import GenUIAgent
import SwiftUI

/// 应用自己还没准备好:没有密钥,不能用麦克风,不能用位置。这些用系统的提示窗说,不出现在设备上。
/// 说过的话还在,弄好以后再发一次就行。
struct SetupAlert: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    private let text = SystemText.mac

    func body(content: Content) -> some View {
        content.alert(model.setup.map(title) ?? "", isPresented: Binding(get: { model.setup != nil }, set: { if !$0 { model.dismissSetup() } }), presenting: model.setup) { setup in
            buttons(setup)
        } message: { Text(message($0)) }
    }

    private func title(_ setup: AppModel.Setup) -> String {
        switch setup {
        case .microphone: text.explain(.ear(.notAllowed))
        case .location: text.pick("GenUI 还不能用位置", "GenUI can’t use your location yet")
        case .service(let error): text.explain(.model(error))
        }
    }

    private func message(_ setup: AppModel.Setup) -> String {
        switch setup {
        case .microphone: text.pick("在系统设置的“隐私与安全性”里，允许 GenUI 使用麦克风。", "Allow GenUI to use the microphone in System Settings, under Privacy & Security.")
        case .location: text.pick("在系统设置的“隐私与安全性”里打开“定位服务”，允许 GenUI 使用。", "Turn on Location Services for GenUI in System Settings, under Privacy & Security.")
        case .service(.keyLocked): text.pick("再发一次，在系统弹出的窗口里选“允许”。", "Send it again, and choose Allow when the system asks.")
        case .service(.noKey): text.pick("开场的几句不用密钥，别的都要请模型来画。", "The opening examples work without one. Anything else needs a model to draw it.") + "\n\n" + text.requestsGo(to: .current)
        case .service: text.requestsGo(to: .current)
        }
    }

    @ViewBuilder
    private func buttons(_ setup: AppModel.Setup) -> some View {
        switch setup {
        case .microphone: allow("Microphone")
        case .location: allow("LocationServices")
        case .service(.keyLocked): Button(text.fine) {}
        case .service:
            Button(text.pick("打开设置…", "Open Settings…")) { openSettings() }
            Button(text.cancel, role: .cancel) {}
        }
    }

    /// 直接打开系统设置里的那一页。
    @ViewBuilder
    private func allow(_ page: String) -> some View {
        Button(text.pick("打开系统设置", "Open System Settings")) {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(page)") { NSWorkspace.shared.open(url) }
        }
        Button(text.cancel, role: .cancel) {}
    }
}
