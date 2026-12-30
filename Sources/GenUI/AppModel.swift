import CoreLocation
import GenUIAgent
import GenUICore
import SwiftUI

/// 窗口的状态:正在看哪个界面、正在生成哪个界面、确认界面开没开。
@MainActor @Observable
final class AppModel {
    /// 这次打开应用以来生成的、从主屏幕上打开过的界面,新的在前。
    private(set) var generated: [ScreenModel] = []
    /// 眼前的界面。没有时,是什么也没要的时候:手机这几种设备上是主屏幕,眼镜上最多一张卡片。只跟着时间线变。
    private(set) var current: ScreenModel?
    /// 看过的、改过的,一步叠着一步。五种设备只有这一条。
    private(set) var line = Timeline()
    /// 还没发出去的话。五种设备只有这一份:手机、平板、电脑写在屏幕的输入栏里,手表和眼镜写成刚说的话。
    var words = "" {
        didSet {
            guard words != oldValue else { return }
            if words.count > ScreenRequest.longest { words = String(words.prefix(ScreenRequest.longest)) }
            // 不是听写进来的字:用户自己在改,就不再听了。
            if !isWriting { listener.cancel() }
            clearProblems()
        }
    }
    /// 还没发出去的照片。
    private(set) var photos: [DraftPhoto] = []
    private(set) var photoProblem: PhotoProblem?
    /// 选照片的窗口开没开。
    var isPickingPhotos = false
    /// 有照片拖到了设备上面。
    var isDropping = false
    let listener: Listener
    private(set) var confirmation: ScreenState.Confirmation?
    /// 确认界面开着时听到的话。和还没发出去的那一句分开。
    private(set) var answer = ""
    /// 按下了确认,正在显示"已付款"。
    private(set) var hasPassed = false
    /// 看到哪一条了。五种设备共用:换一种设备,接着从这里看。只对那个界面算数。
    private(set) var spot: Spot?
    struct Spot: Equatable {
        var screen: String?
        /// `Glance` 或者主屏幕上那一条的编号。
        var item: String
    }

    // MARK: 记忆

    /// 记不记。关掉以后不读也不写,存着的留着。
    private(set) var remembers: Bool
    private static let remembersKey = "remembers"
    @ObservationIgnored private let store: MemoryStore
    /// 和文件里的一样。
    private var stored: Memory
    /// 现在是什么时候。每分钟变一次。过了一夜,时间线从头排,每件事只留最后的样子:那几步里写着的"明天"已经不对了。
    private(set) var now: Date {
        didSet { if !Calendar.current.isDate(oldValue, inSameDayAs: now) { restartLine() } }
    }
    @ObservationIgnored private let clock: () -> Date

    /// 界面显示在哪种设备上。第一次打开是手机,以后是上次选的。
    private(set) var device: Device
    private static let deviceKey = "device"

    /// 应用自己还没准备好,要演示的人先弄好。用系统的提示窗说(见 SetupAlert),不出现在设备上。
    enum Setup: Equatable {
        case service(ModelError)
        case microphone
        case location
    }
    private var serviceProblem: ModelError?
    /// 界面上要用位置,可是以前没有允许过。
    private var isLocationRefused = false

    let keys: any KeyStore
    /// 钥匙串里有没有 DeepSeek 的密钥。
    private(set) var hasKey: Bool
    @ObservationIgnored private let defaults: UserDefaults
    /// 测试时用的假模型。
    @ObservationIgnored private let fake: (any ModelProvider)?
    @ObservationIgnored private var work: Work?
    /// 正在请模型办的一件事。
    private struct Work {
        /// 画在哪个界面上。
        var screen: ScreenModel
        /// 话是对着另一个界面说的,可是画成了新的:原来那个。
        var from: ScreenModel?
        /// 对着界面说的那一句。第一次要的没有。
        var said: ScreenRequest?
        var task: Task<Void, Never>
    }
    /// 刚才那一句没有办成。话已经还回来了,界面没有变。
    private(set) var talkProblem: ScreenModel.Problem?
    @ObservationIgnored private var isWriting = false
    /// 真的位置。测试时是假的,不会弹出系统的窗口。
    @ObservationIgnored private let compass: any Compass
    /// 用户在哪座城市。发给模型的只有这个,确切的地方不发。
    @ObservationIgnored private var city: String?
    /// 正在读的照片。
    @ObservationIgnored private var opening: (id: UUID, task: Task<Void, Never>)?

