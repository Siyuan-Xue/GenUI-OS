import Foundation
import Security
import Synchronization

/// 密钥放在哪里。
public protocol KeyStore: Sendable {
    /// 有没有存过。只看有没有,不读内容,系统不会弹窗。
    var hasKey: Bool { get }
    func read() throws -> String
    func save(_ key: String) throws
    func remove() throws
}

/// 存在这台 Mac 的钥匙串里。读出来之后只留在内存里,不写进文件,也不打印。
public final class Keychain: KeyStore {
    /// 在"钥匙串访问"里看到的名字。
    public static let label = "GenUI – DeepSeek"
    private let service: String
    private let cached = Mutex<String?>(nil)

    public init(service: String = "com.genui.mac.deepseek") { self.service = service }

    private var item: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "api-key"]
    }

    public var hasKey: Bool {
        SecItemCopyMatching(item.merging([kSecReturnAttributes: true]) { $1 } as CFDictionary, nil) == errSecSuccess
    }

    public func read() throws -> String {
        if let key = cached.withLock({ $0 }) { return key }
        var result: CFTypeRef?
        switch SecItemCopyMatching(item.merging([kSecReturnData: true]) { $1 } as CFDictionary, &result) {
        case errSecSuccess:
            guard let data = result as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty else { throw ModelError.noKey }
            cached.withLock { $0 = key }
            return key
        case errSecItemNotFound: throw ModelError.noKey
        default: throw ModelError.keyLocked
        }
    }

    public func save(_ key: String) throws {
        let content: [CFString: Any] = [kSecValueData: Data(key.utf8), kSecAttrLabel: Self.label]
        // 旧的一条如果是重新打包之前存的,系统不让现在的应用删掉它,只能改里面的内容,而且会先问用户。
        SecItemDelete(item as CFDictionary)
        var status = SecItemAdd(item.merging(content) { $1 } as CFDictionary, nil)
        if status == errSecDuplicateItem { status = SecItemUpdate(item as CFDictionary, content as CFDictionary) }
        guard status == errSecSuccess else { throw ModelError.keyLocked }
        cached.withLock { $0 = key }
    }

    public func remove() throws {
        let status = SecItemDelete(item as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw ModelError.keyLocked }
        cached.withLock { $0 = nil }
    }
}

/// 只在内存里。测试和回放时用,碰不到钥匙串。
public final class MemoryKeyStore: KeyStore {
    private let key: Mutex<String?>
    public init(_ key: String? = nil) { self.key = Mutex(key) }
    public var hasKey: Bool { key.withLock { $0 != nil } }
    public func read() throws -> String {
        guard let key = key.withLock({ $0 }) else { throw ModelError.noKey }
        return key
    }
    public func save(_ key: String) { self.key.withLock { $0 = key } }
    public func remove() { key.withLock { $0 = nil } }
}

/// 粘贴进来的密钥:去掉首尾空白,中间不能有空白或看不见的字符。
public func cleanedKey(_ text: String) -> String? {
    let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard key.count >= 8, key.count <= 200, key.unicodeScalars.allSatisfy({ $0.isASCII && $0.value > 32 && $0.value < 127 }) else { return nil }
    return key
}
