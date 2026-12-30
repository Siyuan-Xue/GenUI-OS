import Foundation

/// 还没写完的图纸。模型一边写,应用一边从上往下画:写完整、通过检查的部分才画。
///
/// 已经写完的部分违反了格式,马上报错,不用等它写完;只是指向后面还没写到的内容,就先等着。
/// 全部写完之后,`finish()` 再把整份图纸从头检查一遍,那一次才算数。
public struct BlueprintDraft: Sendable {
    /// 目前可以画的部分。标题和理解条目写完之前没有。
    public private(set) var blueprint: Blueprint?
    /// 模型到现在写了什么。
    public var answer: String { String(decoding: bytes, as: UTF8.self) }
    public var isBlank: Bool { bytes.allSatisfy { $0 == 0x20 || (0x09...0x0D).contains($0) } }
    /// 已经有内容可看,不只是标题。
    public var hasContent: Bool { blueprint.map { draft in Region.allCases.contains { !draft.top(in: $0).isEmpty } } ?? false }

    private let hasPhoto: Bool
    private var bytes: [UInt8] = []
    private var lastEnd = 0

    public init(hasPhoto: Bool = false) { self.hasPhoto = hasPhoto }

    /// 接上新写的一段。能画的内容变多了,返回 true。
    public mutating func append(_ text: String) throws -> Bool {
        bytes.append(contentsOf: text.utf8)
        guard bytes.count <= Blueprint.Limit.bytes else { throw BlueprintError.tooLarge }
        let pieces = Pieces(bytes)
        guard pieces.end > lastEnd else { return false }
        lastEnd = pieces.end
        let kind = Response.kind(pieces.fields.last { $0.name == "kind" }.flatMap { try? JSONDecoder().decode(String.self, from: Data(bytes[$0.range])) }, Set(pieces.fields.map(\.name)))
        // 点几下很短,写完了一起看。
        guard kind != .touch else { return false }
        isNew = kind == .new
        guard let next = try assemble(pieces), next != blueprint else { return false }
        blueprint = next
        return true
    }

    /// 说的是另一件事,要画的是一个新界面。写在回答的最前面,画之前就知道。
    public private(set) var isNew = false

    /// 整份回答,从头检查一遍。可能是一个界面,也可能是在眼前的界面上点几下。
    public func finish() throws -> Response { try Response.decode(Data(bytes), hasPhoto: hasPhoto) }

    // MARK: 拼出能画的部分

    private func assemble(_ pieces: Pieces) throws -> Blueprint? {
        guard case .object(let known) = Schema.blueprint else { return nil }
        var fields: [String: Data] = [:]
        for (name, range) in pieces.fields {
            guard let field = known.first(where: { $0.name == name }) else { throw BlueprintError.unknownField(path: "图纸", field: name) }
            // components 边写边取,不用等整个数组写完。记忆用的几样画面上没有,写坏了也不要紧。
            guard name != "components", !field.isForgiving else { continue }
            let data = Data(bytes[range])
            guard let json = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) else { throw BlueprintError.notJSON }
            try field.schema.check(json, at: "图纸 › \(name)", hasPhoto: hasPhoto)
            fields[name] = data
        }
        func value<T: Decodable>(_ name: String, _ type: T.Type) throws -> T? {
            try fields[name].map { data in
                do { return try JSONDecoder().decode(type, from: data) } catch let error as DecodingError { throw BlueprintError(error) }
            }
        }
        let written = try pieces.components.map { try component(Data(bytes[$0])) }

        guard let version = try value("version", Int.self), let id = try value("id", String.self), let name = try value("name", String.self),
              let locale = try value("locale", String.self), let title = try value("title", String.self),
              let understanding = try value("understanding", [Understanding].self) else { return nil }
        guard version == Blueprint.supportedVersion else { throw BlueprintError.unsupportedVersion(version) }

