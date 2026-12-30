import Foundation
import Observation

/// 听用户说话,把认出来的字一点一点写出来。
@MainActor @Observable
final class Listener {
    enum Phase: Equatable {
        case off
        /// 等系统问完权限、打开麦克风。
        case starting
        case downloading(Double)
        case listening
    }

    enum Problem: Equatable {
        case ear(EarError)
        case nothingHeard
    }

    private(set) var phase = Phase.off
    private(set) var problem: Problem?
    /// 语音模型在松手以后才下载好:告诉用户现在可以说了。
    private(set) var isNowReady = false
    /// 声音有多大,已经变平滑。
    private(set) var level = 0.0

    var language: SpokenLanguage {
        didSet {
            guard language != oldValue else { return }
            defaults.set(language.rawValue, forKey: Self.languageKey)
            // 正在听的时候换语言:已经认出来的留着,接着用新的语言听。
            if phase != .off { restart() }
        }
    }
    private static let languageKey = "spokenLanguage"

    @ObservationIgnored private let ear: any Ear
    @ObservationIgnored private let defaults: UserDefaults
    /// 这么久没有听到新的字,就自己停下,不让麦克风一直开着。
    @ObservationIgnored private let patience: Duration
    /// 不是按住说的:说了几个字以后停这么久,就算说完了。
    @ObservationIgnored private let pause: Duration
    @ObservationIgnored private var session: Session?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []

    /// 一次说话。
    private struct Session {
        let id = UUID()
        /// 说话之前已经有的字。
        let before: String
        let write: (String) -> Void
        /// 听到了话,而且说完了。
        let finish: () -> Void
        /// 按着说话的键。松开才算说完,中间停多久都行。
        var isHeld = false
        var settled = "", latest = ""
        var lastHeard = ContinuousClock.now

        var text: String { Session.join(before, settled + latest) }

        /// 接在已有的字后面。英文之间要空一格,中文不用。
        static func join(_ before: String, _ said: String) -> String {
            let said = said.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let last = before.last, let first = said.first, !last.isWhitespace else { return before + said }
            let needsSpace = (last.isASCII || first.isASCII) && !first.isPunctuation
            return before + (needsSpace ? " " : "") + said
        }
    }

    init(ear: any Ear = MacEar(), defaults: UserDefaults = .standard, patience: Duration = .seconds(15), pause: Duration = .seconds(2)) {
        (self.ear, self.defaults, self.patience, self.pause) = (ear, defaults, patience, pause)
        language = defaults.string(forKey: Self.languageKey).flatMap(SpokenLanguage.init) ?? .preferred()
    }

    var isOn: Bool { phase != .off }

    // MARK: 开始和停下

    /// `before`:已经有的字。`write`:认出来的字连同前面的,一起写回去。`finish`:听到了话,而且说完了。
    func start(after before: String, isHeld: Bool = false, write: @escaping (String) -> Void, finish: @escaping () -> Void = {}) {
        guard !isOn else { return }
        drop()
        (problem, isNowReady, phase) = (nil, false, .starting)
        let session = Session(before: before, write: write, finish: finish, isHeld: isHeld)
        self.session = session
        let events = ear.listen(in: language)
        tasks = [
            Task { [weak self] in
                do {
                    for try await event in events { self?.take(event, session.id) }
                    self?.end(session.id, nil)
                } catch { self?.end(session.id, error as? EarError ?? .unavailable) }
            },
            Task { [weak self, patience, pause] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: min(patience / 4, pause / 4, .seconds(1)))
                    guard let self, let current = self.session, current.id == session.id else { return }
                    let isDone = !current.isHeld && !(current.settled + current.latest).isEmpty
                    if phase == .listening, ContinuousClock.now - current.lastHeard > (isDone ? min(pause, patience) : patience) { return stop() }
                }
            },
        ]
    }

    /// 打的字当作刚说完的话:不开麦克风,从听到以后起走同一条路。
    func hear(_ said: String, after before: String, write: @escaping (String) -> Void, finish: @escaping () -> Void = {}) {
        cancel()
        (problem, isNowReady) = (nil, false)
        let session = Session(before: before, write: write, finish: finish)
        self.session = session
        take(.heard(said, isFinal: true), session.id)
        end(session.id, nil)
    }

    /// 说完了。最后几个字可能要再等一下才定下来。
    func stop() {
        guard isOn else { return }
        ear.finish()
    }

    /// 马上停,后面认出来的都不要了。用户自己开始打字,或者已经把话发出去的时候用。
    func cancel() {
        guard isOn else { return }
        ear.finish()
        drop()
        (phase, level) = (.off, 0)
    }

    func clearProblem() { (problem, isNowReady) = (nil, false) }

    private func restart() {
        guard let session else { return }
        cancel()
        start(after: session.text, isHeld: session.isHeld, write: session.write, finish: session.finish)
    }

    private func drop() {
        tasks.forEach { $0.cancel() }
        (tasks, session) = ([], nil)
    }

    // MARK: 听到了什么

    private func take(_ event: EarEvent, _ id: UUID) {
        guard var session, session.id == id else { return }
        switch event {
        case .downloading(let fraction): phase = .downloading(fraction)
        case .listening:
            phase = .listening
            session.lastHeard = .now
        // 变大时跟得紧,变小时慢慢落下来。
        case .level(let new): level += (new - level) * (new > level ? 0.5 : 0.15)
        case .heard(let text, let isFinal):
            let old = session.text
            if isFinal { (session.settled, session.latest) = (session.settled + text, "") } else { session.latest = text }
            if session.text != old {
                session.lastHeard = .now
                session.write(session.text)
            }
        }
        self.session = session
    }

    private func end(_ id: UUID, _ error: EarError?) {
        guard let session, session.id == id else { return }
        let wasDownloading = if case .downloading = phase { true } else { false }, heard = !session.settled.isEmpty || !session.latest.isEmpty
        if let error { problem = .ear(error) } else if wasDownloading { isNowReady = true } else if !heard { problem = .nothingHeard }
        drop()
        (phase, level) = (.off, 0)
        if error == nil, heard { session.finish() }
    }
}
