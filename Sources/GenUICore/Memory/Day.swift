import Foundation

/// 话里说的日子。"明天去上海"过了一夜,就该说"今天去上海"。只认说得准的几种说法。
public enum Day {
    private struct Mention {
        var range: Range<String.Index>
        /// 那天零点。
        var day: Date
        /// 原话里带着的早晚,如"明晚"的"晚上"。
        var part = ""
        /// "周六"这样的说法,几天之内都还对。
        var isWeekday = false
    }

    /// 相对的说法:离说话那天几天。长的写在前面。
    private static let relative: [(word: String, days: Int, part: String)] = [
        ("大后天", 3, ""), ("后天", 2, ""), ("明天", 1, ""), ("明早", 1, "早上"), ("明晚", 1, "晚上"), ("明日", 1, ""),
        ("今天", 0, ""), ("今早", 0, "早上"), ("今晚", 0, "晚上"), ("今日", 0, ""),
        ("tomorrow", 1, ""), ("tonight", 0, ""), ("today", 0, ""),
    ]
    private static let weekdays: [Character: Int] = ["日": 1, "天": 1, "一": 2, "二": 3, "三": 4, "四": 5, "五": 6, "六": 7, "末": 7]
    private static let english = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

    /// 说的是哪一天。`said`:什么时候说的。
    public static func find(in text: String, said: Date, _ calendar: Calendar = .current) -> Date? {
        days(Question(text: text, said: calendar.startOfDay(for: said), calendar: calendar)) { mention(in: text, said, calendar)?.day }
    }

    /// 同一天说的同一句话。
    private struct Question: Hashable { var text: String, said: Date, calendar: Calendar }
    private static let days = Answers<Question, Date?>()

    private static func mention(in text: String, _ said: Date, _ calendar: Calendar) -> Mention? {
        let start = calendar.startOfDay(for: said), lower = text.lowercased()
        func after(_ days: Int) -> Date { calendar.date(byAdding: .day, value: days, to: start) ?? start }
        func next(_ weekday: Int) -> Int { (weekday - calendar.component(.weekday, from: start) + 7) % 7 }
        func date(year: Int?, month: Int, day: Int) -> Date? {
            guard (1...12).contains(month), (1...31).contains(day) else { return nil }
            func make(_ year: Int) -> Date? { calendar.date(from: DateComponents(year: year, month: month, day: day)) }
            if let year { return make(year) }
            let this = calendar.component(.year, from: start)
            // 年底说"1 月 3 日",是明年的。
            return make(this).flatMap { $0 < after(-60) ? make(this + 1) : $0 }
        }

        // 逐条细认很慢,先看一眼有没有可能:没有数字就没有几月几日,没有那几个字就没有星期几。
        let hasNumber = text.contains(where: \.isNumber)
        if hasNumber, let match = text.firstMatch(of: /(\d{4})-(\d{2})-(\d{2})/), let day = date(year: Int(match.1), month: Int(match.2) ?? 0, day: Int(match.3) ?? 0) { return Mention(range: match.range, day: day) }
        if hasNumber, let match = text.firstMatch(of: /(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]/), let day = date(year: nil, month: Int(match.1) ?? 0, day: Int(match.2) ?? 0) { return Mention(range: match.range, day: day) }
        for (word, days, part) in relative {
            if let range = text.range(of: word, options: .caseInsensitive) { return Mention(range: range, day: after(days), part: part) }
        }
        if text.contains(where: { "周期拜".contains($0) }), let match = text.firstMatch(of: /(下)?(个)?(?:周|星期|礼拜)([一二三四五六日天末])/), let weekday = weekdays[match.3.first ?? " "] {
            // "下周三"是下一个星期里的那天;一周从周一算起。
            let today = (calendar.component(.weekday, from: start) + 5) % 7, wanted = (weekday + 5) % 7
            return Mention(range: match.range, day: match.1 == nil ? after(next(weekday)) : after(7 - today + wanted), isWeekday: true)
        }
        if hasNumber, let match = lower.firstMatch(of: /\b(?:(\d{1,2}) )?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?(?: (\d{1,2}))?\b/),
           let number = (match.1 ?? match.3).flatMap({ Int($0) }), let month = months.firstIndex(of: String(match.2)),
           let day = date(year: nil, month: month + 1, day: number), let range = same(match.range, lower, text) { return Mention(range: range, day: day) }
        if english.contains(where: { lower.contains($0.prefix(3)) }), let match = lower.firstMatch(of: /\b(sun|mon|tue|wed|thu|fri|sat)[a-z]*\b/), let weekday = english.firstIndex(where: { $0 == match.0 || $0.prefix(3) == match.0 }),
           let range = same(match.range, lower, text) { return Mention(range: range, day: after(next(weekday + 1)), isWeekday: true) }
        return nil
    }

