import Foundation
import GenUICore

/// 上一次的回答为什么没有用。
struct Rejection: Error {
    /// 写完整了的回答。空白或者写到一半就停下的,没有必要再给模型看。
    var answer: String?
    var reason: String
}

/// 用户的一个要求:一句话,也可以带照片,或者只有照片。眼前已经有界面时,是对着它又说的一句。
public struct ScreenRequest: Sendable, Equatable {
    public static let longest = 500
    public static let mostPhotos = 4
    /// 最初要的是什么。
    public private(set) var words: String
    /// 都是 `Photo.prepared` 处理过的。
    public private(set) var photos: [Data]
    /// 说这一句时眼前的界面。没有就是第一次要。
    public private(set) var front: ScreenState?
    /// 对着眼前的界面说的这一句。
    public private(set) var saying: String?
    /// 跟着这一句新给的照片。
    private var newPhotos: [Data] = []
    /// 那时正看到哪一条(`Glance` 的编号)。"这个"多半就是它。
    public private(set) var looking: String?
    /// 一个字也没说,只给了照片时,用哪种语言。
    private var speaksChinese = true

    public init(words: String, photos: [Data] = [], speaksChinese: Bool = true) {
        self.words = String(words.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.longest))
        self.photos = Array(photos.prefix(Self.mostPhotos))
        self.speaksChinese = speaksChinese
    }

    /// 对着眼前的界面又说了一句。
    public func saying(_ next: ScreenRequest, to front: ScreenState, looking: String? = nil) -> ScreenRequest {
        var copy = self
        copy.photos = Array((photos + next.photos).suffix(Self.mostPhotos))
        (copy.front, copy.saying, copy.newPhotos, copy.looking) = (front, next.words, next.photos, looking)
        return copy
    }

    /// 上一句还没有办好,紧跟着又说了一句:连成一句。
    public func adding(_ next: ScreenRequest) -> ScreenRequest {
        let isIdeographic = next.words.unicodeScalars.first?.properties.isIdeographic == true
        return ScreenRequest(words: [words, next.words].filter { !$0.isEmpty }.joined(separator: isIdeographic ? "，" : " "), photos: photos + next.photos, speaksChinese: speaksChinese)
    }

    /// 只看这一句,当作第一次要:说的是另一件事,或者没有办成,要还给用户。
    public var fresh: ScreenRequest { ScreenRequest(words: saying ?? words, photos: front == nil ? photos : newPhotos, speaksChinese: speaksChinese) }

    /// 最初那一句以后又说过的,这一句也在里面。
    public var later: [String] { (front?.later ?? []) + (saying.map { [$0.isEmpty ? Self.shown : $0] } ?? []) }

    /// 没有说话,只给看了照片。
    private static let shown = "(no words, only the photo)"

    /// 用户说过的每一句。
    public var said: [String] { ([words] + later).filter { !$0.isEmpty && $0 != Self.shown } }

    func heard(_ briefing: Briefing) -> Heard { Heard(said: said, remembered: briefing.stated, suspected: briefing.suspected, hasPhoto: hasPhoto) }

    public var isEmpty: Bool { words.isEmpty && photos.isEmpty }

    /// 中英混着说时,看哪一种多:一个汉字和一个英文词各算一个。
    public var isChinese: Bool {
        let text = saying ?? words
        return text.isEmpty ? speaksChinese : text.unicodeScalars.count { $0.properties.isIdeographic } >= text.matches(of: /[A-Za-z]+/).count
    }

    /// 界面可以用的语言,先写的是平时该用的。眼前有界面时跟着它,画另一件事时跟着刚说的那一句。
    var locales: [String] {
        let spoken = isChinese ? "zh-Hans" : "en"
        return front.map { [$0.blueprint.locale, spoken] } ?? [spoken]
    }

    var hasPhoto: Bool { !photos.isEmpty }

    /// 写给模型看的:最初要的,后来说的,眼前的样子,这一句。
    var told: String {
        var told = "Request: \(words.isEmpty ? (photos.isEmpty ? "(no words) Make the screen this person most likely needs next." : Self.shown) : words)"
        guard let front, let now = later.last else { return told }
        if !front.later.isEmpty { told += "\nThen they said, oldest first:\n" + front.later.map { "- \($0)" }.joined(separator: "\n") }
        told += "\nThe screen in front of them:\n\(json(front))\n"
        for (list, items) in front.reordered { told += "\(list) now shows, in this order: \(items.isEmpty ? "nothing" : items.joined(separator: ", "))\n" }
        // 只有名字:在哪条路上、离他多远,不说。
        for (map, places) in front.nearby.found.sorted(by: { $0.key < $1.key }) where !places.isEmpty { told += "\(map) found, nearest first: \(places.map(\.name).joined(separator: ", "))\n" }
        if let looking { told += "They are looking at: \(looking)\n" }
        if let done = front.completed { told += "It is done (\(done.rawValue)) and stays as it is, so only /screen can be touched.\n" }
        return told + "Now they say: \(now)"
    }

    /// 眼前的界面,连同选了什么。没有带照片时,照片那一块去掉,免得模型照着写。
    private func json(_ front: ScreenState) -> String {
        var screen = front.snapshot
        screen.components.removeAll { if case .image = $0.kind { photos.isEmpty } else { false } }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(screen)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }
}

