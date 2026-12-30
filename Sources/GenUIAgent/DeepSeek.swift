import Foundation

/// DeepSeek 的对话接口。写法依据 api-docs.deepseek.com(2026-12-25 查看):
/// Chat Completion、JSON Output、Thinking Mode、Vision、Error Codes、Rate Limit。
public struct DeepSeek: ModelProvider {
    static let endpoint = URL(string: "https://api.deepseek.com/chat/completions")!

    /// 等第一个字、等整个回答,最多多久。
    public struct Patience: Sendable {
        public var firstText: Duration
        public var total: Duration
        public init(firstText: Duration = .seconds(20), total: Duration = .seconds(150)) {
            self.firstText = firstText
            self.total = total
        }
    }

    private let key: @Sendable () throws -> String
    private let session: URLSession
    private let endpoint: URL
    private let patience: Patience

    public init(key: @escaping @Sendable () throws -> String, patience: Patience = Patience()) {
        self.init(key: key, patience: patience, configuration: .ephemeral, endpoint: Self.endpoint)
    }

    init(key: @escaping @Sendable () throws -> String, patience: Patience, configuration: URLSessionConfiguration, endpoint: URL) {
        self.key = key
        self.patience = patience
        self.endpoint = endpoint
        // 系统默认会带上应用名、系统版本和这台电脑的语言设置;都换成中性的。
        configuration.httpAdditionalHeaders = ["User-Agent": "client/1.0", "Accept-Language": "en"]
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)
    }

    // MARK: 发送

    public func stream(_ request: ModelRequest) -> AsyncThrowingStream<ModelEvent, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await send(request) { continuation.yield($0) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: Self.reason(for: error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func send(_ request: ModelRequest, _ yield: @escaping @Sendable (ModelEvent) -> Void) async throws {
        // 先拿到密钥再开始计时:第一次读取时系统可能要用户点允许。
        var http = URLRequest(url: endpoint, timeoutInterval: 600)
        http.httpMethod = "POST"
        http.setValue("Bearer \(try key())", forHTTPHeaderField: "Authorization")
        http.setValue("application/json", forHTTPHeaderField: "Content-Type")
        http.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        http.httpBody = try Self.body(request)

        let ready = http
        let started = FirstText()
        try await withThrowingTaskGroup(of: Bool.self) { group in
            group.addTask { try await receive(ready, started, yield); return true }
            // 服务器排队时会一直发空注释,连接不会超时,所以自己看表。
            group.addTask { [patience] in
                try await Task.sleep(for: patience.firstText)
                if await started.hasArrived { return false }
                throw ModelError.timeout
            }
            group.addTask { [patience] in
                try await Task.sleep(for: patience.total)
                throw ModelError.timeout
            }
            defer { group.cancelAll() }
            while let isDone = try await group.next() { if isDone { return } }
        }
    }

    private actor FirstText {
        private(set) var hasArrived = false
        func arrive() { hasArrived = true }
    }

    private func receive(_ http: URLRequest, _ started: FirstText, _ yield: @Sendable (ModelEvent) -> Void) async throws {
        let (bytes, response) = try await session.bytes(for: http)
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw ModelError.interrupted }
        guard status == 200 else {
            var detail: [UInt8] = []
            // 只为了认出"内容有风险";不保存、不显示。
            if status == 400 { for try await byte in bytes { detail.append(byte); if detail.count > 2000 { break } } }
            throw Self.reason(status: status, detail: String(decoding: detail, as: UTF8.self))
        }
        // 自己按换行符分行:系统的 `lines` 会把文字里的特殊换行也当成一行的结尾。
        var line: [UInt8] = []
        for try await byte in bytes {
            guard byte == UInt8(ascii: "\n") else { line.append(byte); continue }
            defer { line.removeAll(keepingCapacity: true) }
            // `: keep-alive` 这样的注释和空行不用管。
            guard line.starts(with: Array("data:".utf8)) else { continue }
            guard let chunk = try? JSONDecoder().decode(Chunk.self, from: Data(line.dropFirst(5))), let choice = chunk.choices.first else {
                throw ModelError.interrupted
            }
            if let text = choice.delta.content, !text.isEmpty {
                await started.arrive()
                yield(.text(text))
            }
            switch choice.finish_reason {
            case nil: continue
            case "stop", "length": yield(.finished(wasCut: choice.finish_reason == "length")); return
            case "content_filter": throw ModelError.refused
            case "insufficient_system_resource": throw ModelError.busy
            default: throw ModelError.interrupted
            }
        }
        throw ModelError.interrupted
    }

    private struct Chunk: Decodable {
        struct Choice: Decodable {
            struct Delta: Decodable { var content: String? }
            var delta: Delta
            var finish_reason: String?
        }
        var choices: [Choice]
    }

    static func body(_ request: ModelRequest) throws -> Data {
        let messages: [[String: Any]] = request.messages.map { message in
            if message.photos.isEmpty { return ["role": message.role.rawValue, "content": message.text] }
            let photos = message.photos.map { photo in
                let type = photo.starts(with: [0x89, 0x50, 0x4E, 0x47]) ? "png" : "jpeg"
                return ["type": "image_url", "image_url": ["url": "data:image/\(type);base64,\(photo.base64EncodedString())"]] as [String: Any]
            }
            return ["role": message.role.rawValue, "content": [["type": "text", "text": message.text]] + photos]
        }
        return try JSONSerialization.data(withJSONObject: [
            "model": request.model,
            "messages": messages,
            "thinking": ["type": "disabled"],
            "response_format": ["type": "json_object"],
            "temperature": 0.3,
            "max_tokens": request.maxTokens,
            "stream": true,
        ] as [String: Any], options: [.sortedKeys, .withoutEscapingSlashes])
    }

    // MARK: 出错的原因

    static func reason(status: Int, detail: String = "") -> ModelError {
        switch status {
        case 400 where detail.contains("Content Exists Risk"): .refused
        case 401, 403: .wrongKey
        case 402: .noCredit
        case 408, 504: .timeout
        case 429: .tooManyRequests
        case 500...: .busy
        default: .badRequest(status)
        }
    }

    private static func reason(for error: any Error) -> any Error {
        switch error {
        case let error as ModelError: error
        case is CancellationError: error
        case let error as URLError:
            switch error.code {
            case .cancelled: CancellationError()
            case .timedOut: ModelError.timeout
            case .notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff: ModelError.offline
            default: ModelError.interrupted
            }
        default: ModelError.interrupted
        }
    }
}
