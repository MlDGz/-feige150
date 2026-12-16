import Foundation

/// Stable IDs are saved independently of menu order. All added profiles await CarWithin road tests.
enum MotorcycleProfile: String, CaseIterable {
    case cfmoto700MT, cfmoto800MT, cfmoto675SRR, benelliTRK, vogeDS800X, zontes368E, zontes368G, zontes703RR, qjSRT550
    case kove625X, moriniXCape1200, kove450Rally, kove800X, shouqu, koveInstrument
    /// 飞戈 150：车机跑安卓，投屏走 Erya。
    case feige150

    enum Transport { case easyConn, yunmo, thinkerRide, shouqu, erya }
    var transport: Transport {
        switch self {
        case .koveInstrument, .feige150: return .erya
        case .shouqu: return .shouqu
        case .kove625X, .moriniXCape1200: return .yunmo
        case .kove450Rally, .kove800X: return .thinkerRide
        default: return .easyConn
        }
    }
    var title: String {
        let names: [Self: String] = [
            .cfmoto700MT: "春风 700MT-ADV", .cfmoto800MT: "春风 800MT", .cfmoto675SRR: "春风 675SRR",
            .benelliTRK: "贝纳利 TRK 502/702/702X", .vogeDS800X: "无极 DS800X", .zontes368E: "升仕 368E",
            .zontes368G: "升仕 368G", .zontes703RR: "升仕 703RR", .qjSRT550: "钱江 SRT550",
            .kove625X: "凯越 625X", .moriniXCape1200: "摩托莫里尼 X-Cape 1200",
            .kove450Rally: "凯越 450 Rally", .kove800X: "凯越 800X", .shouqu: "首驱 480×208", .koveInstrument: "凯越仪表",
            .feige150: "飞戈 150 Pro"
        ]
        return CWL(names[self]!)
    }
    var menuTitle: String { self == .shouqu || self == .feige150 ? title : title + CWL("（实验）") }
    var width: Int {
        switch self { case .shouqu: return 960; case .kove625X, .koveInstrument: return 640; case .moriniXCape1200: return 1024
        case .kove450Rally: return 1280; case .kove800X: return 600; case .feige150: return 480; default: return 1280 }
    }
    var height: Int {
        switch self { case .shouqu: return 416; case .kove625X, .koveInstrument: return 480; case .moriniXCape1200: return 464
        case .kove450Rally: return 640; case .kove800X: return 1024; case .feige150: return 640; default: return 720 }
    }
    var fps: Int { transport == .shouqu ? 5 : (transport == .yunmo || transport == .erya) ? 10 : 30 }
    var defaultAddress: String { self == .feige150 ? "192.168.1.1" : (transport == .yunmo ? "192.168.4.1" : "") }
    /// Erya 三条 TCP 通道：画面 / 控制 / 辅助（南方智行 ClientSocket 同时使用 11111 与 11114）。
    var eryaVideoPort: UInt16 { 11111 }
    var eryaControlPort: UInt16 { 11113 }
    var eryaAuxPort: UInt16 { 11114 }
    var byteCatBLE: Bool { self == .kove450Rally }
    var detail: String {
        switch transport {
        case .erya:
            if self == .feige150 { return CWL("Erya · H.264 · 画面跟随仪表尺寸 · TCP 11111 / 11113") }
            return CWL("Erya · JPEG · 目标 10 FPS · 尺寸由仪表协商")
        case .shouqu: return CWL("480×208 · JPEG · 目标 5 FPS · 仪表逐帧拉取")
        case .easyConn: return CWL("EasyConn / PXC · H.264 · 尺寸由仪表协商")
        case .yunmo: return CWL("Yunmo · JPEG · 目标 10 FPS · 尺寸由仪表协商")
        case .thinkerRide: return "ThinkerRide · H.264 · \(width)×\(height) · 30 FPS"
        }
    }
    var instructions: String {
        var text: String
        if self == .feige150 {
            text = CWL("飞戈 150 Pro 走 Erya 投屏。先用「南方智行」连接车机 Wi-Fi，连上后可以把南方智行划掉；车机热点和 11111/11113 端口不会因此关闭。然后点「启动 CarPlay」。不用时先在 CarWithin 停止 CarPlay。")
        } else if self == .shouqu {
            text = CWL("首驱 480×208 已收到实车投屏成功反馈。先让 iPhone 加入仪表 Wi-Fi，启动仪表互联页面，再在这里启动 CarPlay。声音沿用 iPhone 或蓝牙。")
        } else {
            text = CWL("此车型尚未通过 CarWithin 实车验证。先让 iPhone 加入仪表 Wi-Fi，启动仪表互联页面，再在这里启动 CarPlay。声音沿用 iPhone 或蓝牙。")
        }
        if self == .feige150 {
            text += "\n" + CWL("默认车机 192.168.1.1：画面 11111、控制 11113。11114 是官方 App 同时使用的第三条通道，当前只做端口自检，不参与投屏。南方智行只负责连接车机 Wi-Fi，连上后即可划掉；不要用退出南方智行或 Wi-Fi 断开判断投屏已停止。不用时先在 CarWithin 停止。启动后若长时间停在「正在连接」，先点下方「端口自检」确认三个端口，再导出诊断日志。")
        }
        if self == .koveInstrument {
            text += "\n" + CWL("适用于官方凯越 App 的 Wi-Fi 仪表方案，尚未确认具体车型。先手动加入仪表 Wi-Fi，IP 与端口按仪表二维码填写；默认画面端口 11111、控制端口 11113。仅支持 JPEG 420，暂不包含蓝牙配网、二维码扫描和车把控制。测试后请导出诊断日志，并反馈车型、仪表固件及官方 App 是否能投屏。")
        }
        if self == .shouqu {
            text += "\n" + CWL("在系统设置加入 DIRECT-WJMT_ 开头的仪表 Wi-Fi，并核对 Wi-Fi 预设。IP 留空尝试本机网段 .1，失败时填写仪表实际地址。首次先前台测试；480×208 是投屏区域，仪表英寸数尚待确认。")
        }
        if transport == .thinkerRide { text += "\n" + CWL("先扫描并选择自己的仪表蓝牙。连接会执行配对和投屏启停，请按仪表提示确认。") }
        if self == .kove450Rally { text += "\n" + CWL("连接过程中，在仪表上长按向上键开启投屏。") }
        if self == .cfmoto675SRR { text += "\n" + CWL("部分固件使用 Wi-Fi Direct；需先确认 iPhone 能加入仪表网络，不能保证所有固件可用。") }
        if self == .zontes368G || self == .zontes703RR || self == .kove800X { text += "\n" + CWL("上游仍有部分功能或车型兼容性未确认，车把控制尚未接入。") }
        return text
    }
    var pxcProfile: CfmotoProfile {
        .init(width: width, height: height, fps: 30, bitrate: 3_500_000, label: title, discoversEasyConn: true)
    }
}