    init(keys: any KeyStore = Keychain(), fake: (any ModelProvider)? = nil, ear: any Ear = MacEar(), compass: any Compass = FixedCompass(), defaults: UserDefaults = .standard, store: MemoryStore = MemoryStore(), clock: @escaping () -> Date = { .now }) {
        (self.store, self.clock, now) = (store, clock, clock())
        self.compass = compass
        remembers = defaults.object(forKey: Self.remembersKey) as? Bool ?? true
        stored = Memory()
        listener = Listener(ear: ear, defaults: defaults)
        device = defaults.string(forKey: Self.deviceKey).flatMap(Device.init) ?? .phone
        self.keys = keys
        self.defaults = defaults
        hasKey = keys.hasKey
        self.fake = fake
        if remembers { stored = store.load() }
        restartLine()
    }

    // MARK: 设备

    /// 换一种设备。只换外壳和排法:界面、选中的东西、正在生成的界面、开着的确认都照旧,也不会重新请模型画。
    func display(on device: Device) {
        change(.morph) { self.device = device }
        defaults.set(device.rawValue, forKey: Self.deviceKey)
    }

    // MARK: 切换。确认界面开着的时候不能换。

    func show(_ id: String?) {
        guard confirmation == nil else { return }
        change(.glide) {
            // 手表和眼镜上,没发的话占着整块屏幕:换了东西看,它就收走。输入栏里的不动。
            if !device.canType { discardDraft() }
            let screen = generated.first { $0.id == id }
            // 大事的计划永远是现在的样子,不留以前的。
            line.add(.init(screen: screen?.id, look: screen.flatMap { Goal.isGoal($0.id) ? nil : $0.look }))
            bring(screen)
        }
    }

    /// 摆上来。一件大事停在该办的那一步:手表和眼镜上一次只看得到一条,先看到的不该是已经办好的。
    private func bring(_ screen: ScreenModel?) {
        current = screen
        guard let screen, Goal.isGoal(screen.id) else { return }
        look(at: screen.state.glances.first { $0.kind == .step(.current) }?.id)
    }

    /// 收起眼前的界面。不是取消:正在画的接着画,说"回到刚才"就又在。
    func putAway() {
        guard confirmation == nil else { return }
        change(.glide) {
            now = clock()
            show(nil)
        }
    }

    // MARK: 往回

    var canGoBack: Bool { confirmation == nil && line.previous != nil }

    /// 往回一步:先退掉刚才改的,再往回是更早的事。没有手势,也没有按钮,说"回到刚才"。
    func back() {
        // 记忆里已经挤掉的跳过去。
        while let last = line.previous, let id = last.screen, find(last) == nil { line.drop([id]) }
        guard canGoBack else { return }
        change(.glide) {
            // 正在照刚说的改:退掉的就是这一句。
            if let work, work.said != nil, work.from == nil, work.screen.id == current?.id { return cancelWork() }
            let old = line.now
            line.back()
            arrive()
            // 退掉的那一下动的是哪一条,就让人看到那一条变回去。
            if old.screen == line.now.screen, let item = old.item { look(at: item) }
        }
    }

    /// 退到了时间线上的这一步:照那时候的样子摆。
    private func arrive() {
        if !device.canType { discardDraft() }
        let step = line.now, screen = find(step), old = screen?.state
        if let screen, Goal.isGoal(screen.id) { return bring(screen) }
        if let look = step.look { screen?.restore(look) } else { line.keep(screen?.look) }
        current = screen
        guard let screen, let old, screen.phase == .ready, screen.state != old, memory.thing(screen.id) != nil else { return }
        // 做过的事跟着变成那时的样子。
        remember { $0.restore(screen.id, screen.state, now: now) }
    }

    /// 这一步的界面。看过的样子还在时间线上,就用看过的那一份,不照记忆另开一份。
    private func find(_ step: Timeline.Step) -> ScreenModel? {
        guard let id = step.screen else { return nil }
        return (step.look == nil ? nil : generated.first { $0.id == id }) ?? find(id)
    }

    /// 这件事的界面:这次打开过的,或者照记忆里的样子打开。过了一夜的也重新打开,里面的"明天"才对。都不请模型。
    private func find(_ id: String) -> ScreenModel? {
        let seen = generated.first { $0.id == id }
        if Goal.isGoal(id) { return findGoal(id, seen) }
        if let seen, seen.isWorking || Calendar.current.isDate(seen.day, inSameDayAs: now) { return seen }
        guard let thing = memory.thing(id) else { return seen }
        let screen = ScreenModel(thing, now: now)
        connect(screen)
        generated.removeAll { $0.id == id }
        generated.insert(screen, at: 0)
        return screen
    }

