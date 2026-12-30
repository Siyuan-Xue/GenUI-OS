import Foundation
import GenUICore

/// 记忆存在这台 Mac 上,没有服务器:做过的事在 memory.json,工作区是旁边 workspace 文件夹里的几个文件,每件大事在它的 goals 里各有一份。
/// 测试不给位置,只放在内存里。
@MainActor
final class MemoryStore {
    private let file: URL?
    /// 工作区的文件夹。用户可以打开,用任何编辑器改。
    let folder: URL?
    /// 读不出来又挪不开时,宁可不存,也不盖掉原来的。
    private var canSave = true
    /// 每份文件上次读到或者写下的样子。读不出来的那几份不在里面,也不写。
    private var seen: [Workspace.Page: String] = [:]
    /// 大事的文件名,和上次读到或者写下的内容。
    private var seenGoals: [String: Goal] = [:]
    private var goals: URL? { folder?.appending(path: "goals", directoryHint: .isDirectory) }

    init(file: URL? = nil) {
        self.file = file
        folder = file?.deletingLastPathComponent().appending(path: "workspace", directoryHint: .isDirectory)
    }

    /// 应用自己的那一份。
    static var own: MemoryStore {
        guard let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return MemoryStore() }
        return MemoryStore(file: folder.appending(path: Bundle.main.bundleIdentifier ?? "com.genui.mac").appending(path: "memory.json"))
    }

    func load() -> Memory {
        var memory = loadThings()
        refresh(&memory.workspace)
        return memory
    }

    private func loadThings() -> Memory {
        guard let file, FileManager.default.fileExists(atPath: file.path) else { return Memory() }
        guard let data = try? Data(contentsOf: file) else { canSave = false; return Memory() }
        if let memory = try? Self.decoder.decode(Memory.self, from: data) { return memory }
        // 坏了,或者是更新的版本写的:挪到旁边留着,从头开始记。
        let aside = file.deletingLastPathComponent().appending(path: "memory-\(Int(Date.now.timeIntervalSince1970)).json")
        do { try FileManager.default.moveItem(at: file, to: aside) } catch { canSave = false }
        return Memory()
    }

    /// 重新读工作区:用户可能刚在编辑器里改过。画界面之前、写之前都先读。文件不在了,就回到刚装好的样子。
    func refresh(_ workspace: inout Workspace) {
        guard let folder else { return }
        for page in Workspace.Page.allCases {
            let url = folder.appending(path: page.file)
            guard FileManager.default.fileExists(atPath: url.path) else {
                workspace[page] = Workspace()[page]
                seen[page] = ""
                continue
            }
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { seen[page] = nil; continue }
            workspace[page] = text
            seen[page] = workspace[page]
        }
        let files = goals.flatMap { try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) } ?? []
        let read = files.filter { $0.pathExtension == "md" }.compactMap { url in
            (try? String(contentsOf: url, encoding: .utf8)).map { (name: url.lastPathComponent, goal: Goal(parsing: $0, file: url.lastPathComponent)) }
        }
        seenGoals = [:]
        // 文件名和标题对得上的先算。用户复制了一份来改、标题还一样的,用文件名当名字:当成同一件,存的时候就丢了一份。
        for (name, goal) in read.sorted(by: { ($0.name == $0.goal.file ? 0 : 1, $0.name) < ($1.name == $1.goal.file ? 0 : 1, $1.name) }) {
            var goal = goal
            if seenGoals.values.contains(where: { $0.name.lowercased() == goal.name.lowercased() }) { goal.name = String(name.dropLast(3)) }
            seenGoals[name] = goal
        }
        workspace.load(Array(seenGoals.values))
    }

    /// 清空:读不出来的那几份也写成刚装好的样子。
    func clear() {
        for page in Workspace.Page.allCases { seen[page] = seen[page] ?? "" }
        save(Memory())
    }

    @discardableResult
    func save(_ memory: Memory) -> Bool {
        guard let file, canSave else { return false }
        do {
            let files = FileManager.default
            try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try write(Self.encoder.encode(memory), to: file)
            try save(memory.workspace)
            return true
        } catch { NSLog("GenUI: 记忆没有存下来(%@)", (error as NSError).domain) }
        return false
    }

    /// 只写变了的那几份。第一次存的时候都写,打开文件夹就看得到。忘掉的大事,文件也删掉。
    private func save(_ workspace: Workspace) throws {
        guard let folder else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        for page in Workspace.Page.allCases {
            guard let old = seen[page], old != workspace[page] else { continue }
            try write(Data(workspace[page].utf8), to: folder.appending(path: page.file))
            seen[page] = workspace[page]
        }
        guard let goals else { return }
        let files = Dictionary(workspace.goals.map { ($0.file, $0) }) { first, _ in first }
        if !files.isEmpty { try FileManager.default.createDirectory(at: goals, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]) }
        for (name, goal) in files where seenGoals[name] != goal { try write(Data(goal.text.utf8), to: goals.appending(path: name)) }
        // Mac 的文件名不分大小写:只改了大小写的,就是刚写下的那一份。
        let kept = Set(files.keys.map { $0.lowercased() })
        for name in seenGoals.keys where !kept.contains(name.lowercased()) { try FileManager.default.removeItem(at: goals.appending(path: name)) }
        seenGoals = files
    }

    private func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
        // 只有本人能读。
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()
    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
