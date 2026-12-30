import SwiftUI

/// 头朝哪里,界面停在房间的哪里。按住画面拖动或者按方向键,头才转过去;界面不跟着,它停在房间里。手一停,头就停:移动指针、滑动触控板,头都不动。
@MainActor @Observable
final class Gaze {
    /// 现在看到的。每一帧都在变,画房间的视图自己来取,不惊动别的界面。
    @ObservationIgnored private(set) var sight = Sight()
    /// 界面停在哪里。画的时候用 `shown`,它从原来的地方滑过来。
    private(set) var pin = Pin()
    @ObservationIgnored private(set) var shown = Pin()
    /// 界面不在眼前时,它在哪一边。还看得见一截时没有:知道它在哪里,边上的小按钮反而会盖住它。左右只剩一半时就出来,那时看得见的多半是空的。
    private(set) var side: Edge?
    /// 说界面在哪一边的小按钮占的地方。
    @ObservationIgnored var callFrame: CGRect?
    /// 有新的东西要看:界面看得见的不到 `share` 成,就到眼前来。
    func call(ifBelow share: Double) { if seen.share < share { call() } }
    /// 有东西要动了,从下一帧开始画。
    @ObservationIgnored var wake: () -> Void = {}
    /// 还在动,要一帧一帧地画。
    @ObservationIgnored private(set) var isMoving = false { didSet { if isMoving, !oldValue { wake() } } }

    @ObservationIgnored private var heading = Heading()
    /// 正前方的东西占着哪一块,以正对着眼睛的那一点为准。
    @ObservationIgnored private var content = CGRect(x: -Spread.column / 2, y: -250, width: Spread.column, height: 500)
    /// 按了方向键,正在转过去,每秒多少弧度。
    @ObservationIgnored private var drift = SIMD2<Double>.zero
    @ObservationIgnored private var isHeld = false
    @ObservationIgnored private var move: (from: Heading, spent: Double)?
    /// 系统设了"减弱动态效果":按方向键时直接转到,界面过来时也不滑。
    @ObservationIgnored var isCalm = false
    /// 旁白开着:转完头,界面就到眼前来。旁白量不出斜着的界面,只有正对着时位置才对。
    @ObservationIgnored var staysInFront = false

    /// 抬头、低头到这里为止。
    static let steepest = 72 * Double.pi / 180
    private static let moveTime = 0.7
    /// 按方向键时停得多快:开始时每秒转多少,一共就转它的几分之一。
    private static let drag = 3.4

    func resize(to size: CGSize) {
        guard size != sight.size else { return }
        sight.size = size
        settle()
        isMoving = true
    }

    /// 正前方的东西摆好了,占着这一块。左右、上下都从正对着眼睛的那一点量起。
    func place(_ content: CGRect) {
        guard content != self.content, content.width > 0, content.height > 0 else { return }
        self.content = content
        settle()
    }

    /// 手抓着房间拖:手指下面的东西跟着手指走。
    func drag(by offset: CGSize) {
        isHeld = true
        drift = .zero
        turn(-Double(offset.width) / sight.focal, Double(offset.height) / sight.focal)
        settle()
        isMoving = true
    }

    /// 松手。头停在这里,不再滑。
    func release() {
        isHeld = false
        isMoving = true
    }

    /// 转这么多,慢慢停下。按方向键时用。
    func turn(by angle: Heading) {
        isMoving = true
        if isCalm {
            turn(angle.yaw, angle.pitch)
            settle()
        } else {
            drift += SIMD2(angle.yaw, angle.pitch) * Self.drag
        }
    }

    /// 直接看向那里。测试用。
    func look(to next: Heading) {
        (heading, drift) = (next, .zero)
        settle()
        isMoving = true
    }

    /// 把界面叫到眼前:它从原来的地方滑过来。眼镜不能替人转头,能动的只有界面。
    func call() {
        let look = sight.heading
        let from = shown.heading
        // 正看着天花板或者脚下时也一样,停在正前方:停得平一点,就只看得见它的下半截或者上半截。
        pin.heading = look
        if isCalm || staysInFront { (move, shown.heading) = (nil, pin.heading) } else { move = (from, 0) }
        settle()
        isMoving = true
    }

    /// 过了 `time` 秒。
    func step(_ time: Double) {
        let time = min(time, 1 / 20)
        var isMoving = false
        if !isHeld, abs(drift.x) + abs(drift.y) > 0.004 {
            turn(drift.x * time, drift.y * time)
            drift *= exp(-time * Self.drag)
            isMoving = true
        }
        if let (from, spent) = move {
            let now = min(1, (spent + time) / Self.moveTime), eased = 1 - pow(1 - now, 4)
            shown.heading = Heading(yaw: from.yaw + from.turn(to: pin.heading) * eased, pitch: from.pitch + (pin.heading.pitch - from.pitch) * eased)
            move = now < 1 ? (from, spent + time) : nil
            isMoving = isMoving || now < 1
        }
        settle()
        if !isMoving, !isHeld, staysInFront, pin.heading != sight.heading { call() }
        self.isMoving = isMoving
    }

    private func turn(_ yaw: Double, _ pitch: Double) {
        heading = Heading(yaw: remainder(heading.yaw + yaw, 2 * .pi), pitch: min(Self.steepest, max(-Self.steepest, heading.pitch + pitch)))
    }

    private func settle() {
        if heading != sight.heading { sight.heading = heading }
        let seen = seen, side = seen.share < (seen.side == .top || seen.side == .bottom ? 0.3 : 0.45) ? seen.side : nil
        if side != self.side { self.side = side }
    }

    /// 界面看得见几成,看不见的在哪一边。上下、左右各算各的,取少的一头。
    private var seen: (side: Edge, share: Double) {
        guard sight.size.width > 0 else { return (.leading, 1) }
        let look = sight.heading, focal = sight.focal, center = sight.center
        let across = look.turn(to: pin.heading), down = look.pitch - pin.heading.pitch
        /// `off`:界面往这一边偏了多少。`edge`:从正前方到窗口这一边。`near`、`far`:从界面正对眼睛的那一点到它靠里、靠外的一边。
        func share(_ off: Double, _ edge: CGFloat, _ near: CGFloat, _ far: CGFloat) -> Double {
            let (edge, near, far) = (atan(Double(edge) / focal), atan(Double(near) / Sight.focal), atan(Double(far) / Sight.focal))
            return min(1, max(0, (edge - off + near) / (near + far)))
        }
        let half = content.width / 2, top = max(1, -content.minY), bottom = max(1, content.maxY)
        let wide = share(abs(across), center.x, half, half)
        let tall = down > 0 ? share(down, sight.size.height - center.y, top, bottom) : share(-down, center.y, bottom, top)
        return wide <= tall ? (across > 0 ? .trailing : .leading, wide) : (down > 0 ? .bottom : .top, tall)
    }
}
