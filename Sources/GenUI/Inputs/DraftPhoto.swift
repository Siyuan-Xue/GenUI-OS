import AppKit
import GenUIAgent
import SwiftUI
import UniformTypeIdentifiers

/// 输入栏里还没发出去的一张照片。已经缩小,去掉了地点、时间和机型。
struct DraftPhoto: Identifiable, Equatable {
    let id = UUID()
    let data: Data
    let image: NSImage

    init?(_ data: Data) {
        guard let image = NSImage(data: data) else { return nil }
        (self.data, self.image) = (data, image)
    }

    static func == (one: Self, other: Self) -> Bool { one.id == other.id }
}

/// 照片从哪里来:选的或拖进来的文件,或者直接是图。
enum PhotoSource: Sendable {
    case file(URL)
    /// 拖过来时才临时写出来的文件(比如从"照片"里拖),读完就删。
    case temporary(URL)
    case image(Data)

    func open() throws(Photo.Problem) -> Data {
        switch self {
        case .file(let url): return try Photo.open(url)
        case .temporary(let url):
            defer { try? FileManager.default.removeItem(at: url) }
            return try Photo.open(url)
        case .image(let data): return try Photo.open(data)
        }
    }

    /// 剪贴板里的照片。剪贴板里还有文字时不算,照常粘贴文字。
    @MainActor static func pasted(from board: NSPasteboard = .general) -> [PhotoSource] {
        let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if !files.isEmpty { return files.map(PhotoSource.file) }
        // 从网页上拷的图常常带着它的网址,那也算图。
        if let words = board.string(forType: .string), !words.hasPrefix("http") { return [] }
        return picture(on: board).map { [.image($0)] } ?? []
    }

    static let pictures = [NSPasteboard.PasteboardType.png, .init(UTType.jpeg.identifier), .init(UTType.heic.identifier), .tiff]

    /// 直接放在剪贴板或拖放里的一张图。
    static func picture(on board: NSPasteboard) -> Data? { pictures.lazy.compactMap { board.data(forType: $0) }.first }
}

/// 把照片拖到窗口里的任何地方都行。它盖在最上面,只接拖放,点击照常落在下面的界面上。
/// 不用 SwiftUI 的 `dropDestination`:正在打字时,文字框会先接住文件,写进一串路径。
struct PhotoDrop: NSViewRepresentable {
    @Binding var isTargeted: Bool
    var add: @MainActor ([PhotoSource]) -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }

    func updateNSView(_ view: Catcher, context: Context) {
        view.onTarget = { isTargeted = $0 }
        view.add = add
    }

    final class Catcher: NSView {
        var onTarget: (Bool) -> Void = { _ in }
        var add: @MainActor ([PhotoSource]) -> Void = { _ in }

        init() {
            super.init(frame: .zero)
            registerForDraggedTypes([.fileURL] + PhotoSource.pictures + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) })
        }

        required init?(coder: NSCoder) { nil }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func draggingEntered(_ info: any NSDraggingInfo) -> NSDragOperation {
            onTarget(true)
            return .copy
        }

        override func draggingUpdated(_ info: any NSDraggingInfo) -> NSDragOperation { .copy }
        override func draggingExited(_ info: (any NSDraggingInfo)?) { onTarget(false) }
        override func draggingEnded(_ info: any NSDraggingInfo) { onTarget(false) }

        override func performDragOperation(_ info: any NSDraggingInfo) -> Bool {
            onTarget(false)
            let board = info.draggingPasteboard
            if let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty {
                add(files.map(PhotoSource.file))
            } else if let promises = board.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver], !promises.isEmpty {
                promises.forEach(receive)
            } else if let picture = PhotoSource.picture(on: board) {
                add([.image(picture)])
            } else { return false }
            return true
        }

        private func receive(_ promise: NSFilePromiseReceiver) {
            promise.receivePromisedFiles(atDestination: FileManager.default.temporaryDirectory, options: [:], operationQueue: .main) { [weak self] url, error in
                MainActor.assumeIsolated {
                    if error == nil { self?.add([.temporary(url)]) }
                }
            }
        }
    }
}

/// 在主窗口里按 ⌘V:剪贴板里是照片就放进输入栏,是文字就照常粘贴。
/// 输入栏正在编辑时,系统会把 ⌘V 交给文字框,而文字框不收照片,所以在它前面先看一眼。
@MainActor enum PhotoPaste {
    private static var monitor: Any?
    /// 试的时候换成自己的,不碰用户的剪贴板。
    static var board = NSPasteboard.general

    static func install(_ add: @escaping @MainActor ([PhotoSource]) -> Void) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, event.charactersIgnoringModifiers == "v",
                  event.window != nil, event.window === NSApp.mainScene else { return event }
            let photos = PhotoSource.pasted(from: board)
            guard !photos.isEmpty else { return event }
            add(photos)
            return nil
        }
    }
}
