import CoreGraphics
import Foundation
import ImageIO
import Metal
import Synchronization
import simd

/// 立起来的房间:每一层的每一面是一张图,加上每个方向离眼睛多远。这间房间是自己建的模型,渲染好存在 Resources/ 里。
/// 光和影子都已经在图里,这里只把图贴到算好的位置上,所以不费电。
final class RoomScene: @unchecked Sendable {
    /// 有一张图拍不出来或者读不到,就没有房间。
    static let shared: RoomScene? = {
        defer { ready.withLock { $0 = true } }
        return RoomScene()
    }()
    private static let ready = Mutex(false)
    /// 已经读好了,现在就能画。
    static var isReady: Bool { ready.withLock { $0 } }

    /// 第一次要解开十几张图,半秒多。放在后台做,窗口不会卡住。
    static func load() async { _ = await Task.detached(priority: .userInitiated) { shared != nil }.value }

    /// 朝哪边拍的。
    enum Face: String, CaseIterable, Decodable {
        case front, right, back, left, up, down

        var ahead: SIMD3<Float> {
            switch self {
            case .front: [0, 1, 0]
            case .right: [1, 0, 0]
            case .back: [0, -1, 0]
            case .left: [-1, 0, 0]
            case .up: [0, 0, 1]
            case .down: [0, 0, -1]
            }
        }
        var top: SIMD3<Float> {
            switch self {
            case .up: [0, -1, 0]
            case .down: [0, 1, 0]
            default: [0, 0, 1]
            }
        }
        var right: SIMD3<Float> { cross(ahead, top) }
    }

    /// 从远到近。
    enum Layer: String, CaseIterable, Decodable { case room, table, things }

    struct Plan: Decodable {
        struct Picture: Decodable {
            var layer: Layer
            var face: Face
            /// 左、上、右、下,占整张的几分之几。只留了有东西的那一块。
            var crop: [Float]
        }
        /// 每张比 90 度宽出这么多倍。
        var margin: Float
        /// 量深浅的格子,一边这么多点。
        var grid: Int
        var pictures: [Picture]
    }

    /// 和下面 `source` 里的 `Sheet` 一样。
    private struct Sheet {
        var ahead: SIMD4<Float>, right: SIMD4<Float>, top: SIMD4<Float>
        /// 图上的位置 = 方向 × `scale` + `offset`。
        var scale: SIMD2<Float>, offset: SIMD2<Float>
        /// 只画这一面自己的 90 度,接头处多画一丝。窗外那张整张都画。
        var limit: Float
    }

    private struct Part {
        var sheet: Sheet
        var texture: MTLTexture
        var points: MTLBuffer, corners: MTLBuffer
        var count: Int
    }

    let device: MTLDevice
    let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let parts: [Part]
    /// 每一面缩小的一份,只用来看哪里深、哪里浅。
    let map: RoomMap

    /// 窗外那张图有多宽、上下到哪里:1 米外的宽和高。
    private static let lake = CGRect(x: -0.767, y: -0.387, width: 1.534, height: 0.958)

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let plan = AppResources.data("room.json").flatMap({ try? JSONDecoder().decode(Plan.self, from: $0) }),
              let depths = AppResources.data("depth.bin"),
              let library = try? device.makeLibrary(source: Self.source, options: nil) else { return nil }
        let pipeline = MTLRenderPipelineDescriptor()
        pipeline.vertexFunction = library.makeFunction(name: "place")
        pipeline.fragmentFunction = library.makeFunction(name: "paint")
        let color = pipeline.colorAttachments[0]!
        color.pixelFormat = Self.format
        color.isBlendingEnabled = true
        (color.sourceRGBBlendFactor, color.sourceAlphaBlendFactor) = (.one, .one)
        (color.destinationRGBBlendFactor, color.destinationAlphaBlendFactor) = (.oneMinusSourceAlpha, .oneMinusSourceAlpha)
        guard let state = try? device.makeRenderPipelineState(descriptor: pipeline) else { return nil }

        let names = ["lake.jpg"] + plan.pictures.map { "\($0.layer.rawValue)-\($0.face.rawValue).webp" }
        let pictures = Self.each(names) { name in AppResources.data(name).flatMap(Picture.init) }
        let textures = pictures.map { $0.flatMap { $0.texture(on: device, queue: queue) } }
        guard !textures.contains(where: { $0 == nil }) else { return nil }

