import Foundation
import Observation
import PomoKit
import PomoLive
import PomoUI
import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

/// Everything that exists once the Core is open.
@MainActor
final class Services {
    let engine: PomoEngine
    let timer: TimerViewModel
    let stats: StatsViewModel
    let devices: DevicesViewModel
    let sync: SyncCoordinator

    init(engine: PomoEngine, settings: PomoSettings) {
        let api = engine.api
        self.engine = engine
        self.timer = TimerViewModel(settings: settings, connector: { api })
        self.stats = StatsViewModel(connector: { api })
        self.devices = DevicesViewModel(connector: { api })
        self.sync = SyncCoordinator(runner: api)
    }
}

/// Owns the in-process Core and what shows the Timer outside the app: the mirror runs after every state change (a local
/// Command, an event synced from another Device, a block ending, the app returning to the foreground). `start` is for
/// the screens; `perform` also works when the system started the app only for a button on the Lock Screen.
@MainActor @Observable
final class AppModel {
    enum Phase: Equatable { case starting, ready, failed(String) }

    private(set) var phase: Phase = .starting
    private(set) var services: Services?
    let settings = PomoSettings()

    @ObservationIgnored private let host: EngineHost
    @ObservationIgnored private let mirror: TimerMirror
    @ObservationIgnored private let notificationDelegate = ForegroundNotificationDelegate()
    @ObservationIgnored private var watcher: Task<Void, Never>?
    @ObservationIgnored private var opening = false

    init() {
        let host = EngineHost { @MainActor in
            try await PomoEngine.open(
                directory: try AppModel.dataDirectory(), deviceName: UIDevice.current.name, network: .n0
            )
        }
        self.host = host
        mirror = TimerMirror(
            status: { try? await host.engine().api.status() }, notifications: SystemNotificationScheduler(),
            activity: LiveActivityController(), snapshots: SnapshotWriter()
        )
    }

    /// Opens the Core for the screens. Does nothing once it is open; may be called again after a failure.
    func start() async {
        guard services == nil, !opening else { return }
        opening = true
        defer { opening = false }
        phase = .starting
        UNUserNotificationCenter.current().delegate = notificationDelegate
        do {
            let engine = try await host.engine()
            let services = Services(engine: engine, settings: settings)
            services.timer.onWillStart = { Task { await SystemNotificationScheduler.requestAuthorization() } }
            services.timer.onBlockEnd = { _ in UINotificationFeedbackGenerator().notificationOccurred(.success) }
            self.services = services
            phase = .ready
            services.timer.connect()
            let api = engine.api
            watcher = Task { [mirror] in
                // `opened` first, then every event stored here (local or synced) and every block end.
                do { for try await _ in api.stream() { await mirror.reconcile() } } catch {}
            }
            // The scene may already be active: `scenePhaseChanged` ran before the Core was open.
            if UIApplication.shared.applicationState == .active { activated() }
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active: activated()
        case .background: services?.sync.backgrounded()
        case .inactive: break
        @unknown default: break
        }
    }

    private func activated() {
        guard let services else { return }
        services.sync.foregrounded()
        Task {
            // A block may have ended, or events may have synced, while the app was suspended.
            try? await services.timer.refresh(services.engine.api)
            await mirror.reconcile()
        }
    }

    /// Pause or Resume from the Lock Screen or the island. Returns when both show the new state; the paired Devices hear
    /// of it afterwards.
    func perform(_ action: BlockAction, blockId: String) async throws {
        let engine = try await host.engine()
        guard try await engine.perform(action, blockId: blockId, then: mirror) else { return }
        let offer = Task { await engine.api.offer(within: .seconds(10)) }
        let background = UIApplication.shared.beginBackgroundTask(withName: "Offer to paired devices") { offer.cancel() }
        Task {
            await offer.value
            UIApplication.shared.endBackgroundTask(background)
        }
    }

    /// `Application Support/Pomo`, kept out of backups: restoring a copy of the device key onto a second
    /// phone would give two Devices the same identity.
    static func dataDirectory() throws -> URL {
        var url = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ).appending(path: "Pomo", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
        return url
    }
}
