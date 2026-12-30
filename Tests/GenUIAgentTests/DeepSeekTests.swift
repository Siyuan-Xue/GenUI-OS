import Foundation
import Synchronization
import Testing
@testable import GenUIAgent

/// 假的服务器:按事先写好的内容回答,不碰网络。
private final class FakeServer: URLProtocol, @unchecked Sendable {
    struct Reply: Sendable {
        var status = 200
        var body = ""
        var error: URLError.Code?
        /// 发完内容之后不结束,一直挂着。
        var hangs = false
    }
    static let replies = Mutex<[String: Reply]>([:])
    static let requests = Mutex<[String: (URLRequest, Data)]>([:])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let id = request.url!.lastPathComponent
        var body = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { body.append(contentsOf: buffer[..<count]) }
        }
        Self.requests.withLock { [request] in $0[id] = (request, body) }
        let reply = Self.replies.withLock { $0[id] } ?? Reply(status: 500)
        if let error = reply.error { client?.urlProtocol(self, didFailWithError: URLError(error)); return }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil, headerFields: ["Content-Type": "text/event-stream"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        if !reply.hangs { client?.urlProtocolDidFinishLoading(self) }
    }
}

private let secret = "test-key-not-real"

private func ask(_ reply: FakeServer.Reply, patience: DeepSeek.Patience = .init(), request: ModelRequest? = nil,
                 key: @escaping @Sendable () throws -> String = { secret }) async -> (events: [ModelEvent], error: ModelError?, sent: (URLRequest, Data)?) {
    let id = UUID().uuidString
    FakeServer.replies.withLock { $0[id] = reply }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [FakeServer.self]
    let provider = DeepSeek(key: key, patience: patience, configuration: configuration, endpoint: URL(string: "https://fake.test/\(id)")!)
    var events: [ModelEvent] = []
    do {
        for try await event in provider.stream(request ?? ModelRequest(model: "deepseek-flash", messages: [ModelMessage(.user, "json")], maxTokens: 100)) { events.append(event) }
        return (events, nil, FakeServer.requests.withLock { $0[id] })
    } catch { return (events, error as? ModelError, FakeServer.requests.withLock { $0[id] }) }
}

private func chunk(_ text: String, finish: String? = nil) -> String {
    let text = String(decoding: try! JSONEncoder().encode(text), as: UTF8.self)
    return #"data: {"id":"x","object":"chat.completion.chunk","created":1,"model":"deepseek-flash","choices":[{"index":0,"delta":{"content":\#(text)},"logprobs":null,"finish_reason":\#(finish.map { "\"\($0)\"" } ?? "null")}],"usage":null}"# + "\n\n"
}

@Suite("DeepSeek 接口")
struct DeepSeekTests {
    @Test("读流式回答:跳过保持连接的注释")
    func stream() async {
        let body = ": keep-alive\n\n" + chunk("") + chunk("{\"a\":") + ": keep-alive\n\n" + chunk("\"一\u{2028}二\"}") + chunk("", finish: "stop") + "data: [DONE]\n\n"
        let result = await ask(.init(body: body))
        #expect(result.error == nil)
        #expect(result.events == [.text("{\"a\":"), .text("\"一\u{2028}二\"}"), .finished(wasCut: false)])
    }

