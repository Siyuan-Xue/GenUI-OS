import AppKit
import CoreLocation
import GenUIAgent
import GenUICore
import MapKit
import Testing
@testable import GenUI

/// 位置是真的。这里用假的位置服务,不会弹出系统的窗口。
@MainActor @Suite("真的位置")
struct RealTests {
    @MainActor final class TestCompass: Compass {
        var isAllowed = false, isRefused = false, asked = 0
        /// 用户怎么答。
        var allows = true
        var searches: [String] = []

        func here(_ locale: Locale) async throws(Nearby.Problem) -> Nearby.Here {
            asked += 1
            (isAllowed, isRefused) = (allows, !allows)
            guard allows else { throw .refused }
            return Nearby.Here(place: .init(id: "here", name: "Ferry Building", detail: "1 Ferry Building", latitude: 37.7955, longitude: -122.3937), city: "San Francisco")
        }

        func find(_ what: String, near spot: CLLocationCoordinate2D, _ locale: Locale) async -> [Nearby.Place] {
            searches.append(what)
            return [.init(id: "1", name: "Corner Coffee", detail: "300 ft", latitude: 37.796, longitude: -122.394)]
        }
    }

    private let compass = TestCompass()
    private let replay = Replay([.answer(Prompt.example("pottery")), .answer(Prompt.example("pottery"))])

    private func model() -> AppModel {
        AppModel(keys: MemoryKeyStore("replay"), fake: replay, compass: compass, defaults: MemoryDefaults())
    }

    @Test("我在哪:第一次用到才问用户,问到了写上去;换设备、退回来都不再问", arguments: Device.allCases)
    func whereAmI(device: Device) async throws {
        let model = model()
        model.display(on: device)
        await model.lookAround()
        #expect(compass.asked == 0)
        try model.show(fixture: "here")
        let screen = try #require(model.current)
        #expect(model.need?.here == true)
        await model.lookAround()
        #expect(compass.asked == 1 && screen.state.resolve("{here.place}") == "Ferry Building")
        // 问到了不算一步:"回到刚才"回到它以前。
        #expect(model.line.steps.count == 2)
        try model.show(fixture: "nearby")
        await model.lookAround()
        #expect(compass.searches == ["咖啡"] && model.current?.state.glances.contains { $0.title == "Corner Coffee" } == true)
        model.back()
        await model.lookAround()
        #expect(model.current === screen && screen.state.resolve("{here.place}") == "Ferry Building")
        #expect(compass.asked == 2 && model.setup == nil)
    }

    @Test("没有允许:界面上说清楚,不编;以后再用到,请演示的人去系统设置里打开;打开以后就有了")
    func refused() async throws {
        let model = model()
        compass.allows = false
        try model.show(fixture: "here")
        await model.lookAround()
        let screen = try #require(model.current)
        #expect(screen.state.nearby.problem == .refused && screen.state.nearby.here == nil)
        // 刚刚才说不,不追着问。
        #expect(model.setup == nil)
        await model.lookAround()
        #expect(compass.asked == 1)
        try model.show(fixture: "nearby")
        await model.lookAround()
        #expect(model.setup == .location && compass.searches.isEmpty)
        model.dismissSetup()
        #expect(model.setup == nil)
        (compass.allows, compass.isRefused) = (true, false)
        await model.lookAround()
        #expect(model.current?.state.nearby.here != nil && compass.searches == ["咖啡"])
    }

    @Test("告诉模型的只有城市:没有允许过的不说,确切的地方从来不说")
    func tellsOnlyTheCity() async throws {
        let model = model()
        func ask(_ words: String) async throws -> String {
            model.words = words
            model.ask()
            for _ in 0..<400 where model.current?.isWorking != false { try await Task.sleep(for: .milliseconds(10)) }
            return try #require(await replay.requests.last?.messages.map(\.text).joined())
        }
        await model.findCity()
        #expect(compass.asked == 0)
        #expect(try await !ask("周末想学做陶").contains("They are in San"))
        try model.show(fixture: "here")
        await model.lookAround()
        let sent = try await ask("附近有什么好玩的")
        #expect(sent.contains("They are in San Francisco now."))
        for word in ["Ferry", "37.79", "122.39"] { #expect(!sent.contains(word)) }
    }

    @Test("地图装得下所有的地点,四周留着边;只有一个地点时看得到周围几条街")
    func mapArea() {
        let size = CGSize(width: 340, height: 230)
        let cities = [CLLocationCoordinate2D(latitude: 35.0116, longitude: 135.7681), CLLocationCoordinate2D(latitude: 34.6937, longitude: 135.5023)], area = MapGround.area(cities, size)
        for city in cities { #expect(area.insetBy(dx: area.width * 0.1, dy: area.height * 0.1).contains(MKMapPoint(city))) }
        #expect(abs(area.width / area.height - size.width / size.height) < 0.01)
        let street = MapGround.area([cities[0]], size), meters = street.width / MKMapPointsPerMeterAtLatitude(35)
        #expect(meters > 600 && meters < 1500)
    }

    @Test("地图的出处:中国大陆的还要写高德", arguments: [(121.47, 31.23, true), (116.4, 39.9, true), (126.64, 45.75, true), (114.06, 22.55, true), (135.77, 35.01, false), (126.98, 37.57, false), (121.56, 25.03, false), (114.17, 22.3, false), (-73.98, 40.75, false)])
    func mapSource(longitude: Double, latitude: Double, isInChina: Bool) {
        #expect(MapShift.isInChina(latitude: latitude, longitude: longitude) == isInChina)
    }

    @Test("名字里写过的,地址里不再写一遍", arguments: [
        ("上海市 南京西路1686号", "南京西路1686号", "上海市"), ("北京市 东长安街", "天安门", "北京市 东长安街"), ("Ferry Building", "Ferry Building", nil), ("1 Ferry Building, San Francisco", "1 Ferry Building", "San Francisco"),
    ] as [(String, String, String?)])
    func saysItOnce(address: String, name: String, rest: String?) { #expect(Places.rest(of: address, besides: name) == rest) }

    @Test("中国大陆的地图挪过几百米,位置跟着挪;别处不动")
    func mapShift() {
        let beijing = MapShift.onMap(CLLocationCoordinate2D(latitude: 39.9087, longitude: 116.3975))
        #expect(abs(beijing.latitude - 39.91010) < 0.0001 && abs(beijing.longitude - 116.40374) < 0.0001)
        let ferry = MapShift.onMap(CLLocationCoordinate2D(latitude: 37.7955, longitude: -122.3937))
        #expect(ferry.latitude == 37.7955 && ferry.longitude == -122.3937)
    }
}
