import Foundation
import GenUICore

/// 几句开场。第一次打开时写在第一屏上,点一下就办:替你办一件事,讲明白一件事,看看你身边。
/// 回答是事先写好的,从假的模型(`Replay`)里一个字一个字地放出来,后面的检查、画和操作都和真的一样,所以没有密钥也看得到 GenUI 是什么样。
/// 除了这几句,别的都要请真的模型。
public struct Starter: Sendable, Equatable {
    public let ask: String
    let file: String

    public static let english = [
        Starter(ask: "Book a flight to New York tomorrow", file: "flight.en"),
        Starter(ask: "How does compound interest work?", file: "interest.en"),
        Starter(ask: "Where am I?", file: "here.en"),
    ]
    public static let chinese = [
        Starter(ask: "订一张明天去上海的机票", file: "flight.zh"),
        Starter(ask: "复利是怎么回事？", file: "interest.zh"),
        Starter(ask: "我在哪儿？", file: "here.zh"),
    ]

    var answer: String { AgentResources.url("starters/\(file).json").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "" }

    /// 说的正好是其中一句时,由它来答。大小写和标点不管;带着照片就不是了。
    public static func provider(for request: ScreenRequest) -> (any ModelProvider)? {
        func plain(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }
        let said = request.fresh
        guard said.photos.isEmpty, let starter = (english + chinese).first(where: { plain($0.ask) == plain(said.words) }) else { return nil }
        return Replay([.answer(starter.answer)], pause: .milliseconds(18))
    }
}
