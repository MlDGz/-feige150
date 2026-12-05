import Foundation

/// Erya wire format observed in KOVE Android 1.1.7. Experimental; no vehicle acceptance yet.
enum EryaProtocol {
    static let maximumPayload = 2 * 1024 * 1024
    struct Parameters: Equatable {
        let portraitWidth: Int
        let portraitHeight: Int
        let landscapeWidth: Int
        let landscapeHeight: Int
        let frameRate: Int
        let bitrate: Int
        /// 车机 OK 包的原始 11 字节，保留用于固件差异诊断。
        let raw: [UInt8]

        var width: Int { portraitWidth }
        var height: Int { portraitHeight }
        /// 官方南方智行：bitRate 为 420/422 时使用 JPEG，其余值按 H.264 码率处理。
        var isJPEG: Bool { bitrate == 420 || bitrate == 422 }
        var bitrateBPS: Int { max(bitrate, 0) * 1_000 }
    }
    enum Reply { case parameters(Parameters), event([String: Any]) }
    static func packet(_ function: UInt8, payload: Data = Data()) -> Data {
        precondition(payload.count <= maximumPayload)
        var data = Data([0xaa, 0xbb, 0xcc, function, 0, 0, 0, 0])
        appendLE(UInt32(payload.count), to: &data)
        data.append(payload)
        return data
    }
    static func appendLE(_ value: UInt32, to data: inout Data) {
        for i in 0..<4 { data.append(UInt8(truncatingIfNeeded: value >> (8 * i))) }
    }
    static func start(width: Int = 640, height: Int = 480) -> Data {
        let short = min(width, height), long = max(width, height)
        return packet(4, payload: Data([UInt8(truncatingIfNeeded: short), UInt8(truncatingIfNeeded: short >> 8),
                                       UInt8(truncatingIfNeeded: long), UInt8(truncatingIfNeeded: long >> 8)]))
    }
    static func jpeg(_ jpeg: Data, milliseconds: UInt32) throws -> Data {
        guard !jpeg.isEmpty, jpeg.count <= maximumPayload - 4 else { throw TailingError.protocolFailure("Erya JPEG 长度异常") }
        var body = Data(); appendLE(milliseconds, to: &body); body.append(jpeg)
        return packet(7, payload: body)
    }
    /// 官方 TcpMirrorSendThread：功能 0，videoIndex + checksum16(H.264) + 长度 + 时间戳 + Annex-B。
    static func h264(_ data: Data, milliseconds: UInt32, index: UInt16) -> Data {
        precondition(!data.isEmpty && data.count <= maximumPayload - 4)
        let body = le(milliseconds) + data
        return Data([0xaa, 0xbb, 0xcc, 0]) + le(index) + le(checksum16(data)) + le(UInt32(body.count)) + body
    }
    /// 官方 ScreenRecorder 首帧后每 2 秒发送 WIDTH_HEIGHT（功能 6），飞戈 H.264 也需要。
    static func widthHeight(width: Int, height: Int) -> Data {
        Data([0xaa, 0xbb, 0xcc, 6, 0, 0, 0, 0, 4, 0, 0, 0])
            + le(UInt16(truncatingIfNeeded: width)) + le(UInt16(truncatingIfNeeded: height))
    }
    static func checksum16(_ data: Data) -> UInt16 {
        var sum: UInt64 = 0
        var index = 0
        while index + 3 < data.count {
            let word = UInt64(data[index]) | (UInt64(data[index + 1]) << 8)
                | (UInt64(data[index + 2]) << 16) | (UInt64(data[index + 3]) << 24)
            sum += word
            index += 4
        }
        while index < data.count { sum += UInt64(data[index]); index += 1 }
        var folded = (sum & 0xffff) + (sum >> 16)
        if folded > 0xffff { folded -= 0x10000 }
        // 官方 Java 最后强转 short：大帧折叠一次后仍可能超过 UInt16，直接截断而不是 trap。
        return UInt16(truncatingIfNeeded: folded)
    }
    private static func le(_ value: UInt16) -> Data {
        Data([UInt8(truncatingIfNeeded: value), UInt8(truncatingIfNeeded: value >> 8)])
    }
    private static func le(_ value: UInt32) -> Data {
        Data([UInt8(truncatingIfNeeded: value), UInt8(truncatingIfNeeded: value >> 8),
              UInt8(truncatingIfNeeded: value >> 16), UInt8(truncatingIfNeeded: value >> 24)])
    }
    static func read(_ read: (Int) throws -> Data) throws -> Reply {
        let prefix = [UInt8](try read(2))
        if prefix == [0x4f, 0x4b] {
            let b = [UInt8](try read(11))
            func u16(_ i: Int) -> Int { Int(b[i]) | Int(b[i + 1]) << 8 }
            let portraitWidth = (u16(0) + 1) & ~1, portraitHeight = (u16(2) + 1) & ~1
            let landscapeWidth = (u16(4) + 1) & ~1, landscapeHeight = (u16(6) + 1) & ~1
            let sizes = [portraitWidth, portraitHeight, landscapeWidth, landscapeHeight]
            guard sizes.allSatisfy({ (16...2560).contains($0) }), portraitWidth * portraitHeight <= 4_194_304,
                 landscapeWidth * landscapeHeight <= 4_194_304 else {
                throw TailingError.protocolFailure("Erya 仪表尺寸异常")
            }
            let parameters = Parameters(portraitWidth: portraitWidth, portraitHeight: portraitHeight,
                                        landscapeWidth: landscapeWidth, landscapeHeight: landscapeHeight,
                                        frameRate: Int(b[8]), bitrate: u16(9), raw: b)
            return .parameters(parameters)
        }
        guard prefix == [0xaa, 0xbb] else { throw TailingError.protocolFailure("Erya 响应帧头不匹配（需要 OK 或 AA BB CC）") }
        let header = [UInt8](try read(10))
        guard header[0] == 0xcc, header[1] == 0x0f else { throw TailingError.protocolFailure("Erya 响应功能不匹配") }
        let length = (0..<4).reduce(UInt32(0)) { $0 | UInt32(header[6 + $1]) << (8 * $1) }
        guard length > 0, length <= 4096 else { throw TailingError.protocolFailure("Erya 响应长度异常") }
        let data = try read(Int(length))
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw TailingError.protocolFailure("Erya 响应 JSON 异常")
        }
        return .event(json)
    }
    static func readControl(_ read: (Int) throws -> Data) throws -> [String: Any] {
        guard try read(2) == Data([0x45, 0x59]) else { throw TailingError.protocolFailure("Erya 控制帧头不匹配") }
        let h = [UInt8](try read(8))
        func be(_ offset: Int) -> Int { (0..<4).reduce(0) { ($0 << 8) | Int(h[offset + $1]) } }
        let jsonLength = be(0), extraLength = be(4)
        guard jsonLength > 0, jsonLength <= 65536, extraLength <= maximumPayload else {
            throw TailingError.protocolFailure("Erya 控制长度异常")
        }
        let body = try read(jsonLength)
        if extraLength > 0 { _ = try read(extraLength) }
        guard let json = try JSONSerialization.jsonObject(with: body) as? [String: Any] else {
            throw TailingError.protocolFailure("Erya 控制 JSON 异常")
        }
        return json
    }
}