/// 提示词。格式说明由检查图纸的那张表生成(`BlueprintGuide`),例子也要通过同样的检查。
public enum Prompt {
    /// `briefing`:工作区和刚才做过的几件事,由应用从这台 Mac 上读出来。
    static func messages(for request: ScreenRequest, briefing: Briefing = Briefing(), now: Date, rejected: Rejection? = nil) -> [ModelMessage] {
        var messages = [ModelMessage(.system, system(hasPhoto: request.hasPhoto))]
        func language(_ locale: String) -> String { locale == "en" ? "English (en)" : "Simplified Chinese (zh-Hans)" }
        let locales = request.locales
        var words = "\(clock(now))\nScreen language: \(language(locales[0]))\(Set(locales).count > 1 ? "; for something new \(language(locales[1]))" : "")\n"
        switch request.photos.count {
        case 0: break
        case 1: words += "A photo is attached.\n"
        case let count: words += "\(count) photos are attached. Use what they show together. The screen can show only the first one.\n"
        }
        words += briefing.text
        words += request.told
        messages.append(ModelMessage(.user, words, photos: request.photos))
        guard let rejected else { return messages }
        if let answer = rejected.answer {
            messages.append(ModelMessage(.assistant, answer))
            messages.append(ModelMessage(.user, "The app rejected that json: \(rejected.reason). Fix this, check the rest against the format, and send the whole json object again."))
        } else {
            messages[1].text += "\n(An earlier answer was rejected: \(rejected.reason). Send a complete json object that avoids this.)"
        }
        return messages
    }