/// 飞戈仪表实际屏幕尺寸（Erya 握手 OK 参数回报的宽×高）。
/// 23/24/25 款仪表尺寸不同：首次启动前探测一次并按车机地址记住，
/// 作为 CarPlay 渲染基准（再乘画面倍率），避免写死 480×640 在尺寸不同的仪表上缩放留黑边。
enum FeigePanelSize {
    private static let key = "feigePanelSize.v1"

    static func learned(for address: String) -> (width: Int, height: Int)? {
        guard !address.isEmpty,
              let table = UserDefaults.standard.dictionary(forKey: key) as? [String: String],
              let raw = table[address] else { return nil }
        let parts = raw.split(separator: "x").compactMap { Int($0) }
        guard parts.count == 2, parts[0] >= 64, parts[1] >= 64,
              parts[0] % 2 == 0, parts[1] % 2 == 0 else { return nil }
        return (parts[0], parts[1])
    }

    static func record(width: Int, height: Int, for address: String) {
        guard !address.isEmpty else { return }
        let w = width - width % 2, h = height - height % 2
        guard w >= 64, h >= 64 else { return }
        var table = (UserDefaults.standard.dictionary(forKey: key) as? [String: String]) ?? [:]
        guard table[address] != "\(w)x\(h)" else { return }
        table[address] = "\(w)x\(h)"
        UserDefaults.standard.set(table, forKey: key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
