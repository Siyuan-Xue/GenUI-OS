import Foundation

/// 发给模型的一段对话。和哪一家的模型无关。
public struct ModelMessage: Sendable, Equatable {
    public enum Role: String, Sendable { case system, user, assistant }
    public var role: Role
    public var text: String
    /// JPEG 或 PNG。
    public var photos: [Data]

    public init(_ role: Role, _ text: String, photos: [Data] = []) {
        self.role = role
        self.text = text
        self.photos = photos
    }
}

public struct ModelRequest: Sendable {
    public var model: String
    public var messages: [ModelMessage]
    /// 回答最长多少。
    public var maxTokens: Int

    public init(model: String, messages: [ModelMessage], maxTokens: Int) {
        self.model = model
        self.messages = messages
        self.maxTokens = maxTokens
    }
}

public enum ModelEvent: Sendable, Equatable {
    case text(String)
    /// `wasCut`:写到长度上限被截断。
    case finished(wasCut: Bool)
}

/// 一家模型的接口。要换模型,只要再写一个。
public protocol ModelProvider: Sendable {
    func stream(_ request: ModelRequest) -> AsyncThrowingStream<ModelEvent, any Error>
}

/// 请求没有走完的原因。给用户看的话由界面写。
public enum ModelError: Error, Equatable, Sendable {
    case noKey
    /// 钥匙串里有密钥,但用户没有允许读取。
    case keyLocked
    case wrongKey
    case noCredit
    case tooManyRequests
    case busy
    case offline
    case timeout
    /// 说到一半断了。
    case interrupted
    /// 模型一方不处理这个要求。
    case refused
    /// 请求本身写得不对,是应用的问题。
    case badRequest(Int)
}
