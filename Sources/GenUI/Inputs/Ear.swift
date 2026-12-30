import Foundation

/// 听的一方:麦克风加识别。测试时换成假的。
protocol Ear: Sendable {
    /// 开始听。流结束表示听完了;不要了就取消。
    func listen(in language: SpokenLanguage) -> AsyncThrowingStream<EarEvent, any Error>
    /// 不再听新的,把已经说的认完。
    func finish()
}

enum EarEvent: Sendable, Equatable {
    /// 第一次用这种语言,正在下载苹果的语音模型。0 到 1。
    case downloading(Double)
    case listening
    /// 声音有多大。0 到 1。
    case level(Double)
    /// 听到的话。没有定下来的,后面会被新的一次代替。
    case heard(String, isFinal: Bool)
}

enum EarError: Error, Equatable {
    /// 用户没有允许使用麦克风。
    case notAllowed
    case noMicrophone
    /// 这台 Mac 不能在本机识别这种语言。
    case unavailable
    case noDownload
}
