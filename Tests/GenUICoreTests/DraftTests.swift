import Fixtures
import Foundation
import Testing
@testable import GenUICore

@Suite("边写边画")
struct DraftTests {
    private static let head = #"{"version":1,"id":"t","name":"测试","locale":"zh-Hans","title":"标题","understanding":[{"id":"a","value":"x","options":[{"value":"any","label":"全部"},{"value":"x","label":"叉"}],"filter":{"list":"l","facet":"k"}}],"components":["#

    private func draft(_ text: String, hasPhoto: Bool = true) throws -> BlueprintDraft {
        var draft = BlueprintDraft(hasPhoto: hasPhoto)
        _ = try draft.append(text)
        return draft
    }

    @Test("一个字一个字地写,画面只增不减,最后和整份检查的结果一样", arguments: Fixture.names)
    func grows(name: String) throws {
        let data = try Fixture.data(name)
        // 示例里排版用的空格不算,只看内容。
        let text = String(decoding: data, as: UTF8.self)
        var draft = BlueprintDraft(hasPhoto: true)
        var shown: [String] = [], drawings = 0
        for character in text {
            guard try draft.append(String(character)), let blueprint = draft.blueprint else { continue }
            drawings += 1
            let ids = blueprint.components.map(\.id)
            #expect(Set(ids).isSuperset(of: shown), "\(name):已经画出来的不能消失")
            shown = ids
            _ = ScreenState(blueprint, isDraft: true)
        }
        // 接下来的事和记下的话画面上没有,写完才读。
        var whole = try Blueprint.decode(data, hasPhoto: true)
        (whole.next, whole.notes) = ([], [])
        // 标题先画一次,以后每多一块至少再画一次;只有一块的(比如一张地图)就是两次。
        #expect(drawings > whole.components.count)
        #expect(draft.blueprint == whole)
        #expect(try draft.finish() == .screen(Blueprint.decode(data, hasPhoto: true), isNew: false))
    }

    @Test("标题和理解写完就画;列表写好一项先画一项")
    func itemByItem() throws {
        #expect(try draft(#"{"version":1,"id":"t","name":"测试","locale":"zh-Hans","title":"标题""#).blueprint == nil)
        #expect(try draft(Self.head).blueprint?.title == "标题")
        #expect(try !draft(Self.head).hasContent)
        let list = #"{"id":"l","type":"list","props":{"selection":"single","items":[{"id":"1","title":"一","facets":{"k":"x"}},{"id":"2","title":"二"#
        let half = try draft(Self.head + list)
        #expect(half.blueprint?.list("l")?.items.map(\.id) == ["1"])
        #expect(half.hasContent)
        // 列表到了,理解条目的筛选才接上。
        #expect(try draft(Self.head).blueprint?.understanding.first?.filter == nil)
        #expect(half.blueprint?.understanding.first?.filter != nil)
        // 还没选好之前,不替用户选。
        #expect(ScreenState(try #require(half.blueprint), isDraft: true).selections["l"]?.isEmpty == true)
    }

    @Test("筛选写在列表前面:等列表到了再画,仍然排在列表上面")
    func forwardReference() throws {
        let choice = #"{"id":"c","type":"choice","props":{"options":[{"value":"any","label":"全部"},{"value":"x","label":"叉"}],"selected":"any","filter":{"list":"l","facet":"k"}}}"#
        #expect(try draft(Self.head + choice).blueprint?.components.isEmpty == true)
        let list = #"{"id":"l","type":"list","props":{"selection":"none","items":[{"id":"1","title":"一","facets":{"k":"x"}}]}}"#
        #expect(try draft(Self.head + choice + "," + list).blueprint?.components.map(\.id) == ["c", "l"])
    }

    @Test("写完的部分不对,马上报错,不等写完", arguments: [
        #"{"id":"c","type":"carousel","props":{}}"#,
        #"{"id":"c","type":"payment","props":{"amount":1}}"#,
        #"{"id":"c","type":"rating","props":{"value":9}}"#,
        #"{"id":"c","type":"notice","props":{"text":"字","color":"red"}}"#,
        #"{"id":"c","type":"divider"},{"id":"c","type":"divider"}"#,
    ])
    func failsEarly(component: String) { #expect(throws: BlueprintError.self) { try draft(Self.head + component) } }

    @Test("半截的组件不对,先等着,不报错")
    func waitsForOpenComponent() throws {
        #expect(try draft(Self.head + #"{"id":"m","type":"map","props":{"style":"route","points":[{"id":"a","name":"甲","latitude":1,"longitude":1}"#).blueprint?.components.isEmpty == true)
        #expect(try draft(Self.head + #"{"id":"c","type":"caro"#).blueprint?.components.isEmpty == true)
    }

    @Test("文字里的括号、引号和斜杠不会弄乱")
    func trickyText() throws {
        let text = #"{"id":"n","type":"notice","props":{"text":"a \"}],{[ \\ ","tone":"info"}}"#
        guard case .notice(let props)? = try draft(Self.head + text).blueprint?.component("n")?.kind else { Issue.record("没有画出来"); return }
        #expect(props.text == #"a "}],{[ \ "#)
    }

    @Test("不是 JSON、括号对不上、全是空白:什么都不画,最后报错", arguments: ["你好", "   \n  ", "{]", "[1,2]", #"{"version":1}"#, ""])
    func nonsense(text: String) throws {
        let draft = try draft(text)
        #expect(draft.blueprint == nil)
        #expect(draft.isBlank == text.allSatisfy(\.isWhitespace))
        #expect(throws: BlueprintError.self) { try draft.finish() }
    }
}
