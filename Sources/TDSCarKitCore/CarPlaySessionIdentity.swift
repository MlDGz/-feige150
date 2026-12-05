import Foundation

/// CarPlay advertises an AirPlay Bonjour service on every start. iOS can keep the
/// previous session cached under an unchanged service name, so only the display
/// name is rotated; the MFi device ID and AirPlay pairing key remain stable.
public enum CarPlaySessionIdentity {
    public static func newSuffix() -> String {
        String(UUID().uuidString.prefix(8)).uppercased()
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
