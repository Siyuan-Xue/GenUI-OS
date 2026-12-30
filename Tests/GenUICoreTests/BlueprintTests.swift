import Fixtures
import Foundation
import Testing
@testable import GenUICore

/// 一份最小的、能通过检查的图纸。每个测试只改坏其中一处。
private func minimal(components extra: String = "", button: String? = nil, understanding: String? = nil, version: Int = 1, more: String = "") -> Data {
    let button = button ?? """
    { "id": "go", "type": "button", "props": { "label": "付款", "style": "primary",
      "action": { "type": "confirm", "purpose": "payment", "target": "things" } } }
    """
    return Data("""
    { "version": \(version), "id": "t", "name": "测试", "locale": "zh-Hans", "title": "标题" \(more),
      "understanding": [ \(understanding ?? #"{ "id": "a", "value": "明天" }"#) ],
      "components": [
        { "id": "things", "type": "list", "props": { "selection": "single", "items": [
          { "id": "x", "title": "甲", "provider": "店", "price": { "amount": 10, "currency": "CNY" }, "facets": { "kind": "k" } } ] } },
        \(extra.isEmpty ? "" : extra + ",")
        \(button)
      ] }
    """.utf8)
}

private func rejection(_ data: Data) -> BlueprintError? {
    do { _ = try Blueprint.decode(data, hasPhoto: true); return nil } catch { return error as? BlueprintError }
}

@Suite("读图纸")
struct DecodingTests {
    @Test("都能读;能付款、发送、替用户办的,确认界面都写得出来", arguments: Fixture.names)
    func samples(name: String) throws {
        let blueprint = try Fixture.load(name)
        #expect((ScreenState(blueprint).confirmation != nil) == (blueprint.primaryButton != nil))
    }

    @Test("这几个界面用到了每一种组件")
    func everyComponentIsUsed() throws {
        let data = try Fixture.names.map(Fixture.data)
        let types = try data.flatMap { data in
            let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            return try #require(object["components"] as? [[String: Any]]).compactMap { $0["type"] as? String }
        }
        #expect(Set(types) == Set(Schema.parts(hasPhoto: true).map(\.type)))
    }

