import Foundation

/// 请哪一家的模型来画。要换一家:写一个 `ModelProvider`,把 `current` 换成它。
public struct Service: Sendable {
    /// 界面上怎么称呼它。
    public let name: String
    /// 它把数据存放在哪里。发出去之前要告诉用户。
    public let home: (chinese: String, english: String)
    /// 用它的哪个模型。
    public let model: String
    /// 拿着用户填的密钥去请它。
    public let provider: @Sendable (_ key: @escaping @Sendable () throws -> String) -> any ModelProvider

    public static let deepSeek = Service(name: "DeepSeek", home: ("中国", "China"), model: "deepseek-flash") { DeepSeek(key: $0) }
    public static let current = deepSeek
}
