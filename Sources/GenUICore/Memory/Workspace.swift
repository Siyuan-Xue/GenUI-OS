import Foundation

extension Locale {
    /// 这台 Mac 用的是不是中文以外的语言。还没有听到用户说什么时,照它来。
    public static let isMacEnglish = !(preferredLanguages.first ?? "en").hasPrefix("zh")
}

/// GenUI 的工作区:它自己读、自己写的几份文字。怎么做事一份,知道的一份,每件大事各一份(见 Goal.swift)。
/// 每次画界面之前先读,画完顺手记一笔。文字就是全部,没有另一份数据:用户打开来改过的、自己加的标题和说明都留着。存在哪里由应用管(见 MemoryStore)。
public struct Workspace: Equatable, Sendable {
    /// 每件事只有一个家。
    public enum Page: String, Codable, CaseIterable, Sendable {
        /// 它怎么做事,界面怎么画。
        case soul = "SOUL"
        /// 知道的,关于这个人的事。用户没有说过、只是看出来的,写着"好像"。
        case memory = "MEMORY"

        public var file: String { "\(rawValue).md" }

        /// 最多几条。满了先去掉"好像"的,再去掉最早的;用户自己写进去的不去掉。
        var most: Int {
            switch self {
            case .soul: 12
            case .memory: 30
            }
        }

        private static let isEnglish = Locale.isMacEnglish

        /// 刚装好时的样子。`>` 开头的是写给打开文件的人看的,不发给模型。
        var factory: String {
            switch self {
            case .soul: Self.isEnglish ? """
                # SOUL.md

                > How GenUI behaves. Tell it, such as "fewer words from now on", or edit this file.

                - Guess first: fill in what memory and common sense give, and let guesses show
                - The answer first. Nothing that isn't needed
                - In a chat, just talk: honest, with views of its own, no small print
                - Judge: the best choice comes first
                - Save people effort, and money
                - Behave like a guest: use what you remember to do better, don't bring it up

                """ : """
                # SOUL.md

                > GenUI 怎么做事。跟它说一句就能改，比如“以后字少一点”，也可以直接改这个文件。

                - 先猜：用得上的记忆和常识先填进去，猜的要看得出来
                - 利落：先给答案，用不上的不放
                - 聊天就好好聊：说真话，有自己的想法，不客套
                - 有自己的判断：最合适的放在最前面
                - 替人省事，也替人省钱
                - 像在别人家做客：记得的事用来把界面做好，不拿出来说

                """
            case .memory: Self.isEnglish ? """
                # MEMORY.md

                > What GenUI knows about you. A line with "maybe" is only what it noticed. Health and legal matters are kept only when you say them. ID and account numbers, exact addresses, religion and politics never are.

                """ : """
                # MEMORY.md

                > GenUI 知道的，关于你的事。你没有说过、只是它看出来的，写着“好像”。健康和法律的事，你说了才记，它不猜。证件、账号、详细地址、宗教和政治不记。

                """
            }
        }
    }

    /// 文件里的一条。
    public struct Line: Equatable, Sendable, Identifiable {
        public static let longest = 80
        public var text: String
        /// 哪天记下的,如 2026-12-28。用户自己写进去的没有。
        public var day: String?
        public var id: String { text }
        /// 没有人说过,只是看出来的。照着填的,界面上仍然标成猜的。
        public var isGuess: Bool { text.contains(/好像|似乎/) || text.contains(/(?i)\b(seems?|maybe)\b/) }

        init(_ text: String, day: String? = nil) { (self.text, self.day) = (text, day) }

        /// 标题、说明和空行不是。
        init?(parsing raw: some StringProtocol) {
            var text = raw.trimmingCharacters(in: .whitespaces)
            guard !text.hasPrefix("#"), !text.hasPrefix(">"), !text.hasPrefix("<!--") else { return nil }
            if let bullet = text.prefixMatch(of: /[-*•]\s+/) { text.removeSubrange(bullet.range) }
            if let mark = text.firstMatch(of: /\s*·\s*(\d{4}-\d{2}-\d{2})\s*$/) {
                day = String(mark.1)
                text.removeSubrange(mark.range)
            }
            guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
            self.text = text
        }

