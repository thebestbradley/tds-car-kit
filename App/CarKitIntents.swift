// SPDX-License-Identifier: GPL-3.0-or-later
import AppIntents
import Foundation

/// Commands that Shortcuts (or Siri) can send to the running app.
enum CarKitCommands {
    enum Command: String { case start, reconnect, pause, stop }
    static let notification = Notification.Name("TDSCarKitCommand")
    /// Set when a command arrives before the main screen is ready.
    static var pending: Command?
    static func request(_ command: Command) {
        pending = command
        NotificationCenter.default.post(name: notification, object: command.rawValue)
    }
}

struct StartCarKitIntent: AppIntent {
    static var title: LocalizedStringResource = "Start TDS Car Kit"
    static var description = IntentDescription("On iPad, starts the CarPlay display. On iPhone, connects CarPlay to your iPad (reconnects if it is already connected).")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        CarKitCommands.request(.start)
        return .result()
    }
}

struct ReconnectCarKitIntent: AppIntent {
    static var title: LocalizedStringResource = "Reconnect TDS Car Kit"
    static var description = IntentDescription("Restarts the CarPlay connection if the picture froze or dropped.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        CarKitCommands.request(.reconnect)
        return .result()
    }
}

struct PauseCarKitIntent: AppIntent {
    static var title: LocalizedStringResource = "Pause TDS Car Kit"
    static var description = IntentDescription("Pauses CarPlay on both devices. Run Start TDS Car Kit to resume.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        CarKitCommands.request(.pause)
        return .result()
    }
}

struct StopCarKitIntent: AppIntent {
    static var title: LocalizedStringResource = "Stop TDS Car Kit"
    static var description = IntentDescription("Turns CarPlay off on both devices. Nothing starts by itself until you run Start TDS Car Kit or tap Start.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        CarKitCommands.request(.stop)
        return .result()
    }
}

struct CarKitShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartCarKitIntent(), phrases: ["Start \(.applicationName)", "Connect \(.applicationName)"])
        AppShortcut(intent: ReconnectCarKitIntent(), phrases: ["Reconnect \(.applicationName)"])
        AppShortcut(intent: PauseCarKitIntent(), phrases: ["Pause \(.applicationName)"])
        AppShortcut(intent: StopCarKitIntent(), phrases: ["Stop \(.applicationName)"])
    }
}
