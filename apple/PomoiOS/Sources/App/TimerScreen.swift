import PomoKit
import PomoPhone
import PomoUI
import SwiftUI

/// The Timer tab. It has no bar: the settings button scrolls with the page.
struct TimerScreen: View {
    var timer: TimerViewModel
    var sync: SyncCoordinator
    var openSettings: () -> Void
    @State private var syncFailedAt: Date?

    var body: some View {
        ScrollView {
            TimerPage(timer: timer, syncProblem: syncProblem) { RoundSettingsButton(action: openSettings) }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Tokens.ground.ignoresSafeArea())
        .onChange(of: sync.isSyncing, initial: true) { _, isSyncing in
            if !isSyncing { syncFailedAt = sync.lastError == nil ? nil : .now }
        }
    }

    private var syncProblem: String? {
        guard sync.lastError != nil else { return nil }
        guard let syncFailedAt else { return "Your other devices could not be reached." }
        return "Your other devices could not be reached at \(syncFailedAt.formatted(date: .omitted, time: .shortened))."
    }
}

/// Apple's round button, as in a top bar: 44 points with the padding the system adds.
private struct RoundSettingsButton: View {
    var action: () -> Void

    var body: some View {
        if #available(iOS 26, *) {
            button.buttonStyle(.glass)
        } else {
            button.buttonStyle(.bordered)
        }
    }

    private var button: some View {
        Button(action: action) {
            Image(systemName: "gearshape").font(.title3).frame(width: 30, height: 30)
        }
        .buttonBorderShape(.circle)
        .tint(Tokens.ink)
        .frame(minWidth: 44, minHeight: 44)
        // Symbols in Apple's bars do not grow either: a long press shows the large one.
        .dynamicTypeSize(.large)
        .accessibilityLabel("Settings")
        .accessibilityShowsLargeContentViewer { Label("Settings", systemImage: "gearshape") }
    }
}
