import Foundation
import Darwin
import Security

struct ReceiverConfiguration {
    var name = "CarWithin"
    static let discoveryType = "_tds-carkit._tcp."
    var address: String
    var ssid: String
    var password: String
    var port: UInt16 = 7000
    var width = 1280
    var height = 720
    var maxFPS = 60
    var videoCodec: VideoCodec = .h264
    var wifiChannel: UInt8 = 36
    var audioEnabled = true
    var browserAudio = false
    var airPlayStreamID: UUID?
    var rightHandDrive = false
    var videoOutputPort: UInt16?
    /// HTTPS (WebCodecs) port; nil disables it. Defaults to the HTTP port + 1.
    var secureVideoOutputPort: UInt16?
    let deviceID: String
    /// Keep one stable identity. Rotating the underlying iAP2/BT ID after every idle event
    /// leaves multiple stale vehicle records on iOS and can prevent all future connections.
    var carPlayDeviceID: String { deviceID }
    /// The AirPlay Bonjour name must match the accessory name advertised over iAP2.
    /// A suffix broke fresh-install discovery: iOS accepted 0x4301 but never opened RTSP.
    var carPlayServiceName: String { name }
    /// Experimental CarLife output to a head unit; needs H.264 at or below 1920×1080.
    var carLifeEnabled = false
    /// Head unit IPv4 for CarLife discovery; nil sweeps the local network.
    var carLifeAddress: String?
    var zeehoAddress: String?
    var zeehoAutomaticAddress = false
    var zeehoProfile: TailingDisplayProfile = .zeeho62
    var zeehoFrameRate: ZeehoFrameRate = .fps25
    var zeehoVideoMode: ZeehoVideoMode = .transcode
    /// 新一代 6.2 寸（AE4i Pro+）可单独调的码率与 H.264 档位。
    var zeehoBitrate: ZeehoBitrate = .auto
    var zeehoEncodeProfile: ZeehoEncodeProfile = .baseline
    /// 春风仪表（MotoPlay / PXC）：手机监听 10920/10921/10922，向仪表 10930 探测。
    /// 留空表示自动取本机所在网段的网关（仪表热点一般是 .1）。
    var cfmotoAddress: String?
    var cfmotoProfile: CfmotoProfile?
    var motorcycleProfile: MotorcycleProfile?
    var motorcycleAddress: String?
    var eryaVideoPort: UInt16 = 11111
    var eryaControlPort: UInt16 = 11113
    var motorcycleBluetoothID: UUID?
    var ninebotAddress: String?
    var ninebotMode: NinebotOutput.Mode = .fiveInch
    var tailingAddress: String?
    var tailingPhoneInfo: TailingPhoneInfo?
    var carLinkRelayAddress: String?
    static let carLinkRelayPort: UInt16 = 24890
    /// Physical width declared to the iPhone; larger values fit more (smaller) icons per page.
    var widthPhysicalMM = CarPlayInfo.defaultWidthPhysicalMM
    var browserPerformance: BrowserPerformance = .auto
    var showTouches = false
    /// Square PNG (≤ 192 px) for the car button on the CarPlay home screen; nil hides it.
    var oemIconPNG: Data?
    var oemIconLabel = "CarWithin"

    /// Choices for "CarPlay 图标大小", as declared screen widths (OpenXPlay offers the same four).
    static let iconSizes: [(title: String, widthMM: Int)] = [
        (CWL("超小"), 70), (CWL("更小"), 90), (CWL("小"), 110),
        (CWL("大"), 125), (CWL("默认"), 200), (CWL("较小"), 250), (CWL("最小"), 300)
    ]

    /// CarPlay day/night appearance. Raw values are persisted.
    enum Appearance: Int, CaseIterable {
        case system = 0, light = 1, dark = 2
        var title: String { [CWL("跟随系统"), CWL("白天"), CWL("夜间")][rawValue] }
    }