    /// 一件大事的界面:照着它的文件画,每次打开都是现在的样子。
    private func findGoal(_ id: String, _ seen: ScreenModel?) -> ScreenModel? {
        guard let blueprint = memory.screen(ofGoal: id, now: now) else { return nil }
        if let seen {
            seen.restore(ScreenState(blueprint))
            return seen
        }
        let screen = ScreenModel(id: id, blueprint: blueprint)
        connect(screen)
        generated.insert(screen, at: 0)
        return screen
    }

    /// 从头排:以前做过的事一件一步,然后是眼前的。
    private func restartLine() {
        line = Timeline(memory.things.reversed().map(\.id).filter { $0 != current?.id })
        if let current { line.add(.init(screen: current.id)) }
    }

    /// 主屏幕上摆什么。正在画的那个排在最前面;东西还少时,写几句可以说的话。
    var home: Home {
        var home = Home(memory, now: now, isEnglish: Locale.isMacEnglish)
        if let screen = work?.screen, screen.id != current?.id { home.work(on: screen.id, title: screen.saying) }
        home.offer((home.isEnglish ? Starter.english : Starter.chinese).map(\.ask), after: memory)
        return home
    }

    /// 点了主屏幕上的一样:打开存着的界面,或者和说了那句话一样,马上就办。
    func open(_ entry: Home.Entry) {
        guard confirmation == nil else { return }
        switch entry.action {
        case .ask(let step):
            change(.glide) {
                discardDraft()
                words = step.ask
                ask()
            }
        case .open(let id): open(id)
        }
    }

    private func open(_ id: String) {
        guard find(id) != nil else { return }
        show(id)
    }

    /// 点了一件大事里的一步:画过的,打开它的界面;还没办的,和说了这一步一样,马上就办。已经办好又没有界面的,没有什么可点。
    func act(on step: String, _ state: Goal.Step.State) -> (() -> Void)? {
        guard let current, Goal.isGoal(current.id), current.phase == .ready else { return nil }
        if let thing = memory.thing(step: step, ofGoal: current.id) { return { [weak self] in self?.open(thing.id) } }
        return state == .done ? nil : { [weak self] in self?.ask(step) }
    }

    /// 手表和眼镜上的一条:是一步,就照上面办;是猜的,就听用户说哪里不对。
    func act(on glance: Glance) -> (() -> Void)? {
        switch glance.kind {
        case .step(let state): act(on: glance.title, state)
        case .guess: { [weak self] in self?.toggleListening() }
        default: nil
        }
    }

    /// 没有 `item`:回到了开头,没有特别看哪一条。
    func look(at item: String?) {
        let next = item.map { Spot(screen: current?.id, item: $0) }
        if spot != next { spot = next }
    }

    // MARK: 记忆

    var memory: Memory { remembers ? stored : Memory() }

    private func remember(_ edit: (inout Memory) -> Void) {
        now = clock()
        guard remembers else { return }
        store.refresh(&stored.workspace)
        edit(&stored)
        store.save(stored)
    }

    /// 界面上选了什么、改了什么,都记下来,也是时间线上的一步。
    private func connect(_ screen: ScreenModel) {
        screen.didEdit = { [weak self] screen, old, item in
            guard let self else { return }
            Bell.shared.follow(screen)
            if current?.id == screen.id {
                if let item { look(at: item) }
                line.keep(old.bare)
                line.add(.init(screen: screen.id, look: screen.look, item: item, knob: screen.state.knob(since: old)))
            } else {
                line.fill(screen.id, screen.look)
            }
            note(screen)
        }
    }

    private func note(_ screen: ScreenModel) {
        remember { memory in
            if memory.thing(screen.id) == nil {
                // 刚才忘掉的:事情重新算一件,模型那时候记的几笔、写的计划不再记。
                var thing = Thing(id: screen.id, words: screen.request?.words ?? "", state: screen.state, made: now)
                (thing.blueprint.notes, thing.blueprint.goal) = ([], nil)
                memory.add(thing)
            }
            memory.update(screen.id, screen.state, now: now)
        }
    }

    func setRemembers(_ isOn: Bool) {
        change(.glide) {
            remembers = isOn
            defaults.set(isOn, forKey: Self.remembersKey)
            stored = isOn ? store.load() : Memory()
            if isOn { restartLine() } else { line.drop(Set(line.steps.compactMap(\.screen).filter { find($0) == nil })) }
        }
    }

