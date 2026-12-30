import Foundation
import GenUICore

/// 一次要求办成了什么样。
public enum Outcome: Sendable {
    /// `isNew`:眼前有界面,可是说的是另一件事。
    case screen(Blueprint, isNew: Bool)
    /// 在眼前的界面上点几下就行。都试过,点得了。`notes`:顺手记的几笔。
    case touches([Touch], notes: [Note] = [])
    /// 请求没有走完。
    case failed(ModelError)
    /// 两次回答都不能用。
    case unusable(String)
    case cancelled

    public var blueprint: Blueprint? { if case .screen(let blueprint, _) = self { blueprint } else { nil } }
}

/// 边写边画时,现在可以画的部分。
public struct Sketch: Equatable, Sendable {
    public var blueprint: Blueprint
    /// 说的是另一件事:画成一个新界面,眼前的那个不动。
    public var isNew: Bool

    public init(_ blueprint: Blueprint, isNew: Bool = false) { (self.blueprint, self.isNew) = (blueprint, isNew) }
}

/// 把一句话变成一个界面:请模型写图纸,边写边画,不合格就说明原因再请它写一次。
/// 眼前已经有界面时,话是对着它说的:在上面点几下,换个样子,或者另画一个,由模型看着办。
public struct ScreenGenerator: Sendable {
    /// 平常一个界面不到一千个 token;一整封信、一段代码、一份计划要长得多。
    static let maxTokens = 8000
    static let attempts = 2

    private let provider: any ModelProvider
    private let model: String

    public init(provider: any ModelProvider, model: String = "") { (self.provider, self.model) = (provider, model) }

    /// `draw`:现在可以画的部分;nil 表示刚才画的不算数,先收起来。
    public func generate(_ request: ScreenRequest, briefing: Briefing = Briefing(), now: Date = .now, draw: @Sendable (Sketch?) async -> Void) async -> Outcome {
        var rejection: Rejection?
        // 写着用户说过的,都要在这里面找得到;找不到的标成猜的。
        let heard = request.heard(briefing)
        for _ in 0..<Self.attempts {
            let messages = Prompt.messages(for: request, briefing: briefing, now: now, rejected: rejection)
            do {
                return try await once(ModelRequest(model: model, messages: messages, maxTokens: Self.maxTokens), request, heard, draw)
            } catch let reason as Rejection {
                rejection = reason
                await draw(nil)
            } catch {
                await draw(nil)
                if Task.isCancelled || error is CancellationError { return .cancelled }
                return .failed(error as? ModelError ?? .interrupted)
            }
        }
        return .unusable(rejection?.reason ?? "")
    }

    /// 请一次。回答不能用时,抛出的 `Rejection` 里写着为什么。
    private func once(_ call: ModelRequest, _ request: ScreenRequest, _ heard: Heard, _ draw: @Sendable (Sketch?) async -> Void) async throws -> Outcome {
        var draft = BlueprintDraft(hasPhoto: request.hasPhoto), wasCut = false
        for try await event in provider.stream(call) {
            switch event {
            case .text(let text):
                do {
                    guard try draft.append(text), let blueprint = draft.blueprint else { continue }
                    // 语言不对,一看到就停,不等它写完。
                    try request.check(blueprint.locale)
                    await draw(Sketch((draft.isNew ? heard.seeing(request.front) : heard).mark(blueprint), isNew: draft.isNew && request.front != nil))
                } catch let error as BlueprintError {
                    // 已经写完的部分就不对,不用等它写完。
                    throw Rejection(reason: error.localizedDescription)
                }
            case .finished(let cut): wasCut = cut
            }
        }
        try Task.checkCancellation()
        if draft.isBlank { throw Rejection(reason: "回答是空白的") }
        if wasCut { throw Rejection(reason: "回答太长,没有写完") }
        do {
            switch try draft.finish() {
            case .screen(let blueprint, let isNew):
                try request.check(blueprint.locale)
                return .screen((isNew ? heard.seeing(request.front) : heard).mark(blueprint), isNew: isNew && request.front != nil)
            case .touches(let touches, let notes):
                // 办完的不能再点,可是能收起来、退回去。
                guard var front = request.front, front.completed == nil || touches.allSatisfy({ $0.order != nil }) else { throw BlueprintError.nothingToTouch }
                let marked = heard.mark(touches)
                _ = try front.apply(marked)
                return .touches(marked, notes: notes)
            }
        } catch {
            throw Rejection(answer: draft.answer, reason: error.localizedDescription)
        }
    }
}

private extension ScreenRequest {
    func check(_ answered: String) throws {
        guard locales.contains(answered) else { throw BlueprintError.badValue(path: "locale", reason: "应该是 \(locales[0])") }
    }
}
