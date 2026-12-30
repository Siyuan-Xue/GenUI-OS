import Foundation
@testable import GenUI

/// 按写好的顺序"听"。
final class ScriptedEar: Ear, @unchecked Sendable {
    var events: [EarEvent]
    var failure: EarError?
    private let pause: Duration
    /// 说完以后等人按停止。
    var waits: Bool
    private let lock = NSLock()
    private var isFinished = false
    private(set) var starts = 0

    init(_ events: [EarEvent], failure: EarError? = nil, pause: Duration = .milliseconds(5), waits: Bool = true) {
        (self.events, self.failure, self.pause, self.waits) = (events, failure, pause, waits)
    }

    func listen(in language: SpokenLanguage) -> AsyncThrowingStream<EarEvent, any Error> {
        lock.withLock { (isFinished, starts) = (false, starts + 1) }
        return AsyncThrowingStream { continuation in
            let task = Task {
                for event in events {
                    try? await Task.sleep(for: pause)
                    continuation.yield(event)
                }
                if let failure { return continuation.finish(throwing: failure) }
                while waits, !Task.isCancelled, !lock.withLock({ isFinished }) { try? await Task.sleep(for: .milliseconds(5)) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func finish() { lock.withLock { isFinished = true } }
}
