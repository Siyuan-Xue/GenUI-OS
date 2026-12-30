import Foundation
import GenUICore

/// 测试用的几个画好的界面。合在一起,每一种组件都用到了。
public enum Fixture {
    public static let names = ["flights", "repair", "trip", "menu", "here", "nearby", "reply", "tomorrow", "cities", "interest", "leaf", "running", "login", "colours", "english", "spending", "cold", "dinners"]

    public static func data(_ name: String) throws -> Data {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Screens") else { throw CocoaError(.fileNoSuchFile) }
        return try Data(contentsOf: url)
    }

    public static func load(_ name: String) throws -> Blueprint { try Blueprint.decode(data(name), hasPhoto: true) }
}
