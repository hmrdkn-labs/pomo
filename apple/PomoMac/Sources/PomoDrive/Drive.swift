import AppKit
import PomoMacKit
import PomoUI
import SwiftUI

/// Sends keys and clicks to the running app and prints one line for each step: `ok <step>`, `FAILED <step>` or `skipped <step>`.
@MainActor
final class Drive {
    let app: PomoAppDelegate
    let daemon: FakeTimer
    /// Where to put a picture after each step, or nil.
    let pictures: URL?
    private var pictureCount = 0

    init(app: PomoAppDelegate, daemon: FakeTimer, pictures: URL?) {
        self.app = app
        self.daemon = daemon
        self.pictures = pictures
    }

    private var timer: TimerViewModel { app.env.timer }
    private var panel: TimerPanel { app.menuBar!.panel }

    // MARK: Steps

    static func say(_ line: String) {
        print(line)
        fflush(stdout)
    }

    /// Passes as soon as `holds` is true, and fails when it is not within two seconds.
    @discardableResult
    func step(_ name: String, _ holds: () -> Bool) async -> Bool {
        for _ in 0..<80 where !holds() { try? await Task.sleep(for: .milliseconds(25)) }
        guard holds() else {
            Self.say("FAILED \(name) [\(state)]")
            return false
        }
        Self.say("ok \(name)")
        if !tooWide.isEmpty { Self.say("FAILED \(name): wider than the panel: \(tooWide)") }
        if let pictures, let window = NSApp.keyWindow ?? (panel.isVisible ? panel : nil) {
            await settle()
            pictureCount += 1
            let slug = name.replacingOccurrences(of: "[^A-Za-z0-9]+", with: "-", options: .regularExpression)
            Picture.write(window, to: pictures.appendingPathComponent(String(format: "%02d-%@.png", pictureCount, slug)))
        }
        return true
    }

    /// Long enough for something that must not happen to happen.
    func settle() async { try? await Task.sleep(for: .milliseconds(200)) }

    private var state: String {
        let key = NSApp.keyWindow.map { "\($0.title) \(Swift.type(of: $0.firstResponder ?? $0))" } ?? "none"
        return "menus: \(NSApp.mainMenu?.items.map(\.title) ?? []), key window: \(key), panel open: \(panel.isVisible), timer: \(timer.phaseName), text: \(timer.labelDraft), sent: \(daemon.sent.suffix(3))"
    }

    // MARK: Hands

    func press(_ characters: String, _ code: UInt16 = 0, _ flags: NSEvent.ModifierFlags = [], held: Bool = false) async {
        if let event = Self.key(characters, code, flags, held: held) { deliver(event) }
        try? await Task.sleep(for: .milliseconds(30))
    }

    /// A real key goes through the app's event queue. With `KeyStandIn` AppKit does not know which window has the keys,
    /// so this does what `NSApplication.sendEvent` does with a key.
    private func deliver(_ event: NSEvent) {
        guard KeyStandIn.isOn else { return NSApp.postEvent(event, atStart: false) }
        let window = NSApp.keyWindow
        if event.modifierFlags.contains(.command) {
            if window?.performKeyEquivalent(with: event) == true || NSApp.mainMenu?.performKeyEquivalent(with: event) == true {
                // The event loop does this after each event.
                return NSApp.updateWindows()
            }
        }
        window?.sendEvent(event)
        NSApp.updateWindows()
    }

    /// AppKit's controls that stick out of the panel's margins.
    private var tooWide: String {
        guard let content = NSApp.keyWindow?.contentView, content.bounds.width == 300 else { return "" }
        var found: [String] = []
        func look(_ view: NSView) {
            let place = view.convert(view.bounds, to: content)
            if view is NSControl, !view.isHiddenOrHasHiddenAncestor, place.minX < 14 || place.maxX > 286 { found.append("\(Swift.type(of: view)) \(place)") }
            view.subviews.forEach(look)
        }
        look(content)
        return found.joined(separator: ", ")
    }

