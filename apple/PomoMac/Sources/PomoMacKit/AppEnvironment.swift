import AppKit
import Observation
import PomoUI
import SwiftUI

@MainActor
public final class AppEnvironment {
    public let settings: PomoSettings
    public let launcher: DaemonLauncher
    public let notifier = Notifier()
    public let timer: TimerViewModel
    public let stats: StatsViewModel
    public let devices: DevicesViewModel
    public private(set) var shortcuts: ShortcutsModel!
    let defaults: UserDefaults

    /// `api` and `hotKeys` stand in for the Daemon and for the system's hot keys in tests.
    public init(
        launcher: DaemonLauncher = DaemonLauncher(), defaults: UserDefaults = .standard,
        api: (any PomoAPI & DevicesAPI)? = nil, hotKeys: (any HotKeyRegistering)? = nil
    ) {
        self.launcher = launcher
        self.defaults = defaults
        let settings = PomoSettings(defaults: defaults)
        self.settings = settings
        let connector: @Sendable () async throws -> any PomoAPI & DevicesAPI = {
            if let api { return api }
            return try await launcher.connect()
        }
        timer = TimerViewModel(settings: settings, connector: connector)
        stats = StatsViewModel(connector: connector)
        devices = DevicesViewModel(connector: connector)
        timer.onWillStart = { [notifier] in notifier.requestAuthorizationIfNeeded() }
        timer.onBlockEnd = { [notifier] notice in
            notifier.blockEnded(notice)
            AccessibilityNotification.Announcement("\(notice.kind.title) finished").post()
        }
        let hotKeys = hotKeys ?? CarbonHotKeys { [weak timer] action in
            guard let timer else { return }
            switch action {
            case .toggle: Task { await timer.togglePause() }
            case .skip: Task { await timer.skip() }
            }
        }
        shortcuts = ShortcutsModel(store: ShortcutStore(defaults: defaults), registrar: hotKeys)
        timer.connect()
    }

    /// The Dock icon is off by default: the app runs as an accessory (menu bar only).
    public func applyDockPolicy() {
        let policy: NSApplication.ActivationPolicy = settings.showDockIcon ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        let front = NSApp.keyWindow
        NSApp.setActivationPolicy(policy)
        // Losing the Dock icon also sends the app's windows behind the others, with the switch he just used.
        guard let front else { return }
        NSApp.activate(ignoringOtherApps: true)
        front.makeKeyAndOrderFront(nil)
    }
}