    /// 忘掉主屏幕上的一样。
    func forget(_ entry: Home.Entry) {
        change(.glide) {
            if case .ask(let step) = entry.action { remember { $0.forget(step) } }
            forget(things: entry.things)
        }
    }

    /// 忘掉一件大事,连同里面做过的几件。
    func forget(_ goal: Goal) { change(.glide) { forget(things: [goal.id]) } }

    /// 忘掉工作区里的一条。
    func forget(_ line: Workspace.Line) { change(.glide) { remember { $0.forget(line: line.text) } } }

    /// 用户可能刚改过工作区里的文件。
    func readWorkspace() {
        guard remembers else { return }
        var workspace = stored.workspace
        store.refresh(&workspace)
        if workspace != stored.workspace { stored.workspace = workspace }
    }

    /// 工作区的文件夹。还没有就先写好。
    func workspaceFolder() -> URL? {
        guard remembers else { return nil }
        remember { _ in }
        return store.folder
    }

    /// 忘掉眼前的这一件:正在看的界面;没有界面时,是最上面的那张卡片。
    func forgetThis() {
        guard confirmation == nil else { return }
        change(.glide) {
            guard let current else {
                if let entry = home.lead, entry.reason != .working { forget(entry) }
                return
            }
            if work?.screen.id == current.id { return stop() }
            show(nil)
            forget(things: [current.id])
        }
    }

    private func forget(things ids: Set<String>) {
        var ids = ids
        remember { ids = $0.forget(things: ids) }
        generated.removeAll { ids.contains($0.id) && !$0.isWorking }
        line.drop(ids.filter { id in !generated.contains { $0.id == id } })
    }

    func forgetEverything() {
        change(.glide) {
            remember { $0 = Memory() }
            if remembers { store.clear() }
            generated.removeAll { !$0.isWorking && $0.id != current?.id }
            restartLine()
        }
    }

    /// 每到整分,看看主屏幕上的该不该换。
    func keepTime() async {
        while !Task.isCancelled {
            let wait = 60 - clock().timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
            guard (try? await Task.sleep(for: .seconds(wait + 0.05))) != nil else { return }
            now = clock()
        }
    }

    /// 放进一个已经画好的界面。
    func add(_ screen: ScreenModel) {
        connect(screen)
        change(.glide) {
            generated.insert(screen, at: 0)
            show(screen.id)
        }
    }

    // MARK: 真的东西

    /// 眼前的界面要哪些真的东西:用户在哪里,附近有什么。变了就去问(见 RootView)。
    struct Need: Equatable {
        var screen: String
        var here: Bool
        var searches: [String]
    }

    var need: Need? {
        guard let current, current.phase == .ready else { return nil }
        let blueprint = current.state.blueprint
        return Need(screen: current.id, here: blueprint.needsHere, searches: blueprint.searches.map { "\($0.map) \($0.what)" })
    }

    /// 去问眼前的界面要的真的东西,问到了写上去。第一次用到时,系统会请用户允许;以前没有允许的,用提示窗说怎么打开。
    func lookAround() async {
        guard let screen = current, screen.phase == .ready else { return }
        let blueprint = screen.state.blueprint, locale = screen.text.locale
        if blueprint.needsHere, screen.state.nearby.here == nil, !(screen.state.nearby.problem == .refused && compass.isRefused) {
            let wasRefused = compass.isRefused
            do throws(Nearby.Problem) {
                let here = try await compass.here(locale)
                city = here.city
                screen.learn { ($0.here, $0.problem) = (here, nil) }
            } catch {
                screen.learn { $0.problem = error }
                if wasRefused { isLocationRefused = true }
            }
        }
        for search in blueprint.searches where screen.state.nearby.found[search.map] == nil {
            let near = search.near.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
            guard let spot = near ?? screen.state.nearby.here?.place.spot else { continue }
            let places = await compass.find(search.what, near: spot, locale)
            screen.learn { $0.found[search.map] = places }
        }
    }

    /// 允许过用位置:悄悄看一眼在哪座城市,模型才不用猜。没有允许过的不问。
    func findCity() async {
        guard compass.isAllowed, let here = try? await compass.here(SystemText(isEnglish: listener.language == .english).locale) else { return }
        city = here.city
    }

    // MARK: 生成

