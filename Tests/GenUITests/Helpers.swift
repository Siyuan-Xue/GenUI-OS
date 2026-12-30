import Fixtures
import Foundation
import GenUICore
@testable import GenUI

/// 只在内存里的偏好设置,测试完不留东西。
final class MemoryDefaults: UserDefaults, @unchecked Sendable {
    private var values: [String: Any] = [:]
    override func object(forKey name: String) -> Any? { values[name] }
    override func removeObject(forKey name: String) { values[name] = nil }
    override func bool(forKey name: String) -> Bool { values[name] as? Bool ?? false }
    override func string(forKey name: String) -> String? { values[name] as? String }
    override func set(_ value: Bool, forKey name: String) { values[name] = value }
    override func set(_ value: Any?, forKey name: String) { values[name] = value }
}

extension AppModel {
    /// 摆一个画好的界面(见 Fixtures/Screens)。摆过的就再摆出来。
    @discardableResult
    func show(fixture name: String) throws -> ScreenModel {
        if generated.contains(where: { $0.id == name }) { show(name) } else { add(ScreenModel(id: name, blueprint: try Fixture.load(name))) }
        return current!
    }
}

extension MemoryStore {
    /// 已经用了一周,放在一个临时的文件夹里。先读再存,和应用一样:没读过的那几份不会写。
    @discardableResult
    static func week(_ now: Date, file: URL = FileManager.default.temporaryDirectory.appending(path: "genui-week-\(UUID().uuidString)/memory.json")) -> MemoryStore {
        let store = MemoryStore(file: file)
        _ = store.load()
        store.save(.week(now: now))
        return store
    }
}

/// 2026 年 11 月 16 日,周一,上午 9:41:主屏幕上摆什么和几点有关。
let someMonday = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 16, hour: 9, minute: 41)) ?? .now
