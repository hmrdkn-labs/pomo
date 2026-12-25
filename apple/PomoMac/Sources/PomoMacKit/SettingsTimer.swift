import PomoUI
import SwiftUI

/// Settings > Timer: how long the blocks started from this Mac are.
struct TimerPane: View {
    @Bindable var settings: PomoSettings

    var body: some View {
        SettingsForm {
            Section {
                NumberRow(title: "Focus", value: $settings.focusMinutes, range: 1...180) { _ in "min" }
                NumberRow(title: "Short break", value: $settings.shortBreakMinutes, range: 1...60) { _ in "min" }
                NumberRow(title: "Long break", value: $settings.longBreakMinutes, range: 1...120) { _ in "min" }
                NumberRow(title: "Long break after", value: $settings.longBreakEvery, range: 1...12) {
                    $0 == 1 ? "focus block" : "focus blocks"
                }
            } header: {
                Text("Durations")
            } footer: {
                SettingsNote("Used when you start a block from this Mac. Your iPhone and your agents keep their own lengths.")
            }
        }
    }
}

/// A number that can be typed or stepped. What is typed counts on Return, or when the field, pane or window is left.
struct NumberRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let unit: (Int) -> String
    @State private var typed: String
    @FocusState private var focused: Bool

    init(title: String, value: Binding<Int>, range: ClosedRange<Int>, unit: @escaping (Int) -> String) {
        self.title = title; _value = value; self.range = range; self.unit = unit
        _typed = State(initialValue: String(value.wrappedValue))
    }

    /// The typed number, or `last` when it is not a whole number in `range`.
    nonisolated static func accepted(_ typed: String, in range: ClosedRange<Int>, last: Int) -> Int {
        guard let n = Int(typed.trimmingCharacters(in: .whitespaces)), range.contains(n) else { return last }
        return n
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: Tokens.space1) {
                TextField(title, text: $typed)
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 36)
                    .focused($focused)
                    .onSubmit(commit)
                    .help("\(range.lowerBound) to \(range.upperBound)")
                    .accessibilityLabel("\(title), \(unit(value))")
                Text(unit(value)).accessibilityHidden(true)
                Stepper(title, value: stepped, in: range)
                    .labelsHidden()
                    .padding(.leading, Tokens.space1)
                    .accessibilityValue("\(value) \(unit(value))")
            }
            .foregroundStyle(.secondary)
        }
        .onChange(of: focused) { _, now in if !now { commit() } }
        .onChange(of: value) { _, new in typed = String(new) }
        .onDisappear(perform: commit)
        .onWindow(NSWindow.willCloseNotification, perform: commit)
    }

    /// Steps from the number in the field, which may not be committed yet.
    private var stepped: Binding<Int> {
        Binding(get: { Self.accepted(typed, in: range, last: value) }, set: { value = $0; typed = String($0) })
    }

    private func commit() {
        let n = Self.accepted(typed, in: range, last: value)
        if n != value { value = n }
        typed = String(n)
    }
}
