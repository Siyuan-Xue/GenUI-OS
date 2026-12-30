import Fixtures
import Testing
@testable import GenUICore

@Suite("说一句就照做的几句话")
struct OrderTests {
    @Test("整句就是它才算,客气话、标点、大小写不管", arguments: [
        ("收起来", Order.putAway), ("请把它收起来吧。", .putAway), ("算了", .putAway), ("回到主屏幕", .putAway), ("Put it away, please.", .putAway), ("Never mind", .putAway),
        ("回到刚才", .back), ("帮我撤销一下", .back), ("Go back!", .back), ("undo that", .back),
        ("back", .back), ("Can you go back?", .back), ("Take me back", .back), ("go back to the last one", .back),
        ("返回", .back), ("回去吧", .back), ("能不能返回上一步", .back), ("刚才那个", .back), ("撤销一下吧", .back),
        ("忘掉这个", .forget), ("Please forget this", .forget),
    ])
    func understands(words: String, order: Order) { #expect(Order(words) == order) }

    @Test("说的是别的事,就不是这几句", arguments: [
        "", "吧", "回到上海那天", "关掉水龙头怎么修", "收起来的伞放哪里", "帮我取消航班", "忘掉密码怎么办", "往前走两站", "取消", "go back to the Seattle one", "back pain", "回去的票", "刚才那个航班", "上一个月的账单", "close the window blinds", "forget it", "undo my last payment",
    ])
    func leavesOthers(words: String) { #expect(Order(words) == nil) }
}

@Suite("确认时说的一句")
struct AnswerTests {
    @Test("整句都是答应,才算答应", arguments: [
        "好", "好的。", "好，付款", "嗯，好", "可以", "行吧", "就这个", "对，就这样", "好，帮我订", "是的，发送", "没问题，付吧",
        "Yes", "yes, pay", "Yes please", "ok go ahead", "Sure, book it", "OK, send it", "yeah that's fine", "Yes, pay now",
    ])
    func yes(words: String) { #expect(Answer(words) == .yes) }

    @Test("说不、说等一下、先答应又反悔,都不办", arguments: [
        "不", "不要", "不用了", "先不付", "算了", "取消", "等一下", "先别付", "好，等一下", "No", "no thanks", "Don't pay", "cancel", "wait", "not yet", "yes, no, wait", "Hold on", "let me think",
    ])
    func no(words: String) { #expect(Answer(words) == .no) }

    @Test("只有一两个没有意思的字:接着等", arguments: ["", "嗯", "那个", "um", "please"])
    func unclear(words: String) { #expect(Answer(words) == .unclear) }

    @Test("是个问句,或者要改什么:不算答应", arguments: [
        "好吗？", "可以吗？", "ok?", "is that right?", "付多少", "是不是太贵了", "换成两晚", "改到周日", "不是杭州，是苏州", "回到刚才", "好像不对", "yes, but two nights", "book a table instead", "send it to Mia",
    ])
    func other(words: String) { #expect(Answer(words) == nil) }
}

@Suite("动的是哪一样")
struct KnobTests {
    @Test("加减、开关、筛选、排序说得出是哪一个;挑一项、改一条理解不算")
    func names() throws {
        let menu = ScreenState(try Fixture.load("menu")), flights = ScreenState(try Fixture.load("flights"))
        func knob(_ old: ScreenState, _ edit: (inout ScreenState) -> Void) -> String? {
            var next = old
            edit(&next)
            return next.knob(since: old)
        }
        #expect(knob(menu) { $0.toggles["mild"] = true } == "mild")
        #expect(knob(menu) { $0.steppers["people"] = 3 } == "people")
        #expect(knob(menu) { $0.toggleSortByPrice("dishes") } == "sort/dishes")
        #expect(knob(menu) { $0.select("beef", in: "dishes") } == nil)
        #expect(knob(flights) { $0.editUnderstanding("mode", to: "train") } == nil)
        #expect(knob(menu) { _ in } == nil)
    }
}
