import AppKit
import GenUICore
import IOSurface
import QuartzCore
import SwiftUI

/// 房间,和停在里面的界面。两样在同一帧里一起画,转头时才不会错开。
struct WornScene: NSViewRepresentable {
    @Environment(AppModel.self) private var model
    @Environment(\.appearsActive) private var isWindowActive
    var gaze: Gaze
    var spread: Spread
    /// 界面停在哪一边。玻璃从这里知道后面是什么颜色。
    var heading: Heading
    var home: Home
    var screen: ScreenModel?
    var confirmation: ScreenState.Confirmation?
    var isComposing: Bool

    func makeNSView(context: Context) -> WornSceneView { WornSceneView(gaze: gaze, face: Face(self, context)) }

    func updateNSView(_ view: WornSceneView, context: Context) {
        view.isConfirming = confirmation != nil
        // 房间里只看得见确认的那一张:点它外面的哪里都算取消。
        view.tap = { if model.confirmation != nil { model.cancelConfirmation() } }
        // 里面是另起的一块 SwiftUI:换界面的动画要亲手带进去。
        withTransaction(context.transaction) { view.face.update(self, context) }
        view.needsLayout = true
    }

    /// 界面要画的东西。
    @MainActor @Observable
    final class Face {
        private(set) var home: Home
        private(set) var screen: ScreenModel?
        private(set) var confirmation: ScreenState.Confirmation?
        private(set) var isComposing: Bool
        private(set) var spread: Spread
        private(set) var heading: Heading
        private(set) var isWindowActive: Bool
        private(set) var environment: EnvironmentValues

        init(_ scene: WornScene, _ context: Context) {
            (home, screen, confirmation, isComposing) = (scene.home, scene.screen, scene.confirmation, scene.isComposing)
            (spread, heading, isWindowActive, environment) = (scene.spread, scene.heading, scene.isWindowActive, context.environment)
        }

        func update(_ scene: WornScene, _ context: Context) {
            (home, screen, confirmation, isComposing) = (scene.home, scene.screen, scene.confirmation, scene.isComposing)
            (spread, heading, isWindowActive, environment) = (scene.spread, scene.heading, scene.isWindowActive, context.environment)
        }
    }
}

/// 停在房间里的一处。
private struct PinnedFace: View {
    var face: WornScene.Face
    var side: Spread.Side
    var gaze: Gaze

    var body: some View {
        WornFace(side: side, spread: face.spread, home: face.home, screen: face.screen, confirmation: face.confirmation, isComposing: face.isComposing) { gaze.place($0) }
            .genUI()
            .environment(\.isWindowActive, face.isWindowActive)
            .environment(\.scenery, .room(face.spread.pin(face.heading, on: side)))
            .environment(\.self, face.environment)
    }
}

/// 最底下是房间,上面是界面的三处。每一处平着排好,由 Core Animation 整块转过去:
/// SwiftUI 自己的 `projectionEffect` 会让玻璃鼓起来、错开。
/// 系统不知道它们转过了,所以鼠标的位置要先换回平着时的位置再交给它们。
final class WornSceneView: NSView {
    let face: WornScene.Face
    /// 在房间里点了一下,没有拖。
    var tap: () -> Void = {}
    let gaze: Gaze
    private let room = RoomPicture()
    /// 界面转到工具栏或打字的那一条后面时,在它们跟前淡掉:两层字叠在一起,哪个也读不清。
    private let opening = FlippedView()
    private let shade = Clearing()
    /// 正在确认付款:只有正前方的那一张。右下角打字的那一条收起来了,那里就不用淡。
    var isConfirming = false { didSet { if isConfirming != oldValue { shade.corner.opacity = isConfirming ? 1 : 0 } } }
    private let pieces: [Piece]
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var monitor: Any?
    /// 鼠标现在归谁:界面的哪一处,或者房间。
    private var aim = Aim.room
    /// 这一次滑动归谁。
    private var scrollAim: Aim?
    /// 界面正被按着,还没拖开。
    private var isPressing = false
    /// 从界面上拖起来的,正在转头。
    private var isTurning = false
    /// 按下以后一共拖了多远。
    private var travel: CGFloat = 0
    /// 拖不到这么远,就还是点一下。
    private static let slip: CGFloat = 4

    private enum Aim { case piece(Piece), callButton, room }

    /// 停在房间里的一处。
    @MainActor private final class Piece {
        let side: Spread.Side
        let host: NSHostingView<PinnedFace>
        let holder = FlippedView()
        /// 从平着时的位置到画出来的位置。
        private var transform = ProjectionTransform()