    static func key(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = [], held: Bool = false) -> NSEvent? {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: NSApp.keyWindow?.windowNumber ?? 0, context: nil, characters: characters,
            charactersIgnoringModifiers: characters, isARepeat: held, keyCode: code)
    }

    func command(_ character: String) async {
        let codes: [String: UInt16] = [
            ",": 43, "w": 13, "=": 24, "+": 24, "]": 30, "r": 15, ".": 47, "1": 18, "2": 19, "3": 20, "l": 37, "y": 16, "a": 0,
            "z": 6,
        ]
        await press(character, codes[character] ?? 0, character == "+" ? [.command, .shift] : .command)
    }

    func type(_ text: String) async { for character in text { await press(String(character)) } }
    func enter() async { await press("\r", 36) }
    func escape() async { await press("\u{1b}", 53) }
    func click() { app.menuBar?.item.button?.performClick(nil) }
    /// What AppKit asks when he opens Pomo again from the Finder or Spotlight.
    func openAgain() { _ = NSApp.delegate?.applicationShouldHandleReopen?(NSApp, hasVisibleWindows: false) }

    // MARK: What is on the screen

    var pomoWindows: [NSWindow] { NSApp.windows.filter { $0 is PomoWindow && $0.isVisible } }
    func window(_ id: String) -> NSWindow? { NSApp.windows.first { $0.identifier?.rawValue.hasPrefix(id) == true && $0.isVisible } }
    var statistics: NSWindow? { window("stats") }
    var settings: NSWindow? { window("com_apple_SwiftUI_Settings") }
    var takesText: Bool { NSApp.keyWindow?.firstResponder is NSTextView }
    var labelsSent: [Command] { daemon.sent.filter { if case .label = $0 { true } else { false } } }

    // MARK: The first launch and all keys

    func firstLaunch() async {
        await step("online") { self.timer.isOnline }
        await step("the first launch shows the Pomo window, with where Pomo lives") {
            self.pomoWindows.count == 1 && self.app.pomoWindow?.surface.showsIntro == true
        }
        for _ in 0..<80 where !(NSApp.keyWindow is PomoWindow) { try? await Task.sleep(for: .milliseconds(25)) }
        guard NSApp.keyWindow is PomoWindow else {
            Self.say("skipped every step with keys: this session lets no window take typing (run without --real)")
            return
        }
        await step("no other window opened by itself") { self.statistics == nil && self.settings == nil }
        await command(",")
        await step("⌘, from the Pomo window opens Settings in front") { self.settings?.isKeyWindow == true }
        await command("w")
        await step("⌘W closes Settings") { self.settings == nil }
        app.pomoWindow?.makeKeyAndOrderFront(nil)
        await command("w")
        await step("⌘W closes the Pomo window") { self.pomoWindows.isEmpty }
        openAgain()
        await step("opening Pomo again shows its window, without the first line") {
            self.pomoWindows.count == 1 && self.app.pomoWindow?.surface.showsIntro == false && NSApp.keyWindow is PomoWindow
        }
        openAgain()
        await settle()
        await step("opening it once more keeps the one window") { self.pomoWindows.count == 1 }
        await command("w")
        await step("closed again") { self.pomoWindows.isEmpty }
        await panelOpensAndCloses()
        await walk()
        await labelIsSafe()
        await liveLabel()
        await windowsAndKeys()
    }

    func laterLaunch() async {
        await step("online") { self.timer.isOnline }
        await settle()
        await step("a later launch opens no window") { self.pomoWindows.isEmpty && self.statistics == nil && self.settings == nil }
    }

    private func panelOpensAndCloses() async {
        click()
        await step("a click on the item opens the panel with the cursor in the field") {
            self.panel.isKeyWindow && self.takesText && self.app.menuBar?.item.button?.isHighlighted == true
        }
        await type("essay")
        await step("typing works at once") { self.timer.labelDraft == "essay" }
        await escape()
        await step("Escape closes the panel") { !self.panel.isVisible && self.app.menuBar?.item.button?.isHighlighted == false }
        click()
        await step("one click opens it again and the text is there") { self.panel.isKeyWindow && self.takesText && self.timer.labelDraft == "essay" }
        click()
        await step("a second click closes it") { !self.panel.isVisible }
        click()
        await step("open") { self.panel.isKeyWindow }
        let other = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 50, height: 50), styleMask: .titled, backing: .buffered, defer: false)
        other.isReleasedWhenClosed = false
        other.makeKeyAndOrderFront(nil)
        await step("another window taking the typing closes it") { !self.panel.isVisible && self.timer.labelDraft == "essay" }
        other.close()
        click()
        await step("open once more") { self.panel.isKeyWindow && self.takesText }
        await command("w")
        await step("⌘W closes the panel") { !self.panel.isVisible }
    }

    private func walk() async {
        click()
        await step("walk: open") { self.panel.isKeyWindow && self.takesText }
        await command("a")
        await type("Write the design doc")
        await step("walk: type") { self.timer.labelDraft == "Write the design doc" }
        await enter()
        await step("walk: Return starts focus with that label") { self.daemon.isRunning && self.timer.block?.label == "Write the design doc" }
        await step("walk: while it runs nothing takes typing") { !self.takesText }
        await press("\r", 36, held: true)
        await settle()
        await step("walk: Return held down does nothing more") { self.timer.countdown.status == .running }
        await enter()
        await step("walk: Return pauses") { self.timer.countdown.status == .paused }
        await enter()
        await step("walk: Return resumes") { self.timer.countdown.status == .running }
        await command("+")
        await step("walk: ⌘+ adds five minutes") { self.timer.countdown.plannedMs == 30 * 60_000 }
        await command("=")
        await step("walk: ⌘= does the same") { self.timer.countdown.plannedMs == 35 * 60_000 }
        await command("]")
        await step("walk: ⌘] skips") { !self.timer.isLive && self.daemon.isIdle }
        await command("2")
        await step("walk: ⌘2 chooses a short break") { self.timer.effectiveKind == .shortBreak }
        await command("1")
        await step("walk: ⌘1 chooses focus") { self.timer.effectiveKind == .focus }
        await enter()
        await step("walk: Return starts the next") { self.timer.countdown.status == .running }
        await enter()
        await step("walk: paused") { self.timer.countdown.status == .paused }
        await command("r")
        await step("walk: ⌘R resets") { self.daemon.sent.last == .reset }
        await command(".")
        await step("walk: ⌘. stops") { !self.timer.isLive && self.daemon.sent.last == .stop }
        await command("y")
        await step("walk: ⌘Y opens Statistics in front and closes the panel") { self.statistics?.isKeyWindow == true && !self.panel.isVisible }
        let sent = self.daemon.sent.count
        await command("]")
        await settle()
        await step("a key that cannot be used now does nothing") { self.daemon.sent.count == sent }
    }

    /// An agent starts a block while he types.
    private func labelIsSafe() async {
        statistics?.close()
        click()
        await step("open, idle") { self.panel.isKeyWindow && self.takesText && !self.timer.isLive }
        await command("a")
        await type("my own words")
        await step("typed") { self.timer.labelDraft == "my own words" }
        let labels = labelsSent.count
        daemon.begin("Review the sync tests")
        try? await timer.refresh(daemon)
        // The model has the new block; the field has not been drawn again yet. This is the key that arrives in between.
        let fieldStillThere = takesText
        if let key = Self.key("s", 1) { panel.sendEvent(key) }
        await step("the key between the two reached the old field") { fieldStillThere }
        await type("till typing")
        await settle()
        await step("the agent's label is unchanged and nothing was sent") {
            self.daemon.liveLabel == "Review the sync tests" && self.timer.labelDraft == "Review the sync tests" && self.labelsSent.count == labels
        }
        daemon.finish()
        await step("after the block his text is back") { !self.timer.isLive && self.timer.labelDraft.hasPrefix("my own wordss") }
    }

    private func liveLabel() async {
        daemon.begin("Review the sync tests")
        await step("an agent's block is live and its label is text") { self.timer.isLive && !self.takesText }
        await command("l")
        await step("⌘L makes the label a field") { self.takesText }
        await command("a")
        await type("Sync, second look")
        await enter()
        await step("Return saves it and does not pause") {
            self.daemon.liveLabel == "Sync, second look" && self.timer.countdown.status == .running && !self.takesText
        }
        await command("l")
        await step("edit again") { self.takesText }
        await command("a")
        await type("Third look")
        await escape()
        await step("Escape closes the panel and saves the label") { !self.panel.isVisible && self.daemon.liveLabel == "Third look" }
        click()
        await step("open with a live block: nothing takes typing") { self.panel.isKeyWindow && !self.takesText }
        await escape()
        await step("Escape closes it then too") { !self.panel.isVisible }
        click()
        await step("open for one more edit") { self.panel.isKeyWindow }
        await command("l")
        await step("edit once more") { self.takesText }
        await command("a")
        await type("Fourth")
        daemon.begin("Another block")
        await step("a new block ends the editing; the text went to the old one") {
            !self.takesText && self.daemon.liveLabel == "Another block" && self.labelsSent.last.map { "\($0)".contains("Fourth") } == true
        }
    }

    private func windowsAndKeys() async {
        await command(",")
        await step("⌘, from the panel opens Settings in front") { self.settings?.isKeyWindow == true && !self.panel.isVisible }
        await command("y")
        await step("⌘Y from Settings opens Statistics in front") { self.statistics?.isKeyWindow == true }
        await command(",")
        await step("⌘, from Statistics brings Settings, already open, to the front") { self.settings?.isKeyWindow == true }
        openAgain()
        await settle()
        await step("opening Pomo again brings a window that is open, not a new one") { self.pomoWindows.isEmpty }
        await command("l")
        await step("⌘L from another window edits the label in the Pomo window") { NSApp.keyWindow is PomoWindow && self.takesText }
        await enter()
        await enter()
        await step("Return works in the Pomo window too") { self.timer.countdown.status == .paused }
        app.env.settings.showDockIcon = true
        app.env.applyDockPolicy()
        await step("the Dock icon can be shown") { NSApp.activationPolicy() == .regular }
        await command(".")
        await step("the keys work with the Dock icon") { !self.timer.isLive }
        await type("abc")
        await command("z")
        await step("⌘Z undoes typing") { self.takesText && !self.timer.labelDraft.hasSuffix("abc") }
        app.env.settings.showDockIcon = false
        app.env.applyDockPolicy()
        await step("without it the window stays in front") { NSApp.activationPolicy() == .accessory && NSApp.keyWindow is PomoWindow }
    }
}
