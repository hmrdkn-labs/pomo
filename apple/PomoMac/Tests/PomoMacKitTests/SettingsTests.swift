import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing
@testable import PomoMacKit

@Suite struct TypedNumberTests {
    @Test(arguments: [("90", 90), (" 90 ", 90), ("1", 1), ("180", 180),
                      ("", 25), ("abc", 25), ("0", 25), ("-5", 25), ("181", 25), ("12.5", 25)])
    func wrongInputGoesBackToTheLastGoodValue(typed: String, result: Int) {
        #expect(NumberRow.accepted(typed, in: 1...180, last: 25) == result)
    }
}

@MainActor @Suite struct ShortcutRecordingTests {
    private let registrar = FakeRegistrar()
    private let model: ShortcutsModel
    private let recording: ShortcutRecording

    init() {
        model = ShortcutsModel(store: ShortcutStore(defaults: MemoryDefaults()), registrar: registrar)
        recording = ShortcutRecording(model: model)
    }

    private func key(_ code: Int, _ characters: String, _ flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: UInt16(code)))
    }

    @Test func takesOneCombinationEscCancelsAndDeleteRemoves() throws {
        recording.start(.toggle)
        #expect(try recording.handle(key(kVK_ANSI_J, "j", [.command, .option])) == nil)
        let new = KeyCombo(keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(cmdKey | optionKey))
        #expect(model.combos[.toggle] == new && recording.action == nil)

        recording.start(.toggle)
        #expect(try recording.handle(key(kVK_Escape, "\u{1b}")) == nil)
        #expect(model.combos[.toggle] == new && model.errors.isEmpty && recording.action == nil)

        recording.start(.toggle)
        #expect(try recording.handle(key(kVK_Delete, "\u{7f}")) == nil)
        #expect(model.combos[.toggle] == nil && recording.action == nil)
    }

    /// The system would take the current shortcut first, and it would start or pause the timer.
    @Test func theShortcutsRestWhileOneIsRecorded() throws {
        let before = registrar.registered
        #expect(before.count == ShortcutAction.allCases.count)
        recording.start(.toggle)
        #expect(registrar.registered.isEmpty)
        #expect(try recording.handle(key(kVK_Escape, "\u{1b}")) == nil)
        #expect(registrar.registered == before)
        recording.start(.toggle)
        #expect(try recording.handle(key(kVK_ANSI_J, "j", [.command, .option])) == nil)
        #expect(registrar.registered == model.combos && registrar.registered[.toggle] != before[.toggle])
    }

    /// The third is ⌘W on a French keyboard, where W has the key code of the American Z.
    @Test(arguments: [(kVK_ANSI_W, "w"), (kVK_ANSI_Q, "q"), (kVK_ANSI_Z, "w"), (kVK_ANSI_Comma, ",")])
    func keysOfTheAppKeepTheirMeaning(code: Int, character: String) throws {
        recording.start(.toggle)
        let event = try key(code, character, .command)
        #expect(recording.handle(event) === event)
        #expect(model.combos[.toggle] == ShortcutAction.toggle.defaultCombo && model.errors.isEmpty)
        #expect(recording.action == nil)
    }

    @Test func stopsWhenTheWindowOrThePaneGoes() async throws {
        let host = NSHostingView(rootView: AnyView(ShortcutsPane(model: model, recording: recording)))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 400), styleMask: [.titled, .closable],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()

        recording.start(.toggle)
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        #expect(recording.action == nil)

        recording.start(.toggle)
        window.close()
        #expect(recording.action == nil)

        recording.start(.toggle)
        host.rootView = AnyView(Text("another pane"))
        for _ in 0..<100 where recording.action != nil {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(recording.action == nil)
        recording.stop()
    }
}
