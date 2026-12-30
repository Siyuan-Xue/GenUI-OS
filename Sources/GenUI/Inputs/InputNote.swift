import GenUIAgent
import SwiftUI

/// 正在说话、放照片时的一句说明。总在设备上:手机、平板、电脑写在屏幕的输入栏里,手表和眼镜写在说的话旁边。
struct InputNote: Equatable {
    /// `prompt`:请用户开口。说了第一个字就不用再写了。
    enum Kind { case plain, prompt }
    var kind = Kind.plain
    var words: String

    /// 同一时刻只说一件事,最要紧的在前。
    @MainActor static func current(_ model: AppModel, _ text: SystemText) -> InputNote? {
        // 确认界面开着时,听到什么写在那里(见 SpokenAnswer)。
        if model.confirmation == nil, let note = hearing(model.listener, text, model.words) { return note }
        if let talk = model.talkProblem { return .init(words: text.explain(talk)) }
        if let problem = model.photoProblem { return .init(words: text.explain(problem)) }
        if let service = model.photoDestination { return .init(words: text.photosGo(to: service)) }
        return nil
    }

    /// 听的时候,或者没能听的时候,要说的。
    @MainActor static func hearing(_ listener: Listener, _ text: SystemText, _ words: String) -> InputNote? {
        switch listener.phase {
        case .starting: return .init(kind: .prompt, words: text.openingMicrophone)
        case .downloading(let fraction): return .init(words: text.downloading(listener.language, fraction))
        case .listening: return words.isEmpty ? .init(kind: .prompt, words: text.listening) : nil
        case .off: break
        }
        // 不能用麦克风是应用的事,在窗口的提示窗里说。
        if let problem = listener.problem, problem != .ear(.notAllowed) { return .init(words: text.explain(problem)) }
        return listener.isNowReady ? .init(words: text.readyToSpeak) : nil
    }
}
