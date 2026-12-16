import Foundation

/// Independent Erya JPEG session; deliberately does not probe Yunmo/OTA ports.
final class EryaConnection: @unchecked Sendable {
    private let condition = NSCondition()
    private var control: TailingSocket?
    private var video: TailingSocket?
    private var closed = false
    private var failure: Error?
    private var parameters: EryaProtocol.Parameters?
    private var permit = false
    private var requiresFrameACK = true
    private var lastReply = ProcessInfo.processInfo.systemUptime
    private var began = ProcessInfo.processInfo.systemUptime
    private var frames = 0
    private var videoIndex: UInt16 = 0
    private let log: (String) -> Void
    init(log: @escaping (String) -> Void) { self.log = log }

    /// 只做一次握手读取仪表协商的屏幕分辨率然后断开（不发画面），用于启动 CarPlay 前确定渲染基准。
    /// 不同年款飞戈仪表尺寸不同（23/24/25 款），写死 480×640 会让尺寸不一致的仪表出现黑边。
    static func probeSize(local: String, target: String, videoPort: UInt16, controlPort: UInt16) -> (width: Int, height: Int)? {
        let probe = EryaConnection(log: { _ in })
        defer { probe.close() }
        guard let size = try? probe.start(local: local, target: target, videoPort: videoPort, controlPort: controlPort, attempts: 4),
              size.0 >= 64, size.1 >= 64 else { return nil }
        return (size.0 - size.0 % 2, size.1 - size.1 % 2)
    }

