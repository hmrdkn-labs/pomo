import PomoUI
import SwiftUI

/// Everything SwiftUI shows for Pomo: Settings, Statistics and the menus around the Timer menu. The panel, its menu
/// bar item, the Pomo window and the Timer menu are the app delegate's.
public struct PomoScenes: Scene {
    var app: PomoAppDelegate

    public init(app: PomoAppDelegate) { self.app = app }

    private var env: AppEnvironment { app.env }

    public var body: some Scene {
        Settings { SettingsView(env: env) }
            .commands { PomoCommands(app: app) }

        Window("Statistics", id: "stats") { StatsView(stats: env.stats, timer: env.timer) }
            // High enough for two lines of label and the agent's name in a block of 25 minutes, in a usual week.
            .defaultSize(width: 780, height: 640)
            .windowResizability(.contentMinSize)
            // Its own menu item would open it behind the app in front; the one in `PomoCommands` does not.
            .commandsRemoved()
            .closedAtLaunch()
    }
}

private extension Scene {
    /// SwiftUI may open a `Window` by itself when the app starts.
    func closedAtLaunch() -> some Scene {
        if #available(macOS 15, *) { return defaultLaunchBehavior(.suppressed).restorationBehavior(.disabled) }
        return self
    }
}

struct PomoCommands: Commands {
    var app: PomoAppDelegate
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some Commands {
        let _ = app.adopt(statistics: { openWindow(id: PomoAppDelegate.statisticsId) }, settings: { openSettings() })
        // With nothing in place of "New", SwiftUI leaves out the whole File menu, and ⌘W with it.
        CommandGroup(replacing: .newItem) {
            Button("Open Pomo Window") { app.openPomoWindow() }
        }
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { app.openSettings() }.keyboardShortcut(",")
        }
        CommandGroup(before: .windowList) {
            Button("Statistics") { app.openStatistics() }.keyboardShortcut("y")
        }
    }
}