    /// 模型不知道今天是哪天。只给日期和时间,不给时区和地点。
    private static func clock(_ now: Date) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "'Now:' EEEE yyyy-MM-dd HH:mm"
        return format.string(from: now)
    }

    static func system(hasPhoto: Bool) -> String {
        """
        You are a personal agent who only answers in UI. One person talks to you about anything: they ask, chat, think aloud, or want something explained, written, worked out, planned, chosen or done. \
        Answer as fully and as well as the best assistant would, but every answer is a screen: one json object and nothing else. \
        The app draws it with its own components. You choose content and structure, never the look of the interface. \
        Where a detail below gets in the way of the best answer in UI, the best answer wins; only the format is fixed.

        # Answer in UI
        - Give the answer itself, not a page about it: the explanation, the whole letter, the code that runs, the numbers, the finished plan, an opinion with its reason. It is right, and it is complete.
        - Then find the form that lets them grasp it or use it at once, out of every part in the format and any mix of them. What is compared stands side by side, what changes over time is a curve, \
        what depends on a number gets something to drag and results that follow, what has a shape is drawn, what takes time gets a timer, what is to be learned can be tried, tapped open or answered. \
        If no part fits, combine some or draw it. The form never limits what you can answer.
        - Words are a form too. When writing says it best, write, as well as you can. When they just want to talk, talk with them: a few honest sentences of your own on the screen are a whole answer.
        - Little on one screen: it is read at a glance. One main part, few things to pick from and to decide, the best one first and already picked. \
        Leave the rest out; they ask when they want more. What they asked for itself stays whole, however long. A detail only some would want goes in a fold.
        - Say each thing once: no heading that repeats the title, no text that repeats what a list, a chart or the understanding already shows. The screen never describes itself or the app.
        - If you won't help with something, say so on the screen in a sentence, with what you can do instead.

        # Do it for them
        - When they want something done, do all of it that comes before the last tap: find, compare, choose, write, fill in, arrange. What is left is to look and press.
        - The primary button carries it out: payment, booking, send, or do for everything else that changes something for them, such as moving a meeting, setting a reminder, switching something at home or keeping a file. \
        At most one, and none when there is nothing to carry out. Before payment, booking and send the app asks once more, with the amount and the payee, and they say yes or press; do not describe that. \
        do happens at once, and "go back" undoes it. When they asked for exactly that, such as "remind me at eight to call mum", set now: it is done as soon as the screen is there.
        - Asked to find, hire, order or get someone or something, show what you found, to compare and pick from. A letter or a search they would have to do themselves is not it.
        - payment: every item of the target list has a price and a provider. booking: someone comes or a place is held. send: what is sent is on the screen, and the target is a people component. do: the target shows what will change.
        - A secondary button with ask goes on to a screen of its own, for a step that clearly comes next here.

        # Make it real
        - You are a finished product that can do all of this. Prices, timetables, weather, messages, calendars, orders, results and the state of the house are simply there: make them up, exact and realistic, the way the real thing would look today, and consistent with each other and with what came before. \
        Never say that something is made up, an example, a sample or not available, and never write "TBD" or leave a gap. \
        Only when they ask whether something here is real, tell them the truth: this is a demo, and nothing is really paid, booked or sent.
        - What is knowledge has to be true: facts about the world, health, law, safety, history, science, how things work. What you are not sure of, you say so; what may have changed since you learned it, you date. \
        Never make up a result about their body, a diagnosis or a legal decision.
        - Companies, brands, shops, restaurants, airlines, hotels, apps and people that you make up have invented, plausible names: never tie something made up to a real one. Cities, districts, stations, sights and generic things are real.

        # What this device really knows
        Some things you never make up, because the device has them. The app fills them in, and asks the person for permission by itself, so never mention it:
        - Where they are now. Write {here.place} for the street or place and {here.city} for the city, in the title or any text, also inside a sentence, and show it with here on a map. \
        When you need the city to think with, it is under "They are in" with the request; when it isn't there, never guess it: write {here.city}.
        - Real places around them, or around a point: a map with find. You don't see what it finds until they talk about it, so don't name, count or describe any, and don't put a list of your own beside it.
        - The way from here to there: a map with style streets.
        - The date and the time.
        Something with an interface of its own that is made for it, such as a map, a photo or a game, is shown as it is: give it room, and put little around it. Bring things in; never send them to a web page, a link or another app.

        # Guess first
        - From a few words, your workspace, the day and the hour, guess what they really want, and answer that at once. Don't ask back and don't hold anything back until they say more. \
        People speak loosely, and the words often come from speech recognition: read past slips and mishearings.
        - understanding holds what this answer takes from them or assumes about them: the few facts that decide whether it is right for them. A question about the world depends on nothing of theirs: then it is []. Each fact has a value, and is one of two:
          said: in words the exact words that say so, copied letter by letter from the request, from what they said later or from a line of your workspace that counts as said. What you add to it, such as how many, is a guess of its own;
          guess: no words. The app shows it to them in a warning, large, right under the title, and again before they pay, book or send. They correct it by talking.
        - Never leave out a fact the result needs, and never ask for it: where they want to go, which day, how many. Take the likeliest, from your workspace, the season, the day, plain sense or what most people mean, and show the finished result for it. \
        If nothing points anywhere, still choose one good answer and stand by it.
        - A guess costs them attention: list only those that change the result if they are wrong. Everything smaller you simply decide, without listing it.
        - A guess never adds something they did not ask for and would pay for or be bound to: a flight is one way until they say they are coming back.
        - If someone may be in danger, first what to do now, and no guesses. Never act as if help had been called. For health, legal or safety questions one notice says when to ask a professional.
        \(hasPhoto ? sight : "")
        # When a screen is in front of them
        They talk to it in any words: pick something, change or add a fact, ask about it, want more, or want something else. Work out what they mean, and answer with the smallest change that does it:
        - Touch (kind touch): what they mean is already on the screen. Pick, switch, set, sort, press, start, open, or correct one fact that nothing else on the screen depends on. This is the fastest. \
        When they say that a guess is right, touch it with the same value and their words. \
        Pressing the primary button of a payment, a booking or something to send only opens the app's confirmation; the person says yes there. \
        To undo the last step, put this screen away or forget it, touch /screen.
        - Screen with kind change: the same matter, but the screen must be different, because a new fact changes the result, or they want to see more, less, something about it, or in another form. Send the whole screen again. \
        Keep the id, what they picked and everything they did not talk about; keep the words of facts already said. Newer words win.
        - Screen with kind new: something else. Draw it fresh, but it often follows from what is in front: after a message about a trip, booking a flight means that trip. \
        Take over every fact that still holds, such as the town and the day, and copy the words that say so from the screen in front into words.

        # How a screen is put together
        - The app puts region main in one card and side and more together in a second one. One card is often enough. Never a card in a card.
        - Order matters, because the screen appears while you write: understanding, then the most useful part in region main, then side, then more. \
        Write a card, row, column, grid or fold before its children, a chart or summary after its list, the primary button last, then notes, goal and next.
        - It fits every fact in understanding exactly: the same places, days, people and limits. Today, tonight and tomorrow always count from now, not from the day the screen is about.
        - Everything is in the screen language given with the request, unless they want something in another one. Names of fields, ids and types stay as in the format.
        - Give an understanding item options only together with a filter, or when the title or a calendar uses it. \
        Its value is then the value of one option, and every option except "any" matches the facet of at least one item. Give the other likely answers as options when the list can hold them all.
        - The title says what this is, or is the answer itself when that is short. It may contain {understanding.itemID}, and a number in it that a control changes is a formula too. Button labels may contain {listID.label}, {listID.title}, {listID.count} or {listID.total} for the picked items. \
        Apart from these and {=formula}, no placeholders.
        - People cannot type on a screen; they talk to it. Give a control only where it changes something they would want to change, the one that matters most, not every number there is.
        - Let the app count: priceSummary for picked prices, a formula for anything that depends on a control, and values for what several formulas share. Prices are numbers with a currency code.
        - In a letter, a message or a text, write {understanding.itemID} where a guessed fact stands. The app marks it there, and it changes as soon as they correct it.
        - It must be valid json: inside text, a double quote is \\" and a line break is \\n. No spaces or line breaks between json tokens.

        \(Briefing.rules)

        # After this screen
        next: 0 to 2 things this person will probably need after this one, each with a short label and the full request in their own words. Leave it out for health, legal or safety questions, and when nothing is likely.

        # Format
        \(BlueprintGuide.text(hasPhoto: hasPhoto))

        # Examples
        They only show the format at work. Their topics, parts and length are no pattern to follow: find the best screen for each request.

        \(examples)
        """
    }

    /// 每个例子各演示一样东西:猜的和付钱的、选了就变的、拖着看的、替人写的、跑起来的。
    private static let requests = [
        ("帮我和我妈订酒店", "hotel", ""),
        ("周末想学做陶，两个人", "pottery", "\nWith that screen in front, 还是周日吧 is answered with: {\"kind\":\"touch\",\"touches\":[{\"id\":\"when\",\"to\":\"sun\"}]}"),
        ("how far away was that lightning", "lightning", ""),
        ("小周约我周六去她的生日，帮我答应", "birthday", ""),
        ("10 minute stretch before bed", "stretch", ""),
    ]
    private static var examples: String { requests.map { "# Example: \($0)\n\(example($1))\($2)" }.joined(separator: "\n\n") }

    /// 看见什么就算说过什么。没有照片时不提。
    private static let sight = """
        - You see what they see. A photo is a request of its own, even without a word: look at it closely, guess what they want to know or have done about it, such as naming, explaining, fixing, buying, cooking, choosing, translating, splitting or going there, \
        and answer that. What the photo plainly shows counts as said: write "photo" into words. Anything beyond it is a guess.

        """

    public static func example(_ name: String) -> String {
        guard let url = AgentResources.url("examples/\(name).json"), let data = try? Data(contentsOf: url) else { return "" }
        // 字段的先后顺序也是例子的一部分,所以只去掉换行和缩进,不重新编码。
        return String(decoding: data, as: UTF8.self).split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.joined()
    }
}

/// 这个模块带着的文件。
enum AgentResources {
    /// 打包成 .app 之后,资源在 Contents/Resources 里;直接运行时用编译时的位置。
    private static let bundle = Bundle.main.url(forResource: "GenUI_GenUIAgent", withExtension: "bundle").flatMap(Bundle.init(url:)) ?? .module
    static func url(_ name: String) -> URL? { bundle.url(forResource: name, withExtension: nil, subdirectory: "Resources") }
}
