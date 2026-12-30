import Foundation
import Testing

/// 漏画只在真的窗口里出现,单元测试里重现不了。这里只看着写法;
/// 真的窗口用 tools/screenshots.sh 查:刚打开就写一行 `ask:pottery wait:700`,拍到的应该是正在准备,不是主屏幕。
@Suite("状态变了,界面一定跟着变")
struct ChangeTests {
    @Test("改状态都经过 change,不直接用 withAnimation", arguments: ["AppModel", "ScreenModel"])
    func oneWay(file: String) throws {
        let source = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources/GenUI/\(file).swift")
        #expect(try !String(contentsOf: source, encoding: .utf8).contains("withAnimation("))
    }
}