    @Test("最小的图纸能读")
    func smallest() { #expect(rejection(minimal()) == nil) }

    @Test("英文图纸能读,文字也对")
    func englishBlueprint() throws {
        let state = ScreenState(try Fixture.load("english"))
        #expect(state.resolve(state.blueprint.title) == "To Shanghai tomorrow")
        #expect(state.resolve(state.blueprint.primaryButton!.label) == "Book the 15:30 flight")
    }

}

@Suite("拒绝坏图纸")
struct RejectionTests {
    @Test("不认识的组件")
    func unknownComponent() {
        let error = rejection(minimal(components: #"{ "id": "c", "type": "carousel", "props": {} }"#))
        #expect(error == .unknownComponent(id: "c", type: "carousel"))
        #expect(error?.localizedDescription == "不认识的组件“carousel”(c)")
    }

    @Test("系统界面不能由图纸描述", arguments: ["confirmation", "confirm", "payment", "topCapsule", "inputBar", "understanding"])
    func systemComponents(type: String) {
        #expect(rejection(minimal(components: #"{ "id": "c", "type": "\#(type)", "props": { "amount": 1 } }"#)) == .systemComponent(id: "c", type: type))
    }

    @Test("主要按钮不能夹带确认界面的内容", arguments: ["amount", "title", "message", "payee"])
    func confirmationCannotBeAltered(field: String) {
        let button = """
        { "id": "go", "type": "button", "props": { "label": "付款", "style": "primary",
          "action": { "type": "confirm", "purpose": "payment", "target": "things", "\(field)": "1" } } }
        """
        #expect(rejection(minimal(button: button)) == .unknownField(path: "go › props › action", field: field))
    }

    @Test("最外层不能多出字段")
    func unknownTopLevelField() {
        #expect(rejection(minimal(more: #", "confirmation": {} "#)) == .unknownField(path: "图纸", field: "confirmation"))
    }

    @Test("关系不对", arguments: [
        (#"{ "id": "t", "type": "text", "parent": "nobody", "props": { "text": "字" } }"#, BlueprintError.missingParent(id: "t", parent: "nobody")),
        (#"{ "id": "t", "type": "text", "parent": "things", "props": { "text": "字" } }"#, .notAContainer(id: "t", parent: "things")),
        (#"{ "id": "things", "type": "divider" }"#, .duplicateID("things")),
        (#"{ "id": "a1", "type": "card", "parent": "a2" }, { "id": "a2", "type": "card", "parent": "a1" }"#, .parentLoop("a1")),
        (#"{ "id": "self", "type": "card", "parent": "self" }"#, .parentLoop("self")),
        (#"{ "id": "c", "type": "chart", "props": { "list": "nothing", "groupBy": "kind" } }"#, .missingReference(path: "c", target: "nothing")),
        (#"{ "id": "b", "type": "button", "props": { "label": "{things.secret}", "style": "secondary", "action": { "type": "sortByPrice", "target": "things" } } }"#,
         .badPlaceholder(path: "b", placeholder: "things.secret")),
    ])
    func relations(component: String, expected: BlueprintError) { #expect(rejection(minimal(components: component)) == expected) }

    @Test("值不对", arguments: [
        #"{ "id": "r", "type": "rating", "props": { "value": 7 } }"#,
        #"{ "id": "r", "type": "rating", "props": { "value": "高" } }"#,
        #"{ "id": "s", "type": "stepper", "props": { "label": "份", "value": 9, "min": 0, "max": 5 } }"#,
        #"{ "id": "m", "type": "map", "props": { "style": "route", "points": [ { "id": "p", "name": "点", "latitude": 95, "longitude": 0 }, { "id": "q", "name": "点", "latitude": 0, "longitude": 0 } ] } }"#,
        #"{ "id": "m", "type": "map", "props": {} }"#,
        #"{ "id": "m", "type": "map", "props": { "here": true, "style": "streets" } }"#,
        #"{ "id": "d", "type": "calendar", "props": { "days": ["2026-02-31", "2026-03-01"], "selected": "2026-03-01" } }"#,
        #"{ "id": "i", "type": "image", "props": { "asset": "https://example.com/a.png", "alt": "图" } }"#,
        #"{ "id": "i", "type": "image", "props": { "asset": "photo", "alt": "图", "marker": { "x": 2, "y": 0 } } }"#,
        #"{ "id": "x", "type": "divider", "region": "floating" }"#,
        #"{ "id": "l", "type": "list", "props": { "selection": "none", "items": [ { "id": "n", "title": "负数", "price": { "amount": -1, "currency": "CNY" } } ] } }"#,
        #"{ "id": "l", "type": "list", "props": { "selection": "none", "items": [ { "id": "n", "title": "货币", "price": { "amount": 1, "currency": "XYZ" } } ] } }"#,
    ])
    func badValues(component: String) {
        guard case .badValue(_, let reason)? = rejection(minimal(components: component)) else {
            Issue.record("应该因为值不对被拒绝,实际是 \(String(describing: rejection(minimal(components: component))))")
            return
        }
        #expect(!reason.isEmpty)
    }

    @Test("主要按钮最多一个,没有也可以")
    func primaryButton() {
        let second = #"{ "id": "b", "type": "button", "props": { "label": "再付", "style": "primary", "action": { "type": "confirm", "purpose": "payment", "target": "things" } } }"#
        #expect(rejection(minimal(components: second)) == .primaryButtonCount(2))
        #expect(rejection(minimal(button: #"{ "id": "d", "type": "divider" }"#)) == nil)
    }

    @Test("图片只能是用户给看的那一张")
    func image() {
        let image = minimal(components: #"{ "id": "i", "type": "image", "props": { "asset": "photo", "alt": "图" } }"#)
        #expect((try? Blueprint.decode(image, hasPhoto: true)) != nil)
        #expect((try? Blueprint.decode(image)) == nil)
    }

    @Test("缺字段、多字段、类型不对,原因里说得出是哪一处")
    func reasons() {
        #expect(rejection(minimal(components: #"{ "id": "n", "type": "notice", "props": {} }"#)) == .missingField(path: "n › props", field: "text"))
        #expect(rejection(minimal(components: #"{ "id": "n", "type": "notice", "props": { "text": "字", "icon": "star" } }"#)) == .unknownField(path: "n › props", field: "icon"))
        #expect(rejection(minimal(components: #"{ "id": "n", "type": "toggle", "props": { "label": "字", "on": 1 } }"#)) == .badValue(path: "n › props › on", reason: "应该是 true 或 false"))
        #expect(rejection(minimal(components: #"{ "id": "n", "type": "notice", "props": { "text": "字", "tone": null } }"#)) == nil)
    }

    @Test("付款的每一项都要有价格和收款方")
    func paymentNeedsPayee() {
        let list = #"{ "id": "l", "type": "list", "props": { "selection": "single", "items": [ { "id": "n", "title": "没写收款方", "price": { "amount": 1, "currency": "CNY" } } ] } }"#
        let button = #"{ "id": "go", "type": "button", "props": { "label": "付款", "style": "primary", "action": { "type": "confirm", "purpose": "payment", "target": "l" } } }"#
        #expect(rejection(minimal(components: list, button: button)) == .badValue(path: "go", reason: "要付款的每一项都要有价格和收款方,价格不能是 0"))
    }

    @Test("版本、大小、写法")
    func envelope() {
        #expect(rejection(minimal(version: 2)) == .unsupportedVersion(2))
        #expect(rejection(Data("不是 JSON".utf8)) == .notJSON)
        #expect(rejection(Data("[]".utf8)) != nil)
        #expect(rejection(Data(count: 300_000)) == .tooLarge)
        let long = String(repeating: "长", count: 201)
        #expect(rejection(minimal(understanding: #"{ "id": "a", "value": "\#(long)" }"#)) != nil)
    }
}

@Suite("操作界面")
struct InteractionTests {
    private func state(_ name: String) throws -> ScreenState { ScreenState(try Fixture.load(name)) }

    @Test("把飞机改成高铁,列表和主要按钮跟着变")
    func editUnderstanding() throws {
        var state = try state("flights")
        #expect(state.visibleItems("flights").map(\.id) == ["YF3345", "YC1221", "YC1225"])
        #expect(state.resolve(state.blueprint.primaryButton!.label) == "订 15:30 这一班")

        state.editUnderstanding("mode", to: "train")
        #expect(state.visibleItems("flights").isEmpty)
        #expect(state.confirmation == nil)
        #expect(state.understanding["mode"]?.changed == true)
        #expect(state.understanding["window"]?.changed == false)

        #expect(state.canClearFilters(on: "flights"))
        state.clearFilters(on: "flights")
        #expect(state.visibleItems("flights").map(\.id) == ["G7", "G11", "G17"])
        #expect(state.selectedItems("flights").map(\.id) == ["G17"])
        #expect(state.lowestPriced("flights") == "G17")
    }

    /// 示例里只剩理解条目,没有筛选和排序的按钮;模型还可以写。
    private func english() throws -> ScreenState {
        ScreenState(try Fixture.load("english"))
    }

    @Test("筛选只摆出有内容的选项,筛掉选中的一项时改选")
    func filter() throws {
        var state = try english()
        #expect(state.availableOptions("carrier").map(\.value) == ["any", "yuncheng", "yuanfan"])
        state.choose("yuanfan", in: "carrier")
        #expect(state.selectedItems("flights").map(\.id) == ["YF3345"])
        state.editUnderstanding("mode", to: "train")
        #expect(state.choices["carrier"] == "any")
    }

    @Test("按价格排序")
    func sort() throws {
        var state = try english()
        state.toggleSortByPrice("flights")
        #expect(state.visibleItems("flights").map(\.id) == ["YC1221", "YF3345"])
    }

    @Test("候选之外的值改不进去")
    func rejectUnknownOption() throws {
        var state = try state("flights")
        state.editUnderstanding("mode", to: "rocket")
        #expect(state.understanding["mode"]?.value == "flight")
        state.editUnderstanding("route", to: "北京 → 杭州")
        #expect(state.text(ofUnderstanding: "route") == "北京 → 上海")
        #expect(state.blueprint.understanding.filter(state.isAdjustable).map(\.id) == ["date", "mode", "window"])
    }

    @Test("换日期,大标题跟着变")
    func date() throws {
        var state = try state("flights")
        state.editUnderstanding("date", to: "after")
        #expect(state.resolve(state.blueprint.title) == "后天去上海")
    }

    @Test("点菜:合计由应用算")
    func menu() throws {
        var state = try state("menu")
        #expect(state.resolve(state.blueprint.primaryButton!.label) == "下单 · 2 道菜 · ¥126")
        state.select("mushroom", in: "dishes")
        #expect(state.resolve(state.blueprint.primaryButton!.label) == "下单 · 3 道菜 · ¥162")
        for id in ["mushroom", "bass", "beef"] { state.select(id, in: "dishes") }
        #expect(state.confirmation == nil)
    }

    @Test("确认界面的内容来自选中的那一项")
    func confirmation() throws {
        var state = try state("flights")
        let request = try #require(state.confirmation)
        #expect(request.purpose == .payment)
        #expect(request.amount == Money(640, "CNY"))
        #expect(request.parties == ["云程航空"])
        #expect(request.items == ["YC1221 · 15:30 — 17:40"])
        #expect(request.context == "明天 · 北京 → 上海")

        state.select("YF3345", in: "flights")
        #expect(state.confirmation?.amount == Money(760, "CNY"))
        // 内容已经变了,旧的确认不算数。
        state.complete(request)
        #expect(state.completed == nil)
        state.complete(try #require(state.confirmation))
        #expect(state.completed == .payment)
        // 改了选择就可以重新确认。
        state.select("YC1225", in: "flights")
        #expect(state.completed == nil)
    }

    @Test("分账:发给除自己以外的人,四个人的账对得上")
    func trip() throws {
        let state = try state("trip")
        let request = try #require(state.confirmation)
        #expect(request.purpose == .send)
        #expect(request.parties == ["小周", "阿宁", "大刘"])
        #expect(request.amount == nil)
        // 每个人付的加起来,就是上面写的总数;收的和补的正好抵消。
        guard case .people(let props) = try #require(state.blueprint.component("friends")).kind else { return #expect(Bool(false)) }
        func number(_ text: String?) -> Int { Int((text ?? "").filter(\.isASCII).filter(\.isNumber)) ?? 0 }
        let paid = props.items.map { number($0.detail) }, owed = props.items.map { $0.value?.hasPrefix("收") == true ? number($0.value) : -number($0.value) }
        #expect(paid.reduce(0, +) == number(state.text(ofUnderstanding: "total")))
        #expect(owed.reduce(0, +) == 0)
    }

    @Test("金额的写法")
    func money() {
        #expect(Money(3280, "CNY").formatted == "¥3,280")
        #expect(Money(Decimal(string: "12.5")!, "USD").formatted == "$12.50")
    }
}

@Suite("写给模型的格式说明")
struct GuideTests {
    @Test("说明里有每一种组件、每一个字段,和检查用的是同一张表", arguments: [false, true])
    func complete(hasPhoto: Bool) {
        let guide = BlueprintGuide.text(hasPhoto: hasPhoto)
        for part in Schema.parts(hasPhoto: hasPhoto) {
            #expect(guide.contains("\n\(part.type) /*"))
            for field in part.fields { #expect(guide.contains(field.name + (field.isRequired ? ":" : "?:"))) }
        }
        #expect(guide.contains("\nimage /*") == hasPhoto)
        for name in Schema.system { #expect(!guide.contains("\n\(name) /*")) }
    }
}

@Suite("简短的一串条目")
struct BriefTests {
    private func brief(_ items: String, selection: String = "none") throws -> Component? {
        try Blueprint.decode(minimal(components: """
        { "id": "after", "type": "text", "props": { "text": "说明" } }
        """).replacing("""
        { "id": "things", "type": "list"
        """, with: """
        { "id": "short", "type": "list", "props": { "selection": "\(selection)", "items": [\(items)] } }, { "id": "things", "type": "list"
        """)).brief
    }

    private let short = """
    { "id": "a", "title": "大熊猫基地", "detail": "周六 上午", "note": "早上 8 点前到" }, { "id": "b", "title": "鹤鸣茶社", "detail": "周六 下午" }
    """

    @Test("每条都有很短的标签,只看不选,才算")
    func recognizes() throws {
        #expect(try brief(short)?.id == "short")
        #expect(try brief(short, selection: "single") == nil)
        #expect(try brief(short.replacing(", \"detail\": \"周六 下午\"", with: "")) == nil)
        #expect(try brief(short.replacing("周六 下午", with: "周六下午两点到四点之间都可以")) == nil)
        #expect(try brief(#"{ "id": "a", "title": "只有一条", "detail": "周六" }"#) == nil)
    }
}

private extension Data {
    func replacing(_ old: String, with new: String) -> Data { Data(String(decoding: self, as: UTF8.self).replacing(old, with: new).utf8) }
}
