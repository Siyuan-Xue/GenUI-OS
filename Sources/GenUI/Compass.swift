import CoreLocation
import GenUICore
import MapKit

// 真的东西:用户在哪里,附近有什么。来自这台 Mac,用到的时候系统会请用户允许。
// 不允许就说不知道,从不编一个。

/// 用户在哪里,附近有什么。
@MainActor protocol Compass {
    /// 允许过,不用再问。
    var isAllowed: Bool { get }
    /// 问过,用户没有允许。
    var isRefused: Bool { get }
    /// 没有问过时,系统会先问用户。
    func here(_ locale: Locale) async throws(Nearby.Problem) -> Nearby.Here
    /// 由近到远,最多五个。
    func find(_ what: String, near spot: CLLocationCoordinate2D, _ locale: Locale) async -> [Nearby.Place]
}

/// 平时用的:这台 Mac 的位置服务。
@MainActor final class MacCompass: NSObject, Compass, @MainActor CLLocationManagerDelegate {
    private lazy var manager: CLLocationManager = {
        let manager = CLLocationManager()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        return manager
    }()
    /// 都在等同一个回答。
    private var waiting: [CheckedContinuation<Result<CLLocation, Nearby.Problem>, Never>] = []

    var isAllowed: Bool { ![.notDetermined, .denied, .restricted].contains(manager.authorizationStatus) }
    var isRefused: Bool { [.denied, .restricted].contains(manager.authorizationStatus) }

    func here(_ locale: Locale) async throws(Nearby.Problem) -> Nearby.Here {
        guard !isRefused else { throw .refused }
        let spot: Result<CLLocation, Nearby.Problem> = await withCheckedContinuation { next in
            waiting.append(next)
            guard waiting.count == 1 else { return }
            if isAllowed { manager.requestLocation() } else { manager.requestWhenInUseAuthorization() }
        }
        return await Places.name(try spot.get(), locale)
    }

    func find(_ what: String, near spot: CLLocationCoordinate2D, _ locale: Locale) async -> [Nearby.Place] { await Places.find(what, near: spot, locale) }

    private func answer(_ result: Result<CLLocation, Nearby.Problem>) {
        let waiting = waiting
        self.waiting = []
        for next in waiting { next.resume(returning: result) }
    }

    /// 刚打开时也会来一次,那时还没有人在等。
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard !waiting.isEmpty else { return }
        if isRefused { answer(.failure(.refused)) } else if isAllowed { manager.requestLocation() }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations spots: [CLLocation]) { if let spot = spots.last { answer(.success(spot)) } }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        answer(.failure((error as? CLError)?.code == .denied ? .refused : .lost))
    }
}

/// 不碰位置服务:测试和拍样张用。给了地点,就当作在那里;没有,就当作找不到。
@MainActor struct FixedCompass: Compass {
    var spot: CLLocation?
    var isAllowed: Bool { spot != nil }
    let isRefused = false

    func here(_ locale: Locale) async throws(Nearby.Problem) -> Nearby.Here {
        guard let spot else { throw .lost }
        return await Places.name(spot, locale)
    }

    func find(_ what: String, near spot: CLLocationCoordinate2D, _ locale: Locale) async -> [Nearby.Place] { await Places.find(what, near: spot, locale) }
}

/// 地名、附近的地方和怎么走,都问 Apple 地图。
@MainActor enum Places {
    /// 问不到名字时(比如 Apple 地图在这个网络上只答得出中国大陆的地方),地点还是真的:照样标在地图上,名字空着。
    static func name(_ spot: CLLocation, _ locale: Locale) async -> Nearby.Here {
        // 问名字也要用挪过的地点:不挪,在中国大陆写出来的是几百米以外的那条路。
        let shown = MapShift.onMap(spot.coordinate), request = MKReverseGeocodingRequest(location: CLLocation(latitude: shown.latitude, longitude: shown.longitude))
        request?.preferredLocale = locale
        let item = try? await request?.mapItems.first, address = item?.address?.shortAddress ?? item?.address?.fullAddress, name = item?.name ?? address ?? ""
        let place = Nearby.Place(id: "here", name: name, detail: address.flatMap { rest(of: $0, besides: name) }, latitude: shown.latitude, longitude: shown.longitude)
        return Nearby.Here(place: place, city: item?.addressRepresentations?.cityWithContext ?? item?.addressRepresentations?.cityName ?? "")
    }

