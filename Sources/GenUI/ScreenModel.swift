import AppKit
import GenUIAgent
import GenUICore
import SwiftUI

/// 一个界面:从用户的一句话,到画出来,再到用户操作它、对着它又说几句。
/// 每个界面自己拿着自己的状态,所以切换时旧的界面淡出,不会读到新的内容。
@MainActor @Observable
final class ScreenModel: Identifiable {
    enum Phase: Equatable {
        case waiting
        /// 对着它又说了一句,正在请模型看。原来的样子还在,先不能操作。
        case changing
        /// 边写边画:能看,还不能操作。
        case drawing
        case ready
        case failed(Problem)
    }

    enum Problem: Equatable {
        case model(ModelError)
        /// 模型写的图纸两次都不合格。
        case unusable
    }

    let id: String
    private(set) var request: ScreenRequest?
    /// 对着这个界面说的、正在请模型看的那一句,连同说的时候的样子。
    private(set) var talk: ScreenRequest?
    /// 接着另一个界面说的:在那里说过的话。
    @ObservationIgnored private let earlier: [String]
    /// 用户附的照片。
    private(set) var photos: [NSImage]
    private(set) var phase = Phase.waiting
    /// 画出来的内容。收起来重画的时候也留着上一份,正在淡出的界面还要用。
    var state = ScreenState(.blank)
    /// 画过几遍。换了一个答案,就回到最上面看。
    private(set) var drawings = 0
    /// 用户在上面选了什么。时间线和记忆从这里知道。中间的是动之前的样子。
    @ObservationIgnored var didEdit: (ScreenModel, ScreenState, String?) -> Void = { _, _, _ in }
    /// 哪一天打开的。过了一夜,"明天"就该写成"今天"。
    @ObservationIgnored private(set) var day = Date.distantPast

    init(request: ScreenRequest, earlier: [String] = []) {
        id = UUID().uuidString
        (self.request, self.earlier) = (request, earlier)
        photos = request.photos.compactMap(NSImage.init(data:))
    }

    /// 已经画好的一份:一件大事的计划。
    init(id: String, blueprint: Blueprint) {
        self.id = id
        (request, photos, earlier) = (nil, [], [])
        (state, phase) = (ScreenState(blueprint), .ready)
    }

    /// 做过的一件事:还是上次的样子,选过的都在。不请模型。
    init(_ thing: Thing, now: Date) {
        id = thing.id
        request = thing.words.isEmpty ? nil : ScreenRequest(words: thing.words)
        (photos, earlier) = ([], [])
        day = now
        (state, phase) = (thing.state(now: now), .ready)
    }

    /// 有画好的样子可看。
    private var isDrawn: Bool { phase == .ready || phase == .changing }

    var name: String {
        isDrawn ? state.blueprint.name : request == nil ? id : asked
    }

    /// 用户要的是什么。只有照片时没有原话。
    var asked: String {
        guard let request else { return "" }
        return request.words.isEmpty ? text.photoOnly(photos.count) : request.words
    }

    /// 正在办的是哪一句。
    var saying: String {
        guard let talk else { return asked }
        return talk.fresh.words.isEmpty ? text.photoOnly(talk.fresh.photos.count) : talk.fresh.words
    }

    var text: SystemText {
        SystemText(isEnglish: isDrawn ? state.blueprint.locale.hasPrefix("en") : request.map { !$0.isChinese } ?? state.blueprint.locale.hasPrefix("en"))
    }

    var isWorking: Bool { phase == .waiting || phase == .changing || phase == .drawing }

    /// `item`:动的是哪一条(`Glance` 的编号)。换一种设备,就从这一条接着看。
    func update(at item: String? = nil, _ edit: (inout ScreenState) -> Void) {
        guard phase == .ready else { return }
        let old = state
        var next = state
        edit(&next)
        // 办好的事退不掉:付过款再点别的航班,不能就当没有付过。
        guard old.completed == nil || next.completed != nil else { return }
        change(.glide) {
            state = next
            didEdit(self, old, item)
        }
    }

    /// 说了一句,请模型把这个界面重画好了:和动一下一样,是一步。`old`:重画以前的样子。
    func redrawn(from old: ScreenState) { if phase == .ready { didEdit(self, old, nil) } }

    /// 正在拖一个滑块:没拖以前的样子。
    @ObservationIgnored private var beforeSlide: ScreenState?