        var parts: [Part] = []
        // 窗外:远得多大的动作都看不出它在动。
        let front = Face.front, lake = Self.lake
        let sheet = Sheet(ahead: SIMD4(front.ahead, 0), right: SIMD4(front.right, 0), top: SIMD4(front.top, 0),
                          scale: SIMD2(Float(1 / lake.width), Float(-1 / lake.height)), offset: SIMD2(Float(-lake.minX / lake.width), Float(-lake.minY / lake.height)), limit: 100)
        let wide = [SIMD2<Float>(-1.4, -1), SIMD2(1.4, -1), SIMD2(-1.4, 0.8), SIMD2(1.4, 0.8)].map { (front.ahead + front.right * $0.x + front.top * $0.y) * 1000 }
        if let part = Self.part(sheet, textures[0]!, wide, [0, 1, 2, 1, 3, 2], device) { parts.append(part) }

        let cells = plan.grid * plan.grid
        let values = depths.withUnsafeBytes { Array($0.bindMemory(to: Float16.self)) }
        guard values.count == cells * Face.allCases.count * Layer.allCases.count else { return nil }
        for (index, layer) in Layer.allCases.enumerated() {
            for (side, face) in Face.allCases.enumerated() {
                guard let number = plan.pictures.firstIndex(where: { $0.layer == layer && $0.face == face }) else { continue }
                let start = (index * Face.allCases.count + side) * cells, crop = plan.pictures[number].crop
                let (points, corners) = Self.stand(Array(values[start..<(start + cells)]), face, plan)
                let size = SIMD2(crop[2] - crop[0], crop[3] - crop[1]), half = 0.5 / plan.margin
                let sheet = Sheet(ahead: SIMD4(face.ahead, 0), right: SIMD4(face.right, 0), top: SIMD4(face.top, 0),
                                  scale: SIMD2(half, -half) / size, offset: (0.5 - SIMD2(crop[0], crop[1])) / size, limit: 1.002)
                if let part = Self.part(sheet, textures[number + 1]!, points, corners, device) { parts.append(part) }
            }
        }
        (self.device, self.queue, self.pipeline, self.parts) = (device, queue, state, parts)
        map = RoomMap(lake: pictures[0]!, in: Self.lake, plan: plan, pictures: pictures.dropFirst().map { $0! })
    }

    static let format = MTLPixelFormat.bgra8Unorm

    /// 一面上的格子照着深浅立起来。四角有一角没有东西的格子不要。
    private static func stand(_ depths: [Float16], _ face: Face, _ plan: Plan) -> ([SIMD3<Float>], [UInt32]) {
        let grid = plan.grid
        func way(_ index: Int) -> Float { (2 * Float(index) / Float(grid - 1) - 1) * plan.margin }
        let points = depths.enumerated().map { index, depth in (face.ahead + face.right * way(index % grid) - face.top * way(index / grid)) * Float(depth) }
        var corners: [UInt32] = []
        for row in 0..<(grid - 1) {
            for column in 0..<(grid - 1) {
                let a = row * grid + column, square = [a, a + 1, a + grid, a + 1, a + grid + 1, a + grid]
                if square.allSatisfy({ depths[$0] > 0 }) { corners += square.map(UInt32.init) }
            }
        }
        return (points, corners)
    }

    private static func part(_ sheet: Sheet, _ texture: MTLTexture, _ points: [SIMD3<Float>], _ corners: [UInt32], _ device: MTLDevice) -> Part? {
        guard !corners.isEmpty, let first = device.makeBuffer(bytes: points, length: points.count * MemoryLayout<SIMD3<Float>>.stride),
              let second = device.makeBuffer(bytes: corners, length: corners.count * MemoryLayout<UInt32>.stride) else { return nil }
        return Part(sheet: sheet, texture: texture, points: first, corners: second, count: corners.count)
    }

    /// 几张图一起解。
    private static func each<Result: Sendable>(_ names: [String], _ work: @Sendable (String) -> Result?) -> [Result?] {
        let results = Results<Result>(count: names.count)
        DispatchQueue.concurrentPerform(iterations: names.count) { results.set($0, work(names[$0])) }
        return results.values
    }

    private final class Results<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var values: [Value?]
        init(count: Int) { values = Array(repeating: nil, count: count) }
        func set(_ index: Int, _ value: Value?) { lock.withLock { values[index] = value } }
    }

    /// 从远到近画一遍。
    func draw(_ sight: Sight, into texture: MTLTexture, _ buffer: MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        // 四面都有图,不该露出底来(有测试核对)。
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        var projection = sight.projection
        encoder.setVertexBytes(&projection, length: MemoryLayout.size(ofValue: projection), index: 1)
        for part in parts {
            var sheet = part.sheet
            encoder.setVertexBuffer(part.points, offset: 0, index: 0)
            encoder.setVertexBytes(&sheet, length: MemoryLayout<Sheet>.stride, index: 2)
            encoder.setFragmentBytes(&sheet, length: MemoryLayout<Sheet>.stride, index: 0)
            encoder.setFragmentTexture(part.texture, index: 0)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: part.count, indexType: .uint32, indexBuffer: part.corners, indexBufferOffset: 0)
        }
        encoder.endEncoding()
    }

    /// 图是从眼睛那里拍的:一个点贴哪里的颜色,只看它在眼睛的哪个方向。
    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct Sheet { float4 ahead, right, top; float2 scale, offset; float limit; };
    struct Point { float4 position [[position]]; float3 way; };
    vertex Point place(uint index [[vertex_id]], constant float3 *points [[buffer(0)]], constant float4x4 &projection [[buffer(1)]], constant Sheet &sheet [[buffer(2)]]) {
        float3 point = points[index];
        return { projection * float4(point, 1), float3(dot(point, sheet.right.xyz), dot(point, sheet.top.xyz), dot(point, sheet.ahead.xyz)) };
    }
    fragment float4 paint(Point in [[stage_in]], constant Sheet &sheet [[buffer(0)]], texture2d<float> picture [[texture(0)]]) {
        constexpr sampler smooth(filter::linear, mip_filter::linear, max_anisotropy(4), address::clamp_to_edge);
        float2 way = in.way.xy / in.way.z, place = way * sheet.scale + sheet.offset;
        float4 color = picture.sample(smooth, place);
        bool isOutside = any(abs(way) > sheet.limit) || (sheet.limit < 2 && any(place != saturate(place)));
        return isOutside ? float4(0) : color;
    }
    """
}

/// 解开的一张图:预乘好透明度的 BGRA。
struct Picture: @unchecked Sendable {
    let image: CGImage
    private let bytes: Data

    init?(_ data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let (width, height) = (image.width, image.height)
        var bytes = Data(count: width * height * 4)
        let drawn: CGImage? = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
            context.setBlendMode(.copy)
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return image
        }
        guard let drawn else { return nil }
        (self.image, self.bytes) = (drawn, bytes)
    }

    /// 带一套缩小的,远看时不闪。
    func texture(on device: MTLDevice, queue: MTLCommandQueue) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: RoomScene.format, width: image.width, height: image.height, mipmapped: true)
        guard let texture = device.makeTexture(descriptor: descriptor), let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeBlitCommandEncoder() else { return nil }
        bytes.withUnsafeBytes { texture.replace(region: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: image.width * 4) }
        encoder.generateMipmaps(for: texture)
        encoder.endEncoding()
        buffer.commit()
        return texture
    }
}

/// 从眼睛那里看,每个方向是什么颜色。每一面缩成一小张,几层叠好。
struct RoomMap: Sendable {
    /// 界面上 4 点一格。窗框只有 14 点宽,格子粗了会和旁边的天混成浅色,压在上面的字就读不清了。
    private static let side = 480
    /// 每个点四个数:红绿蓝,第四个不用。
    private var faces: [[UInt8]] = []

    init(lake: Picture, in place: CGRect, plan: RoomScene.Plan, pictures: [Picture]) {
        let side = Self.side, half = CGFloat(side) / 2
        for face in RoomScene.Face.allCases {
            var bytes = [UInt8](repeating: 0, count: side * side * 4)
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: &bytes, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { continue }
            context.interpolationQuality = .high
            /// `left`、`top`、`right`、`bottom`:1 米外往右、往下各多少米。
            func draw(_ picture: Picture, _ left: CGFloat, _ top: CGFloat, _ right: CGFloat, _ bottom: CGFloat) {
                context.draw(picture.image, in: CGRect(x: (left + 1) * half, y: (1 - bottom) * half, width: (right - left) * half, height: (bottom - top) * half))
            }
            if face == .front { draw(lake, place.minX, place.minY, place.maxX, place.maxY) }
            for layer in RoomScene.Layer.allCases {
                for (shot, picture) in zip(plan.pictures, pictures) where shot.layer == layer && shot.face == face {
                    let edges = shot.crop.map { (CGFloat($0) * 2 - 1) * CGFloat(plan.margin) }
                    draw(picture, edges[0], edges[1], edges[2], edges[3])
                }
            }
            faces.append(bytes)
        }
    }

    func color(_ way: SIMD3<Double>) -> SIMD3<Float> {
        let way = SIMD3<Float>(way), side = Self.side
        guard faces.count == RoomScene.Face.allCases.count, let index = RoomScene.Face.allCases.indices.max(by: { dot(way, RoomScene.Face.allCases[$0].ahead) < dot(way, RoomScene.Face.allCases[$1].ahead) }) else { return .one }
        let face = RoomScene.Face.allCases[index], depth = max(dot(way, face.ahead), 1e-6)
        func pixel(_ value: Float) -> Int { min(side - 1, max(0, Int((value + 1) / 2 * Float(side)))) }
        let place = (pixel(-dot(way, face.top) / depth) * side + pixel(dot(way, face.right) / depth)) * 4, bytes = faces[index]
        return SIMD3(Float(bytes[place]), Float(bytes[place + 1]), Float(bytes[place + 2])) / 255
    }
}
