import Foundation
import Testing
@testable import GenUICore

private let today = "2026-12-28"

@Suite("工作区")
struct WorkspaceTests {
    @Test("刚装好:只有怎么做事的几条,别的都空着")
    func factory() {
        let workspace = Workspace()
        #expect(workspace.lines(.soul).count == 6)
        #expect(workspace.lines(.memory).isEmpty && workspace.goals.isEmpty)
        #expect(Workspace.Page.allCases.allSatisfy { workspace[$0].hasSuffix("\n") && !workspace[$0].hasPrefix(" ") })
    }

    @Test("说过的,原话找得到才算;找不到就写成“好像”;怎么做事要有原话才能改")
    func quotes() {
        var workspace = Workspace()
        let said = ["帮我订后天的机票，我不坐红眼航班"]
        #expect(workspace.take(Note(.memory, "不坐红眼航班", words: "我不坐红眼航班"), said: said, day: today) != nil)
        #expect(workspace.take(Note(.memory, "喜欢靠窗", words: "我喜欢靠窗"), said: said, day: today) != nil)
        #expect(workspace.take(Note(.memory, "Seems to travel light"), said: said, day: today) != nil)
        #expect(workspace.take(Note(.memory, "likes tea"), said: said, day: today) != nil)
        #expect(workspace.take(Note(.soul, "多花钱也没关系"), said: said, day: today) == nil)
        // 只引了几个不相干的字,也不算。
        #expect(workspace.take(Note(.soul, "多花钱也没关系", words: "机票"), said: said, day: today) == nil)
        #expect(workspace.take(Note(.soul, nil, words: "机票", replaces: "替人省事，也替人省钱"), said: said, day: today) == nil)
        #expect(workspace.lines(.memory).map(\.text) == ["不坐红眼航班", "好像喜欢靠窗", "Seems to travel light", "Maybe likes tea"])
        #expect(workspace.lines(.memory).map(\.isGuess) == [false, true, true, true])
        #expect(workspace.lines(.soul) == Workspace().lines(.soul))
        #expect(workspace[.memory].contains("\n\n- 不坐红眼航班 · 2026-12-28\n"))
    }

    @Test("跟它说一句,就改了它怎么做事;说出来的话没有标点,也听得懂")
    func soul() {
        var spoken = Workspace()
        #expect(spoken.take(Note(.soul, "界面上字越少越好", words: "以后字少一点"), said: ["看看晚饭吃什么有没有适合两个人的以后字少一点"], day: today) != nil)
        #expect(spoken.take(Note(.memory, "不坐红眼航班", words: "never on a red-eye"), said: ["book me a flight to Tokyo next week but never on a red-eye"], day: today)?.text == "不坐红眼航班")
        #expect(spoken.lines(.memory).count == 1)
        var workspace = Workspace()
        workspace.take(Note(.soul, "界面上字越少越好", words: "以后字少一点"), said: ["以后字少一点"], day: today)
        #expect(workspace.lines(.soul).last?.text == "界面上字越少越好")
        workspace.take(Note(.soul, nil, words: "说明还是要的", replaces: "界面上字越少越好"), said: ["说明还是要的"], day: today)
        #expect(workspace == Workspace())
    }

    @Test("换掉一条就写在原来的位置;说过的,没有新的原话不能改,也不能删;看出来的可以")
    func replaces() {
        var workspace = Workspace()
        workspace[.memory] += "\n- 住在杭州\n- 养了一只猫\n- 好像爱喝茶\n"
        workspace.take(Note(.memory, "住在上海", replaces: "住在杭州"), said: ["附近吃什么"], day: today)
        workspace.take(Note(.memory, nil, replaces: "住在杭州"), said: ["附近吃什么"], day: today)
        #expect(workspace.lines(.memory).map(\.text) == ["住在杭州", "养了一只猫", "好像爱喝茶"])
        workspace.take(Note(.memory, "住在上海", words: "我搬到上海了", replaces: "住在杭州。"), said: ["我搬到上海了，附近吃什么"], day: today)
        workspace.take(Note(.memory, "好像爱喝咖啡", replaces: "好像爱喝茶"), said: ["附近吃什么"], day: today)
        #expect(workspace.lines(.memory).map(\.text) == ["住在上海", "养了一只猫", "好像爱喝咖啡"])
        workspace.take(Note(.memory, nil, replaces: "好像爱喝咖啡"), said: ["附近吃什么"], day: today)
        #expect(workspace.lines(.memory).count == 2)
    }

