import Foundation

/// CarPlay advertises an AirPlay Bonjour service on every start. iOS can keep the
/// previous session cached under an unchanged service name. The display suffix is
/// derived from the per-session AirPlay key, while the MFi device ID stays stable.
public enum CarPlaySessionIdentity {
    public static func newSuffix() -> String {
        String(UUID().uuidString.prefix(8)).uppercased()
    }

    /// Uses the persistent AirPlay public key so the Bonjour suffix follows the stable
    /// receiver identity, without changing the vehicle ID stored by iOS.
    public static func airPlaySuffix(publicKey: Data) -> String {
        String(publicKey.suffix(2).map { String(format: "%02X", $0) }.joined())
    }

    /// Builds a Bonjour-safe service name no longer than 63 UTF-8 bytes.
    public static func serviceName(baseName: String, suffix: String) -> String {
        let normalizedSuffix = String(suffix.uppercased().prefix(8))
        guard !normalizedSuffix.isEmpty else {
            return truncatedUTF8(baseName, maxBytes: 63)
        }
        let maxBaseBytes = max(0, 63 - normalizedSuffix.utf8.count - 1)
        return truncatedUTF8(baseName, maxBytes: maxBaseBytes) + " " + normalizedSuffix
    }

    /// Creates a valid locally administered MAC-like CarPlay device ID for one session.
    /// The stable prefix preserves vendor identity while the UUID-derived suffix makes
    /// iOS treat a later start as a fresh receiver instead of reusing a stale car record.
    public static func deviceID(stableDeviceID: String, sessionUUID: UUID) -> String {
        let stableBytes = stableDeviceID.split(separator: ":").compactMap { UInt8($0, radix: 16) }
        let prefix = stableBytes.prefix(3)
        let uuid = sessionUUID.uuid
        let randomBytes: [UInt8] = [uuid.0, uuid.1, uuid.2]
        var bytes = Array(prefix) + randomBytes
        while bytes.count < 6 { bytes.append(UInt8.random(in: 0...255)) }
        bytes[0] = (bytes[0] | 0x02) & 0xfe
        return bytes.prefix(6).map { String(format: "%02X", $0) }.joined(separator: ":")
    }

    private static func truncatedUTF8(_ value: String, maxBytes: Int) -> String {
        var scalars: [Unicode.Scalar] = []
        var byteCount = 0
        for scalar in value.unicodeScalars {
            let scalarBytes = String(scalar).utf8.count
            guard byteCount + scalarBytes <= maxBytes else { break }
            scalars.append(scalar)
            byteCount += scalarBytes
        }
        return String(String.UnicodeScalarView(scalars))
    }
}