    /// 提这个要求,有没有人能画。没有密钥时,只有开场的几句有准备好的回答。
    private func canAnswer(_ request: ScreenRequest) -> Bool { hasKey || Starter.provider(for: request) != nil }

    /// 密钥可能刚在设置里存好或者删掉。
    func refreshKey() { hasKey = keys.hasKey }

    var setup: Setup? { serviceProblem.map(Setup.service) ?? (listener.problem == .ear(.notAllowed) ? .microphone : isLocationRefused ? .location : nil) }

    func dismissSetup() {
        switch setup {
        case .service: serviceProblem = nil
        case .location: isLocationRefused = false
        case .microphone, nil: listener.clearProblem()
        }
    }

    /// 办写好的话和照片。眼前有界面,就是对着它说的:点一下、改一改,还是另画一个,由模型看着办。没有,就画一个。
    func ask() {
        // 照片还在读,读完再发。
        if let task = opening?.task { Task { await task.value; ask() }; return }
        let request = draft
        guard !request.isEmpty, confirmation == nil else { return }
        if let order { return obey(order) }
        // 没有人能画:话留着,先请演示的人弄好。
        refreshKey()
        guard canAnswer(request) else {
            return change(.glide) {
                listener.cancel()
                serviceProblem = .noKey
            }
        }
        change(.glide) {
            if !photos.isEmpty { defaults.set(true, forKey: Self.photoNoteKey) }
            clearInput()
            send(request)
        }
    }

    /// 按了界面上"接着做"的按钮:和说了这一句一样,马上就办。写到一半的话不动。
    func ask(_ words: String) {
        let request = ScreenRequest(words: words, speaksChinese: listener.language == .chinese)
        guard !request.isEmpty, confirmation == nil, current?.isWorking != true else { return }
        refreshKey()
        guard canAnswer(request) else { return change(.glide) { serviceProblem = .noKey } }
        change(.glide) { send(request) }
    }

    /// 写着的话和放好的照片。
    private var draft: ScreenRequest { ScreenRequest(words: words, photos: photos.map(\.data), speaksChinese: listener.language == .chinese) }

    private func send(_ request: ScreenRequest) {
        guard let current else { return _ = begin(ScreenModel(request: request)) }
        // 还没办好又说了一句:接在刚才那一句后面,一起办。
        if let work, work.screen.id == current.id {
            work.task.cancel()
            self.work = nil
            guard let said = work.said else {
                current.restart(current.request?.adding(request) ?? request)
                return _ = begin(current)
            }
            unsay(work)
            if let screen = self.current { say(said.adding(request), to: screen) }
            return
        }
        guard current.phase == .ready else {
            // 没画成的那一次,话已经还回来了:重新发就不留着它。
            if current.request != nil { remove(current) }
            return _ = begin(ScreenModel(request: request))
        }
        say(request, to: current)
    }

    /// 对着一个画好的界面说一句。
    @discardableResult
    func say(_ request: ScreenRequest, to screen: ScreenModel) -> Task<Void, Never> {
        // 手表上一次只看得到一条,"这个"就是它。
        let item = device != .watch ? nil : spot?.screen == screen.id ? spot?.item : screen.state.firstGlance?.id
        screen.hear(request, looking: item)
        return begin(screen)
    }

    /// 写着的是不是不用请模型就能照做的一句。
    private var order: Order? { photos.isEmpty ? Order(words) : nil }

    private func obey(_ order: Order) {
        change(.glide) {
            discardDraft()
            perform(order)
        }
    }

    func perform(_ order: Order) {
        switch order {
        case .putAway: putAway()
        case .back: back()
        case .forget: forgetThis()
        }
    }

    private func clearInput() {
        listener.cancel()
        (words, photos, photoProblem, talkProblem) = ("", [], nil, nil)
    }

    /// 没画成或者停下了:话和照片还回来,可以改了再发。已经在写别的就不动。
    private func giveBack(_ request: ScreenRequest?) {
        guard let request, words.isEmpty, photos.isEmpty else { return }
        words = request.words
        photos = request.photos.compactMap(DraftPhoto.init)
    }

    @discardableResult
    func begin(_ screen: ScreenModel) -> Task<Void, Never> {
        let said = screen.talk?.fresh
        change(.glide) {
            // 一次只办一件;还没办完的那件不要了。
            cancelWork()
            connect(screen)
            if said == nil { place(screen) }
        }
        readWorkspace()
        var briefing = memory.briefing(current: screen.id)
        if compass.isAllowed { briefing.city = city?.isEmpty == false ? city : nil }
        let task = Task { [briefing] in
            let outcome = await generate(screen, briefing)
            guard !Task.isCancelled else { return }
            change(.glide) { finish(outcome) }
        }
        work = Work(screen: screen, said: said, task: task)
        return task
    }