    /// 拖着一个滑块。跟着变的地方马上变,不等动画;松了手才算一步,也才记下来。
    func slide(_ id: String, to value: Double, isDone: Bool) {
        guard phase == .ready, case .slider(let props)? = state.blueprint.component(id)?.kind else { return beforeSlide = nil }
        if beforeSlide == nil { beforeSlide = state }
        let value = props.snapped(value)
        if state.sliders[id] != value { state.sliders[id] = value }
        guard isDone, let old = beforeSlide else { return }
        beforeSlide = nil
        if old != state { didEdit(self, old, id) }
    }

    /// 把一条理解换成另一个候选。
    func correct(_ item: Understanding, to value: String) {
        guard state.understanding[item.id]?.value != value else { return }
        update { $0.editUnderstanding(item.id, to: value) }
    }

    // MARK: 真的东西

    /// 应用问到了用户在哪里,附近有什么。不是用户动的,不算一步。
    func learn(_ edit: (inout Nearby) -> Void) {
        var next = state
        edit(&next.nearby)
        if next != state { change(.glide) { state = next } }
    }

    // MARK: 往回

    /// 现在的样子:画的是什么,选了什么。时间线上一步存一份,退回去就照着摆。正在画的、没画成的没有。
    var look: ScreenState? { phase == .ready ? state.bare : nil }

    /// 照那时候的样子摆。正在画的不动。
    func restore(_ look: ScreenState) {
        guard !isWorking, look != self.look else { return }
        var next = look
        next.keepNearby(of: state)
        change(.glide) { (state, phase) = (next, .ready) }
    }

    // MARK: 对着它说

    /// 又说了一句。原来的样子先留着,等模型看完再变。
    func hear(_ next: ScreenRequest, looking: String?) {
        guard phase == .ready else { return }
        // 没有原话的(一件大事的计划),标题就是它。确切的地方不发给模型,所以用不写着它的那一份。
        let first = request ?? ScreenRequest(words: state.bare.resolve(state.blueprint.title))
        change(.glide) { (talk, phase) = (first.saying(next, to: state, looking: looking), .changing) }
    }

    /// 这一句不算了:没有办成,或者停下了。回到说之前的样子。
    func unhear() {
        guard var front = talk?.front else { return }
        front.keepNearby(of: state)
        change(.glide) { (state, talk, phase) = (front, nil, .ready) }
    }

    /// 这一句只要在上面点几下。算一步。返回按了主要按钮没有。
    func touch(_ touches: [Touch]) -> Bool {
        guard let talk, talk.front != nil else { return false }
        unhear()
        let front = state
        var next = front
        let isPressed = (try? next.apply(touches)) ?? false
        guard next != front else { return isPressed }
        next.later = talk.later
        update(at: next.spot(touches)) { $0 = next }
        return isPressed
    }

    // MARK: 生成

    /// 从头来。`request`:话变了,比如还没画好又说了一句。
    func restart(_ request: ScreenRequest? = nil) {
        change(.glide) {
            if let request { (self.request, photos) = (request, request.photos.compactMap(NSImage.init(data:))) }
            phase = .waiting
        }
    }

    /// 模型写好了一部分。nil 表示刚才画的不算数。
    func draw(_ blueprint: Blueprint?) {
        change(.glide) {
            guard let blueprint else {
                if let front = talk?.front { (state, phase) = (front, .changing) } else { phase = .waiting }
                return
            }
            var next = ScreenState(blueprint, isDraft: true)
            next.keepNearby(of: state)
            // 换一个样子时,新的有了内容才换掉旧的,不先闪成一个空架子。
            guard talk == nil || Region.allCases.contains(where: { !next.top(in: $0).isEmpty }) else { return }
            if phase == .changing { drawings += 1 }
            (state, phase) = (next, .drawing)
        }
    }

    /// 返回重画以前的样子。第一次画的没有。今天画的也算今天打开过的:收起来再点开还是它,拍的照片也还在。
    @discardableResult
    func finish(_ outcome: Outcome, now: Date = .now) -> ScreenState? {
        let front = talk?.front
        change(.glide) {
            switch outcome {
            case .screen(let blueprint, _):
                if phase == .changing { drawings += 1 }
                var next = ScreenState(blueprint.drawn(now: now), later: talk?.later ?? earlier)
                next.keepNearby(of: state)
                (state, day) = (next, now)
                if let talk, !talk.fresh.photos.isEmpty { photos = talk.photos.compactMap(NSImage.init(data:)) }
                (talk, phase) = (nil, .ready)
                AccessibilityNotification.Announcement(state.resolve(blueprint.title)).post()
            case .failed(let error): phase = .failed(.model(error))
            case .touches, .unusable, .cancelled: phase = .failed(.unusable)
            }
        }
        return front
    }
}
