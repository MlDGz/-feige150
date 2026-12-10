import AppIntents
import Foundation

/// 2.0：把「启动 / 停止投屏」暴露给快捷指令、Siri 和自动化。
/// 真正的执行仍落在 ReceiverViewController，这里只负责把命令送进去；
/// 冷启动时命令先写进 UserDefaults，由页面出现后消费。
enum CarWithinShortcutCommand: String {
    case start
    case stop

    static let notification = Notification.Name("CarWithinShortcutCommand")
    static let defaultsKey = "pendingShortcutCommand"
}

struct StartCarPlayIntent: AppIntent {
    static var title: LocalizedStringResource = LocalizedStringResource(
        "intent.start.title",
        defaultValue: "启动飞戈投屏"
    )
    static var description: IntentDescription = IntentDescription(
        LocalizedStringResource(
            "intent.start.desc",
            defaultValue: "启动 CarWithin 的 CarPlay 接收，并向飞戈仪表投屏。"
        )
    )
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            UserDefaults.standard.set(CarWithinShortcutCommand.start.rawValue,
                                      forKey: CarWithinShortcutCommand.defaultsKey)
            NotificationCenter.default.post(name: CarWithinShortcutCommand.notification,
                                            object: CarWithinShortcutCommand.start.rawValue)
        }
        return .result()
    }
}

struct StopCarPlayIntent: AppIntent {
    static var title: LocalizedStringResource = LocalizedStringResource(
        "intent.stop.title",
        defaultValue: "停止飞戈投屏"
    )
    static var description: IntentDescription = IntentDescription(
        LocalizedStringResource(
            "intent.stop.desc",
            defaultValue: "停止 CarWithin 的 CarPlay 接收和仪表投屏。"
        )
    )
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            UserDefaults.standard.set(CarWithinShortcutCommand.stop.rawValue,
                                      forKey: CarWithinShortcutCommand.defaultsKey)
            NotificationCenter.default.post(name: CarWithinShortcutCommand.notification,
                                            object: CarWithinShortcutCommand.stop.rawValue)
        }
        return .result()
    }
}

/// 让两个动作出现在「快捷指令」的 App 快捷指令区，并支持 Siri 直接说。
struct CarWithinAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartCarPlayIntent(),
            phrases: [
                "用\(.applicationName)启动投屏",
                "启动\(.applicationName)投屏",
                "\(.applicationName)开始投屏"
            ],
            shortTitle: LocalizedStringResource("shortcut.start", defaultValue: "启动投屏"),
            systemImageName: "play.circle.fill"
        )
        AppShortcut(
            intent: StopCarPlayIntent(),
            phrases: [
                "用\(.applicationName)停止投屏",
                "\(.applicationName)关闭投屏"
            ],
            shortTitle: LocalizedStringResource("shortcut.stop", defaultValue: "停止投屏"),
            systemImageName: "stop.circle.fill"
        )
    }
}