    /// 新的界面摆到眼前。
    private func place(_ screen: ScreenModel) {
        if !generated.contains(where: { $0.id == screen.id }) { generated.insert(screen, at: 0) }
        line.add(.init(screen: screen.id))
        current = screen
    }

    private func draw(_ sketch: Sketch?) {
        change(.glide) {
            // 对着一件大事的计划说的,可能只是改计划:有了内容才另起一个。
            if let sketch, !sketch.blueprint.components.isEmpty || !Goal.isGoal(work?.screen.id ?? "") { branch(isNew: sketch.isNew) }
            work?.screen.draw(sketch?.blueprint)
        }
    }

    /// 要不要另画一个:说的是另一件事;或者眼前的已经办完了,是一件大事的计划,都原样留着。
    private func branch(isNew: Bool) {
        guard let work, let talk = work.screen.talk, let front = talk.front else { return }
        let old = work.screen
        guard isNew || front.completed != nil || Goal.isGoal(old.id) else { return }
        let next = isNew ? ScreenModel(request: talk.fresh) : ScreenModel(request: ScreenRequest(words: talk.words, photos: talk.photos), earlier: talk.later)
        connect(next)
        old.unhear()
        self.work?.screen = next
        self.work?.from = old
        // 说完以后去看别的了,就不抢到眼前来。
        if current?.id == old.id { place(next) } else { generated.insert(next, at: 0) }
    }

    private func finish(_ outcome: Outcome) {
        if case .screen(let blueprint, let isNew) = outcome { branch(isNew: isNew || blueprint.isGoalItself) }
        guard let work else { return }
        self.work = nil
        let screen = work.screen
        switch outcome {
        case .screen(let blueprint, _):
            if blueprint.isGoalItself, let goal = blueprint.goal, let request = screen.request, let id = keep(goal, blueprint.notes, said: request.said) {
                let isFront = current?.id == screen.id
                remove(screen)
                if isFront { open(id) }
                return
            }
            let old = screen.finish(outcome, now: now)
            remember { $0.add(Thing(id: screen.id, words: screen.request?.words ?? "", state: screen.state, made: now)) }
            if let old { screen.redrawn(from: old) } else { line.fill(screen.id, screen.look) }
            // 用户明说了要办的提醒、日程:画好就办好了。退一步就是还没办的样子。
            if let action = screen.state.blueprint.primaryButton?.action, action.purpose == .act, action.now == true, let request = screen.state.confirmation {
                screen.update(at: "action") { $0.complete(request) }
            }
        case .touches(let touches, let notes):
            // 画了一半又改成只点几下:画的不要,点在原来那个上。
            let target = work.from ?? screen
            if work.from != nil { remove(screen) }
            if target.talk == nil, let said = work.said { target.hear(said, looking: nil) }
            if !notes.isEmpty, let said = target.talk?.said { remember { $0.learn(notes, said: said, from: target.id, now: now) } }
            if let order = touches.lazy.compactMap(\.order).first {
                target.unhear()
                guard current?.id == target.id else { return }
                // 忘掉的找不回来:写好了,要再按一下。
                if order == .forget { giveBack(ScreenRequest(words: target.text.forgetThis)) } else { perform(order) }
                return
            }
            if target.touch(touches), current?.id == target.id { requestConfirmation() }
        case .failed, .unusable, .cancelled:
            if case .failed(let error) = outcome, error.needsSetup {
                takeBack(work)
                serviceProblem = error
            } else if let said = work.said {
                unsay(work)
                giveBack(said)
                talkProblem = if case .failed(let error) = outcome { .model(error) } else { .unusable }
            } else {
                screen.finish(outcome)
                giveBack(screen.request)
            }
        }
    }

    /// 说的是整件大事:记下计划,由它自己的界面来答。返回界面的编号;不该记的没有。
    private func keep(_ goal: Goal, _ notes: [Note], said: [String]) -> String? {
        var name: String?
        remember { memory in
            name = memory.plan(goal, said: said, now: now)
            memory.learn(notes, said: said, from: "", now: now)
        }
        return memory.workspace.goals.first { $0.name == name }?.id
    }

