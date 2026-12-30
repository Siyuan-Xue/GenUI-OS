import AVFoundation
import Speech
import Synchronization

/// 用苹果的本机识别(Speech 框架的 SpeechAnalyzer 和 SpeechTranscriber)。
/// 声音只在内存里过一遍,不存成文件,也不发到任何地方。语音模型由系统下载和保管。
final class MacEar: Ear {
    private let source: any AudioSource
    private let isFinishing = Mutex(false)

    init(source: any AudioSource = Microphone()) { self.source = source }

    func listen(in language: SpokenLanguage) -> AsyncThrowingStream<EarEvent, any Error> {
        isFinishing.withLock { $0 = false }
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await run(language) { continuation.yield($0) }
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func finish() {
        isFinishing.withLock { $0 = true }
        source.stop()
    }

    private func run(_ language: SpokenLanguage, _ yield: @escaping @Sendable (EarEvent) -> Void) async throws {
        try await source.prepare()
        guard SpeechTranscriber.isAvailable, let locale = await SpeechTranscriber.supportedLocale(equivalentTo: language.locale) else { throw EarError.unavailable }
        // 只要逐步更新的结果。"更快出结果"的选项会漏掉开头的字,不用。
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [])
        try await install(transcriber, yield)
        // 下载期间已经松手或者按了停止:不打开麦克风。
        guard !isFinishing.withLock(\.self) else { return }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { throw EarError.unavailable }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        try await analyzer.prepareToAnalyze(in: format)
        try Task.checkCancellation()

        try await withTaskCancellationHandler {
            let reading = Task {
                for try await result in transcriber.results { yield(.heard(String(result.text.characters), isFinal: result.isFinal)) }
            }
            do {
                let audio = try source.start(in: format) { yield(.level($0)) }
                yield(.listening)
                if let end = try await analyzer.analyzeSequence(audio) { try await analyzer.finalizeAndFinish(through: end) } else { await analyzer.cancelAndFinishNow() }
                try await reading.value
            } catch {
                source.stop()
                reading.cancel()
                await analyzer.cancelAndFinishNow()
                throw error
            }
        } onCancel: { source.stop() }
    }

    /// 模型已经在这台 Mac 上时不用等。没有才下载,而且只在用户按了麦克风以后。
    private func install(_ transcriber: SpeechTranscriber, _ yield: @escaping @Sendable (EarEvent) -> Void) async throws {
        do {
            guard let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) else { return }
            yield(.downloading(request.progress.fractionCompleted))
            let progress = request.progress
            let watch = Task {
                while !Task.isCancelled {
                    try await Task.sleep(for: .milliseconds(300))
                    yield(.downloading(progress.fractionCompleted))
                }
            }
            defer { watch.cancel() }
            try await request.downloadAndInstall()
        } catch is CancellationError { throw CancellationError() } catch { throw EarError.noDownload }
    }
}

/// 声音从哪里来。平时是麦克风,测试时是一个文件。
protocol AudioSource: Sendable {
    /// 能不能用:有没有麦克风,用户允不允许。
    func prepare() async throws
    func start(in format: AVAudioFormat, level: @escaping @Sendable (Double) -> Void) throws -> AsyncStream<AnalyzerInput>
    func stop()
}

final class Microphone: AudioSource {
    private struct Session: ~Copyable {
        var engine: AVAudioEngine?
        var input: AsyncStream<AnalyzerInput>.Continuation?
    }
    private let session = Mutex(Session())

    func prepare() async throws {
        guard AVCaptureDevice.default(for: .audio) != nil else { throw EarError.noMicrophone }
        // 第一次用时系统会问;只问这一次。
        guard await AVCaptureDevice.requestAccess(for: .audio) else { throw EarError.notAllowed }
    }

    func start(in format: AVAudioFormat, level: @escaping @Sendable (Double) -> Void) throws -> AsyncStream<AnalyzerInput> {
        let engine = AVAudioEngine()
        let natural = engine.inputNode.outputFormat(forBus: 0)
        guard natural.sampleRate > 0, natural.channelCount > 0, let converter = AudioConverter(from: natural, to: format) else { throw EarError.noMicrophone }
        let (audio, input) = AsyncStream<AnalyzerInput>.makeStream()
        engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: natural) { @Sendable buffer, _ in
            level(buffer.loudness)
            if let converted = converter.convert(buffer) { input.yield(AnalyzerInput(buffer: converted)) }
        }
        engine.prepare()
        do { try engine.start() } catch {
            engine.inputNode.removeTap(onBus: 0)
            input.finish()
            throw EarError.noMicrophone
        }
        session.withLock { [engine = Handed(engine)] in ($0.engine, $0.input) = (engine.value, input) }
        return audio
    }

    func stop() {
        session.withLock { session in
            session.engine?.inputNode.removeTap(onBus: 0)
            session.engine?.stop()
            session.input?.finish()
            (session.engine, session.input) = (nil, nil)
        }
    }

    private struct Handed<Value>: @unchecked Sendable { let value: Value; init(_ value: Value) { self.value = value } }
}

/// 把麦克风的声音换成识别要的格式。
final class AudioConverter: @unchecked Sendable {
    private let converter: AVAudioConverter
    private let format: AVAudioFormat

    init?(from natural: AVAudioFormat, to format: AVAudioFormat) {
        guard let converter = AVAudioConverter(from: natural, to: format) else { return nil }
        // 不在开头补静音,时间才对得上。
        converter.primeMethod = .none
        (self.converter, self.format) = (converter, format)
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let room = AVAudioFrameCount((Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate).rounded(.up)) + 16
        guard let result = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: room) else { return nil }
        nonisolated(unsafe) var rest: AVAudioPCMBuffer? = buffer
        var error: NSError?
        converter.convert(to: result, error: &error) { _, status in
            defer { rest = nil }
            status.pointee = rest == nil ? .noDataNow : .haveData
            return rest
        }
        return error == nil && result.frameLength > 0 ? result : nil
    }
}

extension AVAudioPCMBuffer {
    /// 平均有多响,0 到 1:-50 分贝以下算安静,-10 分贝算很响。
    var loudness: Double {
        guard let samples = floatChannelData?[0], frameLength > 0 else { return 0 }
        var sum: Float = 0
        for index in 0..<Int(frameLength) { let sample = samples[index * stride]; sum += sample * sample }
        let decibels = 10 * log10(Double(sum) / Double(frameLength) + 1e-12)
        return min(1, max(0, (decibels + 50) / 40))
    }
}
