import PomoUI
import SwiftUI

struct RootView: View {
    var model: AppModel

    var body: some View {
        Group {
            switch model.phase {
            case .starting:
                ProgressView("Opening…").frame(maxWidth: .infinity, maxHeight: .infinity)
            case let .failed(message):
                ContentUnavailableView {
                    Label("Pomo could not start", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                }
            case .ready:
                if let services = model.services {
                    tabs(services)
                }
            }
        }
        .background(Tokens.ground.ignoresSafeArea())
        .foregroundStyle(Tokens.ink)
        .tint(Tokens.ink)
    }

    /// The tab bar tint is `ink`, and `accent` only while a focus block runs. Screen content keeps `ink`.
    private func tabs(_ services: Services) -> some View {
        let countdown = services.timer.countdown
        let focusRunning = countdown.status == .running && countdown.kind == .focus
        return TabView {
            TimerScreen(timer: services.timer, sync: services.sync)
                .screenChrome()
                .tabItem { Label("Timer", systemImage: "timer") }
            StatsScreen(stats: services.stats, timer: services.timer)
                .screenChrome()
                .tabItem { Label("Stats", systemImage: "chart.bar") }
            DevicesScreen(devices: services.devices, sync: services.sync)
                .screenChrome()
                .tabItem { Label("Devices", systemImage: "iphone.and.arrow.forward") }
            SettingsScreen(settings: model.settings, devices: services.devices)
                .screenChrome()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(focusRunning ? Tokens.accent : Tokens.ink)
    }
}

private struct ScreenChrome: ViewModifier {

    func body(content: Content) -> some View {
        content
            .tint(Tokens.ink)
            .toolbarBackground(Tokens.ground, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
    }
}

extension View {
    /// Content tint `ink` and a flat `ground` tab bar.
    func screenChrome() -> some View { modifier(ScreenChrome()) }
}
