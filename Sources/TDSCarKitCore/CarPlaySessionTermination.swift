import Foundation

/// Receiver-initiated RTSP teardown sent before the iAP2 accessory endpoint is destroyed.
/// Closing AirPlay first lets iOS clear the active CarPlay session instead of keeping a stale
/// session that blocks the next wireless reconnect.
public enum CarPlaySessionTermination {
    public static func request(target: String, cseq: Int) -> Data {
        let requestTarget = target.isEmpty ? "*" : target
        let header = "TEARDOWN \(requestTarget) RTSP/1.0\r\nCSeq: \(max(1, cseq))\r\n\r\n"
        return Data(header.utf8)
    }
}
