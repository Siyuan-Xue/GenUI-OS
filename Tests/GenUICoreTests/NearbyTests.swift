import Fixtures
import Foundation
@testable import GenUICore
import Testing

private let ferry = Nearby.Here(place: Nearby.Place(id: "here", name: "渡轮大厦", detail: "旧金山, 渡轮大厦 1 号", latitude: 37.7955, longitude: -122.3937), city: "旧金山")

/// 用户在哪里、附近有什么:真的才写,从不编。
@Suite("真的位置")
struct NearbyTests {
    private func sample(_ name: String) throws -> ScreenState { ScreenState(try Fixture.load(name)) }

    @Test("我在哪:问到以前说正在看,问到了写真的;没有允许的说清楚,不编一个")
    func here() throws {
        var state = try sample("here")
        #expect(state.blueprint.needsHere && state.blueprint.searches.isEmpty)
        #expect(state.resolve(state.blueprint.title) == "你在的地方")
        #expect(state.glances.map(\.detail) == ["正在看你在哪里"])
        state.nearby.problem = .refused
        #expect(state.glances.first?.detail == "允许 GenUI 使用位置，就看得到了")
        state.nearby = Nearby(here: ferry)
        #expect(state.resolve("{here.place}在{here.city}") == "渡轮大厦在旧金山")
        // 标题和地图写的是同一处,只占一条。
        #expect(state.glances.map(\.title) == ["渡轮大厦"] && state.glances.first?.detail == "旧金山, 渡轮大厦 1 号")
        // 知道在哪里,可是说不出名字:照样有地图,不说找不到,也不编一个名字。
        state.nearby = Nearby(here: .init(place: .init(id: "here", name: "", latitude: 37.7955, longitude: -122.3937), city: ""))
        #expect(state.resolve("{here.place}在{here.city}") == "你在的地方在你的城市")
        #expect(state.glances.map(\.title) == ["你在的地方"] && state.glances.first?.detail == nil)
    }

    @Test("附近:找到几个写几个,由近到远;没有找过的不写")
    func nearby() throws {
        var state = try sample("nearby")
        let search = try #require(state.blueprint.searches.first)
        #expect(state.blueprint.needsHere && search.what == "咖啡" && search.near == nil)
        #expect(state.glances.first?.title == "咖啡")
        state.nearby = Nearby(here: ferry, found: [search.map: [.init(id: "1", name: "第一家", detail: "120 米", latitude: 37.79, longitude: -122.39), .init(id: "2", name: "第二家", latitude: 37.8, longitude: -122.39)]])
        // 从最近的那一家写起,用户自己在哪条路上不写:不然像是那家店的地址。
        #expect(state.glances.prefix(2).map(\.title) == ["第一家", "第二家"])
        #expect(state.glances[0].id == "map/1" && state.glances[0].detail == "120 米")
        #expect(state.picture(at: "map/1")?.id == "map")
        state.nearby.found = [search.map: []]
        #expect(state.glances.first?.title == "咖啡" && state.glances.first?.detail == Nearby.nothing(isEnglish: false))
    }

    @Test("在别的地方附近找:不用知道用户在哪里")
    func elsewhere() throws {
        let map = #"{"id":"m","type":"map","region":"main","props":{"find":"拉面","points":[{"id":"k","name":"京都站","latitude":34.9858,"longitude":135.7588}]}}"#
        let blueprint = try Blueprint.decode(Data(#"{"version":1,"id":"a","name":"拉面","locale":"zh-Hans","title":"京都站的拉面","understanding":[],"components":[\#(map)]}"#.utf8))
        #expect(!blueprint.needsHere)
        #expect(blueprint.searches.first?.near?.name == "京都站")
    }

    @Test("在哪里只留在眼前:时间线上比的那一份里没有,记忆里也没有")
    func staysHere() throws {
        var state = try sample("here")
        let bare = state
        state.nearby = Nearby(here: ferry)
        #expect(state != bare && state.bare == bare)
        var memory = Memory()
        memory.add(Thing(id: "here", words: "我在哪", state: state, made: .now))
        let saved = String(decoding: try JSONEncoder().encode(memory), as: UTF8.self) + memory.briefing().before.joined()
        for word in ["渡轮", "旧金山", "37.7955"] { #expect(!saved.contains(word)) }
    }

    @Test("换了样子:在哪里照旧;找的还是那几样,找到的才留着")
    func keeps() throws {
        var old = try sample("nearby")
        old.nearby = Nearby(here: ferry, found: ["map": []])
        var same = try sample("nearby"), other = try sample("here")
        same.keepNearby(of: old)
        other.keepNearby(of: old)
        #expect(same.nearby == old.nearby)
        #expect(other.nearby == Nearby(here: ferry))
    }

    @Test("用位置回答的那一条不是猜的")
    func isNotGuess() throws {
        var blueprint = try Fixture.load("here")
        blueprint.understanding = [Understanding(id: "from", value: "{here.place}"), Understanding(id: "to", value: "机场")]
        let heard = Heard(said: ["叫辆车"]).mark(blueprint)
        #expect(heard.understanding.map(\.uncertain) == [nil, true])
    }
}