    private func generate(_ screen: ScreenModel, _ briefing: Briefing) async -> Outcome {
        guard let request = screen.talk ?? screen.request else { return .cancelled }
        let service = Service.current, provider: any ModelProvider
        if fake == nil, let starter = Starter.provider(for: request) {
            provider = starter
        } else {
            // 系统可能弹窗请用户允许读取密钥,所以不能占着主线程。
            do { _ = try await Task.detached { [keys] in try keys.read() }.value } catch { return .failed(error as? ModelError ?? .keyLocked) }
            provider = fake ?? service.provider { [keys] in try keys.read() }
        }
        return await ScreenGenerator(provider: provider, model: service.model).generate(request, briefing: briefing) { [weak self] sketch in
            guard !Task.isCancelled else { return }
            await self?.draw(sketch)
        }
    }

    /// 停止。
    func stop() {
        guard let work else { return }
        change(.glide) {
            work.task.cancel()
            self.work = nil
            takeBack(work)
        }
    }

    /// 当作没有提过这个要求:接着看提它以前看的,话还回来。
    private func takeBack(_ work: Work) {
        if let said = work.said {
            unsay(work)
            giveBack(said)
        } else {
            remove(work.screen)
            giveBack(work.screen.request)
        }
    }

    /// 对着界面说的那一句不算了:画到一半的新界面收掉,原来的回到说之前的样子。
    private func unsay(_ work: Work) {
        if work.from != nil { remove(work.screen) } else { work.screen.unhear() }
    }

    /// 不要这个界面了。正看着它,就退到它前面的那一步。
    private func remove(_ screen: ScreenModel) {
        generated.removeAll { $0.id == screen.id }
        line.drop([screen.id])
        if current?.id == screen.id { arrive() }
    }

    func retry() {
        guard let current, case .failed = current.phase, let request = current.request else { return }
        change(.glide) {
            // 还回来的就是这一份,一起收走;用户已经改了就留着。
            if draft.said == request.said { clearInput() }
            current.restart()
            begin(current)
        }
    }

    /// 要办别的了,这一件不要了。
    private func cancelWork() {
        guard let work else { return }
        work.task.cancel()
        self.work = nil
        if work.said != nil, work.from == nil { return work.screen.unhear() }
        generated.removeAll { $0.id == work.screen.id }
        line.drop([work.screen.id])
    }

    // MARK: 说话

    /// 按一下开始听,再按一下停。
    func toggleListening() { listener.isOn ? listener.stop() : listen() }

    /// 现在能不能说。确认界面开着时也能:说"好"和按下去一样。
    var canSpeak: Bool { !hasPassed }

    /// 按住 Agent 键、按输入栏的麦克风、⌘L 都是它。前面已经有的字留着,接着说。`isHeld`:按住说,松开才算说完;不然停一会儿就算说完。
    func listen(isHeld: Bool = false) {
        speak { listener.start(after: $0, isHeld: isHeld, write: $1, finish: $2) }
    }

    /// 手表和眼镜没有键盘:试的时候打字代替说话。从听到以后起,和说话一模一样。
    func hear(_ typed: String) {
        let typed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        speak { listener.hear(typed, after: $0, write: $1, finish: $2) }
    }

    private func speak(_ start: (_ before: String, _ write: @escaping (String) -> Void, _ finish: @escaping () -> Void) -> Void) {
        guard canSpeak else { return }
        guard confirmation == nil else {
            return change(.glide) {
                answer = ""
                start("", { [weak self] in self?.answer = $0 }, { [weak self] in self?.settle() })
            }
        }
        change(.glide) {
            // 屏幕上看不见的旧话不接着说:没画成的那一句还回来了,手表和眼镜上显示的是哪里不对。
            if !device.canType, !isComposing { clearInput() }
            (photoProblem, talkProblem) = (nil, nil)
            start(words, { [weak self] text in
                guard let self else { return }
                isWriting = true
                words = text
                isWriting = false
            }, { [weak self] in
                // 说完就办,不用再按发送:说错了,说一句"回到刚才"就行。忘掉的找不回来,要再按一下。
                guard let self, order != .forget else { return }
                ask()
            })
        }
    }

