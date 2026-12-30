import Fixtures
import Foundation
import Testing
@testable import GenUICore

private func sample(_ name: String) throws -> ScreenState { ScreenState(try Fixture.load(name)) }

@Suite("一瞥:手表和眼镜上的内容")
struct GlanceTests {
    @Test("有警告时,所有提醒排在最前面,没标成警告的用药禁忌也一样")
    func safetyComesFirst() throws {
        let glances = try sample("cold").glances
        #expect(glances[0].kind == .warning)
        #expect(glances[1].title.contains("复方感冒药"))
        #expect(glances[1].kind == .notice)
        #expect(glances[2].kind == .guess && glances[3].kind == .item)
        #expect(try sample("cold").firstGlance == glances[0])
    }

    @Test("替用户写的话认得出来,别人说的不算:照着猜的写的几个字,小屏幕上也要看得出来")
    func written() throws {
        let state = try sample("reply"), written = state.glances.filter(\.isWritten)
        #expect(!written.isEmpty)
        for component in state.blueprint.components {
            guard case .messages(let props) = component.kind else { continue }
            for (index, item) in props.items.enumerated() where item.isMe != true { #expect(!written.contains { $0.id == "\(component.id)/\(index + 1)" }) }
        }
    }

    @Test("没有警告时,先是猜的,再是主要的内容,小提示跟在后面")
    func mainThingsFirst() throws {
        let glances = try sample("dinners").glances
        #expect(glances.first == Glance(id: Glance.guess, kind: .guess, title: "今天到周日 · 1–2 人"))
        #expect(glances[1].title == "周四 · 青菜鸡蛋汤面")
        #expect(glances[1].section == "四顿晚饭")
        #expect(glances.dropLast().last?.kind == .notice)
        #expect(glances.contains { $0.section == "买菜清单" && $0.choice != nil })
    }

    @Test("手机上写着的每一件事,这里都有:标题、理解条目、评分、价格、环形图里的每一类", arguments: Fixture.names)
    func everyFactIsHere(name: String) throws {
        let state = try sample(name), blueprint = state.blueprint
        let shown = state.glances.flatMap { [$0.section, $0.title, $0.detail, $0.note, $0.value, $0.badge] }.compactMap(\.self).joined(separator: "\n")
        /// 卡片里只有一张照片时,标题是照片的说明,跟着照片一起省掉。
        func hasFacts(_ card: String?) -> Bool {
            guard let card else { return true }
            return blueprint.children(of: card).contains { child in
                switch child.kind { case .image, .divider, .heading, .button, .choice, .calendar: false; default: true }
            }
        }
        var facts = [state.resolve(blueprint.title)] + blueprint.understanding.map { state.text(ofUnderstanding: $0.id) }
        for component in blueprint.components {
            // 此刻不该出现的,和收着的,都不算。
            guard state.isShown(component), component.parent.map({ state.blueprint.component($0)?.kind }).map({ if case .fold = $0 { false } else { true } }) ?? true else { continue }
            switch component.kind {
            case .heading(let props): if hasFacts(component.parent) { facts.append(props.text) }
            case .text(let props): facts += Prose.blocks(state.resolve(props.text)).map { Prose.plain($0.text) }
            case .notice(let props): facts.append(props.text)
            case .list(let props):
                for item in state.visibleItems(component.id) {
                    facts += [item.title, props.detail(of: item), item.note, item.price?.formatted, item.priceSuffix, item.rating?.formatted(.number.precision(.fractionLength(1)))].compactMap(\.self)
                }
                if let badge = props.lowestBadge, state.lowestPriced(component.id) != nil { facts.append(badge) }
            case .steps(let props): facts += props.items.flatMap { [$0.title, $0.detail].compactMap(\.self) }
            case .people(let props): facts += props.items.flatMap { [$0.name, $0.detail, $0.value].compactMap(\.self) }
            case .chart(let props): facts += state.groups(props).flatMap { [$0.label, $0.amount.formatted] } + [props.totalLabel, state.sum(props.list)?.formatted].compactMap(\.self)
            case .priceSummary(let props): facts += state.total(props.list).map { [props.totalLabel, $0.formatted] } ?? []
            case .rating(let props): facts += [props.value.formatted(.number.precision(.fractionLength(1))), props.detail].compactMap(\.self)
            case .map(let props): facts += props.points.map(\.name) + [props.find].compactMap(\.self)
            case .toggle(let props): facts += [props.label, props.detail].compactMap(\.self)
            case .stepper(let props): facts += [props.label, String(props.value)]
            case .card(let props): if hasFacts(component.id), let title = props.title { facts.append(title) }
            case .facts(let props): facts += props.items.flatMap { [$0.label, $0.value, $0.detail].compactMap(\.self).map(state.resolve) }
            case .table(let props): facts += props.rows.flatMap(\.self)
            case .slider(let props): facts.append(props.label)
            case .gauge(let props): facts += [props.label, props.detail].compactMap(\.self)
            case .timer(let props): facts += [props.label].compactMap(\.self)
            case .fold(let props): facts.append(props.title)
            case .drawing(let props): facts.append(props.alt)
            case .diagram(let props): facts += props.nodes.flatMap { [$0.title, $0.detail].compactMap(\.self) } + props.links.compactMap(\.label)
            case .schedule(let props): facts += props.items.flatMap { [$0.time, $0.end, $0.title, $0.detail].compactMap(\.self) }
            case .month(let props): facts += props.marks.compactMap(\.label)
            case .messages(let props): facts += props.items.flatMap { [$0.from, Prose.plain($0.text)] }
            case .colors(let props): facts += props.items.flatMap { [$0.name, $0.hex] } + props.items.indices.compactMap(props.written)
            // 曲线只写几个要紧的点,长文只写开头。
            case .plot, .document: break
            // 只是画面,或者只是筛选和排序的按钮;主要按钮在手表和眼镜上一直都在。
            case .image, .divider, .row, .column, .grid, .button, .choice, .calendar: break
            }
        }
        for fact in facts { #expect(shown.contains(fact), "\(name) 里少了“\(fact)”") }
    }

    @Test("订票:只有班次,最后一条是标题和理解条目;先看选中的那一班")
    func flights() throws {
        let state = try sample("flights")
        #expect(state.glances.dropLast().map(\.title) == state.visibleItems("flights").map(\.title))
        #expect(state.glances.last?.id == Glance.title)
        #expect(state.glances.last?.title == "明天去上海")
        #expect(state.glances.last?.detail == "明天 · 北京 → 上海 · 飞机 · 15–16 点")
        #expect(state.firstGlance?.id == "flights/YC1221")
        #expect(state.glances.contains { $0.badge == "最便宜" })
    }

    @Test("由谁来办:条目里没写到的补上,已经写了的、几项都是同一家的不重复")
    func providers() throws {
        func item(_ id: String, _ title: String, _ detail: String?, _ provider: String?) -> ListProps.Item { .init(id: id, title: title, detail: detail, provider: provider) }
        let flights = ListProps(items: [item("a", "11:40 → 15:05", "Nonstop", "Northlight Air"), item("b", "13:15 → 16:50", nil, "Cedar Pacific"),
                                        item("c", "14:00 → 18:28", "High-speed rail G17", "Rail"), item("d", "19:00", "随时出发", nil)], selection: .single)
        #expect(flights.items.map(flights.detail) == ["Northlight Air · Nonstop", "Cedar Pacific", "High-speed rail G17", "随时出发"])
        let menu = ListProps(items: [item("a", "清蒸鲈鱼", "要等 20 分钟", "山野小馆"), item("b", "清炒豌豆苗", nil, "山野小馆")], selection: .multiple)
        #expect(menu.items.map(menu.detail) == ["要等 20 分钟", nil])
    }

    @Test("分账:先是谁收谁补,再是总数,最后是明细")
    func trip() throws {
        let state = try sample("spending"), glances = state.glances
        #expect(glances.prefix(4).allSatisfy { $0.kind == .person })
        let total = try #require(glances.firstIndex { $0.kind == .total })
        #expect(glances[total].value == state.sum("expenses")?.formatted)
        #expect(total < (try #require(glances.firstIndex { $0.kind == .item })))
    }

    @Test("在手表上选,和在别处选是同一回事:主要按钮和合计跟着变")
    func picking() throws {
        var state = try sample("menu")
        let before = try #require(state.confirmation)
        let other = try #require(state.glances.first { $0.kind == .item && !$0.isOn })
        state.pick(try #require(other.choice))
        #expect(state.glances.first { $0.id == other.id }?.isOn == true)
        #expect(state.confirmation?.items.count == before.items.count + 1)

        let mild = try #require(state.glances.first { $0.choice == .toggle("mild") })
        #expect(!mild.isOn)
        state.pick(.toggle("mild"))
        #expect(state.toggles["mild"] == true)
    }

    @Test("筛到什么都没有时,说明白,并且能放宽条件")
    func empty() throws {
        var state = try sample("flights")
        state.editUnderstanding("mode", to: "train")
        #expect(state.visibleItems("flights").isEmpty)
        let glance = try #require(state.glances.first)
        #expect(glance.choice == .clearFilters(list: "flights"))
        state.pick(try #require(glance.choice))
        #expect(!state.visibleItems("flights").isEmpty)
    }

    @Test("每一条都有自己的编号,有字可看", arguments: Fixture.names)
    func identity(name: String) throws {
        let glances = try sample(name).glances
        #expect(Set(glances.map(\.id)).count == glances.count)
        #expect(glances.allSatisfy { !$0.title.isEmpty })
        #expect(!glances.isEmpty)
    }

}