        /// 写进文件的样子。
        var raw: String { "- \(text)" + (day.map { " · \($0)" } ?? "") }

        /// 不是用户说的,写明白。
        static func guess(_ text: String) -> String {
            if Line(text).isGuess { return text }
            return text.unicodeScalars.contains { $0.properties.isIdeographic } ? "好像\(text)" : "Maybe \(text)"
        }
    }

    /// 正在办的和办过的大事,刚动过的在前。每件一份文件。
    public internal(set) var goals: [Goal] = []

    /// 和刚装好时一样的不放在这里。
    private var changed: [Page: String] = [:]

    public init() {}

    /// 一份文件的全部文字。
    public subscript(page: Page) -> String {
        get { changed[page] ?? page.factory }
        set {
            let text = newValue.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).joined(separator: "\n")
            changed[page] = text == page.factory ? nil : text
        }
    }

    /// 一份里的每一条,一样的只算一次。
    public func lines(_ page: Page) -> [Line] {
        self[page].split(whereSeparator: \.isNewline).compactMap { Line(parsing: $0) }.reduce(into: []) { lines, line in
            if !lines.contains(where: { $0.text == line.text }) { lines.append(line) }
        }
    }

    /// 哪一份里有这一条。大小写、空格和标点不管,有没有"好像"也不管。
    public func find(_ text: String) -> (page: Page, line: Line)? {
        let core = Self.core(text)
        guard !core.isEmpty else { return nil }
        for page in Page.allCases {
            if let line = lines(page).first(where: { Self.core($0.text) == core }) { return (page, line) }
        }
        return nil
    }

    // MARK: 记一笔

    /// 记下模型写的一笔。用户说过的,原话要真的在 `said` 里找得到;找不到的只能算看出来的,写成"好像",也改不了用户说过的。返回写下的那一条。
    /// `guesses`:这一次看出来的记不记。健康和法律的事从来只记说过的。
    @discardableResult
    public mutating func take(_ note: Note, said: [String], guesses: Bool = true, day: String) -> Line? {
        let isSaid = note.words.map { Self.isSaid($0, in: said) } ?? false, old = note.replaces.flatMap(find)
        if let old, !old.line.isGuess, !isSaid { return nil }
        guard var text = note.line.map(Self.clean), !text.isEmpty else {
            if let old { remove(old.line.text) }
            return nil
        }
        if !isSaid {
            // 怎么做事只听用户的;说过的,不用再猜一遍。
            guard guesses, note.file == .memory, find(text)?.line.isGuess != false, !Sensitive.isCareful(text) else { return nil }
            text = Line.guess(text)
        }
        guard text.count <= Line.longest, !Sensitive.isSecret(text) else { return nil }
        return put(Line(text, day: day), on: note.file, replacing: old?.line.text)
    }

    /// 引的是不是一句完整的话:够长,或者占它所在那半句的一半以上(说出来的话常常没有标点)。从"附近有什么吃的"里只引"附近"两个字,说明不了什么。
    private static func isSaid(_ words: String, in said: [String]) -> Bool {
        // 一个英文词顶两个汉字。
        let weight = words.unicodeScalars.count { $0.properties.isIdeographic } + words.matches(of: /[A-Za-z]+/).count * 2
        if weight >= 6, Heard(said: said).source(of: words) == .said { return true }
        return (said + said.flatMap { $0.split { "，。！？；、,.!?;\n".contains($0) }.map(String.init) }).contains { part in
            Heard(said: [part]).source(of: words) == .said && plain(words).count * 2 >= plain(part).count
        }
    }

    /// 写下一条。已经有的不写第二遍;在别的那份里的挪过来。
    @discardableResult
    mutating func put(_ line: Line, on page: Page, replacing old: String? = nil) -> Line {
        if let same = find(line.text), same.page != page { remove(same.line.text) }
        let olds = Set([line.text, old].compactMap(\.self).map(Self.core))
        var isDone = false
        rewrite(page) { current in
            guard olds.contains(Self.core(current.text)) else { return current }
            defer { isDone = true }
            return isDone ? nil : line
        }
        if !isDone {
            if let old { remove(old) }
            append(line, to: page)
        }
        while lines(page).count > page.most {
            guard let last = lines(page).filter({ $0.day != nil }).min(by: { ($0.isGuess ? 0 : 1, $0.day ?? "") < ($1.isGuess ? 0 : 1, $1.day ?? "") }) else { break }
            rewrite(page) { $0.text == last.text ? nil : $0 }
        }
        return line
    }

    /// 去掉一条,不管在哪一份里。
    public mutating func remove(_ text: String) {
        let core = Self.core(text)
        for page in Page.allCases where lines(page).contains(where: { Self.core($0.text) == core }) {
            rewrite(page) { Self.core($0.text) == core ? nil : $0 }
        }
    }

    // MARK: 文字

    /// 逐条改。没有改到的原样留着。
    private mutating func rewrite(_ page: Page, _ change: (Line) -> Line?) {
        let rows = self[page].split(separator: "\n", omittingEmptySubsequences: false).compactMap { raw -> String? in
            guard let line = Line(parsing: raw) else { return String(raw) }
            guard let new = change(line) else { return nil }
            return new == line ? String(raw) : new.raw
        }
        self[page] = (Self.withoutBlankEnd(rows) + [""]).joined(separator: "\n")
    }

    private mutating func append(_ line: Line, to page: Page) {
        var rows = Self.withoutBlankEnd(self[page].split(separator: "\n", omittingEmptySubsequences: false).map(String.init))
        // 接着列表写;上面是标题或说明,就空一行。
        if let last = rows.last, Line(parsing: last) == nil { rows.append("") }
        self[page] = (rows + [line.raw, ""]).joined(separator: "\n")
    }

    private static func withoutBlankEnd(_ rows: [String]) -> [String] {
        var rows = rows
        while let last = rows.last, last.allSatisfy(\.isWhitespace) { rows.removeLast() }
        return rows
    }

    /// 一行写得下,不带列表符号和句号,也冒充不了日子。
    static func clean(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).joined(separator: " ").replacing(/\s*·\s*(\d)/) { "，\($0.1)" }
        return line.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "。.#>-*•")))
    }

    static func plain(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }

    /// 比是不是同一条时,"好像"不算。
    private static func core(_ text: String) -> String { plain(text.replacing(/好像|似乎/, with: "").replacing(/(?i)^maybe\s+/, with: "")) }

    public static func day(_ date: Date, _ calendar: Calendar = .current) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day())
    }
}

