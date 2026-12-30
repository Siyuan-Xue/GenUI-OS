import SwiftUI

@main
struct GenUIApp: App {
    @NSApplicationDelegateAdaptor(AppLook.self) private var look
    @State private var model = Self.model()

    init() {
        // macOS 会把字描粗一点,同样是 500 的字看起来更重。只在这个应用里关掉。
        UserDefaults.standard.register(defaults: ["AppleFontSmoothing": 0])
    }

    var body: some Scene {
        Window("GenUI", id: "main") {
            RootView()
                .environment(model)
                .onAppear { PhotoPaste.install { [model] in model.add($0) } }
                .task { await model.keepTime() }
                .task { await model.findCity() }
                #if DEBUG
                .task { await Snapshot.takeIfAsked(model) }
                #endif
        }
        .defaultSize(width: 1100, height: 800)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu(SystemText.mac.pick("设备", "Device")) { DeviceCommands(model: model) }
        }

        Settings {
            SettingsView().environment(model)
        }
    }

    private static func model() -> AppModel {
        #if DEBUG
        if let model = Snapshot.model { return model }
        #endif
        return AppModel(compass: MacCompass(), store: .own)
    }
}