        init(_ side: Spread.Side, _ face: WornScene.Face, _ gaze: Gaze) {
            self.side = side
            host = NSHostingView(rootView: PinnedFace(face: face, side: side, gaze: gaze))
            // 里面是 GenUI,总是浅色。
            host.appearance = NSAppearance(named: .aqua)
            host.sizingOptions = []
            host.safeAreaRegions = []
            holder.wantsLayer = true
            holder.addSubview(host)
        }

        func turn(to sight: Sight, _ pin: Pin) {
            guard let turned = pin.transform(in: sight, size: host.frame.size) else { return holder.isHidden = true }
            // 平着时它就排在平视时该在的地方,所以平视时什么变换也没有。
            transform = ProjectionTransform(CGAffineTransform(translationX: -host.frame.minX, y: -host.frame.minY)).concatenating(turned)
            holder.layer?.sublayerTransform = transform.layerTransform
            holder.isHidden = false
        }

        /// 平着时的哪一点画在了这里。
        func flat(_ point: CGPoint) -> CGPoint {
            var back = transform
            return back.invert() ? point.applying(back) : point
        }

        /// 这里画着这一处的什么东西吗。
        func target(at point: CGPoint) -> NSView? {
            let flat = flat(point)
            return !holder.isHidden && host.frame.contains(flat) ? host.hitTest(flat) : nil
        }
    }

