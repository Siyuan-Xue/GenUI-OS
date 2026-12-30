import SwiftUI

/// 界面跟着状态变,都从这里改:一件事里要改的几样放在一起,带着同一个动画。
///
/// 为什么不直接用 `withAnimation`:在按钮以外(答案到了、照片读完了),同一刻先后有两批改动时,
/// SwiftUI 会在后一批的第一样东西*正要*写进去的时候,先把前一批画完。这时读到的是旧值,
/// 写进去以后又不再通知,界面就一直停在旧的样子。所以每一批都先改一个没有人在意的数,
/// 让它去挨这一下;一批里面不再分开,`change` 里再用 `change` 也算同一批。
@MainActor
func change(_ animation: Animation, _ body: () -> Void) {
    if Batch.shared.isOpen { return body() }
    Batch.shared.isOpen = true
    defer { Batch.shared.isOpen = false }
    withAnimation(animation) {
        Batch.shared.count &+= 1
        body()
    }
}

@MainActor @Observable
final class Batch {
    static let shared = Batch()
    /// 窗口最外层读它(见 RootView),它才起作用。
    fileprivate(set) var count = 0
    @ObservationIgnored fileprivate var isOpen = false
}