    /// 手表和眼镜上正在说,或者写着一句还没发的话,带着发送和取消。能打字的设备上,这些都在输入栏里。
    var isComposing: Bool {
        guard !device.canType, confirmation == nil else { return false }
        if listener.isOn || listener.isNowReady || photoProblem != nil || talkProblem != nil { return true }
        if let problem = listener.problem, problem != .ear(.notAllowed) { return true }
        // 没画成时还回来的那一句不算,先让人看到是怎么了。只比话和照片:换了说哪种语言,也还是同一句。
        if let current, case .failed = current.phase, let sent = current.request, (sent.words, sent.photos) == (draft.words, draft.photos) { return false }
        return !draft.isEmpty
    }

    /// 不发了。
    func discardDraft() {
        clearInput()
        listener.clearProblem()
    }

    // MARK: 照片

    enum PhotoProblem: Equatable {
        case file(Photo.Problem)
        case tooMany
    }

    /// 选的、拖进来的、粘贴的都走这里。缩小、去掉附带的信息以后才放好。五种设备都收:在手表和眼镜上,就当是它们刚拍的。
    func add(_ sources: [PhotoSource]) {
        guard !sources.isEmpty, confirmation == nil else { return }
        clearProblems()
        let before = opening?.task, id = UUID()
        opening = (id, Task {
            await before?.value
            for source in sources {
                guard photos.count < ScreenRequest.mostPhotos else { change(.glide) { photoProblem = .tooMany }; break }
                let result = await Task.detached(priority: .userInitiated) { () -> Result<Data, Photo.Problem> in
                    do throws(Photo.Problem) { return .success(try source.open()) } catch { return .failure(error) }
                }.value
                switch result {
                case .success(let data): if let photo = DraftPhoto(data) { change(.glide) { photos.append(photo) } }
                case .failure(let problem): change(.glide) { photoProblem = .file(problem) }
                }
            }
            if opening?.id == id { opening = nil }
        })
    }

    func remove(_ photo: DraftPhoto) {
        change(.glide) {
            photos.removeAll { $0 == photo }
            photoProblem = nil
        }
    }

    /// 第一次发照片之前,说一声照片会发给谁。以后不再说。
    var photoDestination: Service? { photos.isEmpty || defaults.bool(forKey: Self.photoNoteKey) ? nil : .current }

    private static var photoNoteKey: String { "sentPhotosTo\(Service.current.name)" }

    private func clearProblems() {
        (photoProblem, talkProblem) = (nil, nil)
        listener.clearProblem()
    }

    // MARK: 确认

    /// 按下了主要按钮。付款、预约、发送找不回来,先问一声;提醒、日程这些马上就办好,说"回到刚才"就撤回。
    func requestConfirmation() {
        guard confirmation == nil, let current, current.phase == .ready, let request = current.state.confirmation else { return }
        if request.purpose == .act { return current.update(at: "action") { $0.complete(request) } }
        change(.rise) {
            stopHearing()
            (confirmation, hasPassed) = (request, false)
        }
    }

    func cancelConfirmation() {
        guard !hasPassed else { return }
        change(.glide) {
            stopHearing()
            confirmation = nil
        }
    }

    /// 确认界面开着时说完了一句。答应了就办;说不,或者"回到刚才""收起来",就不办了;说的是别的,多半是哪里要改,先不办,照着改。
    private func settle() {
        guard confirmation != nil, !hasPassed else { return }
        let said = answer
        switch Answer(said) {
        case .yes: pass()
        case .no: cancelConfirmation()
        case .unclear: change(.glide) { answer = "" }
        case nil:
            cancelConfirmation()
            if Order(said) == nil { ask(said) }
        }
    }

    private func stopHearing() {
        listener.cancel()
        listener.clearProblem()
        answer = ""
    }

    /// 确认了:先让人看到"已付款",再收起来。
    func pass() {
        guard confirmation != nil, !hasPassed else { return }
        change(.glide) {
            stopHearing()
            hasPassed = true
        }
        Task {
            try? await Task.sleep(for: .seconds(1.1))
            finishConfirmation()
        }
    }

    /// 确认通过:这件事办完了,界面自己收起来。退回去看,是办好的样子。这一步只是演示,没有真的付款、预约或发送。
    func finishConfirmation() {
        guard let request = confirmation, let current else { return }
        change(.glide) {
            (confirmation, hasPassed) = (nil, false)
            current.update { $0.complete(request) }
            guard current.state.completed != nil else { return }
            line.settle(current.id, as: current.look)
            spot = nil
            putAway()
        }
    }
}

extension ModelError {
    /// 密钥的事,演示的人弄好了才能再试。
    var needsSetup: Bool {
        switch self {
        case .noKey, .keyLocked, .wrongKey: true
        default: false
        }
    }
}
