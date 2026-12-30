import Foundation

/// 不用请模型,在这台 Mac 上就能照做的几句话。整句就是它才算:"回到上海那天"不是往回,"关掉水龙头怎么修"也不是收起来。
public enum Order: String, Sendable {
    /// 收起眼前的界面。没有取消,退一步就又在。
    case putAway = "away"
    /// 退一步。
    case back
    /// 忘掉眼前的这一件。
    case forget

    public init?(_ words: String) {
        let plain = Self.plain(words)
        guard let order = Self.phrases.first(where: { $0.value.contains(plain) })?.key else { return nil }
        self = order
    }

    /// 只留字母、数字和汉字;客气话和语气词不算。
    private static func plain(_ words: String) -> String {
        var plain = String(words.lowercased().filter { $0.isLetter || $0.isNumber })
        for start in ["canyou", "couldyou", "please", "能不能", "请", "麻烦", "帮我", "把它", "把这个"] where plain.hasPrefix(start) { plain.removeFirst(start.count) }
        for end in ["please", "好吗", "吗", "吧", "一下"] where plain.hasSuffix(end) { plain.removeLast(end.count) }
        return plain
    }

    private static let phrases: [Order: Set<String>] = [
        .putAway: ["收起来", "收起", "收好", "放一边", "先放一边", "先放着", "关掉", "关上", "算了", "不看了", "回主屏幕", "回到主屏幕", "回首页", "回到首页",
                   "putaway", "putitaway", "putthisaway", "putthataway", "close", "closeit", "closethis", "nevermind", "gohome"],
        .back: ["回到刚才", "回到刚才那个", "回到刚才那一步", "回到上一步", "上一步", "退回去", "退一步", "往回", "往回退", "后退", "撤销",
                "回去", "返回", "返回上一步", "返回刚才", "刚才那个", "上一个", "回到上一个", "回到前面",
                "back", "goback", "gobackonestep", "gobacktothelastone", "gobacktothepreviousone", "takemeback", "stepback", "previous", "undo", "undothat", "undoit"],
        .forget: ["忘掉这个", "忘了这个", "忘掉它", "忘掉这件事", "忘了这件事", "forgetthis", "forgetthisone", "forgetaboutthis"],
    ]
}

/// 确认界面开着时说的一句。整句都是答应的话,才算答应:听错了、只说了半句、是个问句,都不会就这么付出去。
/// 不是这三样的没有:多半是哪里要改,照平常说的办。
public enum Answer: Sendable {
    case yes, no
    /// 只有"嗯""那个"这样的字:不算答应,接着等。
    case unclear

    public init?(_ words: String) {
        // "don't" 和 "that’s" 里的撇号也去掉。
        let plain = String(words.lowercased().filter { $0.isLetter || $0.isNumber })
        func matches(_ pattern: String) -> Bool { plain.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
        let (yes, no, soft) = (Self.agreeing, Self.refusing, Self.filler)
        if matches("(?:\(soft))*") { self = .unclear }
        // 先答应又反悔,算反悔。
        else if matches("(?:\(soft)|\(yes))*(?:\(no))(?:\(soft)|\(yes)|\(no)|了)*") { self = .no }
        else if !words.contains(where: { "?？".contains($0) }), matches("(?:\(soft))*(?:\(yes))(?:\(soft)|\(yes))*") { self = .yes }
        else { return nil }
    }

    private static let agreeing = "yes|yeah|yep|yup|ok|okay|sure|goahead|goforit|confirm|confirmed|agree|agreed|doit|noproblem|correct|right|thatsright|thatsfine|fine|soundsgood|lookgood|looksgood|perfect|great|pay|book|buy|order|send"
        + "|好的?|可以了?|行|对|是的?|没问题|确认|确定|同意|就这样|就这么办|就这个了?|就它了?|(?:付款?|支付|买|下单|预?约|预?订|定|发送?|办)了?"
    private static let refusing = "no|nope|nah|not|dont|donot|cancel|stop|wait|waitasecond|waitaminute|waitamoment|holdon|nevermind|later|notyet|notnow|letmethink"
        + "|不要?|不用|别|取消|算了|等等|等一下|等一等|等会儿?|停|再想想|想想|再说|以后"
    private static let filler = "please|it|this|that|now|then|i|lets|for|thanks|thankyou|um|uh|well|and|嗯|呃|啊|呀|吧|那个?|就|先|我|你|请|帮我|还是|再|要|现在|谢谢"
}