    struct Resolution { let label: String; let width: Int; let height: Int }
    /// Offered display sizes, landscape. Index order matches the settings control.
    static let resolutions = [
        Resolution(label: "480P", width: 800, height: 480),
        Resolution(label: "720P", width: 1280, height: 720),
        Resolution(label: "1080P", width: 1920, height: 1080),
        Resolution(label: "2K", width: 2560, height: 1440),
        Resolution(label: "4K", width: 3840, height: 2160)
    ]
    static let defaultResolutionIndex = 1

    struct AspectRatio {
        let width: Int
        let height: Int
        var title: String { "\(width):\(height)" }
    }
    static let aspectRatios = [
        AspectRatio(width: 16, height: 9), .init(width: 16, height: 10),
        .init(width: 4, height: 3), .init(width: 3, height: 2), .init(width: 1, height: 1),
        .init(width: 21, height: 9), .init(width: 32, height: 9),
        .init(width: 3, height: 1), .init(width: 4, height: 1),
        .init(width: 3, height: 4), .init(width: 9, height: 16), .init(width: 9, height: 19),
        .init(width: 9, height: 20), .init(width: 1, height: 3), .init(width: 1, height: 4)
    ]

    /// Treat the resolution tier as a pixel budget. Align both edges for video encoding.
    static func fixedDisplaySize(area: Int, ratio: AspectRatio, maxWidth: Int, maxHeight: Int) -> (Int, Int) {
        let aspect = min(max(Double(ratio.width) / Double(ratio.height), 320 / Double(maxHeight)),
                         Double(maxWidth) / 320)
        let height = max(320, 320 / aspect, min(Double(maxHeight), Double(maxWidth) / aspect,
                                               (Double(area) / aspect).squareRoot()))
        return (min(maxWidth, max(320, Int(height * aspect / 2) * 2)),
                min(maxHeight, max(320, Int(height / 2) * 2)))
    }

    static func wifiIPv4Address() -> String? {
        localIPv4Addresses(interface: "en0").first
    }