    private static func same(_ range: Range<String.Index>, _ lower: String, _ text: String) -> Range<String.Index>? {
        guard lower.count == text.count else { return nil }
        let start = text.index(text.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: range.lowerBound))
        return start..<text.index(start, offsetBy: lower.distance(from: range.lowerBound, to: range.upperBound))
    }

    /// 那一天现在怎么说:今天、明天、后天,再远就写日期。
    public static func name(_ day: Date, now: Date, isEnglish: Bool = false, _ calendar: Calendar = .current) -> String {
        switch calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: day)).day {
        case 0: return isEnglish ? "today" : "今天"
        case 1: return isEnglish ? "tomorrow" : "明天"
        case 2 where !isEnglish: return "后天"
        default:
            let (month, date) = (calendar.component(.month, from: day), calendar.component(.day, from: day))
            return isEnglish ? "\(months[month - 1].capitalized) \(date)" : "\(month) 月 \(date) 日"
        }
    }

    /// 把"明天""周五"换成几月几日:记在文件里,哪天看都一样。
    static func fixed(_ text: String, said: Date, isEnglish: Bool, _ calendar: Calendar = .current) -> String {
        guard let mention = mention(in: text, said, calendar) else { return text }
        return replace(mention, in: text, with: name(mention.day, now: .distantPast, isEnglish: isEnglish, calendar))
    }

    /// 换掉话里的那个日子,前面多出来的词也去掉:"this Friday""这周五"换成别的说法就没有 this 和这,"on Friday"换成 tomorrow 就没有 on。
    private static func replace(_ mention: Mention, in text: String, with name: String) -> String {
        var before = text[..<mention.range.lowerBound]
        if let word = before.firstMatch(of: /(?i)(这个?|\b(this|next) )$/) { before = before[..<word.range.lowerBound] }
        if ["today", "tomorrow"].contains(name), let word = before.firstMatch(of: /(?i)\bon $/) { before = before[..<word.range.lowerBound] }
        // 在句子开头的,大写照旧。
        let first = before.isEmpty && text.first?.isUppercase == true ? name.prefix(1).uppercased() : String(name.prefix(1))
        return before + first + name.dropFirst() + mention.part + text[mention.range.upperBound...]
    }

    /// 把 `said` 那天说的话,换成 `now` 该有的说法。同一天说的原样不动。
    public static func refresh(_ text: String, said: Date, now: Date, isEnglish: Bool = false, _ calendar: Calendar = .current) -> String {
        guard !calendar.isDate(said, inSameDayAs: now), let mention = mention(in: text, said, calendar) else { return text }
        // "周六"还没到,仍然叫周六。
        if mention.isWeekday, mention.day > now { return text }
        return replace(mention, in: text, with: name(mention.day, now: now, isEnglish: isEnglish, calendar))
    }

    /// 话里最后一个几点几分,从零点算起多少分钟。
    static func lastTime(in text: String) -> Int? {
        times(text) {
            text.matches(of: /(?:^|[^\d:])([01]?\d|2[0-3]):([0-5]\d)(?!\d)/).last.flatMap { match in Int(match.1).flatMap { hour in Int(match.2).map { hour * 60 + $0 } } }
        }
    }
    private static let times = Answers<String, Int?>()

    /// 主屏幕上的问候,和日期写在一起。
    public static func greeting(_ now: Date, isEnglish: Bool = false, _ calendar: Calendar = .current) -> String {
        switch calendar.component(.hour, from: now) {
        case 5..<11: isEnglish ? "Good morning" : "早上好"
        case 11: isEnglish ? "Good morning" : "中午好"
        case 12: isEnglish ? "Good afternoon" : "中午好"
        case 13..<18: isEnglish ? "Good afternoon" : "下午好"
        default: isEnglish ? "Good evening" : "晚上好"
        }
    }

    public static func today(_ now: Date, isEnglish: Bool = false, _ calendar: Calendar = .current) -> String {
        if isEnglish {
            var style = Date.FormatStyle(locale: Locale(identifier: "en_US")).weekday(.wide).month(.wide).day()
            (style.calendar, style.timeZone) = (calendar, calendar.timeZone)
            return now.formatted(style)
        }
        let names = ["日", "一", "二", "三", "四", "五", "六"]
        return "\(calendar.component(.month, from: now)) 月 \(calendar.component(.day, from: now)) 日 周\(names[calendar.component(.weekday, from: now) - 1])"
    }
}
