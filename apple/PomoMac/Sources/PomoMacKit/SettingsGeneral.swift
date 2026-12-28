import AppKit
import PomoUI
import ServiceManagement
import SwiftUI

/// "Open at login", as the system keeps it.
struct LoginItem {
    var status: () -> SMAppService.Status
    var set: (Bool) throws -> Void

    @MainActor static let system = LoginItem(
        status: { SMAppService.mainApp.status },
        set: { on in if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } })
}

/// Settings > General.
struct GeneralPane: View {
    @Bindable var settings: PomoSettings
    let dataFolder: URL
    let applyDockPolicy: () -> Void
    let login: LoginItem
    let hasUpdater: Bool
    @State private var openAtLogin = false
    @State private var loginError: String?
    @State private var checksForUpdates = false

    init(settings: PomoSettings, dataFolder: URL, applyDockPolicy: @escaping () -> Void,
         login: LoginItem = .system, hasUpdater: Bool = Updates.controller != nil) {
        self.settings = settings; self.dataFolder = dataFolder; self.applyDockPolicy = applyDockPolicy
        self.login = login; self.hasUpdater = hasUpdater
    }

    var body: some View {
        SettingsForm {
            Section {
                Toggle(isOn: Binding(get: { openAtLogin }, set: setLogin)) {
                    Text("Open at login")
                    if let loginError { Text(loginError).foregroundStyle(Tokens.danger) }
                }
                Toggle("Show Dock icon", isOn: $settings.showDockIcon)
                    .onChange(of: settings.showDockIcon) { _, _ in applyDockPolicy() }
            } header: {
                Text("On this Mac")
            } footer: {
                SettingsNote("When you quit Pomo, a running block goes on in the background. Your agents can still use the timer.")
            }
            if hasUpdater {
                Section {
                    Toggle("Check for updates every day", isOn: $checksForUpdates)
                        .onChange(of: checksForUpdates) { _, on in Updates.checksAutomatically = on }
                } footer: {
                    SettingsNote("Pomo asks GitHub for the latest version. It sends nothing about you or your blocks.")
                }
            }
            Section {
                LabeledContent {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([dataFolder]) }
                } label: {
                    Text("Data folder")
                    Text((dataFolder.path as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(1).truncationMode(.middle)
                        .textSelection(.enabled)
                        .help(dataFolder.path)
                }
            }
        }
        .onAppear(perform: refresh)
        // The login item can be changed in System Settings while this window is open.
        .onWindow(NSWindow.didBecomeKeyNotification, perform: refresh)
    }

    private func refresh() {
        openAtLogin = login.status() == .enabled
        if openAtLogin { loginError = nil }
        checksForUpdates = Updates.checksAutomatically
    }

    private func setLogin(_ on: Bool) {
        do {
            try login.set(on)
            loginError = on && login.status() == .requiresApproval
                ? "Allow Pomo in System Settings > General > Login Items." : nil
        } catch {
            loginError = "This could not be changed: \(error.localizedDescription)"
        }
        openAtLogin = login.status() == .enabled
    }
}
