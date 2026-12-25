import PomoKit
import PomoUI
import SwiftUI

/// The Settings sheet, with Devices inside.
struct SettingsScreen: View {
    var settings: PomoSettings
    var devices: DevicesViewModel
    var sync: SyncCoordinator
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    stepper("Focus", minutes(settings.focusMinutes), Bindable(settings).focusMinutes, 1...180)
                    stepper("Short break", minutes(settings.shortBreakMinutes), Bindable(settings).shortBreakMinutes, 1...60)
                    stepper("Long break", minutes(settings.longBreakMinutes), Bindable(settings).longBreakMinutes, 1...90)
                    stepper(
                        "Long break after", settings.longBreakEvery == 1 ? "1 focus block" : "\(settings.longBreakEvery) focus blocks",
                        Bindable(settings).longBreakEvery, 1...12)
                } header: {
                    Text("Durations")
                } footer: {
                    Text("Used when this iPhone starts a block. Blocks started on another device keep that device's length.")
                }
                Section {
                    NavigationLink("Devices") { DevicesScreen(devices: devices, sync: sync) }
                }
                Section("About") {
                    LabeledContent("Device", value: devices.ownName)
                    LabeledContent("Data", value: "On this iPhone and your paired devices only")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if #available(iOS 26, *) {
                        Button(role: .close) { dismiss() }
                    } else {
                        Button("Close") { dismiss() }
                    }
                }
            }
            .task { await devices.load() }
        }
    }

    private func minutes(_ n: Int) -> String { "\(n) min" }

    private func stepper(_ name: String, _ value: String, _ binding: Binding<Int>, _ range: ClosedRange<Int>) -> some View {
        Stepper(value: binding, in: range) { LabeledContent(name, value: value) }
            .accessibilityLabel(name)
            .accessibilityValue(value)
    }
}
