import PomoUI
import SwiftUI

struct RootView: View {
    var model: AppModel

    var body: some View {
        switch model.phase {
        case .starting:
            Tokens.ground.ignoresSafeArea()
        case let .failed(message):
            ContentUnavailableView {
                Label("Pomo could not start", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") { Task { await model.start() } }
            }
            .background(Tokens.ground.ignoresSafeArea())
        case .ready:
            if let services = model.services {
                Tabs(services: services, settings: model.settings)
            }
        }
    }
}

/// Timer and Stats. Settings opens over either of them.
private struct Tabs: View {
    var services: Services
    var settings: PomoSettings
    @State private var showsSettings = false

    var body: some View {
        TabView {
            TimerScreen(timer: services.timer, sync: services.sync) { showsSettings = true }
                .tabItem { Label("Timer", systemImage: "timer") }
            StatsScreen(stats: services.stats, timer: services.timer) { showsSettings = true }
                .tabItem { Label("Stats", systemImage: "chart.bar") }
        }
        .tint(Tokens.ink)
        .sheet(isPresented: $showsSettings) {
            SettingsScreen(settings: settings, devices: services.devices, sync: services.sync)
        }
    }
}