    /// 地址里已经写在名字里的那一截不再写一遍:"上海市 南京西路1686号"在"南京西路1686号"下面只写"上海市"。
    static func rest(of address: String, besides name: String) -> String? {
        let rest = name.isEmpty ? address : address.replacingOccurrences(of: name, with: "").trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        return rest.isEmpty ? nil : rest
    }

    static func find(_ what: String, near spot: CLLocationCoordinate2D, _ locale: Locale) async -> [Nearby.Place] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = what
        request.region = MKCoordinateRegion(center: spot, latitudinalMeters: 3000, longitudinalMeters: 3000)
        request.resultTypes = .pointOfInterest
        guard let items = try? await MKLocalSearch(request: request).start().mapItems else { return [] }
        let here = CLLocation(latitude: spot.latitude, longitude: spot.longitude)
        // 一屏少放一点:最近的三个。要别的,说一句就换。
        return items.map { ($0, $0.location.distance(from: here)) }.sorted { $0.1 < $1.1 }.prefix(3).enumerated().map { index, found in
            let (item, distance) = found, far = Measurement(value: distance, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road).locale(locale))
            return Nearby.Place(id: String(index + 1), name: item.name ?? what, detail: far, address: item.address?.shortAddress,
                                latitude: item.location.coordinate.latitude, longitude: item.location.coordinate.longitude)
        }
    }

    /// 一站一站,真的走得通的路。近的走着去,远的开车。问不到就没有。
    static func ways(_ stops: [CLLocationCoordinate2D]) async -> [[CLLocationCoordinate2D]] {
        var ways: [[CLLocationCoordinate2D]] = []
        for (start, end) in zip(stops, stops.dropFirst()) {
            let (from, to) = (CLLocation(latitude: start.latitude, longitude: start.longitude), CLLocation(latitude: end.latitude, longitude: end.longitude))
            let request = MKDirections.Request()
            (request.source, request.destination) = (MKMapItem(location: from, address: nil), MKMapItem(location: to, address: nil))
            request.transportType = from.distance(from: to) < 2500 ? .walking : .automobile
            guard let line = try? await MKDirections(request: request).calculate().routes.first?.polyline else { continue }
            var way = [CLLocationCoordinate2D](repeating: .init(), count: line.pointCount)
            line.getCoordinates(&way, range: NSRange(location: 0, length: line.pointCount))
            ways.append(way)
        }
        return ways
    }
}

/// 中国大陆的地图按规定挪过几百米:位置服务给的地点要跟着挪,才落在对的街上。别处不变。
enum MapShift {
    static func onMap(_ spot: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        guard isInChina(latitude: spot.latitude, longitude: spot.longitude) else { return spot }
        let x = spot.longitude - 105, y = spot.latitude - 35, wave = 20 * sin(6 * .pi * x) + 20 * sin(2 * .pi * x)
        var north = -100 + 2 * x + 3 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * abs(x).squareRoot()
        north += (wave + 20 * sin(.pi * y) + 40 * sin(.pi * y / 3) + 160 * sin(.pi * y / 12) + 320 * sin(.pi * y / 30)) * 2 / 3
        var east = 300 + x + 2 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * abs(x).squareRoot()
        east += (wave + 20 * sin(.pi * x) + 40 * sin(.pi * x / 3) + 150 * sin(.pi * x / 12) + 300 * sin(.pi * x / 30)) * 2 / 3
        // 从米换成度。
        let angle = spot.latitude * .pi / 180, flat = 0.00669342162296594323, bend = 1 - flat * sin(angle) * sin(angle), radius = 6378245.0
        return CLLocationCoordinate2D(latitude: spot.latitude + north * 180 / (radius * (1 - flat) / (bend * bend.squareRoot()) * .pi),
                                      longitude: spot.longitude + east * 180 / (radius / bend.squareRoot() * cos(angle) * .pi))
    }

    /// 大致在中国大陆。那里的 Apple 地图用的是高德的数据,出处也要写上。
    static func isInChina(latitude y: Double, longitude x: Double) -> Bool {
        if (118.5...131).contains(x), (38.8...52).contains(y) { return x < 124.5 || y > 42 }
        // 去掉台湾、越南北部和港澳。
        return (98...122.6).contains(x) && (18...42).contains(y) && !(x > 119.8 && y < 25.6) && !(x < 107.9 && y < 22.5) && !((113.5...114.5).contains(x) && y < 22.53)
    }
}