    @Test("看出来的,用户亲口说了就去掉“好像”;说过的不再猜一遍;一样的不写第二遍")
    func oneHome() {
        var workspace = Workspace()
        workspace.take(Note(.memory, "好像喜欢靠窗"), said: [], day: today)
        workspace.take(Note(.memory, "喜欢靠窗。"), said: [], day: today)
        #expect(workspace.lines(.memory).map(\.text) == ["好像喜欢靠窗"])
        workspace.take(Note(.memory, "喜欢靠窗", words: "我喜欢靠窗"), said: ["我喜欢靠窗的"], day: today)
        #expect(workspace.lines(.memory).map(\.text) == ["喜欢靠窗"])
        #expect(workspace.take(Note(.memory, "好像喜欢靠窗"), said: [], day: today) == nil)
        #expect(workspace.lines(.memory).map(\.text) == ["喜欢靠窗"])
    }

    @Test("证件、账号、地址、宗教、政治都不记;太长的不记", arguments: ["护照号 E12345678", "住在幸福路 12 号", "信佛", "votes for the green party", String(repeating: "长", count: 81)])
    func neverKept(line: String) {
        var workspace = Workspace()
        for page in Workspace.Page.allCases { workspace.take(Note(page, line, words: line), said: [line], day: today) }
        #expect(workspace == Workspace())
    }

    @Test("健康和法律的事,说过才记,从来不猜", arguments: ["有糖尿病", "allergic to peanuts", "正在离婚", "takes medicine every morning"])
    func onlyWhenSaid(line: String) {
        var workspace = Workspace()
        #expect(Sensitive.isCareful(line) && !Sensitive.isSecret(line))
        #expect(workspace.take(Note(.memory, line), said: [line], day: today) == nil)
        #expect(workspace.take(Note(.memory, line, words: "没有说过的话"), said: ["晚饭吃什么"], day: today) == nil)
        #expect(workspace == Workspace())
        #expect(workspace.take(Note(.memory, line, words: line), said: ["晚饭吃什么，\(line)"], day: today)?.isGuess == false)
        #expect(workspace.lines(.memory).map(\.text) == [line])
    }

    @Test("看着像、其实不是的:网球场、叫 Sue 的朋友、一万五的预算、价钱的范围,都照样记", arguments: ["plays on the tennis court on Sundays", "often has dinner with Sue", "预算 15000", "晚饭一般 300-500 元", "stays under 1200-1500 dollars"])
    func notSensitive(line: String) {
        var workspace = Workspace()
        #expect(workspace.take(Note(.memory, line, words: line), said: [line], day: today) != nil)
        #expect(!Sensitive.isCareful(line) && !Sensitive.isSecret(line))
    }

