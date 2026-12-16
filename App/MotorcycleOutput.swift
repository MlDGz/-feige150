import Accelerate
import CoreImage
import Foundation
import ImageIO
import VideoToolbox

final class MotorcycleOutput {
    private let queue: DispatchQueue
    private var session: Session?

    init(name: String = "cfmoto") {
        queue = DispatchQueue(label: "CarWithin.\(name)", qos: .userInitiated)
    }

    deinit { stop() }

    func start(localAddress: String, targetAddress: String, device: UUID?, profile: MotorcycleProfile,
               eryaVideoPort: UInt16 = 11111, eryaControlPort: UInt16 = 11113,
               onState: @escaping (String) -> Void, onLog: @escaping (String) -> Void,
               requestKeyframe: @escaping () -> Void, onFailure: @escaping (String) -> Void,
               onNegotiatedSize: ((Int, Int) -> Void)? = nil) {
        stop()
        let next = Session(queue: queue, localAddress: localAddress, targetAddress: targetAddress,
                           device: device, profile: profile, eryaVideoPort: eryaVideoPort, eryaControlPort: eryaControlPort,
                           onState: onState, onLog: onLog, requestKeyframe: requestKeyframe, onFailure: onFailure,
                           onNegotiatedSize: onNegotiatedSize)
        session = next
        next.start()
    }

    func append(_ data: Data, codec: VideoCodec, keyframe: Bool) {
        guard codec == .h264 else { return }
        session?.append(data, keyframe: keyframe)
    }

    func stop() {
        guard let previous = session else { return }
        session = nil
        previous.cancel()
        queue.async { previous.close() }
    }

    private final class Session: @unchecked Sendable {
        let queue: DispatchQueue
        let profile: MotorcycleProfile
        let onState: (String) -> Void
        let onLog: (String) -> Void
        let requestKeyframe: () -> Void
        let onFailure: (String) -> Void
        let onNegotiatedSize: ((Int, Int) -> Void)?
        private let lock = NSLock()
        private var cancelled = false
        private var acceptingFrames = true
        private var queued = 0
        private var skipping = false
        private var decoded: CVPixelBuffer?
        private var decodeError: Error?
        private var encoded: Result<H264EncodedFrame, Error>?

        private var encodeWidth: Int
        private var encodeHeight: Int
        private var encodeBitrate: Int
        private var outputFPS: Int
        private var eryaH264 = false
        private var erya: EryaConnection?
        private let eryaVideoPort: UInt16
        private let eryaControlPort: UInt16
        private let yunmo: YunmoConnection?
        private let thinker: ThinkerRideConnection?
        private let shouqu: ShouquConnection?
        private let localAddress: String
        private let targetAddress: String
        private let device: UUID?
        private var decoder: TailingH264Decoder?
        private var encoder: H264Encoder?
        private var parameters = VideoParameterSets(codec: .h264)
        private var waitingForIDR = true
        private var latest: CVPixelBuffer?
        private lazy var compositor = CIContext(options: [.cacheIntermediates: false])
        private var lastKeyframe = -Double.infinity
        private var lastCodecFailure = -Double.infinity
        private var realJPEGFrames = 0
        private var realH264Frames = 0
        private var placeholderPixelBuffer: CVPixelBuffer?
        private var status = ""

        init(queue: DispatchQueue, localAddress: String, targetAddress: String, device: UUID?,
             profile: MotorcycleProfile, eryaVideoPort: UInt16, eryaControlPort: UInt16, onState: @escaping (String) -> Void, onLog: @escaping (String) -> Void,
             requestKeyframe: @escaping () -> Void, onFailure: @escaping (String) -> Void, onNegotiatedSize: ((Int, Int) -> Void)? = nil) {
            self.queue = queue
            self.eryaVideoPort = eryaVideoPort; self.eryaControlPort = eryaControlPort
            self.erya = profile.transport == .erya ? EryaConnection(log: onLog) : nil
            self.profile = profile
            self.encodeWidth = profile.width
            self.encodeHeight = profile.height
            self.encodeBitrate = profile.width * profile.height * 3
            self.outputFPS = profile.fps
            self.localAddress = localAddress; self.targetAddress = targetAddress; self.device = device
            self.yunmo = profile.transport == .yunmo ? YunmoConnection(log: onLog) : nil
            self.thinker = profile.transport == .thinkerRide ? ThinkerRideConnection(profile: profile, log: onLog) : nil
            self.shouqu = profile.transport == .shouqu ? ShouquConnection(local: localAddress, target: targetAddress, log: onLog) : nil
            self.onState = onState
            self.onLog = onLog
            self.requestKeyframe = requestKeyframe
            self.onFailure = onFailure
            self.onNegotiatedSize = onNegotiatedSize
        }

