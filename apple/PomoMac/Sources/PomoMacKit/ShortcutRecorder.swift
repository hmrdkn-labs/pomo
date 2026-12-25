import AppKit
import Observation
import PomoUI
import SwiftUI

/// Settings > Shortcuts: the keys that work from any app, and the ones inside Pomo.
struct ShortcutsPane: View {
    let model: ShortcutsModel
    @State private var recording: ShortcutRecording

    init(model: ShortcutsModel, recording: ShortcutRecording? = nil) {
        self.model = model
        _recording = State(initialValue: recording ?? ShortcutRecording(model: model))
    }

    private static let keysInPomo = [
        ("Start, pause or resume", "Return"), ("Add 5 minutes", "⌘+"), ("Skip", "⌘]"), ("Reset", "⌘R"), ("Stop", "⌘."),
        ("Focus, short break, long break", "⌘1 ⌘2 ⌘3"), ("Edit label", "⌘L"), ("Statistics", "⌘Y"), ("Settings", "⌘,"),
    ]

    var body: some View {
        SettingsForm {
            Section {
                ForEach(ShortcutAction.allCases) { ShortcutRecorder(action: $0, model: model, recording: recording) }
            } header: {
                Text("From any app")
            } footer: {
                SettingsNote("Click a shortcut, then press the new keys. Esc cancels, Delete removes the shortcut.")
            }
            Section("In Pomo") {
                ForEach(Self.keysInPomo, id: \.0) { name, keys in
                    LabeledContent(name) { Text(keys).accessibilityLabel(KeyCombo.spoken(keys)) }
                }
            }
        }
        .onDisappear { recording.stop() }
        .onWindow(NSWindow.willCloseNotification, NSWindow.didResignKeyNotification) { recording.stop() }
    }
}

/// Which shortcut is being recorded: one at a time, because while one is, it takes every key pressed in the app.
@MainActor @Observable
final class ShortcutRecording {
    private(set) var action: ShortcutAction?
    @ObservationIgnored private let model: ShortcutsModel
    @ObservationIgnored private var monitor: Any?

    init(model: ShortcutsModel) { self.model = model }

    func toggle(_ action: ShortcutAction) {
        if self.action == action { stop() } else { start(action) }
    }

    func start(_ action: ShortcutAction) {
        stop()
        self.action = action
        model.pause()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handle(event)
        }
    }

    func stop() {
        if action != nil { model.resume() }
        action = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// Takes the key, or gives it back when it has to do its usual work.
    func handle(_ event: NSEvent) -> NSEvent? {
        guard let action else { return event }
        // The key that started the recording may still be held down.
        if event.isARepeat { return nil }
        stop()
        if KeyCombo.keepsItsMeaning(event) { return event }
        switch Int(event.keyCode) {
        case 53:  // esc
            break
        case 51, 117:  // delete, forward delete
            model.set(nil, for: action)
        default:
            model.set(KeyCombo(keyCode: UInt32(event.keyCode), modifiers: KeyCombo.carbonModifiers(event.modifierFlags)),
                      for: action)
        }
        return nil
    }
}

/// Click, press a combination, done.
private struct ShortcutRecorder: View {
    let action: ShortcutAction
    let model: ShortcutsModel
    let recording: ShortcutRecording

    private var isRecording: Bool { recording.action == action }
    private var combo: KeyCombo? { model.combos[action] }

    var body: some View {
        LabeledContent {
            HStack(spacing: Tokens.space2) {
                if combo != action.defaultCombo {
                    Button { recording.stop(); model.reset(action) } label: { Image(systemName: "arrow.counterclockwise") }
                        .buttonStyle(.borderless)
                        .help("Restore \(action.defaultCombo.display)")
                        .accessibilityLabel("Restore the first shortcut for \(action.title)")
                }
                Button { recording.toggle(action) } label: {
                    Text(isRecording ? "Press the keys…" : combo?.display ?? "None").frame(minWidth: 104)
                }
                .accessibilityLabel("\(action.title) shortcut")
                .accessibilityValue(combo.map { KeyCombo.spoken($0.display) } ?? "None")
                .accessibilityHint(isRecording ? "Press the new keys" : "Records a new shortcut")
            }
        } label: {
            Text(action.title)
            if let error = model.errors[action], !isRecording { Text(error).foregroundStyle(Tokens.danger) }
        }
    }
}