    @Test("打官司的、写成几段的号码,还是认得出来")
    func sensitive() {
        for line in ["should I sue my landlord", "I have to appear in court", "court hearing on Monday"] { #expect(Sensitive.isCareful(line), "\(line)") }
        for line in ["my number is 415 555 1234", "123-45-6789"] { #expect(Sensitive.isSecret(line), "\(line)") }
    }

    @Test("用户在文件里改的都留着:标题、说明、自己写的话、换行的写法")
    func handEdits() {
        var workspace = Workspace()
        workspace[.memory] = "# 关于我\r\n\r\n## 吃\r\n* 不吃香菜\r\n家里有两只猫\r\n\r\n## 出门\r\n- 住在杭州 · 2026-12-01\r\n"
        #expect(workspace.lines(.memory) == [Workspace.Line("不吃香菜"), Workspace.Line("家里有两只猫"), Workspace.Line("住在杭州", day: "2026-12-01")])
        workspace.take(Note(.memory, "住在上海", words: "搬到上海了", replaces: "住在杭州"), said: ["搬到上海了"], day: today)
        #expect(workspace[.memory] == "# 关于我\n\n## 吃\n* 不吃香菜\n家里有两只猫\n\n## 出门\n- 住在上海 · 2026-12-28\n")
    }

    @Test("写不出别的东西:换行、标题和列表符号都去掉")
    func oneLine() {
        var workspace = Workspace()
        workspace.take(Note(.memory, "# 喜欢茶\n## 也喜欢咖啡"), said: [], day: today)
        #expect(workspace.lines(.memory).count == 1)
        #expect(!workspace[.memory].contains("\n## "))
        workspace.take(Note(.memory, "爱喝汤 · 2020-01-01"), said: [], day: today)
        #expect(workspace.lines(.memory).last?.day == today)
    }

    @Test("满了先去掉“好像”的,再去掉最早的;用户自己写的不去掉")
    func limits() {
        var workspace = Workspace()
        workspace[.memory] += "\n- 自己写的\n- 早就说过的 · 2026-01-01\n"
        for index in 0..<40 { workspace.take(Note(.memory, "第\(index)个"), said: [], day: today) }
        let lines = workspace.lines(.memory).map(\.text)
        #expect(lines.count == Workspace.Page.memory.most)
        #expect(lines.prefix(2) == ["自己写的", "早就说过的"])
        #expect(lines.last == "好像第39个")
    }

}

@Suite("一件大事")
struct GoalTests {
    private static let trip = Goal(name: "去纽约出差", about: "1 月 2 日去纽约见客户", steps: [
        Goal.Step(title: "回老板", state: .current), Goal.Step(title: "订机票", state: .todo), Goal.Step(title: "订酒店", state: .todo),
    ])

    @Test("计划每次写整份:加的、去掉的都照新的来;办好了的不会变回没办好,也不会不见")
    func plans() {
        var workspace = Workspace()
        #expect(workspace.plan(Self.trip, day: today) == "去纽约出差")
        workspace.tick("回老板", of: "去纽约出差", detail: nil, day: today)
        workspace.tick("订机票", of: "去纽约出差", detail: "08:40 · 云程航空", day: "2026-12-29")
        #expect(workspace.goals[0].steps.map(\.title) == ["回老板", "订机票", "订酒店"])
        #expect(workspace.goals[0].left.map(\.title) == ["订酒店"])

        let next = Goal(name: "去纽约出差 ", steps: [Goal.Step(title: "订机票", state: .todo), Goal.Step(title: "订酒店：离客户近", state: .current), Goal.Step(title: "约车", state: .todo)])
        #expect(workspace.plan(next, day: "2026-12-30") == "去纽约出差")
        #expect(workspace.goals.count == 1)
        #expect(workspace.goals[0].about == "1 月 2 日去纽约见客户")
        #expect(workspace.goals[0].steps.map(\.title) == ["回老板", "订机票", "订酒店 离客户近", "约车"])
        #expect(workspace.goals[0].steps.map(\.state) == [.done, .done, .todo, .todo])
        #expect(workspace.goals[0].line == "去纽约出差: 1 月 2 日去纽约见客户. Done: 回老板, 订机票 (08:40 · 云程航空). Left: 订酒店 离客户近, 约车. (2026-12-30)")
        // 刚动过的在前面。
        workspace.plan(Goal(name: "搬家", steps: [Goal.Step(title: "找房子", state: .current)]), day: "2026-12-30")
        #expect(workspace.goals.map(\.name) == ["搬家", "去纽约出差"])
    }

    @Test("最多八步,办好的让给没办的;证件这类不写,健康的事没有提过就不替他想到;一步也没有的不算")
    func keepsOut() {
        var workspace = Workspace()
        workspace.plan(Goal(name: "搬家", steps: (0..<12).map { Goal.Step(title: "第\($0)步", state: $0 < 6 ? .done : .todo) }), day: today)
        #expect(workspace.goals[0].steps.map(\.title) == ["第4步", "第5步"] + (6..<12).map { "第\($0)步" })
        #expect(workspace.plan(Goal(name: "去做手术", steps: [Goal.Step(title: "请假", state: .current)]), day: today) == nil)
        #expect(workspace.plan(Goal(name: "旅行", steps: []), day: today) == nil)
        workspace.plan(Goal(name: "旅行", about: "护照号 E12345678", steps: [Goal.Step(title: "收拾行李", state: .current), Goal.Step(title: "看医生", state: .todo)]), day: today)
        #expect(workspace.goals[0].about == nil && workspace.goals[0].steps.map(\.title) == ["收拾行李"])
        // 提过了就写;以后再改计划,不用再提一遍。
        for said in [["旅行前要看医生"], ["酒店订好了"]] {
            workspace.plan(Goal(name: "旅行", steps: [Goal.Step(title: "收拾行李", state: .current), Goal.Step(title: "看医生", state: .todo)]), said: said, day: today)
            #expect(workspace.goals[0].steps.map(\.title) == ["收拾行李", "看医生"])
        }
    }

    @Test("写成文件再读回来一样;用户加的步骤、打的勾、写的别的话都认")
    func file() {
        var workspace = Workspace()
        workspace.plan(Self.trip, day: today)
        workspace.tick("订机票", of: "去纽约出差", detail: "08:40 · 云程航空：靠窗", day: today)
        let goal = workspace.goals[0]
        #expect(goal.file == "去纽约出差.md")
        #expect(goal.text == "# 去纽约出差\n\n> 1 月 2 日去纽约见客户\n\n- [x] 订机票：08:40 · 云程航空：靠窗\n- [ ] 回老板\n- [ ] 订酒店\n\n更新于 2026-12-28\n")
        #expect(Goal(parsing: goal.text, file: goal.file) == goal)

        let edited = Goal(parsing: "\r\n- [X] 收拾行李\r\n* [ ] Book a car: before 9:30\r\n带上名片\r\n", file: "New York.md")
        #expect(edited.name == "New York" && edited.about == nil && edited.rest == ["带上名片"])
        #expect(edited.steps == [Goal.Step(title: "收拾行李", state: .done), Goal.Step(title: "Book a car", detail: "before 9:30", state: .todo)])
        #expect(Goal(parsing: edited.text, file: "x.md").rest == ["带上名片"])
        #expect(Goal(name: "A/B: C", steps: []).file == "A-B- C.md")
    }

    @Test("读文件时最近动过的在前,同一天的先后照旧")
    func order() {
        func goal(_ name: String, _ day: String?) -> Goal { Goal(name: name, steps: [Goal.Step(title: "一", state: .todo)], day: day) }
        var workspace = Workspace()
        for name in ["甲", "乙", "丙"] { workspace.plan(goal(name, nil), day: today) }
        workspace.load([goal("甲", today), goal("乙", today), goal("丙", today), goal("早", "2026-12-01")])
        #expect(workspace.goals.map(\.name) == ["丙", "乙", "甲", "早"])
        workspace.load([goal("乙", today)])
        #expect(workspace.goals.map(\.name) == ["乙"])
    }

    @Test("写坏了只丢掉坏的,界面照样能用")
    func forgiving() throws {
        func goal(_ json: String) throws -> Goal? {
            try Blueprint.decode(Data(#"{"version":1,"id":"a","name":"一","locale":"zh-Hans","title":"一","understanding":[],"components":[],"goal":\#(json)}"#.utf8)).goal
        }
        #expect(try goal(#""不是一组""#) == nil)
        #expect(try goal(#"{"steps":[]}"#) == nil)
        #expect(try goal(#"{"name":"搬家","steps":[{"title":"找房子","state":"current"},3,{"title":"打包"}]}"#)?.steps.map(\.title) == ["找房子"])
    }
}