/// 模型画完界面顺手记的一笔。记在哪份、算不算数,由应用定(见 `Workspace.take`)。
public struct Note: Codable, Equatable, Sendable {
    public var file: Workspace.Page
    /// 要记的一条。没有就是去掉 `replaces`。
    public var line: String?
    /// 用户的原话。没有的只能算看出来的。
    public var words: String?
    /// 换掉原来的哪一条,照抄。
    public var replaces: String?

    public init(_ file: Workspace.Page, _ line: String?, words: String? = nil, replaces: String? = nil) {
        (self.file, self.line, self.words, self.replaces) = (file, line, words, replaces)
    }

    /// 写坏了的不要,别的照样留着。
    static func some<Key: CodingKey>(in box: KeyedDecodingContainer<Key>, _ key: Key) -> [Note] {
        Array(((try? box.decode(Lossy<Note>.self, forKey: key))?.items ?? []).prefix(Blueprint.Limit.extras))
    }
}

/// 画一个界面之前,GenUI 先看的:整个工作区,和刚才做过的几件事,随要求一起发给模型。
public struct Briefing: Equatable, Sendable {
    public var soul: [String] = []
    public var memory: [Workspace.Line] = []
    /// 每件大事一行。
    public var goals: [String] = []
    /// 刚才做过的几件事,先后不变:说了什么、界面上有什么、选了什么、办成了没有。
    /// 新的要求是不是接着它们说的,由模型判断;接着说的,从这里来的算知道的。
    public var before: [String] = []
    /// 用户现在在哪座城市。允许过用位置才有;再细的不说。
    public var city: String?

    public init() {}

    /// 引用了它,界面上就不标成猜的。
    public var stated: [String] { memory.filter { !$0.isGuess }.map(\.text) + goals + before + [city].compactMap(\.self) }
    public var suspected: [String] { memory.filter(\.isGuess).map(\.text) }
}
