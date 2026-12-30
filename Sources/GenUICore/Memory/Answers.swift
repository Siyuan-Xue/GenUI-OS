import Synchronization

/// 问过的话记着答案,只在内存里,不写到别处。
/// 主屏幕每次都要把做过的每件事重新看一遍:牵不牵涉健康、说的是哪一天、几点。这些规则慢,可是同样的话答案总是一样。
final class Answers<Question: Hashable & Sendable, Answer: Sendable>: Sendable {
    private let known = Mutex<[Question: Answer]>([:])

    func callAsFunction(_ question: Question, _ find: () -> Answer) -> Answer {
        if let answer = known.withLock({ $0[question] }) { return answer }
        let answer = find()
        known.withLock {
            // 记得太多了就从头记起。
            if $0.count >= 1000 { $0 = [:] }
            $0[question] = answer
        }
        return answer
    }
}