    func start(local: String, target: String, videoPort: UInt16 = 11111, controlPort: UInt16 = 11113, attempts: Int = 16) throws -> (Int, Int) {
        do {
            let c = try connect(local: local, target: target, port: controlPort, isControl: true)
            DispatchQueue.global(qos: .utility).async { [self] in receiveControl(c) }
            let v = try connect(local: local, target: target, port: videoPort, isControl: false)
            condition.lock(); began = ProcessInfo.processInfo.systemUptime; lastReply = began; condition.unlock()
            DispatchQueue.global(qos: .userInitiated).async { [self] in receiveVideo(v) }
            for attempt in 1...max(1, attempts) {
                try v.write(EryaProtocol.start())
                log("Erya start request \(attempt); awaiting OK parameters")
                condition.lock()
                let deadline = Date().addingTimeInterval(0.5)
                while !closed && failure == nil && parameters == nil {
                    if !condition.wait(until: deadline) { break }
                }
                let ready = parameters; let error = failure; let stopped = closed
                condition.unlock()
                if stopped { throw TailingError.closed }
                if let error { throw error }
                if let ready {
                    let hex = ready.raw.map { String(format: "%02X", $0) }.joined(separator: " ")
                    let mode = ready.isJPEG ? "JPEG" : "H.264"
                    log("Erya negotiated \(ready.width)×\(ready.height) \(ready.frameRate) FPS bitrate=\(ready.bitrate) mode=\(mode); OK raw=[\(hex)]")
                    return (ready.width, ready.height)
                }
            }
            throw TailingError.timeout("Erya 未返回 OK 参数，请核对仪表互联页面、IP 和端口")
        } catch { close(); throw error }
    }
    private func connect(local: String, target: String, port: UInt16, isControl: Bool) throws -> TailingSocket {
        let channel = isControl ? "control" : "video"
        var bindAddress = local
        var triedSystemRoute = false
        for attempt in 1...4 {
            let socket = try TailingSocket.create()
            condition.lock()
            if closed { condition.unlock(); socket.close(); throw TailingError.closed }
            if isControl { control = socket } else { video = socket }
            condition.unlock()
            log("Erya \(channel) TCP \(bindAddress) → \(target):\(port) attempt=\(attempt)")
            do {
                try socket.connect(localIP: bindAddress, remoteIP: target, port: port)
                log("Erya \(channel) connected")
                return socket
            } catch {
                socket.close()
                guard case TailingError.system(_, let code) = error else { throw error }
                // 65 = EHOSTUNREACH：本地网络权限被拒、选错网卡、或被 VPN 抢走 192.168.x 时都会出现。
                // 先不绑定源地址、交给系统默认路由再试一次，排除“绑错网卡”。
                if code == 65, !triedSystemRoute {
                    triedSystemRoute = true
                    bindAddress = "0.0.0.0"
                    log("Erya \(channel) TCP\(port) 不可达(65)，改用系统默认路由重试")
                    continue
                }
                // Only retry an explicitly refused connection; preserve other network errors.
                guard code == 61 else { throw error }
                log("Erya \(channel) TCP\(port) refused (61)")
                if attempt >= 4 {
                    throw TailingError.protocolFailure("Erya \(isControl ? "控制" : "画面")端口 \(port) 拒绝连接；请核对仪表二维码端口、互联页面及官方 App 是否仍占用连接")
                }
                condition.lock()
                _ = condition.wait(until: Date().addingTimeInterval(0.5))
                let stopped = closed, problem = failure
                condition.unlock()
                if stopped { throw TailingError.closed }
                if let problem { throw problem }
            }
        }
        throw TailingError.closed
    }
    private func receiveControl(_ socket: TailingSocket) {
        do {
            while true {
                // An idle control channel is valid while video ACKs keep arriving.
                let first: Data
                do { first = try socket.readExactly(1, timeout: 1) }
                catch TailingError.timeout(_) { continue }
                var pending = first
                let event = try EryaProtocol.readControl { count in
                    if !pending.isEmpty {
                        let prefix = pending; pending.removeAll()
                        return prefix + (count > prefix.count ? try socket.readExactly(count - prefix.count, timeout: 5) : Data())
                    }
                    return try socket.readExactly(count, timeout: 5)
                }
                let details = ["type", "ack", "ver", "state", "code"].compactMap { key in
                    event[key].map { "\(key)=\($0)" }
                }.joined(separator: " ")
                if let fun = event["fun"] as? String,
                   ["mirrorControl", "closeHeart", "funSwitch", "active"].contains(fun) {
                    log("Erya control event=\(fun) \(details)")
                } else { log("Erya control message \(details.isEmpty ? "received (content omitted)" : details)") }
                // Never log raw JSON: it may contain user, location or authentication data.
                if event["fun"] as? String == "mirrorControl", String(describing: event["type"] ?? "") == "0" {
                    throw TailingError.protocolFailure("Erya 仪表请求停止投屏")
                }
            }
        } catch { fail(error) }
    }
    private func receiveVideo(_ socket: TailingSocket) {
        do {
            while true {
                var firstRead = true
                let reply = try EryaProtocol.read { count in
                    defer { firstRead = false }
                    condition.lock()
                    let waitsForInstrumentReply = requiresFrameACK
                    condition.unlock()
                    // H.264 与飞戈 no-ACK 模式不等待逐帧回复；JPEG 模式保留接收超时。
                    let timeout: TimeInterval? = waitsForInstrumentReply ? 15 : nil
                    return try socket.readExactly(count, timeout: timeout, waitForFirstByte: firstRead)
                }
                condition.lock()
                switch reply {
                case .parameters(let p):
                    if let old = parameters, old != p {
                        failure = TailingError.protocolFailure("Erya 参数改变，请重新连接")
                    } else {
                        parameters = p
                        // OK 参数包本身就是首帧发送许可；飞戈不会再单独补一条 ACK。
                        permit = true
                        // 官方 SDK：420/422 为 JPEG，需要逐帧 ACK；其余为 H.264，不等 ACK。
                        requiresFrameACK = p.isJPEG
                        if !p.isJPEG {
                            log("Erya H.264 no-ACK mode：已关闭逐帧门禁与视频接收超时")
                        }
                        lastReply = ProcessInfo.processInfo.systemUptime
                    }
                case .event(let json):
                    if json["ack"] != nil { permit = true }
                    if json["ack"] != nil || json["ver"] != nil { lastReply = ProcessInfo.processInfo.systemUptime }
                }
                condition.broadcast(); let failed = failure != nil; condition.unlock()
                if failed { return }
            }
        } catch { fail(error) }
    }
    private func fail(_ error: Error) {
        condition.lock(); if !closed && failure == nil { failure = error }; condition.broadcast(); condition.unlock()
    }
    private func checkLocked() throws {
        if closed { throw TailingError.closed }
        if let failure { throw failure }
        // 飞戈不回逐帧 ACK/心跳；发送持续进行时不能用接收超时判定断线。
        if requiresFrameACK && ProcessInfo.processInfo.systemUptime - lastReply > 12 { throw TailingError.timeout("Erya 等待仪表心跳或 ACK") }
    }
    func checkHealth() throws { condition.lock(); defer { condition.unlock() }; try checkLocked() }
    func waitWritable() throws {
        condition.lock(); defer { condition.unlock() }
        let deadline = Date().addingTimeInterval(12)
        while !permit {
            try checkLocked()
            if !condition.wait(until: deadline) { throw TailingError.timeout("Erya 等待图片 ACK") }
        }
        try checkLocked()
    }
    func send(_ jpeg: Data) throws {
        condition.lock()
        do { try checkLocked() } catch { condition.unlock(); throw error }
        guard permit, let socket = video else { condition.unlock(); throw TailingError.protocolFailure("Erya 未取得发送许可") }
        permit = requiresFrameACK ? false : true
        let elapsed = UInt32(truncatingIfNeeded: UInt64(max(0, ProcessInfo.processInfo.systemUptime - began) * 1000))
        frames += 1; let count = frames
        condition.unlock()
        try socket.write(EryaProtocol.jpeg(jpeg, milliseconds: elapsed))
        if count == 1 || count % 100 == 0 { log("Erya JPEG sent frame=\(count) bytes=\(jpeg.count)") }
    }
    func mediaParameters() -> EryaProtocol.Parameters? {
        condition.lock(); defer { condition.unlock() }; return parameters
    }
    func sendH264(_ data: Data) throws {
        condition.lock()
        do { try checkLocked() } catch { condition.unlock(); throw error }
        guard let socket = video, parameters?.isJPEG == false else {
            condition.unlock(); throw TailingError.protocolFailure("Erya 未进入 H.264 模式")
        }
        videoIndex &+= 1
        let index = videoIndex
        let elapsed = UInt32(truncatingIfNeeded: UInt64(max(0, ProcessInfo.processInfo.systemUptime - began) * 1000))
        frames += 1; let count = frames
        condition.unlock()
        try socket.write(EryaProtocol.h264(data, milliseconds: elapsed, index: index))
        if count == 1 || count % 100 == 0 { log("Erya H.264 sent frame=\(count) bytes=\(data.count) index=\(index)") }
    }
    func sendWidthHeight(width: Int, height: Int) throws {
        condition.lock()
        do { try checkLocked() } catch { condition.unlock(); throw error }
        guard let socket = video else { condition.unlock(); throw TailingError.protocolFailure("Erya 画面通道未连接") }
        condition.unlock()
        try socket.write(EryaProtocol.widthHeight(width: width, height: height))
    }
    func close() {
        condition.lock()
        guard !closed else { condition.unlock(); return }
        closed = true; let c = control, v = video; control = nil; video = nil; permit = false
        condition.broadcast(); condition.unlock()
        if let v { try? v.write(EryaProtocol.packet(5), timeout: 0.15); v.close() }
        c?.close()
    }
}
