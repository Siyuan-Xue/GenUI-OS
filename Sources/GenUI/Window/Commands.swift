import SwiftUI

/// 菜单里的"设备"。
struct DeviceCommands: View {
    var model: AppModel

    var body: some View {
        let text = SystemText.mac, current = model.device, listener = model.listener
        ForEach(Array(Device.allCases.enumerated()), id: \.element) { index, device in
            Toggle(device.name, isOn: Binding(get: { current == device }, set: { _ in model.display(on: device) }))
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
        }
        Divider()
        // 五种设备都一样。按住 Agent 键也是说话。
        Button(listener.isOn ? text.stopListening : text.speak, systemImage: "mic", action: model.toggleListening)
            .keyboardShortcut("l")
            .disabled(!model.canSpeak)
        Picker(text.spokenLanguage, selection: Binding(get: { listener.language }, set: { listener.language = $0 })) {
            Text(verbatim: "English").tag(SpokenLanguage.english)
            Text(verbatim: "中文").tag(SpokenLanguage.chinese)
        }
        Divider()
        Button(text.putAway, systemImage: "tray.and.arrow.down", action: model.putAway)
            .keyboardShortcut("h", modifiers: [.command, .shift])
            .disabled(model.current == nil || model.confirmation != nil)
    }
}