    static func localIPv4Addresses(interface: String? = nil) -> [String] {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return [] }
        defer { freeifaddrs(first) }
        var result: [String] = []
        var current = first
        while let entry = current {
            defer { current = entry.pointee.ifa_next }
            let name = String(cString: entry.pointee.ifa_name)
            guard interface == nil || interface == name,
                  let address = entry.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  entry.pointee.ifa_flags & UInt32(IFF_UP) != 0,
                  entry.pointee.ifa_flags & UInt32(IFF_LOOPBACK) == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                let value = String(cString: host)
                if interface != nil && (value.hasPrefix("169.254.") || value.hasPrefix("0.")) { continue }
                if name == "en0" { result.insert(value, at: 0) }
                else { result.append(value) }
            }
        }
        return result
    }

    /// 1.2.44：0x4301 会话地址集合。首个地址由调用方的 address 承担，这里补充同一网卡上的
    /// 其他可用地址（多 IPv4 + IPv6 link-local），供 iOS 在首选地址不可达时改用。
    static func localSessionAddresses(excluding address: String) -> [String] {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return [] }
        defer { freeifaddrs(first) }
        var result: [String] = []
        var current = first
        while let entry = current {
            defer { current = entry.pointee.ifa_next }
            let name = String(cString: entry.pointee.ifa_name)
            guard name == "en0", let addr = entry.pointee.ifa_addr,
                  entry.pointee.ifa_flags & UInt32(IFF_UP) != 0,
                  entry.pointee.ifa_flags & UInt32(IFF_LOOPBACK) == 0 else { continue }
            let family = addr.pointee.sa_family
            guard family == UInt8(AF_INET) || family == UInt8(AF_INET6) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            var value = String(cString: host)
            if family == UInt8(AF_INET6) {
                if let scope = value.firstIndex(of: "%") { value = String(value[value.startIndex..<scope]) }
                guard value.lowercased().hasPrefix("fe80:") else { continue }
            }
            guard value != address, value != "127.0.0.1", !result.contains(value) else { continue }
            result.append(value)
        }
        return result
    }

    private static let rotateIdentityKey = "rotateCarPlayIdentityOnNextStart"
    private static let legacyDeviceIDKey = "receiverDeviceID"
    private static let deviceIDService = "local.tds.carkit.deviceid"
    private static let deviceIDAccount = "receiver"

    /// Keep the vehicle identity in the Keychain so deleting and reinstalling the app does
    /// not create another stale car record on iOS. UserDefaults is only a migration fallback.
    static func persistentDeviceID() -> String {
        // Discard the experimental rotation flag left by 1.2.28/1.2.29.
        UserDefaults.standard.removeObject(forKey: rotateIdentityKey)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: deviceIDService, kSecAttrAccount as String: deviceIDAccount,
            kSecAttrSynchronizable as String: false]
        var lookup = query; lookup[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data,
           let value = String(data: data, encoding: .utf8), isValidDeviceID(value) {
            UserDefaults.standard.set(value, forKey: legacyDeviceIDKey)
            return value
        }
        if let legacy = UserDefaults.standard.string(forKey: legacyDeviceIDKey), isValidDeviceID(legacy) {
            _ = saveDeviceID(legacy, query: query)
            return legacy
        }
        let value = generateDeviceID()
        _ = saveDeviceID(value, query: query)
        UserDefaults.standard.set(value, forKey: legacyDeviceIDKey)
        return value
    }

    private static func saveDeviceID(_ value: String, query: [String: Any]) -> Bool {
        let data = Data(value.utf8)
        let attributes: [String: Any] = [kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil)
        if status == errSecDuplicateItem {
            return SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecSuccess
        }
        return status == errSecSuccess
    }

    private static func isValidDeviceID(_ value: String) -> Bool {
        let parts = value.split(separator: ":")
        return parts.count == 6 && parts.allSatisfy { $0.count == 2 && UInt8($0, radix: 16) != nil }
    }

    private static func generateDeviceID() -> String {
        var random = [UInt8](repeating: 0, count: 6)
        _ = SecRandomCopyBytes(kSecRandomDefault, random.count, &random)
        random[0] = (random[0] | 2) & 0xfe
        return random.map { String(format: "%02X", $0) }.joined(separator: ":")
    }

    func validate(requiresLocalAddress: Bool = true, requiresWiFiCredentials: Bool = true) throws {
        var parsed = in_addr()
        guard inet_pton(AF_INET, address, &parsed) == 1 else {
            throw ConfigurationError(CWL("请选择有效的 IPv4 地址。"))
        }
        if requiresLocalAddress && !Self.localIPv4Addresses().contains(address) {
            throw ConfigurationError(CWL("请选择属于本机当前网络连接的 IP 地址。"))
        }
        // Fixed presets or a size that follows the head unit: even, within 320…3840 per side and
        // at most 4K in area; the requested CarPlay frame rate is 30–60 in steps of 5.
        guard (320...3840).contains(width), (320...3840).contains(height), width % 2 == 0, height % 2 == 0,
              width * height <= 3840 * 2160,
              (30...60).contains(maxFPS), maxFPS % 5 == 0, (60...400).contains(widthPhysicalMM) else {
            throw ConfigurationError(CWL("请选择受支持的分辨率和帧率。"))
        }
        if let carLifeAddress {
            var parsedCarLife = in_addr()
            guard inet_pton(AF_INET, carLifeAddress, &parsedCarLife) == 1 else {
                throw ConfigurationError(CWL("CarLife 车机 IP 地址无效，请填写 IPv4 地址或留空。"))
            }
        }
        if let zeehoAddress, !zeehoAutomaticAddress {
            var target = in_addr()
            guard inet_pton(AF_INET, zeehoAddress, &target) == 1, zeehoAddress != address,
                  !zeehoAddress.hasPrefix("127."), !zeehoAddress.hasPrefix("0."),
                  !zeehoAddress.hasPrefix("169.254."), UInt32(bigEndian: target.s_addr) < 0xe0000000 else {
                throw ConfigurationError(CWL("请输入有效的极核仪表 IPv4 地址，与本机 IP 不同。"))
            }
        }
        if let cfmotoAddress, !cfmotoAddress.isEmpty {
            var target = in_addr()
            guard inet_pton(AF_INET, cfmotoAddress, &target) == 1, cfmotoAddress != address,
                  !cfmotoAddress.hasPrefix("127."), !cfmotoAddress.hasPrefix("0."),
                  !cfmotoAddress.hasPrefix("169.254."), UInt32(bigEndian: target.s_addr) < 0xe0000000,
                  !cfmotoAddress.hasSuffix(".0"), !cfmotoAddress.hasSuffix(".255") else {
                throw ConfigurationError("请输入春风仪表真实的 IPv4 地址（不能用网段地址 .0 或广播地址 .255），留空则自动取网关 .1。")
            }
        }
        if let profile = motorcycleProfile {
            if profile.transport == .erya && (eryaVideoPort == 0 || eryaControlPort == 0 || eryaVideoPort == eryaControlPort) {
                throw ConfigurationError(CWL("请输入 1–65535 范围内的不同画面和控制端口。"))
            }
            if let ip = motorcycleAddress, !ip.isEmpty {
                var target = in_addr()
                guard inet_pton(AF_INET, ip, &target) == 1, ip != address,
                      !ip.hasPrefix("127."), !ip.hasPrefix("0."), !ip.hasPrefix("169.254."),
                      UInt32(bigEndian: target.s_addr) < 0xe0000000,
                      !ip.hasSuffix(".0"), !ip.hasSuffix(".255") else { throw ConfigurationError(CWL("请输入有效的仪表 IPv4 地址。")) }
            }
            if profile.transport == .thinkerRide && motorcycleBluetoothID == nil { throw ConfigurationError(CWL("请先扫描并选择仪表蓝牙。")) }
        }
        if let ninebotAddress {
            var target = in_addr()
            guard inet_pton(AF_INET, ninebotAddress, &target) == 1, ninebotAddress != address,
                  !ninebotAddress.hasPrefix("127."), !ninebotAddress.hasPrefix("0."),
                  !ninebotAddress.hasPrefix("169.254."), UInt32(bigEndian: target.s_addr) < 0xe0000000 else {
                throw ConfigurationError(CWL("请输入有效的九号仪表 IPv4 地址，与本机 IP 不同。"))
            }
        }
        if let tailingAddress {
            var target = in_addr()
            guard inet_pton(AF_INET, tailingAddress, &target) == 1, tailingAddress != address,
                  !tailingAddress.hasPrefix("127."), !tailingAddress.hasPrefix("0."),
                  UInt32(bigEndian: target.s_addr) < 0xe0000000 else {
                throw ConfigurationError(CWL("请输入有效的台铃仪表 IPv4 地址，与本机 IP 不同。"))
            }
        }
        if let carLinkRelayAddress {
            var address = in_addr()
            guard inet_pton(AF_INET, carLinkRelayAddress, &address) == 1 else {
                throw ConfigurationError(CWL("请输入 CarLink 中继的 IPv4 地址。"))
            }
        }
        guard requiresWiFiCredentials else { return }
        guard !ssid.isEmpty, ssid.utf8.count <= 32 else {
            throw ConfigurationError(ssid.isEmpty ? CWL("启动前请输入 Wi-Fi 名称。") : CWL("Wi-Fi 名称不能超过 32 个 UTF-8 字节。"))
        }
        guard password.isEmpty || (8...63).contains(password.utf8.count) else {
            throw ConfigurationError(CWL("请输入 8–63 字节的 Wi-Fi 密码，开放网络则留空。"))
        }
    }
}

struct ConfigurationError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
