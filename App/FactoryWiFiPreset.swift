import Foundation

/// Built-in Wi-Fi preset. CI injects the password from a GitHub Secret before generating
/// the Xcode project; the public source repository intentionally contains no password.
enum FactoryWiFiPreset {
    static let ssid = "kt_ap_00B868"
    static let password = ""
    static let channel: UInt8 = 36
    static let isOpen = false
}
