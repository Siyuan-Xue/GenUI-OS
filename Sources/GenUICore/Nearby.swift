import Foundation

/// 只有这台设备知道的:用户在哪里,附近有什么地方。这些是真的,从来不编。
/// 界面上写得出来;不存,确切的地方也不随要求发给模型。
public struct Nearby: Equatable, Sendable {
    /// 一个真的地方。
    public struct Place: Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        /// 用户在的地方写在哪条路上;附近的地方写多远。
        public var detail: String?
        /// 附近的地方在哪条路上。点了它才写出来。
        public var address: String?
        public var latitude: Double
        public var longitude: Double

        public init(id: String, name: String, detail: String? = nil, address: String? = nil, latitude: Double, longitude: Double) {
            (self.id, self.name, self.detail, self.address, self.latitude, self.longitude) = (id, name, detail, address, latitude, longitude)
        }
    }

    public struct Here: Equatable, Sendable {
        /// 最近的地方,或者哪条路几号。知道在哪里、可是地图说不出名字时,名字是空的。
        public var place: Place
        /// 哪座城市。告诉模型的只有这一样。不知道时是空的。
        public var city: String

        public init(place: Place, city: String) { (self.place, self.city) = (place, city) }
    }

    public enum Problem: Error, Equatable, Sendable {
        /// 用户没有允许。
        case refused
        /// 允许了,可是这时候找不到。
        case lost
    }

    public var here: Here?
    public var problem: Problem?
    /// 每张地图上找到的地方,用那张地图的编号存。
    public var found: [String: [Place]] = [:]

    public init(here: Here? = nil, problem: Problem? = nil, found: [String: [Place]] = [:]) { (self.here, self.problem, self.found) = (here, problem, found) }

    /// 文字里写 `{here.place}` `{here.city}`,由应用换成真的。
    static let target = "here"
    static let fields: Set<String> = ["place", "city"]

    /// 还不知道,或者说不出名字时,这样说。
    func written(_ field: String, isEnglish: Bool) -> String {
        if let known = field == "city" ? here?.city : here?.place.name, !known.isEmpty { return known }
        return field == "city" ? (isEnglish ? "your city" : "你的城市") : (isEnglish ? "Where you are" : "你在的地方")
    }

    /// 找过了,没有找到。
    public static func nothing(isEnglish: Bool) -> String { isEnglish ? "Apple Maps found nothing nearby" : "Apple 地图在附近没有找到" }

    /// 还不知道用户在哪里时,界面上说清楚为什么。
    public func missing(isEnglish: Bool) -> String? {
        guard here == nil else { return nil }
        return switch problem {
        case nil: isEnglish ? "Finding where you are" : "正在看你在哪里"
        case .refused: isEnglish ? "Let GenUI use your location to see this" : "允许 GenUI 使用位置，就看得到了"
        case .lost: isEnglish ? "Couldn’t find where you are right now" : "这会儿找不到你在哪里"
        }
    }
}

extension ScreenState {
    /// 只有选的、改的和说过的,没有用户在哪里:时间线上比的、留的是这一份。
    public var bare: ScreenState {
        var state = self
        state.nearby = Nearby()
        return state
    }

    /// 换了一个样子,知道的还算数:用户在哪里照旧;找的还是那几样,找到的也照旧。
    public mutating func keepNearby(of old: ScreenState) {
        nearby = old.nearby
        func searches(_ blueprint: Blueprint) -> [String] { blueprint.searches.map { "\($0.map) \($0.what) \($0.near.map { "\($0.latitude),\($0.longitude)" } ?? "")" } }
        if searches(blueprint) != searches(old.blueprint) { nearby.found = [:] }
    }
}

extension Blueprint {
    /// 要知道用户在哪里才画得完。
    public var needsHere: Bool {
        func mentions(_ text: String) -> Bool { text.contains("{\(Nearby.target).") }
        return mentions(title) || understanding.contains { mentions($0.value) } || components.contains { component in
            if case .map(let props) = component.kind, props.here == true || (props.find != nil && props.points.isEmpty) { return true }
            return component.kind.written.contains(where: mentions)
        }
    }

    /// 要在地图上找的:哪张地图,找什么,在哪个地方的附近(没有就是用户身边)。
    public var searches: [(map: String, what: String, near: MapProps.Point?)] {
        components.compactMap { component in
            guard case .map(let props) = component.kind, let what = props.find else { return nil }
            return (component.id, what, props.here == true ? nil : props.points.last)
        }
    }
}
