#if DEBUG
import AppKit
import CoreLocation
import GenUIAgent
import GenUICore
import ScreenCaptureKit

/// 只在调试版里有:按清单一张一张地拍自己的窗口,拍完就退出。用法见 tools/screenshots.sh。
/// 不请模型,不读钥匙串,不碰用户自己的记忆,也不问用户在哪里。只有地图来自 Apple 地图。
///
/// `GENUI_SHOTS` 每行一张:`文件名 设备 界面 宽x高 [confirm]`。
/// 界面是 `home`,开场第几句(`1` `2` `3`),或者一份图纸的位置。用逗号连着写几样就一样一样地做,后面带 `!` 的办完它,如 `1!,2,home`。`confirm`:打开确认界面。
@MainActor
enum Snapshot {
    private static let environment = ProcessInfo.processInfo.environment

    /// 当作在这里:旧金山渡轮大厦,中文是北京鼓楼。和开场那张机票从哪里出发对得上。
    private static let spot = SystemText.mac.isEnglish ? CLLocation(latitude: 37.7955, longitude: -122.3937) : CLLocation(latitude: 39.9408, longitude: 116.3893)

    /// 时间总是同一个早晨,拍出来的才能前后对比。
    static let model: AppModel? = environment["GENUI_SHOTS"] == nil ? nil : AppModel(
        keys: MemoryKeyStore(), compass: FixedCompass(spot: spot), defaults: UserDefaults(suiteName: "com.genui.shots") ?? .standard,
        clock: { Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 16, hour: 9, minute: 41)) ?? .now })

    static func takeIfAsked(_ model: AppModel) async {
        guard let shots = environment["GENUI_SHOTS"], let folder = environment["GENUI_SHOTS_DIR"] else { return }
        for shot in shots.split(separator: "\n").map({ $0.split(separator: " ").map(String.init) }) where shot.count >= 4 {
            do {
                try await take(model, shot).write(to: URL(filePath: folder).appending(path: "\(shot[0]).png"))
                print("ok \(shot[0])")
            } catch { print("failed \(shot[0]): \(error)") }
        }
        exit(0)
    }

    private static func take(_ model: AppModel, _ shot: [String]) async throws -> Data {
        let size = shot[3].split(separator: "x").compactMap { Double($0) }
        guard let window = NSApp.mainScene, let device = Device(rawValue: shot[1]), size.count == 2 else { throw CocoaError(.featureUnsupported) }
        // 不在最前面的窗口,玻璃会暗一些。
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.setFrame(CGRect(x: 40, y: 40, width: size[0], height: size[1]), display: true)
        model.cancelConfirmation()
        model.forgetEverything()
        model.display(on: device)
        for part in shot[2].split(separator: ",") {
            let isDone = part.hasSuffix("!"), name = String(isDone ? part.dropLast() : part)
            model.show(nil)
            if let number = Int(name) {
                model.ask((SystemText.mac.isEnglish ? Starter.english : Starter.chinese)[number - 1].ask)
                for _ in 0..<200 where model.current?.isWorking != false { try await Task.sleep(for: .milliseconds(100)) }
            } else if name != "home" {
                model.add(ScreenModel(id: UUID().uuidString, blueprint: try Blueprint.decode(Data(contentsOf: URL(filePath: name)), hasPhoto: true)))
            }
            if isDone {
                model.requestConfirmation()
                model.finishConfirmation()
            }
        }
        if shot.contains("confirm") { model.requestConfirmation() }
        if device == .glasses { await RoomScene.load() }
        try await Task.sleep(for: .seconds(2))
        guard NSApp.isActive, window.isKeyWindow else { throw NotInFront() }
        guard let png = try await picture(of: window).representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        return png
    }

    /// 别的应用到了前面,玻璃是暗的:这一张不算,要重拍。
    private struct NotInFront: Error {}

    /// 只列得出本应用的窗口,拍不到屏幕上的其他内容。
    private static func picture(of window: NSWindow) async throws -> NSBitmapImageRep {
        guard let target = try await SCShareableContent.currentProcess.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else { throw CocoaError(.featureUnsupported) }
        let configuration = SCStreamConfiguration()
        (configuration.width, configuration.height) = (Int(window.frame.width * window.backingScaleFactor), Int(window.frame.height * window.backingScaleFactor))
        (configuration.showsCursor, configuration.ignoreShadowsSingleWindow) = (false, true)
        return NSBitmapImageRep(cgImage: try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: target), configuration: configuration))
    }
}
#endif