        func start() {
            report("正在连接\(profile.title)仪表…")
            DispatchQueue.global(qos: .userInitiated).async { [self] in
                do {
                    let size: (Int, Int)
                    if let erya { size = try erya.start(local: localAddress, target: targetAddress, videoPort: eryaVideoPort, controlPort: eryaControlPort) }
                    else if let shouqu { size = try shouqu.start() }
                    else if let yunmo { size = try yunmo.start(local: localAddress, target: targetAddress) }
                    else if let thinker, let device { size = try thinker.start(local: localAddress, target: targetAddress, device: device) }
                    else { throw ConfigurationError(CWL("请先扫描并选择仪表蓝牙。")) }
                    guard active else { return }
                    encodeWidth = size.0; encodeHeight = size.1
                    onNegotiatedSize?(size.0, size.1)
                    var first = true
                    var nextFrame = ProcessInfo.processInfo.systemUptime
                    var placeholderJPEG: Data?
                    var nextPlaceholder = ProcessInfo.processInfo.systemUptime
                    var nextHeartbeat = ProcessInfo.processInfo.systemUptime
                    if let erya, let negotiated = erya.mediaParameters() {
                        eryaH264 = !negotiated.isJPEG
                        if eryaH264 {
                            encodeBitrate = negotiated.bitrateBPS > 0 ? negotiated.bitrateBPS : 3_000_000
                            outputFPS = max(1, negotiated.frameRate)
                            try erya.sendWidthHeight(width: size.0, height: size.1)
                            nextHeartbeat = ProcessInfo.processInfo.systemUptime + 2
                            onLog("Erya 按仪表协商切换 H.264 · \(size.0)×\(size.1) · \(outputFPS) FPS · \(encodeBitrate / 1000) kbps")
                        } else {
                            outputFPS = 10
                        }
                    }
                    nextFrame = ProcessInfo.processInfo.systemUptime + 1.0 / Double(outputFPS)
                    report("仪表已连接，等待 CarPlay 画面…")
                    while active {
                        try erya?.checkHealth(); try yunmo?.checkHealth(); try thinker?.checkHealth(); try shouqu?.checkHealth()
                        let now = ProcessInfo.processInfo.systemUptime
                        // 心跳/健康检查：官方 ScreenRecorder 首帧后每 2 秒发送 WIDTH_HEIGHT（功能 6）。
                        // JPEG 与 H.264 模式都保持这条心跳，防止车机把静默控制通道判为失联。
                        if let erya, now >= nextHeartbeat {
                            try erya.sendWidthHeight(width: encodeWidth, height: encodeHeight)
                            nextHeartbeat = now + 2
                        }
                        let ready = queue.sync { latest != nil }
                        if !ready {
                            // CarPlay 从认证到出画要 3–8 秒，飞戈这类车机收不到帧就会主动断开。
                            // 出画之前按 200ms（5 FPS）节奏补发同尺寸、同编码的占位帧保活，
                            // 与 CarWithin-feige150（gcjer）实测有效的节奏一致。
                            guard let erya else { Thread.sleep(forTimeInterval: 0.05); continue }
                            guard now >= nextPlaceholder else { Thread.sleep(forTimeInterval: 0.05); continue }
                            nextPlaceholder = now + 0.2
                            if eryaH264 {
                                guard let data = try queue.sync(execute: { try placeholderH264(at: now) }) else { continue }
                                try erya.waitWritable()
                                try erya.sendH264(data)
                                onLog("已发送 CarPlay H.264 占位帧保活 · \(encodeWidth)×\(encodeHeight) · \(data.count) bytes")
                                report("等待 CarPlay 画面 · H.264 占位帧保活 · \(encodeWidth)×\(encodeHeight)")
                            } else {
                                if placeholderJPEG == nil {
                                    placeholderJPEG = try Session.placeholderFrame(width: encodeWidth, height: encodeHeight)
                                }
                                if let placeholderJPEG {
                                    try erya.waitWritable()
                                    try erya.send(placeholderJPEG)
                                    onLog("已发送 CarPlay 占位帧保活 · \(encodeWidth)×\(encodeHeight) · \(placeholderJPEG.count) bytes")
                                    report("等待 CarPlay 画面 · 占位帧保活 · \(encodeWidth)×\(encodeHeight)")
                                }
                            }
                            continue
                        }
                        let remaining = nextFrame - ProcessInfo.processInfo.systemUptime
                        if remaining > 0 { Thread.sleep(forTimeInterval: min(remaining, 0.04)); continue }
                        nextFrame = ProcessInfo.processInfo.systemUptime + 1.0 / Double(outputFPS)
                        guard active else { break }
                        if let erya, eryaH264 {
                            try erya.waitWritable()
                            let result = queue.sync { () -> H264EncodedFrame? in
                                guard active, let image = latest else { return nil }
                                return encode(image, at: ProcessInfo.processInfo.systemUptime,
                                              forceKeyframe: first || ProcessInfo.processInfo.systemUptime - lastKeyframe >= 1)
                            }
                            guard let result else { continue }
                            try erya.sendH264(result.data)
                            first = false
                            realH264Frames += 1
                            if realH264Frames == 1 || realH264Frames % 100 == 0 {
                                onLog("飞戈已发送真实 CarPlay H.264 画面 frame=\(realH264Frames) bytes=\(result.data.count)")
                            }
                            report("正在投屏 · \(encodeWidth)×\(encodeHeight) · H.264 · \(outputFPS) FPS")
                            continue
                        }
                        if yunmo != nil || shouqu != nil || erya != nil {
                            try yunmo?.waitWritable(); try erya?.waitWritable()
                            var sentQuality: Double?
                            let jpeg: Data? = try queue.sync {
                                guard active, let image = latest else { return nil }
                                let fitted = try fittedImage(image)
                                if profile == .feige150 {
                                    // 飞戈 JPEG 固件按 48 KiB 软上限逐档降质量，68 KiB 硬上限兜底。
                                    var fallback: Data?
                                    for quality in [0.6, 0.55, 0.5, 0.45, 0.42] {
                                        guard let data = compositor.jpegRepresentation(of: CIImage(cvPixelBuffer: fitted),
                                            colorSpace: CGColorSpaceCreateDeviceRGB(), options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: quality]) else { continue }
                                        fallback = data
                                        sentQuality = quality
                                        if data.count <= 48 * 1024 { return data }
                                    }
                                    if let fallback, fallback.count <= 68 * 1024 { return fallback }
                                    return nil
                                }
                                let qualities: [Double] = shouqu == nil ? [0.6] : [0.65, 0.5, 0.35, 0.2]
                                for quality in qualities {
                                    if let data = compositor.jpegRepresentation(of: CIImage(cvPixelBuffer: fitted),
                                        colorSpace: CGColorSpaceCreateDeviceRGB(), options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: quality]),
                                       shouqu == nil || data.count <= ShouquProtocol.maximumJPEGBytes { return data }
                                }
                                return nil
                            }
                            guard let jpeg else { continue }
                            try erya?.send(jpeg); try yunmo?.send(jpeg); try shouqu?.send(jpeg)
                            if erya != nil {
                                realJPEGFrames += 1
                                if realJPEGFrames == 1 || realJPEGFrames % 100 == 0 {
                                    onLog("飞戈已发送真实 CarPlay JPEG 画面 frame=\(realJPEGFrames) bytes=\(jpeg.count) q=\(sentQuality.map { String(format: "%.2f", $0) } ?? "?")")
                                }
                            }
                            report("正在投屏 · \(encodeWidth)×\(encodeHeight) · JPEG · \(outputFPS) FPS")
                            continue
                        }
                        let result = queue.sync { () -> H264EncodedFrame? in
                            guard active, let image = latest else { return nil }
                            return encode(image, at: ProcessInfo.processInfo.systemUptime, forceKeyframe: first)
                        }
                        guard let result else {
                            // 仪表已经拉帧，这里保留请求，等一帧可编码画面用关键帧补上。
                            var recovered: H264EncodedFrame?
                            for _ in 0..<20 where active && recovered == nil {
                                Thread.sleep(forTimeInterval: 0.05)
                                recovered = queue.sync {
                                    guard let image = latest else { return nil }
                                    return encode(image, at: ProcessInfo.processInfo.systemUptime, forceKeyframe: true)
                                }
                            }
                            guard let recovered else { throw TailingError.timeout("等待 H.264 编码画面") }
                            try thinker?.send(recovered.data)
                            first = false
                            report("正在投屏 · \(encodeWidth)×\(encodeHeight) · H.264")
                            continue
                        }
                        try thinker?.send(result.data)
                        first = false
                        report("正在投屏 · \(encodeWidth)×\(encodeHeight) · H.264")
                    }
                } catch {
                    if active {
                        let message = "\(profile.title)输出中断：\(error.localizedDescription)"
                        onLog(message)
                        report("\(profile.title)连接失败：\(error.localizedDescription)")
                        onFailure(message)
                    }
                }
                erya?.close(); yunmo?.close(); thinker?.close(); shouqu?.close()
                queue.async { [self] in close() }
            }
        }

        private static func placeholderFrame(width: Int, height: Int) throws -> Data {
            let bounds = CGRect(x: 0, y: 0, width: max(width, 1), height: max(height, 1))
            let image = CIImage(color: CIColor(red: 0.05, green: 0.05, blue: 0.06)).cropped(to: bounds)
            let context = CIContext(options: [.useSoftwareRenderer: true])
            guard let data = context.jpegRepresentation(of: image, colorSpace: CGColorSpaceCreateDeviceRGB(),
                options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.3]) else {
                throw TailingError.protocolFailure(CWL("无法生成占位帧"))
            }
            return data
        }

        private func placeholderH264(at now: Double) throws -> Data? {
            if placeholderPixelBuffer == nil {
                var buffer: CVPixelBuffer?
                let status = CVPixelBufferCreate(kCFAllocatorDefault, encodeWidth, encodeHeight, kCVPixelFormatType_32BGRA,
                                                 [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
                guard status == kCVReturnSuccess, let buffer else {
                    throw TailingError.protocolFailure("无法分配 H.264 占位帧（\(status)）")
                }
                let bounds = CGRect(x: 0, y: 0, width: encodeWidth, height: encodeHeight)
                compositor.render(CIImage(color: .black).cropped(to: bounds), to: buffer,
                                  bounds: bounds, colorSpace: CGColorSpaceCreateDeviceRGB())
                placeholderPixelBuffer = buffer
            }
            guard let buffer = placeholderPixelBuffer else { return nil }
            return encode(buffer, at: now, forceKeyframe: true)?.data
        }

        private var active: Bool { lock.withLock { !cancelled } }

        func cancel() { lock.withLock { cancelled = true }; erya?.close(); yunmo?.close(); thinker?.close(); shouqu?.close() }

        func append(_ data: Data, keyframe: Bool) {
            let (accepted, needsKeyframe) = lock.withLock {
                guard !cancelled, acceptingFrames else { return (false, false) }
                if queued >= 6 {
                    let request = !skipping
                    skipping = true
                    return (false, request)
                }
                guard !skipping || keyframe else { return (false, false) }
                skipping = false
                queued += 1
                return (true, false)
            }
            if needsKeyframe { requestKeyframe() }
            guard accepted else { return }
            queue.async { [self] in
                defer { lock.withLock { queued -= 1 } }
                guard lock.withLock({ !cancelled && acceptingFrames }) else { return }
                decode(data, keyframe: keyframe)
            }
        }

        private func decode(_ data: Data, keyframe: Bool) {
            autoreleasepool {
            do {
                var picture: [Data] = []
                for unit in try AnnexB.units(in: data) {
                    if VideoCodec.h264.parameterSet(unit) != nil {
                        if parameters.absorb(unit) { waitingForIDR = true }
                    } else { picture.append(unit) }
                }
                if waitingForIDR {
                    guard parameters.isComplete, keyframe, !picture.isEmpty else { return }
                    guard ProcessInfo.processInfo.systemUptime - lastCodecFailure >= 0.5 else {
                        requestKeyframe()
                        return
                    }
                    decoder?.invalidate()
                    decoder = try TailingH264Decoder(configuration: parameters.decoderConfigurationRecord(),
                        output: { [weak self] image in
                            guard let self else { return }
                            self.lock.withLock { self.decoded = image }
                        }, failure: { [weak self] error in
                            guard let self else { return }
                            self.lock.withLock { self.decodeError = error }
                        })
                    waitingForIDR = false
                }
                guard let decoder, !picture.isEmpty else { return }
                try decoder.decode(AnnexB.lengthPrefixed(picture),
                    presentationTimeMicroseconds: Int64(ProcessInfo.processInfo.systemUptime * 1_000_000), isKeyframe: keyframe)
                decoder.waitForFrames()
                let (image, error) = lock.withLock {
                    defer { decoded = nil; decodeError = nil }
                    return (decoded, decodeError)
                }
                if let error { throw error }
                if let image { latest = image }
            } catch {
                decoder?.invalidate()
                decoder = nil
                lock.withLock { decoded = nil; decodeError = nil }
                waitingForIDR = true
                logCodecFailure("解码", error)
                requestKeyframe()
            }
            }
        }

        private func encode(_ image: CVPixelBuffer, at now: Double, forceKeyframe: Bool) -> H264EncodedFrame? {
            return autoreleasepool {
            do {
                if encoder == nil {
                    guard now - lastCodecFailure >= 0.5 else { return nil }
                    encoder = try H264Encoder(width: encodeWidth, height: encodeHeight,
                                              fps: outputFPS, bitrate: encodeBitrate) { [weak self] result in
                        guard let self else { return }
                        self.lock.withLock { self.encoded = result }
                    }
                    lastKeyframe = -.infinity
                }
                guard let encoder else { return nil }
                let stamp = CMTime(seconds: now, preferredTimescale: 1_000_000)
                try encoder.encode(try fittedImage(image), presentationTime: stamp,
                                   forceKeyframe: forceKeyframe || now - lastKeyframe >= 1)
                encoder.complete()
                let result = lock.withLock {
                    defer { encoded = nil }
                    return encoded
                }
                let frame = try result?.get()
                if frame?.isKeyframe == true { lastKeyframe = now }
                return frame
            } catch H264EncoderError.frameDropped {
                return nil
            } catch {
                encoder?.invalidate()
                encoder = nil
                lastKeyframe = -.infinity
                lock.withLock { encoded = nil }
                logCodecFailure("编码", error)
                return nil
            }
            }
        }

        /// 2.0：缩放目标缓冲改为固定池轮转。原先每帧 CVPixelBufferCreate 一块 1.2 MB 的
        /// BGRA IOSurface，30 FPS 就是每秒 36 MB 反复申请释放，iOS 侧回收不及时会把
        /// videocodecd 的 IOSurface 池撑爆（实机诊断里到过 3.9 GB），最终整机内存耗尽被 Jetsam。
        private var scaledPool: [CVPixelBuffer] = []
        private var scaledPoolIndex = 0

        private func fittedImage(_ image: CVPixelBuffer) throws -> CVPixelBuffer {
            let width = encodeWidth, height = encodeHeight
            if scaledPool.isEmpty
                || CVPixelBufferGetWidth(scaledPool[0]) != width
                || CVPixelBufferGetHeight(scaledPool[0]) != height {
                scaledPool.removeAll()
                for _ in 0..<2 {
                    var made: CVPixelBuffer?
                    let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA,
                                                     [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &made)
                    guard status == kCVReturnSuccess, let created = made else {
                        scaledPool.removeAll()
                        throw ConfigurationError("无法分配\(profile.title)缩放画面（\(status)）")
                    }
                    scaledPool.append(created)
                }
                scaledPoolIndex = 0
            }
            // 编码在本队列上同步完成后才复用，两块轮转足够，不会覆盖正在编码的帧。
            let buffer = scaledPool[scaledPoolIndex]
            scaledPoolIndex = (scaledPoolIndex + 1) % scaledPool.count

            // 2.0(18)：彻底移除热路径里的 CoreImage。实测 1.4×（每帧都走 CI 缩放）时内存
            // 每秒涨 40 MB，1×（帧直通、不走 CI）时 5 分钟才涨 300 MB；且解码不出新画的那
            // 一分钟内存几乎不动（1200 帧只涨 40 MB）。改用 Accelerate/vImage 直接在像素
            // 缓冲上缩放：纯 C 接口，不经过 ObjC/CIContext，没有中间纹理、没有自动释放对象。
            CVPixelBufferLockBaseAddress(image, .readOnly)
            CVPixelBufferLockBaseAddress(buffer, [])
            defer {
                CVPixelBufferUnlockBaseAddress(buffer, [])
                CVPixelBufferUnlockBaseAddress(image, .readOnly)
            }
            guard let srcBase = CVPixelBufferGetBaseAddress(image),
                  let dstBase = CVPixelBufferGetBaseAddress(buffer) else {
                throw ConfigurationError("\(profile.title)画面缓冲不可用")
            }
            let srcWidth = CVPixelBufferGetWidth(image), srcHeight = CVPixelBufferGetHeight(image)
            let srcRow = CVPixelBufferGetBytesPerRow(image), dstRow = CVPixelBufferGetBytesPerRow(buffer)

            if srcWidth == width, srcHeight == height {
                let copyBytes = min(srcRow, dstRow)
                for row in 0..<height {
                    memcpy(dstBase + row * dstRow, srcBase + row * srcRow, copyBytes)
                }
                return buffer
            }
            for row in 0..<height { memset(dstBase + row * dstRow, 0, dstRow) }
            let scale = min(Double(width) / Double(srcWidth), Double(height) / Double(srcHeight))
            let scaledWidth = max(1, min(width, Int((Double(srcWidth) * scale).rounded())))
            let scaledHeight = max(1, min(height, Int((Double(srcHeight) * scale).rounded())))
            let x0 = (width - scaledWidth) / 2, y0 = (height - scaledHeight) / 2
            var source = vImage_Buffer(data: srcBase, height: vImagePixelCount(srcHeight),
                                       width: vImagePixelCount(srcWidth), rowBytes: srcRow)
            var target = vImage_Buffer(data: dstBase + y0 * dstRow + x0 * 4, height: vImagePixelCount(scaledHeight),
                                       width: vImagePixelCount(scaledWidth), rowBytes: dstRow)
            let status = vImageScale_ARGB8888(&source, &target, nil, vImage_Flags(kvImageHighQualityResampling))
            guard status == kvImageNoError else {
                throw ConfigurationError("\(profile.title)缩放画面失败（\(status)）")
            }
            return buffer
        }

        private func logCodecFailure(_ stage: String, _ error: Error) {
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastCodecFailure > 4 { onLog("\(profile.title)\(stage)恢复：\(error.localizedDescription)") }
            lastCodecFailure = now
        }

        private func report(_ message: String) {
            guard active, message != status else { return }
            status = message
            DispatchQueue.main.async { [weak self] in
                guard let self, self.active else { return }
                self.onState(message)
            }
        }

        func close() {
            scaledPool.removeAll(); scaledPoolIndex = 0
            lock.withLock { acceptingFrames = false }
            erya?.close(); yunmo?.close(); thinker?.close(); shouqu?.close()
            decoder?.invalidate()
            decoder = nil
            encoder?.invalidate()
            encoder = nil
            latest = nil
            placeholderPixelBuffer = nil
        }
    }
}
