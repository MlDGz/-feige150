import Foundation

/// iAP2 accessory identification and wireless session request fields.
public enum AccessoryMessages {
    public struct WiFi {
        public let ssid: String
        public let password: String
        public let channel: UInt8
        public init(ssid: String, password: String, channel: UInt8 = 36) throws {
            guard (1...32).contains(ssid.utf8.count), !ssid.contains("\0"),
                  password.isEmpty || ((8...63).contains(password.utf8.count) && !password.contains("\0")),
                  (1...196).contains(channel) else {
                throw ProtocolError.malformed("Wi-Fi name, password or channel")
            }
            self.ssid = ssid; self.password = password; self.channel = channel
        }
    }
    private static func string(_ id: UInt16, _ value: String) -> IAP2Parameter {
        IAP2Parameter(id: id, value: Data(value.utf8) + Data([0]))
    }
    private static func group(_ id: UInt16, _ values: [IAP2Parameter]) throws -> IAP2Parameter {
        IAP2Parameter(id: id, value: try values.reduce(into: Data()) { $0.append(try $1.encoded()) })
    }
    private static func messageList(_ ids: [UInt16]) -> Data {
        Data(ids.flatMap { [UInt8($0 >> 8), UInt8($0 & 0xFF)] })
    }
    public static func identification(name: String, deviceID: String, ssid: String) throws -> IAP2Message {
        let mac = deviceID.split(separator: ":").compactMap { UInt8($0, radix: 16) }
        guard mac.count == 6 else { throw ProtocolError.malformed("accessory device ID") }
        var fields = [string(0, name), string(1, "CP-Receiver-1"), string(2, "OEM"), string(3, "SN000001"),
            string(4, "1.0.0"), string(5, "1.0.0"),
            IAP2Parameter(id: 6, value: messageList([0xAA01, 0xAA03, 0x4301, 0x5703])),
            IAP2Parameter(id: 7, value: messageList([0xAA00, 0xAA02, 0xAA04, 0xAA05, 0x4300, 0x4E0D, 0x4E0E, 0x5702])),
            IAP2Parameter(id: 8, value: Data([0])), IAP2Parameter(id: 9, value: Data([0, 0])),
            string(12, "en"), string(13, "en")]
        // Wireless identification must not also advertise USBHost. iOS uses these transport
        // components to decide how to continue CarPlay after authentication.
        fields.append(try group(17, [IAP2Parameter(id: 0, value: Data([0, 0])), string(1, "blue"),
            IAP2Parameter(id: 2, value: Data()), IAP2Parameter(id: 3, value: Data(mac)),
            string(4, "blue"), IAP2Parameter(id: 5, value: Data())]))
        fields.append(try group(24, [IAP2Parameter(id: 0, value: Data([0, 1])), string(1, ssid),
            IAP2Parameter(id: 2, value: Data()), IAP2Parameter(id: 3, value: Data([0, 1])),
            IAP2Parameter(id: 4, value: Data()), IAP2Parameter(id: 5, value: Data())]))
        return IAP2Message(id: 0x1d01, parameters: fields)
    }
    public static func startSession(address: String, port: UInt16, deviceID: String, field4Value: String = "", wifi: WiFi? = nil, additionalAddresses: [String] = []) throws -> IAP2Message {
        // sendCarPlayStartSessionManual calls appendU32TLV for parameter 2.
        // Wireless CarPlay field4 carries the receiver AirPlay public key as lowercase hex.
        // Keep the default empty for wired/local callers that do not advertise AirPlay.
        let portBytes = Data([0, 0, UInt8(truncatingIfNeeded: port >> 8), UInt8(truncatingIfNeeded: port)])
        var fields: [IAP2Parameter] = []
        if let wifi {
            // 1.2.44：param 3 可重复出现，承载全部可用会话地址（首个是主地址，其后是同网卡备用地址）。
            // 主地址不可达时 iOS 可以直接改用后面的地址，不必整轮丢弃会话。
            let sessionAddresses = ([address] + additionalAddresses.filter { $0 != address }).map { string(3, $0) }
            fields.append(try group(1, [string(0, wifi.ssid), string(1, wifi.password),
                IAP2Parameter(id: 2, value: Data([wifi.channel]))] + sessionAddresses + [
                IAP2Parameter(id: 4, value: Data([wifi.password.isEmpty ? 0 : 2]))]))
        } else {
            fields.append(try group(0, [string(0, address)]))
        }
        fields += [IAP2Parameter(id: 2, value: portBytes), string(3, deviceID), string(4, field4Value), string(5, "509.11")]
        return IAP2Message(id: 0x4301, parameters: fields)
    }
    public static func wifiConfiguration(wifi: WiFi) throws -> IAP2Message {
        IAP2Message(id: 0x5703, parameters: [
            string(1, wifi.ssid), string(2, wifi.password),
            IAP2Parameter(id: 3, value: Data([wifi.password.isEmpty ? 0 : 2])),
            IAP2Parameter(id: 4, value: Data([wifi.channel]))
        ])
    }
}
