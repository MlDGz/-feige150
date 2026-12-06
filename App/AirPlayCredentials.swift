import Foundation
import CryptoKit
import Security

/// Persist Wi-Fi credentials on-device. Keychain is preferred; sideloaded builds without
/// Keychain access use an encrypted, file-protected fallback instead of plaintext defaults.
enum WiFiCredentials {
    private static let temporaryLock = NSLock()
    private static var temporaryPasswords: [String: String] = [:]

    private static var fallbackDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("WiFiCredentials", isDirectory: true)
    }

    private static func fallbackFile(for ssid: String) -> URL {
        let name = SHA256.hash(data: Data(ssid.utf8)).map { String(format: "%02x", $0) }.joined()
        return fallbackDirectory.appendingPathComponent(name + ".wifi")
    }

    private static func fallbackKey() throws -> SymmetricKey {
        let keyFile = fallbackDirectory.appendingPathComponent("fallback.key")
        if let data = try? Data(contentsOf: keyFile), data.count == 32 {
            return SymmetricKey(data: data)
        }
        var key = Data(count: 32)
        let result = key.withUnsafeMutableBytes { bytes -> OSStatus in
            guard let baseAddress = bytes.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, 32, baseAddress)
        }
        guard result == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(result)) }
        try FileManager.default.createDirectory(at: fallbackDirectory, withIntermediateDirectories: true)
        try key.write(to: keyFile, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return SymmetricKey(data: key)
    }

    private static func saveFallback(_ password: String, for ssid: String) throws {
        let sealed = try AES.GCM.seal(Data(password.utf8), using: fallbackKey())
        var payload = Data([0x43, 0x57, 0x46, 0x01])
        payload.append(contentsOf: sealed.nonce)
        payload.append(contentsOf: sealed.ciphertext)
        payload.append(contentsOf: sealed.tag)
        try FileManager.default.createDirectory(at: fallbackDirectory, withIntermediateDirectories: true)
        var file = fallbackFile(for: ssid)
        try payload.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try file.setResourceValues(values)
    }

    private static func readFallback(for ssid: String) throws -> String? {
        let payload: Data
        do { payload = try Data(contentsOf: fallbackFile(for: ssid)) }
        catch CocoaError.fileReadNoSuchFile { return nil }
        guard payload.count > 4 + 12 + 16,
              payload.prefix(4) == Data([0x43, 0x57, 0x46, 0x01]) else {
            throw NSError(domain: "WiFiCredentials", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "已保存的 Wi-Fi 凭据格式无效"])
        }
        let nonce = try AES.GCM.Nonce(data: Data(payload[4..<16]))
        let ciphertext = Data(payload[16..<(payload.count - 16)])
        let tag = Data(payload.suffix(16))
        let box = try AES.GCM.SealedBox(nonce: nonce, ciphertext: ciphertext, tag: tag)
        let data = try AES.GCM.open(box, using: fallbackKey())
        guard let password = String(data: data, encoding: .utf8) else {
            throw NSError(domain: "WiFiCredentials", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "已保存的 Wi-Fi 密码无法读取"])
        }
        return password
    }

    private static func removeFallback(for ssid: String) throws {
        let file = fallbackFile(for: ssid)
        if FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
    }

    static func isTemporary(for ssid: String) -> Bool {
        temporaryLock.lock(); defer { temporaryLock.unlock() }
        return temporaryPasswords[ssid] != nil
    }

    static let temporaryNotice = CWL("当前签名无法访问钥匙串，且本机加密保存失败。密码仅在本次 App 运行期间保留，App 重新启动后需重新输入。")

    static func savedMessage(for ssid: String) -> String {
        isTemporary(for: ssid) ? temporaryNotice : CWL("Wi-Fi 名称和密码已保存到本机")
    }

    private static func query(_ ssid: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "local.tds.carkit.wifi",
         kSecAttrAccount as String: ssid]
    }
    static func password(for ssid: String) throws -> String? {
        guard !ssid.isEmpty else { return nil }
        temporaryLock.lock()
        let temporary = temporaryPasswords[ssid]
        temporaryLock.unlock()
        if let temporary { return temporary }
        var lookup = query(ssid); lookup[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data,
           let password = String(data: data, encoding: .utf8) {
            return password
        }
        if status == errSecItemNotFound || status == errSecMissingEntitlement {
            return try readFallback(for: ssid)
        }
        throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
    }
    static func save(_ password: String, for ssid: String) throws {
        let attributes: [String: Any] = [kSecValueData as String: Data(password.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(query(ssid) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query(ssid).merging(attributes) { _, value in value } as CFDictionary, nil)
        }
        if status == errSecSuccess || status == errSecItemNotFound {
            try? removeFallback(for: ssid)
        } else if status == errSecMissingEntitlement {
            do { try saveFallback(password, for: ssid) }
            catch {
                temporaryLock.lock(); temporaryPasswords[ssid] = password; temporaryLock.unlock()
                return
            }
        } else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        temporaryLock.lock(); temporaryPasswords.removeValue(forKey: ssid); temporaryLock.unlock()
    }
    static func forget(_ ssid: String) throws {
        let status = SecItemDelete(query(ssid) as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound && status != errSecMissingEntitlement {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        try removeFallback(for: ssid)
        temporaryLock.lock(); temporaryPasswords.removeValue(forKey: ssid); temporaryLock.unlock()
    }
}

/// Persistent receiver key, independent of the accessory certificate identity.
final class AirPlayCredentials {
    private static let resetKey = "airPlayIdentityResetV2"

    /// Run once per install/update migration. Deleting and reinstalling the app clears
    /// UserDefaults, so a fresh install always gets a fresh AirPlay pairing identity.
    static func resetForNewInstallIfNeeded() -> Bool {
        guard !UserDefaults.standard.bool(forKey: resetKey) else { return false }
        let identityQuery: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "local.tds.carkit.airplay", kSecAttrAccount as String: "identity"]
        let controllerQuery: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "local.tds.carkit.controllers"]
        let identityStatus = SecItemDelete(identityQuery as CFDictionary)
        let controllerStatus = SecItemDelete(controllerQuery as CFDictionary)
        guard identityStatus == errSecSuccess || identityStatus == errSecItemNotFound,
              controllerStatus == errSecSuccess || controllerStatus == errSecItemNotFound else { return false }
        UserDefaults.standard.set(true, forKey: resetKey)
        return true
    }

    /// Starts a fresh AirPlay pairing session while preserving the MFi/CarPlay vehicle ID.
    /// This prevents iOS from reusing a cached RTSP session after the instrument Wi-Fi drops.
    static func rotateForNewSession() throws -> AirPlayCredentials {
        let queries: [[String: Any]] = [
            [kSecClass as String: kSecClassGenericPassword,
             kSecAttrService as String: "local.tds.carkit.airplay", kSecAttrAccount as String: "identity"],
            [kSecClass as String: kSecClassGenericPassword,
             kSecAttrService as String: "local.tds.carkit.controllers"]
        ]
        for query in queries {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
            }
        }
        return try AirPlayCredentials()
    }

    let signingKey: Curve25519.Signing.PrivateKey
    let identifier: String
    private func pairingQuery(_ identifier: String) -> [String: Any] {
        let account = SHA256.hash(data: Data(identifier.utf8)).map { String(format: "%02x", $0) }.joined()
        return [kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "local.tds.carkit.controllers", kSecAttrAccount as String: account]
    }
    func controller(_ identifier: String) throws -> Curve25519.Signing.PublicKey? {
        var query = pairingQuery(identifier); query[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        return try Curve25519.Signing.PublicKey(rawRepresentation: data)
    }
    func saveController(_ identifier: String, key: Data) throws {
        if let existing = try controller(identifier) {
            guard existing.rawRepresentation == key else { throw ProtocolError.malformed(CWL("已配对控制端的密钥发生变化")) }
            return
        }
        var item = pairingQuery(identifier); item[kSecValueData as String] = key
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
    init() throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "local.tds.carkit.airplay", kSecAttrAccount as String: "identity"]
        var lookup = query; lookup[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data {
            let values = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            guard let key = values?["key"] as? Data, let id = values?["id"] as? String else { throw ProtocolError.malformed(CWL("已存储的 AirPlay 身份无效")) }
            signingKey = try Curve25519.Signing.PrivateKey(rawRepresentation: key); identifier = id
        } else if status == errSecItemNotFound {
            signingKey = Curve25519.Signing.PrivateKey(); identifier = UUID().uuidString
            let data = try PropertyListSerialization.data(fromPropertyList: ["key": signingKey.rawRepresentation, "id": identifier], format: .binary, options: 0)
            var item = query; item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let stored = SecItemAdd(item as CFDictionary, nil)
            guard stored == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(stored)) }
        } else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}
