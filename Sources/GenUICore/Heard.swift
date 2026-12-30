import Foundation

// 先猜,再听用户说。
//
// 每次都直接画猜到的界面。界面靠的每一条(`Understanding`)不是用户说过的,就是猜的。
// 哪些是用户说过的,由应用照着原话核对,不靠模型自觉:没有人说过的,一律标成猜的。

/// 到现在为止听到了什么。
public struct Heard: Equatable, Sendable {
    /// 用户说过的每一句。
    public var said: [String]
    /// 这次一起发出去的几句记忆,都是用户自己说过的。
    public var remembered: [String]
    /// 也是一起发出去的,可是写着"好像"。引用了它,界面上还是标成猜的。
    public var suspected: [String]
    public var hasPhoto: Bool

    public init(said: [String], remembered: [String] = [], suspected: [String] = [], hasPhoto: Bool = false) {
        (self.said, self.remembered, self.suspected, self.hasPhoto) = (said, remembered, suspected, hasPhoto)
    }

    /// 接着眼前的界面办下一件事:老板的消息里写着周五去纽约,订机票时就知道了,不用再说一遍,也不算猜。
    public func seeing(_ front: ScreenState?) -> Heard {
        var copy = self
        copy.remembered += front?.known ?? []
        return copy
    }

    /// 从哪里知道的。
    public enum Source: Equatable, Sendable { case said, remembered, suspected, photo }

    /// 照片里看到的,没有原话可抄,就写这个词。
    static let photo = "photo"

    /// 这几个字是谁说的。没有人说过就没有。大小写、空格和标点不管,英文要整个词对上。
    public func source(of words: String) -> Source? {
        let wanted = Self.pieces(words)
        guard !wanted.isEmpty else { return nil }
        if said.contains(where: { Self.pieces($0).contains(wanted) }) { return .said }
        if remembered.contains(where: { Self.pieces($0).contains(wanted) }) { return .remembered }
        if hasPhoto, wanted == [Self.photo] { return .photo }
        return suspected.contains { Self.pieces($0).contains(wanted) } ? .suspected : nil
    }

    /// 写着的原话真有人说过,或者值本身就是说过的几个字。
    func knows(_ value: String, words: String?) -> Bool { [words, value].contains { $0.flatMap(source).map { $0 != .suspected } == true } }

    /// 没有人说过的,标成猜的,写错的原话去掉。
    public func mark(_ blueprint: Blueprint) -> Blueprint {
        var blueprint = blueprint
        for index in blueprint.understanding.indices {
            let item = blueprint.understanding[index]
            if item.words.flatMap(source) == nil { blueprint.understanding[index].words = nil }
            // 用户在哪里是设备告诉它的,不是猜的。
            let isHere = Nearby.fields.contains { item.value == "{\(Nearby.target).\($0)}" }
            blueprint.understanding[index].uncertain = isHere || knows(item.text(for: item.value), words: item.words) ? nil : true
        }
        return blueprint
    }

    public func mark(_ touches: [Touch]) -> [Touch] {
        touches.map { touch in
            var touch = touch
            if let value = touch.to, !knows(value, words: touch.words) { touch.words = nil } else { touch.words = touch.words ?? touch.to }
            return touch
        }
    }

    /// 一个汉字一块,别的文字一个词一块。
    private static func pieces(_ text: String) -> [String] {
        var pieces: [String] = [], word = ""
        func close() { if !word.isEmpty { pieces.append(word); word = "" } }
        for character in text.lowercased() {
            if character.unicodeScalars.contains(where: \.properties.isIdeographic) {
                close()
                pieces.append(String(character))
            } else if character.isLetter || character.isNumber {
                // "3个人"和"Seattle7"都在字的种类变了的地方断开。
                if let last = word.last, last.isNumber != character.isNumber { close() }
                word.append(character)
            } else if character != "'" && character != "’" { close() }
        }
        close()
        return pieces
    }
}

/// 模型的一次回答:一个界面,或者在眼前的界面上点几下。没有第三种,从不反过来问用户。
public enum Response: Equatable, Sendable {
    /// `isNew`:说的是另一件事。不然就是眼前这件事换了样子。
    case screen(Blueprint, isNew: Bool)
    /// `notes`:顺手往工作区里记的几笔。画一个界面时,它们写在图纸里。
    case touches([Touch], notes: [Note] = [])

    /// 写在回答的最前面。眼前没有界面时可以不写。
    enum Kind: String { case touch, change, new }

    public static func decode(_ data: Data, hasPhoto: Bool) throws -> Response {
        guard data.count <= Blueprint.Limit.bytes else { throw BlueprintError.tooLarge }
        guard let json = try? JSONSerialization.jsonObject(with: data) else { throw BlueprintError.notJSON }
        let fields = json as? [String: Any] ?? [:], kind = kind(fields["kind"] as? String, Set(fields.keys))
        guard kind == .touch else { return .screen(try Blueprint.decode(data, hasPhoto: hasPhoto), isNew: kind == .new) }
        try Schema.touch.check(json, at: "操作", hasPhoto: hasPhoto)
        do {
            let answer = try JSONDecoder().decode(Touches.self, from: data)
            return .touches(answer.touches, notes: answer.notes)
        } catch let error as DecodingError { throw BlueprintError(error) }
    }

    private struct Touches: Decodable {
        var touches: [Touch], notes: [Note]
        private enum CodingKeys: String, CodingKey { case touches, notes }

        init(from decoder: Decoder) throws {
            let box = try decoder.container(keyedBy: CodingKeys.self)
            touches = try box.decode([Touch].self, forKey: .touches)
            notes = Note.some(in: box, .notes)
        }
    }

    /// 写了点哪里就是点,哪怕忘了写是哪一种。
    static func kind(_ name: String?, _ fields: Set<String>) -> Kind? { name.flatMap(Kind.init) ?? (fields.contains("touches") ? .touch : nil) }
}
