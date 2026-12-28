import AppKit
import PomoMacKit
import PomoUI
import SwiftUI

/// PomoDrive <defaults suite> first|later|pictures [folder] [--real]
///
/// Runs Pomo's own scenes with a timer in this process, its own settings and no hot keys, then sends it keys or draws
/// it. It always ends by itself. With `--real` macOS decides which window has the keys, which needs an unlocked Mac and
/// takes the keyboard for half a minute; without it `KeyStandIn` does.
@main
struct PomoDriveApp: App {
    @NSApplicationDelegateAdaptor(PomoAppDelegate.self) private var app

    @MainActor private static let daemon = FakeTimer()
    @MainActor private static var started = false

    init() {
        // On another thread, because a hang would be on the main one.
        DispatchQueue.global().asyncAfter(deadline: .now() + 55) {
            print("FAILED to end within 55 seconds")
            fflush(stdout)
            _exit(3)
        }
        if CGSessionCopyCurrentDictionary() == nil {
            print("skipped everything: no window server")
            exit(0)
        }
        if !CommandLine.arguments.contains("--real") { KeyStandIn.turnOn() }
        let suite = CommandLine.arguments.dropFirst().first ?? "pomo-drive"
        let daemon = Self.daemon
        PomoAppDelegate.makeEnvironment = {
            AppEnvironment(
                launcher: DaemonLauncher(home: URL(fileURLWithPath: "/nonexistent/pomo-drive")),
                defaults: UserDefaults(suiteName: suite)!, api: daemon, hotKeys: NoHotKeys())
        }
    }

    var body: some Scene {
        let _ = Self.start(app)
        PomoScenes(app: app)
    }

    @MainActor private static func start(_ app: PomoAppDelegate) {
        guard !started else { return }
        started = true
        let arguments = CommandLine.arguments
        let folder = arguments.count > 3 && !arguments[3].hasPrefix("-") ? URL(fileURLWithPath: arguments[3], isDirectory: true) : nil
        if let folder { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        Task {
            while app.menuBar == nil { try? await Task.sleep(for: .milliseconds(20)) }
            switch arguments.dropFirst(2).first {
            case "first": await Drive(app: app, daemon: daemon, pictures: folder).firstLaunch()
            case "later": await Drive(app: app, daemon: daemon, pictures: folder).laterLaunch()
            case "pictures": if let folder { await Gallery(app: app, daemon: daemon, folder: folder).draw() }
            default: Drive.say("FAILED: say first, later or pictures")
            }
            Drive.say("end")
            exit(0)
        }
    }
}

/// Takes nothing from the system: ⌃⌥⌘P stays with the real Pomo.
@MainActor
private final class NoHotKeys: HotKeyRegistering {
    func register(_ action: ShortcutAction, combo: KeyCombo) throws {}
    func unregister(_ action: ShortcutAction) {}
}
