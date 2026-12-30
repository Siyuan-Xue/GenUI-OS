import GenUIAgent
import SwiftUI

// 这个文件夹里是窗口自己的东西:工具栏、提示窗、设置和菜单。
// 全部用系统的组件、字体、颜色和玻璃,总是浅色,紧凑、方一点,一眼看得出不是 GenUI(见 AppPanel.swift)。
// 用 GenUI 的人只碰设备:GenUI 的功能和设计(Tokens、壁纸、宋体、墨黑按钮)都在设备上,不放在这里。

struct RootView: View {
    @Environment(AppModel.self) private var model
    /// 换过几次能不能打字。
    @State private var turn = 0
    /// 窗口里能摆东西的地方有多大。
    @State private var area = CGSize.zero

    var body: some View {
        @Bindable var model = model
        let _ = Batch.shared.count
        // 正在看的界面和确认在这里读,一路传下去:换设备和换界面赶在同一刻时,里面自己读会漏掉更新。
        Stage(device: model.device, home: model.home, screen: model.current, confirmation: model.confirmation, isComposing: model.isComposing, strip: strip)
            .frame(minWidth: 640, minHeight: 500)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { area = $0 }
            // 不能打字的设备,右下角有一条打字代替说话的。能打字的,输入栏在它自己的屏幕上。
            .overlay(alignment: .bottomTrailing) {
                // 每次都是新的一条:很快地换过去又换回来时,不会接着用淡出到一半的那条,里面还有上次的字。
                if !model.device.canType { RequestBar().id(turn).padding(RequestBar.margin).environment(\.isOverPicture, model.device == .glasses) }
            }
            .onChange(of: model.device.canType) { turn += 1 }
            // 照片拖到窗口的哪里都行,落在设备上。
            .overlay { PhotoDrop(isTargeted: $model.isDropping, add: model.add) }
            .toolbar { StageToolbar(model: model) }
            // 没有内容滚到工具栏下面,不用底色和分隔线。
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .modifier(SetupAlert())
            .fileImporter(isPresented: $model.isPickingPhotos, allowedContentTypes: Photo.types, allowsMultipleSelection: true) { result in
                if case .success(let files) = result { model.add(files.map(PhotoSource.file)) }
            }
            .onAppear(perform: model.refreshKey)
            // 界面要真的位置时去问。在系统设置里允许以后回来,再问一次。
            .task(id: model.need) { await model.lookAround() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await model.lookAround() } }
    }

    private var strip: CGFloat {
        guard !model.device.canType, let design = model.device.design else { return 0 }
        return RequestBar.strip(in: area) { DeviceStage.fit(model.device, design, in: area).touches($0) }
    }
}

extension NSApplication {
    /// 主窗口,不是设置窗口。
    var mainScene: NSWindow? { windows.first { $0.identifier?.rawValue.hasPrefix("main") == true } }
}
