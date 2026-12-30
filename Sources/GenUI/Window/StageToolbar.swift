import SwiftUI

/// 工具栏上只有一样:换设备。GenUI 自己的功能都在设备上,不放在这里。
struct StageToolbar: ToolbarContent {
    var model: AppModel

    var body: some ToolbarContent {
        let text = SystemText.mac
        ToolbarItem(placement: .principal) {
            Picker(text.pick("设备", "Device"), selection: Binding(get: { model.device }, set: { model.display(on: $0) })) {
                ForEach(Device.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .buttonBorderShape(.roundedRectangle(radius: 6))
            .help(text.pick("显示在哪种设备上", "The same GenUI on another device"))
            .appPanel()
            .environment(\.isOverPicture, model.device == .glasses)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}