    init(gaze: Gaze, face: WornScene.Face) {
        (self.gaze, self.face) = (gaze, face)
        pieces = Spread.Side.allCases.map { Piece($0, face, gaze) }
        super.init(frame: .zero)
        wantsLayer = true
        opening.wantsLayer = true
        opening.layer?.mask = shade.layer
        pieces.forEach { opening.addSubview($0.holder) }
        addSubview(room)
        addSubview(opening)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
        gaze.wake = { [weak self] in self?.link?.isPaused = false }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("只在代码里建") }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func layout() {
        super.layout()
        let spread = face.spread
        (room.frame, opening.frame) = (bounds, bounds)
        for piece in pieces { (piece.holder.frame, piece.host.frame) = (bounds, spread.place(of: piece.side).offsetBy(dx: spread.origin.x, dy: spread.origin.y)) }
        if bounds.height > 1 { shade.place(in: bounds, clear: spread.clear, bar: RequestBar.place(in: bounds.size)) }
        draw()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        draw()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        if let monitor { NSEvent.removeMonitor(monitor) }
        (link, monitor) = (nil, nil)
        guard window != nil else { return }
        let link = displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown, .rightMouseUp, .mouseMoved, .scrollWheel]) { [weak self] event in
            guard let self else { return event }
            return route(event)
        }
    }

    // MARK: 画

    @objc private func tick(_ link: CADisplayLink) {
        gaze.step(last == 0 ? link.duration : link.timestamp - last)
        last = link.timestamp
        draw()
        if !gaze.isMoving { (link.isPaused, last) = (true, 0) }
    }

    /// 房间和界面一起换到新的样子。房间这一帧没有画成,界面也先不动。
    private func draw() {
        guard let window, bounds.width > 1, bounds.height > 1 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if room.draw(gaze.sight, scale: window.backingScaleFactor) {
            for piece in pieces { piece.turn(to: gaze.sight, face.spread.pin(gaze.shown.heading, on: piece.side)) }
        }
        CATransaction.commit()
    }

    // MARK: 鼠标

    /// 这里是界面的哪一处,还是房间。
    private func owner(of point: CGPoint) -> Aim {
        // 确认付款时两边的收起来了,看不见,也点不到。
        pieces.first { (!isConfirming || $0.side == .middle) && $0.target(at: point) != nil }.map(Aim.piece) ?? .room
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let place = superview.map { convert(point, from: $0) } ?? point
        guard bounds.contains(place) else { return nil }
        guard case .piece(let piece) = aim else { return self }
        return piece.host.hitTest(place) ?? self
    }

    /// 鼠标在这里时,最上面的是不是这个视图:工具栏、输入栏和小按钮在它上面。
    private func isOnTop(_ event: NSEvent) -> Bool {
        aim = .room
        return window?.contentView?.superview?.hitTest(event.locationInWindow) === self
    }

    func route(_ event: NSEvent) -> NSEvent? {
        guard let window, event.window === window || (event.window == nil && event.windowNumber == window.windowNumber) else { return event }
        let place = convert(event.locationInWindow, from: nil)
        switch event.type {
        case .leftMouseDragged where isTurning:
            gaze.drag(by: CGSize(width: event.deltaX, height: event.deltaY))
            return nil
        case .leftMouseUp where isTurning:
            stopTurning()
            return nil
        case .leftMouseDragged, .leftMouseUp, .rightMouseUp:
            guard isPressing else { return event }
            if case .piece(let piece) = aim { return follow(event, piece.flat(place)) }
            return follow(event, place)
        case .leftMouseDown, .rightMouseDown:
            if isTurning { stopTurning() }
            (isPressing, travel) = (false, 0)
            guard window.attachedSheet == nil else { return event }
            guard isOnTop(event) else {
                // 小按钮在房间上面,从它上面也拖得动。
                if event.type == .leftMouseDown, gaze.callFrame?.contains(place) == true { (aim, isPressing) = (.callButton, true) }
                return event
            }
            aim = owner(of: place)
            guard case .piece(let piece) = aim else { return event }
            isPressing = true
            return moved(event, to: piece.flat(place))
        case .mouseMoved:
            guard window.attachedSheet == nil, isOnTop(event) else { return event }
            aim = owner(of: place)
            // 从哪里都能拖,所以界面上和房间里是同一只手。
            NSCursor.openHand.set()
            guard case .piece(let piece) = aim else { return event }
            return moved(event, to: piece.flat(place))
        case .scrollWheel:
            return scroll(event, place)
        default:
            return event
        }
    }

    /// 按着界面时后面的事。拖过一点点,转的就是头:界面当作没有按过,再往后都归房间。点一下、按住不动,还归界面。
    private func follow(_ event: NSEvent, _ flat: CGPoint) -> NSEvent {
        let offset = CGSize(width: event.deltaX, height: event.deltaY)
        if event.type == .leftMouseDragged { travel += abs(offset.width) + abs(offset.height) } else { isPressing = false }
        guard event.type == .leftMouseDragged, travel >= Self.slip else { return moved(event, to: flat) }
        (isPressing, isTurning) = (false, true)
        NSCursor.closedHand.set()
        gaze.drag(by: offset)
        // 在很远的地方松手,按着的按钮就不算点过。
        let away = CGPoint(x: flat.x, y: flat.y + 100_000)
        window?.sendEvent(moved(event, to: away))
        return moved(event, to: away, as: .leftMouseUp)
    }

    private func stopTurning() {
        isTurning = false
        gaze.release()
        NSCursor.openHand.set()
    }

    private func moved(_ event: NSEvent, to place: CGPoint, as type: NSEvent.EventType? = nil) -> NSEvent {
        NSEvent.mouseEvent(with: type ?? event.type, location: convert(place, to: nil), modifierFlags: event.modifierFlags, timestamp: event.timestamp, windowNumber: event.windowNumber, context: nil,
                           eventNumber: event.type == .mouseMoved ? 0 : event.eventNumber, clickCount: event.type == .mouseMoved ? 0 : event.clickCount, pressure: event.type == .mouseMoved ? 0 : event.pressure) ?? event
    }

    /// 滑动只滚界面,从不转头:手指在鼠标上碰一下也是滑动,头会自己动。从哪里开始滑就归哪里,滑到底不换。
    private func scroll(_ event: NSEvent, _ place: CGPoint) -> NSEvent? {
        let isNew = event.phase == .began || event.phase == .mayBegin || (event.phase.isEmpty && event.momentumPhase.isEmpty)
        if isNew { scrollAim = nil }
        if scrollAim == nil {
            guard isOnTop(event) else { return event }
            scrollAim = owner(of: place)
        }
        if case .piece(let piece) = scrollAim { (piece.target(at: place) ?? piece.host).scrollWheel(with: event) }
        return nil
    }

    /// 界面没有用上的鼠标事件会一层层传上来,比如窗口在后面时点的第一下。那不是点在房间里,不能算。
    private var isInRoom: Bool { if case .room = aim { true } else { false } }

    override func mouseDown(with event: NSEvent) {
        guard isInRoom else { return }
        travel = 0
        NSCursor.closedHand.set()
    }

    override func mouseDragged(with event: NSEvent) {
        guard isInRoom else { return }
        let offset = CGSize(width: event.deltaX, height: event.deltaY)
        travel += abs(offset.width) + abs(offset.height)
        // 点一下时手抖一点点,不算拖。
        if travel >= Self.slip { gaze.drag(by: offset) }
    }

    override func mouseUp(with event: NSEvent) {
        guard isInRoom else { return }
        gaze.release()
        NSCursor.openHand.set()
        if travel < Self.slip { tap() }
    }
}

