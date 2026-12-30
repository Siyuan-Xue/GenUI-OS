import Foundation

/// 不联网的模型:按顺序放出事先准备好的回答,一个字一个字地来。没有密钥时的几句开场(`Starter`)和测试都用它。
public struct Replay: ModelProvider {
    public enum Turn: Sendable {
        case answer(String, cut: Bool = false)
        case failure(ModelError, after: String = "")
        /// 一直等,直到被取消。
        case silence
    }

    private let turns: Turns
    private let pause: Duration
    private let piece: Int

    /// 每隔 `pause` 放出 `piece` 个字。
    public init(_ turns: [Turn], pause: Duration = .zero, piece: Int = 12) {
        self.turns = Turns(turns)
        self.pause = pause
        self.piece = piece
    }

    /// 收到过的请求。
    public var requests: [ModelRequest] { get async { await turns.requests } }

    private actor Turns {
        private var rest: [Turn]
        private(set) var requests: [ModelRequest] = []
        init(_ turns: [Turn]) { rest = turns }
        func next(_ request: ModelRequest) -> Turn? {
            requests.append(request)
            // 只剩最后一个时重复用它。
            return rest.count > 1 ? rest.removeFirst() : rest.first
        }
    }

    public func stream(_ request: ModelRequest) -> AsyncThrowingStream<ModelEvent, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                func say(_ text: String) async throws {
                    var rest = text[...]
                    while !rest.isEmpty {
                        if pause > .zero { try await Task.sleep(for: pause) }
                        try Task.checkCancellation()
                        continuation.yield(.text(String(rest.prefix(piece))))
                        rest = rest.dropFirst(piece)
                    }
                }
                do {
                    switch await turns.next(request) {
                    case .answer(let text, let cut)?:
                        try await say(text)
                        continuation.yield(.finished(wasCut: cut))
                        continuation.finish()
                    case .failure(let error, let text)?:
                        try await say(text)
                        continuation.finish(throwing: error)
                    case .silence?:
                        try await Task.sleep(for: .seconds(3600))
                    case nil: continuation.finish(throwing: ModelError.interrupted)
                    }
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
