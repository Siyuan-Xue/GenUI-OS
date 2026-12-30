import Fixtures
import Foundation
import Testing
@testable import GenUICore

/// 订机票:目的地说过,出发地、日期和舱位是猜的。
private let flight = #"""
{"version":1,"id":"flight","name":"Flight","locale":"en","title":"Fly to {understanding.to}",
"understanding":[{"id":"to","label":"To","value":"Tokyo","words":"to Tokyo"},{"id":"from","label":"From","value":"Seattle"},{"id":"date","label":"Date","value":"This Friday"},{"id":"cabin","value":"Economy","words":"cheap seat"}],
"components":[
{"id":"flights","type":"list","props":{"selection":"single","items":[
{"id":"a","title":"11:40","provider":"Northwind","price":{"amount":742,"currency":"USD"},"facets":{"stops":"0"}},
{"id":"b","title":"13:25","provider":"Cedar Sky","price":{"amount":684,"currency":"USD"},"facets":{"stops":"0"}},
{"id":"c","title":"09:15","provider":"Bluecrest","price":{"amount":559,"currency":"USD"},"facets":{"stops":"1"}}],"selected":["a"]}},
{"id":"stops","type":"choice","props":{"options":[{"value":"any","label":"Any"},{"value":"0","label":"Nonstop"},{"value":"1","label":"1 stop"}],"selected":"any","filter":{"list":"flights","facet":"stops"}}},
{"id":"sort","type":"button","props":{"label":"Cheapest first","style":"secondary","action":{"type":"sortByPrice","target":"flights"}}},
{"id":"aisle","type":"toggle","props":{"label":"Aisle seat","on":true}},
{"id":"bags","type":"stepper","props":{"label":"Bags","value":1,"min":0,"max":3}},
{"id":"book","type":"button","props":{"label":"Book","style":"primary","action":{"type":"confirm","purpose":"payment","target":"flights"}}}]}
"""#

private func screen(_ said: [String] = ["book me a flight to Tokyo"]) throws -> ScreenState {
    ScreenState(Heard(said: said).mark(try Blueprint.decode(Data(flight.utf8), hasPhoto: false)))
}

@Suite("先猜,猜的要让人看得到")
struct GuessTests {
    @Test("没有人说过的标成猜的,写错的原话去掉")
    func marks() throws {
        let state = try screen()
        #expect(!state.isGuess("to"))
        #expect(state.isGuess("from"))
        #expect(state.isGuess("cabin"))
        #expect(state.blueprint.understanding.last?.words == nil)
        #expect(state.guesses == ["Seattle", "This Friday", "Economy"])
    }

    @Test("标题里说过的不再写一遍,别的照写;猜的另有地方写")
    func facts() throws {
        #expect(try screen(["a cheap seat to Tokyo"]).facts.map(\.id) == ["cabin"])
        #expect(try screen().facts.isEmpty)
    }

    @Test("原话怎么对:不管大小写、空格和标点,英文要整个词对上", arguments: [
        ("Tokyo", Heard.Source.said), ("to tokyo", .said), ("okyo", nil), ("flight tokyo", nil), ("两个人", .said), ("两 个 人", .said), ("2 个人", nil),
        ("靠窗", .remembered), ("photo", nil), ("", nil), ("…", nil),
    ])
    func quotes(words: String, source: Heard.Source?) {
        #expect(Heard(said: ["Book me a flight to Tokyo!", "我们两个人"], remembered: ["喜欢靠窗的座位"]).source(of: words) == source)
    }

    @Test("照片里看到的算说过的,没有照片时不算")
    func photo() {
        #expect(Heard(said: [""], hasPhoto: true).source(of: "photo") == .photo)
        #expect(Heard(said: [""]).source(of: "photo") == nil)
    }

    @Test("值本身就是用户说的,忘了写原话也算说过")
    func bareValue() {
        var blueprint = Blueprint.blank
        blueprint.understanding = [Understanding(id: "to", value: "Tokyo"), Understanding(id: "when", value: "Friday")]
        #expect(Heard(said: ["Tokyo please"]).mark(blueprint).understanding.map(\.uncertain) == [nil, true])
    }

    @Test("引用了一句猜来的记忆:还是猜的,原话留着")
    func suspected() {
        var blueprint = Blueprint.blank
        blueprint.understanding = [Understanding(id: "seat", value: "Window", words: "window seat")]
        let item = Heard(said: ["book it"], suspected: ["seems to like a window seat"]).mark(blueprint).understanding[0]
        #expect(item.uncertain == true)
        #expect(item.words == "window seat")
    }

    @Test("不能空着,也不能写“待定”充数:要猜一个", arguments: ["", "TBD", "待定", "—"])
    func hollow(value: String) throws {
        let item = #""label":"Date","value":"This Friday""#
        #expect(throws: BlueprintError.self) { try Blueprint.decode(Data(flight.replacing(item, with: #""label":"Date","value":"\#(value)""#).utf8), hasPhoto: false) }
        #expect(throws: BlueprintError.self) { try Blueprint.decode(Data(flight.replacing(item, with: #""label":"Date""#).utf8), hasPhoto: false) }
    }

    @Test("有猜的也能付款,确认时把猜的单独写出来;用户改掉或者说对了,就不再是猜的;付完了也不是")
    func confirms() throws {
        var state = try screen()
        #expect(state.confirmation?.context == "Tokyo" && state.confirmation?.guesses == ["Seattle", "This Friday", "Economy"])
        #expect(try !state.apply([Touch("date", to: "Fri, Jan 1", words: "friday")]))
        #expect(state.understanding["date"]?.changed == true)
        // 说"对,就从西雅图走":还是那几个字,可是不再是猜的。
        _ = try state.apply([Touch("from", to: "Seattle", words: "yes from there")])
        #expect(state.confirmation?.context == "Tokyo · Seattle · Fri, Jan 1" && state.guesses == ["Economy"])
        let whole = try #require(state.confirmation)
        state.complete(whole)
        #expect(state.completed == .payment && state.guesses.isEmpty && !state.isGuess("cabin"))
    }

    @Test("有候选可挑的,说对了也不再是猜的")
    func agrees() throws {
        let text = flight.replacing(#""value":"This Friday"}"#, with: #""value":"0","options":[{"value":"any","label":"Any"},{"value":"0","label":"Nonstop"}],"filter":{"list":"flights","facet":"stops"}}"#)
        var state = ScreenState(Heard(said: ["book me a flight to Tokyo"]).mark(try Blueprint.decode(Data(text.utf8), hasPhoto: false)))
        #expect(state.guesses == ["Seattle", "Nonstop", "Economy"])
        _ = try state.apply([Touch("date", to: "0")])
        #expect(state.isGuess("date"))
        _ = try state.apply([Touch("date", to: "0", words: "nonstop is right")])
        #expect(state.guesses == ["Seattle", "Economy"] && state.text(ofUnderstanding: "date") == "Nonstop")
    }

    @Test("标题和信里提到猜的那一条,写着猜的内容,改了就跟着变")
    func title() throws {
        var blueprint = try screen().blueprint
        blueprint.title = "Fly on {understanding.date}"
        var state = ScreenState(blueprint)
        #expect(state.resolve(blueprint.title) == "Fly on This Friday")
        _ = try state.apply([Touch("date", to: "Sunday", words: "Sunday")])
        #expect(state.resolve(blueprint.title) == "Fly on Sunday")
    }

    @Test("手表和眼镜上:猜的合成最前面的一条,先看它;最后一条里只有说过的")
    func glances() throws {
        var state = try screen()
        #expect(state.glances.first == Glance(id: Glance.guess, kind: .guess, title: "Seattle · This Friday · Economy"))
        #expect(state.firstGlance?.id == Glance.guess)
        #expect(state.glances.last?.detail == "Tokyo")
        _ = try state.apply([Touch("date", to: "Friday", words: "Friday"), Touch("from", to: "Seattle", words: "Seattle"), Touch("cabin", to: "Economy", words: "economy")])
        #expect(state.glances.first?.kind == .item)
        #expect(state.glances.last?.detail == "Tokyo · Seattle · Friday · Economy")
    }

    @Test("边写边画也认得猜的")
    func draft() throws {
        var draft = BlueprintDraft()
        for character in flight { _ = try draft.append(String(character)) }
        let drawn = try #require(draft.blueprint)
        #expect(ScreenState(Heard(said: ["to Tokyo"]).mark(drawn), isDraft: true).guesses == ["Seattle", "This Friday", "Economy"])
    }

    @Test("存起来再打开,改过的还在;话里的日子跟着日期走")
    func saves() throws {
        var state = try screen()
        _ = try state.apply([Touch("date", to: "tomorrow", words: "tomorrow"), Touch("from", to: "Boston", words: "Boston")])
        state.later = ["tomorrow from Boston"]
        let day = Date(timeIntervalSince1970: 1_798_400_000)
        let thing = Thing(id: "x", words: "book me a flight to Tokyo", state: state, made: day)
        let back = try JSONDecoder().decode(Thing.self, from: JSONEncoder().encode(thing))
        #expect(back == thing)
        #expect(back.state(now: day).text(ofUnderstanding: "from") == "Boston")
        #expect(back.state(now: day).later == ["tomorrow from Boston"])
        #expect(!back.state(now: day).isGuess("from"))
        #expect(back.state(now: day.addingTimeInterval(86400)).text(ofUnderstanding: "date").lowercased() == "today")
        #expect(back.state(now: day).guesses == ["Economy"])
        // 主屏幕上写着还没付。
        var memory = Memory()
        memory.add(Thing(id: "y", words: "", state: try screen(), made: day))
        #expect(Home(memory, now: day).lead?.reason == .unfinished)
    }
}

@Suite("对着眼前的界面说")
struct TouchTests {
    @Test("一句话里点几下:选、换、开关、数量、排序")
    func touches() throws {
        var state = try screen()
        let isPressed = try state.apply([
            Touch("flights", to: "b"), Touch("aisle", to: "off"), Touch("bags", to: "9"), Touch("sort"), Touch("from", to: "Boston"),
        ])
        #expect(!isPressed)
        #expect(state.selectedItems("flights").map(\.id) == ["b"])
        #expect(state.toggles["aisle"] == false)
        #expect(state.steppers["bags"] == 3)
        #expect(state.visibleItems("flights").map(\.id) == ["c", "b", "a"])
        #expect(state.text(ofUnderstanding: "from") == "Boston")
        // 没有人说过的,点上去也还是猜的。
        #expect(state.isGuess("from"))
        _ = try state.apply([Touch("sort", off: true), Touch("stops", to: "Nonstop")])
        #expect(state.visibleItems("flights").map(\.id) == ["a", "b"])
    }

    @Test("筛掉了的也能选:先放宽条件")
    func hidden() throws {
        var state = try screen()
        _ = try state.apply([Touch("stops", to: "0"), Touch("flights", to: "c")])
        #expect(state.selectedItems("flights").map(\.id) == ["c"])
        #expect(state.visibleItems("flights").count == 3)
    }

    @Test("多选的列表:再说一遍不会去掉,要去掉得说清楚")
    func multiple() throws {
        var state = ScreenState(try Blueprint.decode(Data(flight.replacing(#""selection":"single""#, with: #""selection":"multiple""#).utf8)))
        _ = try state.apply([Touch("flights", to: "a"), Touch("flights", to: "c")])
        #expect(state.selections["flights"] == ["a", "c"])
        _ = try state.apply([Touch("flights", to: "a", off: true)])
        #expect(state.selections["flights"] == ["c"])
    }

    @Test("说“就订这个”:只是按了按钮,付不付由应用和用户定")
    func press() throws {
        var state = try screen()
        #expect(try state.apply([Touch("date", to: "Friday", words: "Friday"), Touch("book")]))
        #expect(state.completed == nil)
    }

    @Test("有一下点不了,就都不点", arguments: [
        Touch("flights", to: "z"), Touch("nothing", to: "a"), Touch("flights"), Touch("stops", to: "9"), Touch("bags", to: "two"), Touch("date", to: "TBD"),
    ])
    func rejects(bad: Touch) throws {
        var state = try screen()
        let before = state
        #expect(throws: BlueprintError.self) { try state.apply([Touch("flights", to: "b"), bad]) }
        #expect(state == before)
    }

    @Test("回答里的几下能读;写了 touches 就是,忘了写是哪一种也行")
    func decodes() throws {
        for kind in [#""kind":"touch","#, ""] {
            #expect(try Response.decode(Data(#"{\#(kind)"touches":[{"id":"flights","to":"b"}]}"#.utf8), hasPhoto: false) == .touches([Touch("flights", to: "b")]))
        }
        // 顺手记的几笔写坏了,不妨碍点。
        for (notes, kept) in [(#"[{"file":"MEMORY","line":"爱坐靠窗","words":"靠窗"},3]"#, [Note(.memory, "爱坐靠窗", words: "靠窗")]), (#""不是一串""#, [])] {
            #expect(try Response.decode(Data(#"{"kind":"touch","touches":[{"id":"flights","to":"b"}],"notes":\#(notes)}"#.utf8), hasPhoto: false) == .touches([Touch("flights", to: "b")], notes: kept))
        }
        #expect(throws: BlueprintError.self) { try Response.decode(Data(#"{"kind":"touch"}"#.utf8), hasPhoto: false) }
        #expect(throws: BlueprintError.self) { try Response.decode(Data(#"{"kind":"touch","touches":[]}"#.utf8), hasPhoto: false) }
        guard case .screen(_, true) = try Response.decode(Data(flight.replacing(#"{"version""#, with: #"{"kind":"new","version""#).utf8), hasPhoto: false) else { Issue.record("应该是另一件事"); return }
    }

    @Test("眼前的样子写成图纸:选的、改的都在,自己也通过检查;排过序的说明先后")
    func snapshot() throws {
        var state = try screen()
        _ = try state.apply([Touch("flights", to: "c"), Touch("aisle", to: "off"), Touch("bags", to: "2"), Touch("sort"), Touch("date", to: "Friday", words: "Friday")])
        let copy = state.snapshot
        try copy.validate()
        #expect(copy.list("flights")?.selected == ["c"])
        #expect(copy.understanding.map(\.value) == ["Tokyo", "Seattle", "Friday", "Economy"])
        #expect(ScreenState(copy).steppers["bags"] == 2)
        #expect(ScreenState(copy).toggles["aisle"] == false)
        #expect(state.reordered.map(\.items) == [["c", "b", "a"]])
        #expect(try screen().reordered.isEmpty)
        for name in Fixture.names { try ScreenState(Fixture.load(name)).snapshot.validate() }
    }
}