/// 界面看得见的地方:工具栏以下的整个窗口,只避开右下角打字的那一条。那一条左边没有东西挡着,界面斜着垂下来也看得全。
/// 淡的每一段都单独是短短的一条。画在一整块渐变里时,最后一格淡不到头,会留下一道硬边。
@MainActor private final class Clearing {
    let layer = CALayer()
    /// 打字的那一条收起来时,把右下角补上。
    let corner = CALayer()
    private let (middle, left) = (CALayer(), CALayer())
    private let (top, low, side) = (CAGradientLayer(), CAGradientLayer(), CAGradientLayer())
    /// 上面淡掉的一段有多长:淡到工具栏后面去。
    private static let fade: CGFloat = 14
    /// 右下角淡掉的一段有多长。淡得快一些,界面和打字的那一条之间才留得出一道空。
    private static let lowFade: CGFloat = 10
    /// 界面和打字的那一条之间空多少:上边、左边。
    private static let gap = CGSize(width: 4, height: 8)

    init() {
        let (clear, solid) = (CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 1))
        [middle, left, corner].forEach { $0.backgroundColor = solid }
        corner.opacity = 0
        top.colors = [clear, solid]
        [low, side].forEach { $0.colors = [solid, clear] }
        (side.startPoint, side.endPoint) = (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5))
        layer.sublayers = [top, middle, low, left, side, corner]
    }

    func place(in window: CGRect, clear: ClosedRange<CGFloat>, bar: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.frame = window
        let start = clear.lowerBound, end = max(start, bar.minY - Self.gap.height - Self.lowFade), rest = window.height - end
        let edge = max(0, bar.minX - Self.gap.width - Self.lowFade)
        top.frame = CGRect(x: 0, y: start - Self.fade, width: window.width, height: Self.fade)
        middle.frame = CGRect(x: 0, y: start, width: window.width, height: end - start)
        low.frame = CGRect(x: 0, y: end, width: window.width, height: Self.lowFade)
        left.frame = CGRect(x: 0, y: end, width: edge, height: rest)
        side.frame = CGRect(x: edge, y: end, width: Self.lowFade, height: rest)
        corner.frame = CGRect(x: 0, y: end, width: window.width, height: rest)
        CATransaction.commit()
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

private extension ProjectionTransform {
    var layerTransform: CATransform3D {
        var next = CATransform3DIdentity
        (next.m11, next.m12, next.m14) = (m11, m12, m13)
        (next.m21, next.m22, next.m24) = (m21, m22, m23)
        (next.m41, next.m42, next.m44) = (m31, m32, m33)
        return next
    }
}

/// 房间画在哪里:画好一张,就换成图层的内容。用 CAMetalLayer 会比界面慢半帧到一帧。
private final class RoomPicture: NSView {
    private let scene = RoomScene.shared
    private var pool: [(surface: IOSurface, texture: MTLTexture)] = []
    private var shown: (sight: Sight, scale: CGFloat)?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        layer?.contentsGravity = .resize
        layer?.isOpaque = true
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("只在代码里建") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// 没有空的画布时返回 false,等下一帧。
    func draw(_ sight: Sight, scale: CGFloat) -> Bool {
        if let shown, shown.sight == sight, shown.scale == scale { return true }
        let (width, height) = (Int((sight.size.width * scale).rounded()), Int((sight.size.height * scale).rounded()))
        guard let scene, width > 1, height > 1 else { return true }
        if pool.first.map({ $0.texture.width != width || $0.texture.height != height }) ?? true {
            pool = (0..<4).compactMap { _ in Self.canvas(width, height, scene.device) }
        }
        guard let index = pool.firstIndex(where: { !$0.surface.isInUse }), let buffer = scene.queue.makeCommandBuffer() else { return false }
        let next = pool.remove(at: index)
        pool.append(next)
        scene.draw(sight, into: next.texture, buffer)
        buffer.commit()
        buffer.waitUntilCompleted()
        layer?.contentsScale = scale
        layer?.contents = next.surface
        shown = (sight, scale)
        return true
    }

    private static func canvas(_ width: Int, _ height: Int, _ device: MTLDevice) -> (surface: IOSurface, texture: MTLTexture)? {
        let row = (width * 4 + 255) / 256 * 256
        guard let surface = IOSurface(properties: [.width: width, .height: height, .bytesPerElement: 4, .bytesPerRow: row, .allocSize: row * height, .pixelFormat: kCVPixelFormatType_32BGRA]) else { return nil }
        if let space = CGColorSpace(name: CGColorSpace.sRGB)?.copyPropertyList() { IOSurfaceSetValue(surface, kIOSurfaceColorSpace, space) }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: RoomScene.format, width: width, height: height, mipmapped: false)
        (descriptor.usage, descriptor.storageMode) = (.renderTarget, .shared)
        return device.makeTexture(descriptor: descriptor, iosurface: surface, plane: 0).map { (surface, $0) }
    }
}
