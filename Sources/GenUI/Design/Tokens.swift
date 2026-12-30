// 颜色、尺寸、圆角、字和时间。要改样子就改这里。
import SwiftUI

enum Tokens {
    // 颜色:雾蓝、墨黑、雾白
    static let mist100 = Color(.sRGB, red: 231 / 255, green: 238 / 255, blue: 243 / 255, opacity: 1)
    static let mist800 = Color(.sRGB, red: 70 / 255, green: 104 / 255, blue: 136 / 255, opacity: 1)
    static let wallBaseLight = Color(.sRGB, red: 159 / 255, green: 182 / 255, blue: 198 / 255, opacity: 1)
    static let ink = Color(.sRGB, red: 20 / 255, green: 24 / 255, blue: 29 / 255, opacity: 1)
    static let text1 = Color(.sRGB, red: 20 / 255, green: 24 / 255, blue: 29 / 255, opacity: 1)
    static let textOnInk = Color(.sRGB, red: 255 / 255, green: 255 / 255, blue: 255 / 255, opacity: 1)
    static let textOnInk2 = Color(.sRGB, red: 255 / 255, green: 255 / 255, blue: 255 / 255, opacity: 0.6)
    static let hairline = Color(.sRGB, red: 20 / 255, green: 24 / 255, blue: 29 / 255, opacity: 0.08)
    /// 雾蓝:只给 GenUI 自己。
    static let agent = Color(.sRGB, red: 149 / 255, green: 174 / 255, blue: 197 / 255, opacity: 1)
    static let agentSoft = Color(.sRGB, red: 149 / 255, green: 174 / 255, blue: 197 / 255, opacity: 0.22)
    static let ok = Color(.sRGB, red: 52 / 255, green: 199 / 255, blue: 89 / 255, opacity: 1)
    static let danger = Color(.sRGB, red: 255 / 255, green: 59 / 255, blue: 48 / 255, opacity: 1)
    /// 猜的,和要当心的事:只改字的颜色。
    static let warning = Color(.sRGB, red: 154 / 255, green: 52 / 255, blue: 18 / 255, opacity: 1)
    static let warningOnInk = Color(.sRGB, red: 246 / 255, green: 200 / 255, blue: 120 / 255, opacity: 1)

    // 尺寸和圆角(点)
    static let rCard: CGFloat = 40
    static let rInset: CGFloat = 20
    static let margin: CGFloat = 22
    static let s2: CGFloat = 8
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 20
    static let s6: CGFloat = 28
    static let s7: CGFloat = 40

    // 时长(秒)
    static let durMicro: Double = 0.18
    static let durUi: Double = 0.42
    static let durScene: Double = 0.7

    // 缓动曲线
    static let easeGlide = UnitCurve.bezier(startControlPoint: .init(x: 0.2, y: 0.8), endControlPoint: .init(x: 0.2, y: 1))
    static let easeInOut = UnitCurve.bezier(startControlPoint: .init(x: 0.65, y: 0), endControlPoint: .init(x: 0.35, y: 1))

    // 字号
    static let tDisplay = TypeToken(size: 40, weight: .regular, lineHeight: 1.12, face: .display)
    static let tNumber = TypeToken(size: 58, weight: .regular, lineHeight: 1, face: .displayNum)
    static let tTitle = TypeToken(size: 18, weight: .medium, lineHeight: 1.3, face: .cn)
    static let tBody = TypeToken(size: 15, weight: .regular, lineHeight: 1.45, face: .cn)
    static let tLabel = TypeToken(size: 14, weight: .medium, lineHeight: 1.3, face: .cn)
    static let tCaption = TypeToken(size: 12, weight: .medium, lineHeight: 1.3, face: .cn)
}
