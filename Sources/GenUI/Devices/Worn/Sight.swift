import SwiftUI
import simd

/// 朝哪里:往右、往上是正的,单位是弧度。平视窗外是 0。
struct Heading: Equatable {
    var yaw = 0.0
    var pitch = 0.0

    static func degrees(_ yaw: Double, _ pitch: Double) -> Heading { Heading(yaw: yaw * .pi / 180, pitch: pitch * .pi / 180) }

    /// 往右多少才转到 `other`,走近的那一边:-π 到 π。
    func turn(to other: Heading) -> Double { remainder(other.yaw - yaw, 2 * .pi) }

    var ahead: SIMD3<Double> { SIMD3(sin(yaw) * cos(pitch), cos(yaw) * cos(pitch), sin(pitch)) }
    var right: SIMD3<Double> { SIMD3(cos(yaw), -sin(yaw), 0) }
    var up: SIMD3<Double> { cross(right, ahead) }

    /// 眼睛在哪里,以平视时为准,单位是米。脖子在眼睛的后下方,头一转,眼睛跟着挪一点:近的东西动得多,远的动得少。
    var eye: SIMD3<Double> { ahead * Self.reach + up * Self.rise - SIMD3(0, Self.reach, Self.rise) }
    private static let reach = 0.055, rise = 0.07
}

/// 一眼看到的:头朝哪里,窗口多大。把房间里的位置换成窗口里的位置。房间里往右是 x,往前(窗外)是 y,往上是 z,单位是米。
struct Sight: Equatable {
    var heading = Heading()
    var size = CGSize.zero

    /// 正前方 1 米外、1 米宽的东西在窗口里有多宽。窗口小,看到的就少,东西的大小不变;窗口很大时才一起放大,不然边上拉得太长。
    var focal: Double { max(Self.focal, Double(size.width) * 0.62) }
    static let focal = 1000.0
    /// 正前方在窗口里的哪一点。比正中高一些:这样平视时竖线都是竖的,也看得见桌子。
    var center: CGPoint { CGPoint(x: size.width / 2, y: size.height / 2 - focal * 0.088) }

    /// 房间里的一点:往右、往上、往前各多远。
    private func seen(_ point: SIMD3<Double>) -> SIMD3<Double> {
        let way = point - heading.eye
        return SIMD3(dot(way, heading.right), dot(way, heading.up), dot(way, heading.ahead))
    }

    /// 房间里的一点落在窗口的哪里。在身后时没有。
    func place(of point: SIMD3<Double>) -> CGPoint? {
        let seen = seen(point)
        return seen.z > 0.05 ? CGPoint(x: center.x + focal * seen.x / seen.z, y: center.y - focal * seen.y / seen.z) : nil
    }

    /// 给显卡用的同一个换算。不比较前后:一层一层从远到近画。
    var projection: simd_float4x4 {
        let (width, height, eye) = (Double(max(1, size.width)), Double(max(1, size.height)), heading.eye)
        let (middleX, middleY) = (Double(center.x), Double(center.y))
        func row(_ axis: SIMD3<Double>) -> SIMD4<Double> { SIMD4(axis, -dot(axis, eye)) }
        let (x, y, z) = (row(heading.right), row(heading.up), row(heading.ahead))
        let rows = [x * (2 * focal / width) + z * (2 * middleX / width - 1), y * (2 * focal / height) + z * (1 - 2 * middleY / height), z - SIMD4(0, 0, 0, 0.02), z]
        return simd_float4x4(rows: rows.map { SIMD4<Float>($0) })
    }
}

/// 界面上的一处在房间里的位置:面对着它,离眼睛 1.15 米。平视着它时,它的 1 点正好是窗口里的 1 点。
struct Pin: Equatable {
    var heading = Heading()
    /// 正对着眼睛的那一点,从这一处的左上角量起。
    var middle = CGPoint.zero

    static let distance = 1.15

    /// 界面上的一点在房间里的哪里。
    func point(_ place: CGPoint) -> SIMD3<Double> {
        let scale = Self.distance / Sight.focal
        let (across, down) = (Double(place.x - middle.x) * scale, Double(place.y - middle.y) * scale)
        return heading.eye + heading.ahead * Self.distance + heading.right * across - heading.up * down
    }

    /// 把界面画到窗口里要做的变换。有一角到了眼睛后面时没有。
    func transform(in sight: Sight, size: CGSize) -> ProjectionTransform? {
        let (look, focal, scale) = (sight.heading, sight.focal, Self.distance / Sight.focal)
        let (middleX, middleY) = (Double(sight.center.x), Double(sight.center.y))
        /// 界面往右一点、往下一点,和它的左上角,在眼睛看来各是多少。
        func seen(_ way: SIMD3<Double>) -> SIMD3<Double> {
            let depth = dot(way, look.ahead)
            return SIMD3(focal * dot(way, look.right) + middleX * depth, -focal * dot(way, look.up) + middleY * depth, depth)
        }
        let (across, down, corner) = (seen(heading.right * scale), seen(heading.up * -scale), seen(point(.zero) - look.eye))
        let (width, height) = (Double(size.width), Double(size.height))
        for (x, y) in [(0, 0), (width, 0), (0, height), (width, height)] where corner.z + across.z * x + down.z * y < 0.08 { return nil }
        // 除以左上角的远近:平视时正好是整个挪过去,一点不缩放,字最清楚。
        var transform = ProjectionTransform()
        (transform.m11, transform.m12, transform.m13) = (across.x / corner.z, across.y / corner.z, across.z / corner.z)
        (transform.m21, transform.m22, transform.m23) = (down.x / corner.z, down.y / corner.z, down.z / corner.z)
        (transform.m31, transform.m32, transform.m33) = (corner.x / corner.z, corner.y / corner.z, 1)
        return transform
    }
}
