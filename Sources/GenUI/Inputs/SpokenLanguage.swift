import Foundation

/// 说话用哪种语言。识别时一次只能用一种,所以给一个小开关。
enum SpokenLanguage: String, CaseIterable, Sendable {
    case chinese = "zh-CN"
    case english = "en-US"

    var locale: Locale { Locale(identifier: rawValue) }

    /// 开关上的字。
    var mark: String { self == .chinese ? "中" : "EN" }

    /// 系统语言里排在最前面的那一种。两种都没有就用英文。
    static func preferred(_ languages: [String] = Locale.preferredLanguages) -> Self {
        for language in languages {
            if language.hasPrefix("zh") { return .chinese }
            if language.hasPrefix("en") { return .english }
        }
        return .english
    }
}