        var draft = Blueprint(version: version, id: id, name: name, locale: locale, title: title, understanding: understanding.filter { !$0.value.isEmpty }, components: [])
        draft.values = try value("values", [Worked].self) ?? []
        for index in draft.understanding.indices { draft.understanding[index].filter = nil }
        // 指向的内容可能写在后面(比如筛选在列表上面),所以放得进去的先放,直到再也放不进去;先后顺序不变。
        var waiting = Array(written.enumerated()), ready: [(offset: Int, element: Component)] = []
        while true {
            let before = waiting.count
            waiting = try waiting.filter { item in
                guard try draft.accept(item.element) else { return true }
                draft.components.append(item.element)
                ready.append(item)
                return false
            }
            if waiting.isEmpty || waiting.count == before { break }
        }
        draft.components = ready.sorted { $0.offset < $1.offset }.map(\.element)
        // 正在写的那一个:列表写好了前几项,就先画前几项。还缺东西就等一等。
        if let open = pieces.open, let unfinished = try? component(Data(open)), unfinished.growsItemByItem,
           (try? draft.accept(unfinished)) == true { draft.components.append(unfinished) }
        for (index, item) in understanding.enumerated() {
            if let filter = item.filter, draft.accepts(filter) { draft.understanding[index].filter = filter }
        }
        return draft.hasReadyTitle ? draft : nil
    }

    private func component(_ data: Data) throws -> Component {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { throw BlueprintError.notJSON }
        try Schema.component.check(json, at: "组件", hasPhoto: hasPhoto)
        do { return try JSONDecoder().decode(Component.self, from: data) } catch let error as DecodingError { throw BlueprintError(error) }
    }

    // MARK: 找出写完整的部分

    /// 最外层写完的字段、`components` 里写完的组件,和正在写的那个组件里已经写完的几项。
    struct Pieces {
        private(set) var fields: [(name: String, range: Range<Int>)] = []
        private(set) var components: [Range<Int>] = []
        /// 正在写的组件,截到最后一个写完的项,补上括号。
        private(set) var open: [UInt8]?
        private(set) var end = 0

        init(_ bytes: [UInt8]) {
            var closers: [UInt8] = []
            var inString = false, escaped = false
            var stringStart = 0, name = "", valueStart: Int?, expectsName = true
            var componentStart: Int?
            var tail: (end: Int, closers: [UInt8])?
            /// 正文:组件的 props 里的 `text`,从哪里开始写的。
            var propName = "", proseStart: Int?

            for (index, byte) in bytes.enumerated() {
                if inString {
                    if escaped { escaped = false }
                    else if byte == UInt8(ascii: "\\") { escaped = true }
                    else if byte == UInt8(ascii: "\"") {
                        inString = false
                        if closers.count == 4, componentStart != nil {
                            if proseStart != nil { (proseStart, propName) = (nil, "") } else if propName.isEmpty { propName = String(decoding: bytes[(stringStart + 1)..<index], as: UTF8.self) }
                        }
                        if closers.count == 1, expectsName {
                            name = String(decoding: bytes[(stringStart + 1)..<index], as: UTF8.self)
                            expectsName = false
                        }
                    }
                    continue
                }
                switch byte {
                case UInt8(ascii: "\""):
                    inString = true
                    stringStart = index
                    if closers.count == 4, componentStart != nil, propName == "text" { proseStart = index }
                case UInt8(ascii: ",") where closers.count == 4: propName = ""
                case UInt8(ascii: ":") where closers.count == 1 && valueStart == nil:
                    valueStart = index + 1
                case UInt8(ascii: "{"), UInt8(ascii: "["):
                    if closers.count == 2, name == "components", byte == UInt8(ascii: "{") { componentStart = index; tail = nil }
                    closers.append(byte == UInt8(ascii: "{") ? UInt8(ascii: "}") : UInt8(ascii: "]"))
                case UInt8(ascii: "}"), UInt8(ascii: "]"):
                    // 括号对不上就停下;整份检查时会说"不是有效的 JSON"。
                    guard closers.last == byte else { return }
                    if closers.count == 1, let start = valueStart { finishField(start..<index) }
                    closers.removeLast()
                    if closers.count == 2, name == "components", let start = componentStart {
                        components.append(start..<(index + 1))
                        componentStart = nil
                        tail = nil
                        end = index + 1
                    } else if componentStart != nil, byte == UInt8(ascii: "}"), closers.last == UInt8(ascii: "]") {
                        tail = (index + 1, closers)
                    }
                    if closers.isEmpty { return }
                case UInt8(ascii: ",") where closers.count == 1:
                    if let start = valueStart { finishField(start..<index) }
                default: break
                }
            }
            if let start = componentStart, let tail {
                open = Array(bytes[start..<tail.end]) + tail.closers.dropFirst(2).reversed()
                end = max(end, tail.end)
            }

            // 正文写到一半:截到最后一个整字,补上引号。一次至少多出几个字,不为每个字母重排一遍。
            if let start = componentStart, let proseStart, inString {
                var end = bytes.count - (bytes.count - proseStart) % 24
                while end > proseStart + 1, bytes[end - 1] == UInt8(ascii: "\\") || bytes[end - 1] >= 0x80 && (end == bytes.count || bytes[end] & 0xC0 == 0x80) { end -= 1 }
                // `\u4e2d` 断在中间时退到它前面。
                if let slash = bytes[proseStart..<end].suffix(6).lastIndex(of: UInt8(ascii: "\\")), end - slash < 6, slash + 1 < end, bytes[slash + 1] == UInt8(ascii: "u") { end = slash }
                if end > proseStart + 1 {
                    open = Array(bytes[start..<end]) + [UInt8(ascii: "\"")] + closers.dropFirst(2).reversed()
                    self.end = max(self.end, end)
                }
            }

            func finishField(_ range: Range<Int>) {
                fields.append((name, range))
                end = range.upperBound
                valueStart = nil
                expectsName = true
            }
        }
    }
}

private extension Component {
    /// 一项一项往下排、前几项单独看也成立的组件,和写到哪里都能先看的正文。
    var growsItemByItem: Bool {
        switch kind { case .list, .steps, .people, .facts, .schedule, .messages, .text, .document: true; default: false }
    }
}
