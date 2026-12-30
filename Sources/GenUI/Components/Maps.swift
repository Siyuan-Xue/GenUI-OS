import GenUICore
import MapKit
import SwiftUI

// 地图自己的样子就是最好的样子:原样放进来,不改颜色,不重画,只给它地方。

/// 苹果的地图:地名、街道、拖动、缩放和指南针都是它自己的。上面标出地点、怎么走、用户在哪里、附近找到了什么。
/// 手表上和房间里放一张静止的,也是苹果画的。
struct MapView: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isCompact
    @Environment(\.zoom) private var zoom
    @Environment(\.scenery) private var scenery
    @State private var size = CGSize.zero
    @State private var camera = MapCameraPosition.automatic
    /// 一站一站真的路。
    @State private var ways: [[CLLocationCoordinate2D]] = []
    /// 点了附近的哪一个。
    @State private var picked: String?
    var id: String
    var props: MapProps
    /// 手表上只有画面。
    var isBare = false

    private var here: Nearby.Place? { props.here == true || props.points.isEmpty ? model.state.nearby.here?.place : nil }
    private var points: [Nearby.Place] { props.points.map { Nearby.Place(id: "point/\($0.id)", name: $0.name, latitude: $0.latitude, longitude: $0.longitude) } }
    private var found: [Nearby.Place] { model.state.nearby.found[id] ?? [] }
    private var pins: [Nearby.Place] { points + found }
    /// 从哪里走到哪里。
    private var stops: [Nearby.Place] { props.style == nil ? [] : (props.here == true ? [here].compactMap(\.self) : []) + points }

    var body: some View {
        let isMissing = here == nil && (props.here == true || props.points.isEmpty)
        VStack(alignment: .leading, spacing: Tokens.s4) {
            if here != nil || !pins.isEmpty {
                map.containerRelativeFrame(.vertical) { screen, _ in isWhole && !isBare && !scenery.isRoom ? min(height, max(240, screen - Self.around)) : height }
                    .clipShape(SoftRect.inset).appearsPartly()
            }
            if !isBare {
                if isMissing, let words = model.state.nearby.missing(isEnglish: model.text.isEnglish) { Text(words).type(Tokens.tBody).wrapsFully().appearsWhole() }
                // 标题写的是哪里,下面是哪条路几号。
                if props.here == true, props.points.isEmpty, props.find == nil, let address = here?.detail { Text(address).type(Tokens.tBody).wrapsFully().appearsWhole() }
                if model.state.nearby.found[id]?.isEmpty == true { Text(model.text.nothingNearby).type(Tokens.tBody).wrapsFully().appearsWhole() }
                if !found.isEmpty { VStack(spacing: Tokens.s3) { ForEach(found) { row($0) } } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: stops) { ways = props.style == .streets ? await Places.ways(stops.map(\.spot)) : [] }
    }

    /// 整个界面就是看这张地图。
    private var isWhole: Bool { props.points.isEmpty && props.find == nil }

    /// 整个界面就是看地图时,它的上下还有标题和卡片的边,一共这么高。电脑的屏幕矮,地图要让一让,才整张看得到。
    private static let around: CGFloat = 240

    /// 整个界面就是看地图时,高一些。
    private var height: CGFloat {
        if isBare { return 104 * zoom }
        if props.find != nil { return isCompact ? 250 : 320 }
        return props.points.isEmpty ? (isCompact ? 380 : 430) : isCompact ? 230 : 280
    }

    private var map: some View {
        ZStack {
            if size.width > 40 {
                let area = MapGround.area((stops + pins + [here].compactMap(\.self)).map(\.spot), size)
                if isBare || scenery.isRoom {
                    StillMap(area: area, size: size, pins: pins, named: Set(points.map(\.id) + [picked].compactMap(\.self)), here: here, lines: props.style == .route ? [MapGround.flight(stops.map(\.spot))] : ways, isBare: isBare)
                } else {
                    live.onChange(of: [area.minX, area.minY, area.width, area.height], initial: true) { withAnimation(.glide) { camera = .rect(area) } }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
    }

    private var live: some View {
        Map(position: $camera, selection: $picked) {
            if props.style == .route { MapPolyline(coordinates: stops.map(\.spot), contourStyle: .geodesic).stroke(.blue, lineWidth: 4) }
            ForEach(Array(ways.enumerated()), id: \.offset) { _, way in
                MapPolyline(coordinates: way).stroke(.blue, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            }
            ForEach(pins) { pin in Marker(pin.name, coordinate: pin.spot).tint(.red).tag(pin.id) }
            if let here { Annotation(here.name, coordinate: here.spot) { HereDot() }.annotationTitles(.hidden) }
        }
        .mapStyle(.standard)
        // 地图自己的几个钮,照原样。
        .mapControls {
            MapCompass()
            MapZoomStepper()
            MapScaleView()
        }
        // 颜色也是它自己的,不跟着 GenUI 的墨黑。
        .tint(.blue)
        // 整个界面就是一张地图时,滚轮缩放地图;旁边还有别的内容时,滚轮滚的是整页。拖动、加减号和双指缩放都照旧。
        .overlay { if !isWhole { ScrollCatcher() } }
    }

    /// 附近的一个地方,多远。点一下,地图上就指给他看,也写出在哪条路上。
    private func row(_ place: Nearby.Place) -> some View {
        Button { picked = picked == place.id ? nil : place.id } label: {
            HStack(spacing: Tokens.s4) {
                Image(systemName: picked == place.id ? "mappin.circle.fill" : "mappin.circle").font(.system(size: 20, weight: .light)).foregroundStyle(Tokens.ink).readable(GlassText.large).contentTransition(.symbolEffect(.replace)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(place.name).font(Tokens.tBody.font().weight(.medium)).inked(Tokens.text1).wrapsFully()
                    let detail = [place.detail, picked == place.id ? place.address : nil].compactMap(\.self).joined(separator: " · ")
                    if !detail.isEmpty { Text(detail).type(Tokens.tCaption).wrapsFully() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(picked == place.id ? .isSelected : [])
        .spot("\(id)/\(place.id)")
        .appearsWhole()
    }
}

extension Nearby.Place {
    var spot: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

/// 用户在的地方:和苹果地图里一样,一个蓝点,白边。
private struct HereDot: View {
    var size: CGFloat = 22

    var body: some View {
        Circle().fill(.white).frame(width: size, height: size).shadow(color: .black.opacity(0.3), radius: 3, y: 1)
            .overlay { Circle().fill(.blue).padding(size * 0.16) }
            .accessibilityHidden(true)
    }
}

/// 一个地点:和苹果地图里一样,红的圆,白边,下面一个小尖指着那一处。
private struct StillPin: View {
    var side: CGFloat

    var body: some View {
        ZStack {
            Path { path in
                path.addEllipse(in: CGRect(x: 0, y: 0, width: side, height: side))
                path.addLines([CGPoint(x: side * 0.34, y: side * 0.95), CGPoint(x: side * 0.66, y: side * 0.95), CGPoint(x: side * 0.5, y: side * 1.16)])
            }
            .fill(.white).shadow(color: .black.opacity(0.3), radius: side * 0.1, y: side * 0.04)
            Circle().fill(Color.red.gradient).padding(side * 0.07)
            Image(systemName: "mappin").resizable().scaledToFit().foregroundStyle(.white).frame(height: side * 0.52)
        }
        .frame(width: side, height: side)
    }
}

/// 一张静止的苹果地图。上面的几样由自己标,照苹果地图里的样子。
private struct StillMap: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.zoom) private var zoom
    @State private var ground: NSImage?
    var area: MKMapRect
    var size: CGSize
    var pins: [Nearby.Place]
    /// 写出名字的几个:别的地点名字写在下面的单子里,全写在图上会叠在一起。
    var named: Set<String>
    var here: Nearby.Place?
    var lines: [[CLLocationCoordinate2D]]
    var isBare: Bool

    var body: some View {
        ZStack {
            Color(white: 0.95)
            if let ground { Image(nsImage: ground).resizable().interpolation(.high).transition(.opacity) }
            Canvas { context, _ in
                for line in lines { context.stroke(Path { $0.addLines(line.map(place)) }, with: .color(.blue), style: .init(lineWidth: 5, lineCap: .round, lineJoin: .round)) }
            }
            ForEach(pins) { pin in
                let spot = place(pin.spot), side: CGFloat = isBare ? 20 * zoom : 26
                // 小尖落在那一处,圆在它上面。
                StillPin(side: side).position(x: spot.x, y: spot.y - side * 0.66)
                // 手表上写不下几个名字,名字写在下面。
                if !isBare, named.contains(pin.id) {
                    Text(pin.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(.black).lineLimit(1).shadow(color: .white, radius: 1).shadow(color: .white, radius: 1).fixedSize()
                        .position(x: spot.x, y: spot.y + 9)
                }
            }
            if let here { HereDot(size: isBare ? 16 * zoom : 22).position(place(here.spot)) }
        }
        .overlay(alignment: .bottomLeading) {
            if ground != nil, !isBare { Text(model.text.mapCredit(hasAmap: MapGround.isInChina(area))).font(.system(size: 10, weight: .medium)).foregroundStyle(.black.opacity(0.6)).padding(8) }
        }
        .clipped()
        .task(id: [area.minX, area.minY, area.width, area.height]) {
            let next = await MapGround.draw(area, size)
            withAnimation(.glide) { ground = next }
        }
        .accessibilityElement()
        .accessibilityLabel(([here].compactMap(\.self) + pins).map(\.name).joined(separator: ", "))
        .accessibilityAddTraits(.isImage)
    }

    private func place(_ spot: CLLocationCoordinate2D) -> CGPoint {
        let point = MKMapPoint(spot)
        return CGPoint(x: (point.x - area.minX) / area.width * size.width, y: (point.y - area.minY) / area.height * size.height)
    }
}

/// 看地图的哪一块,和那一块静止的样子。同一块只请苹果画一次。
@MainActor
enum MapGround {
    private static var drawn: [String: NSImage] = [:]

    static func draw(_ area: MKMapRect, _ size: CGSize) async -> NSImage? {
        let key = "\(area.minX) \(area.minY) \(area.width) \(area.height) \(size)"
        if let known = drawn[key] { return known }
        let options = MKMapSnapshotter.Options()
        (options.mapRect, options.size, options.preferredConfiguration, options.appearance) = (area, size, MKStandardMapConfiguration(), NSAppearance(named: .aqua))
        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }
        drawn[key] = snapshot.image
        return snapshot.image
    }

    /// 装得下全部地点,四周留出地方,长宽和画面一样。
    static func area(_ spots: [CLLocationCoordinate2D], _ size: CGSize) -> MKMapRect {
        let points = spots.map(MKMapPoint.init), xs = points.map(\.x), ys = points.map(\.y)
        guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max(), let first = spots.first else { return .world }
        let room = CGSize(width: max(40, size.width - 110), height: max(24, size.height - 90))
        // 只有一个地点,或者挨得很近时,也看得到周围几条街。
        let nearest = MKMapPointsPerMeterAtLatitude(first.latitude) * 900 / size.width
        let scale = max((right - left) / room.width, (bottom - top) / room.height, nearest)
        return MKMapRect(x: (left + right - scale * size.width) / 2, y: (top + bottom - scale * size.height) / 2, width: scale * size.width, height: scale * size.height)
    }

    /// 飞过去的一条线:照地球的弧度。
    static func flight(_ stops: [CLLocationCoordinate2D]) -> [CLLocationCoordinate2D] {
        guard stops.count > 1 else { return [] }
        let line = MKGeodesicPolyline(coordinates: stops, count: stops.count)
        var way = [CLLocationCoordinate2D](repeating: .init(), count: line.pointCount)
        line.getCoordinates(&way, range: NSRange(location: 0, length: line.pointCount))
        return way
    }

    /// 中间那一点在中国大陆:出处要写上高德。
    static func isInChina(_ area: MKMapRect) -> Bool {
        let middle = MKMapPoint(x: area.midX, y: area.midY).coordinate
        return MapShift.isInChina(latitude: middle.latitude, longitude: middle.longitude)
    }
}