    @Test("请求的内容:关掉思考、JSON 模式、流式,密钥只在请求头里,没有能认出人的信息")
    func request() async throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2]), jpeg = Data([0xFF, 0xD8, 1])
        let sent = try #require(await ask(.init(body: chunk("", finish: "stop")), request: ModelRequest(
            model: "deepseek-flash", messages: [ModelMessage(.system, "s"), ModelMessage(.user, "看", photos: [png]), ModelMessage(.user, "看", photos: [jpeg])], maxTokens: 9)).sent)
        let json = try #require(JSONSerialization.jsonObject(with: sent.1) as? [String: Any])
        #expect(Set(json.keys) == ["model", "messages", "thinking", "response_format", "temperature", "max_tokens", "stream"])
        #expect(json["model"] as? String == "deepseek-flash")
        #expect(json["thinking"] as? [String: String] == ["type": "disabled"])
        #expect(json["response_format"] as? [String: String] == ["type": "json_object"])
        let text = String(decoding: sent.1, as: UTF8.self)
        #expect(text.contains("data:image/png;base64,iVBORwEC"))
        #expect(text.contains("data:image/jpeg;base64,/9gB"))
        #expect(!text.contains(secret))
        #expect(sent.0.value(forHTTPHeaderField: "Authorization") == "Bearer \(secret)")
        let headers = (sent.0.allHTTPHeaderFields ?? [:]).filter { $0.key != "Authorization" }
        #expect(headers["User-Agent"] == "client/1.0")
        #expect(headers["Accept-Language"] == "en")
        #expect(!headers.description.localizedCaseInsensitiveContains("genui"))
    }

    @Test("服务器的错误码", arguments: [
        (400, ModelError.badRequest(400)), (401, .wrongKey), (402, .noCredit), (413, .badRequest(413)), (422, .badRequest(422)),
        (429, .tooManyRequests), (500, .busy), (503, .busy), (504, .timeout),
    ])
    func status(code: Int, expected: ModelError) async { #expect(await ask(.init(status: code, body: "{}")).error == expected) }

    @Test("内容被拒绝")
    func refused() async {
        #expect(await ask(.init(status: 400, body: #"{"error":{"message":"Content Exists Risk"}}"#)).error == .refused)
        #expect(await ask(.init(body: chunk("a") + chunk("", finish: "content_filter"))).error == .refused)
    }

    @Test("没有网、连接中断", arguments: [
        (URLError.Code.notConnectedToInternet, ModelError.offline), (.cannotFindHost, .offline), (.timedOut, .timeout), (.networkConnectionLost, .interrupted),
    ])
    func network(code: URLError.Code, expected: ModelError) async { #expect(await ask(.init(error: code)).error == expected) }

    @Test("说到一半没了、内容看不懂、写到上限、服务器忙不过来")
    func endings() async {
        #expect(await ask(.init(body: chunk("a"))).error == .interrupted)
        #expect(await ask(.init(body: "data: {oops}\n\n")).error == .interrupted)
        #expect(await ask(.init(body: chunk("a", finish: "length"))).events.last == .finished(wasCut: true))
        #expect(await ask(.init(body: chunk("a", finish: "insufficient_system_resource"))).error == .busy)
    }

    @Test("等不到第一个字、写得太久,都算超时;只有注释也算没有字")
    func timeouts() async {
        let short = DeepSeek.Patience(firstText: .milliseconds(80), total: .milliseconds(300))
        #expect(await ask(.init(body: ": keep-alive\n\n", hangs: true), patience: short).error == .timeout)
        let slow = await ask(.init(body: chunk("a"), hangs: true), patience: short)
        #expect(slow.error == .timeout)
        #expect(slow.events == [.text("a")])
    }

    @Test("没有密钥:不发请求")
    func noKey() async {
        let result = await ask(.init(), key: { throw ModelError.noKey })
        #expect(result.error == .noKey)
        #expect(result.sent == nil)
    }

    @Test("错误信息里不会带出密钥")
    func errorsHideKey() async {
        let result = await ask(.init(status: 401, body: #"{"error":{"message":"Your api key: \#(secret) is invalid"}}"#))
        #expect(!String(reflecting: result.error).contains(secret))
    }

    @Test("粘贴的密钥去掉首尾空白,中间有空白就不收")
    func cleaning() {
        #expect(cleanedKey("  sk-12345678\n") == "sk-12345678")
        #expect(cleanedKey("sk-1234 5678") == nil)
        #expect(cleanedKey("密钥密钥密钥密钥") == nil)
        #expect(cleanedKey("short") == nil)
    }
}

/// 用一条假的条目试钥匙串,用完就删。平时跳过,免得每次测试都碰用户的钥匙串。
@Suite("钥匙串", .enabled(if: ProcessInfo.processInfo.environment["GENUI_KEYCHAIN_TEST"] != nil))
struct KeychainTests {
    @Test("存、换、读、删")
    func roundTrip() throws {
        let service = "com.genui.mac.selftest"
        let keychain = Keychain(service: service)
        try keychain.remove()
        #expect(!keychain.hasKey)
        #expect(throws: ModelError.noKey) { try keychain.read() }
        try keychain.save("dummy-one")
        #expect(keychain.hasKey)
        try keychain.save("dummy-two")
        // 另开一个,确认读的是钥匙串,不是内存里留着的。
        #expect(try Keychain(service: service).read() == "dummy-two")
        try keychain.remove()
        #expect(!keychain.hasKey)
        #expect(throws: ModelError.noKey) { try keychain.read() }
    }
}
