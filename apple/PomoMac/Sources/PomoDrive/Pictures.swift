import AppKit
import PomoMacKit
import PomoUI
import SwiftUI

/// Drawings the app makes of its own windows. They work while the screen is locked; they are not screen photos.
@MainActor
enum Picture {
    static func write(_ window: NSWindow, to file: URL) {
        let frame = window.styleMask.contains(.titled) ? window.contentView?.superview : window.contentView
        if let frame { write(frame, to: file) }
    }

    static func write(_ view: NSView, to file: URL) {
        view.layoutSubtreeIfNeeded()
        let size = view.bounds.size
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return }
        rep.size = size
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: file)
    }
}

/// The panel in every state, and the menu bar item in every shape, light and dark.
@MainActor
struct Gallery {
    let app: PomoAppDelegate
    let daemon: FakeTimer
    let folder: URL

    private var timer: TimerViewModel { app.env.timer }

    func draw() async {
        let minute: Int64 = 60_000, sketch: Int64 = 17 * 60_000 + 32_000
        await shoot("idle") {}
        daemon.setToday(Today(focusMs: 0, completedFocus: 0))
        await shoot("idle, no focus yet") {}
        daemon.setToday(Today(focusMs: 25 * minute, completedFocus: 1))
        timer.kindOverride = .shortBreak
        await shoot("idle, short break chosen") {}
        timer.kindOverride = nil
        daemon.setToday(Today(focusMs: 75 * minute, completedFocus: 3))
        daemon.refusesCommands = true
        await timer.start()
        await shoot("a command that failed") {}
        daemon.refusesCommands = false

        await shoot("running") { daemon.begin("Review the sync tests", left: sketch) }
        await shoot("running, label being edited", editing: true) {}
        await shoot("paused") { daemon.pauseElsewhere() }
        await shoot("no label") { daemon.begin(nil, source: "user", left: sketch) }
        await shoot("long label and agent name") {
            daemon.begin("Go through every sync test again and write down which ones wait for the network", source: "agent:release-notes-and-changelog-writer-eu-001", left: sketch)
        }
        await shoot("a hundred minutes and more") { daemon.begin("Write the design doc", source: "user", minutes: 180, left: 172 * minute + 8_000) }
        await shoot("at 00-00, not closed yet") { daemon.begin("Review the sync tests", left: 1) }
        await shoot("short break") { daemon.begin(nil, source: "user", kind: .shortBreak, minutes: 5, left: 2 * minute + 41_000) }
        daemon.finish()
        _ = await until { !timer.isLive }
        timer.labelDraft = ""
        daemon.fail("Pomo's background part stopped (exit code 1). What it wrote is in /Users/you/.pomo/pomod.log.")
        _ = await until { !timer.isOnline }
        await shoot("not reachable") {}
        daemon.fail(nil)
        daemon.keepsWaiting = true
        timer.retry()
        await shoot("loading") {}
        daemon.keepsWaiting = false
        _ = await until { timer.isOnline }
        await window("the Pomo window, first launch", intro: true)
        for dark in [false, true] { menuBars(dark: dark) }
    }

    private func until(_ holds: () -> Bool) async -> Bool {
        for _ in 0..<100 where !holds() { try? await Task.sleep(for: .milliseconds(20)) }
        return holds()
    }

    private func shoot(_ name: String, editing: Bool = false, _ set: () -> Void) async {
        set()
        try? await Task.sleep(for: .milliseconds(150))
        for dark in [false, true] {
            let surface = PanelSurface()
            let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.show(PanelView(app: app, surface: surface), resizing: surface)
            window.setFrameOrigin(NSPoint(x: -4000, y: 0))
            window.orderFrontRegardless()
            if editing { surface.editing = timer.block?.id }
            try? await Task.sleep(for: .milliseconds(350))
            Picture.write(window, to: file(name, dark))
            window.close()
        }
    }

    private func window(_ name: String, intro: Bool) async {
        for dark in [false, true] {
            app.openPomoWindow(intro: intro)
            guard let window = app.pomoWindow else { return }
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            try? await Task.sleep(for: .milliseconds(400))
            Picture.write(window, to: file(name, dark))
            window.close()
        }
    }

    private func file(_ name: String, _ dark: Bool) -> URL {
        folder.appendingPathComponent("\(name), \(dark ? "dark" : "light").png")
    }

    private func menuBars(dark: Bool) {
        let rows: [(Glyph, String)] = [
            (.idle, ""), (.focus, "17:32"), (.paused, "17:32"), (.breakTime, "02:41"), (.focus, "11:11"), (.focus, "172:08"), (.offline, ""),
        ]
        let sheet = NSView(frame: NSRect(x: 0, y: 0, width: 120, height: rows.count * 34))
        sheet.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        sheet.wantsLayer = true
        sheet.layer?.backgroundColor = (dark ? NSColor(white: 0.16, alpha: 1) : NSColor(red: 0.72, green: 0.79, blue: 0.86, alpha: 1)).cgColor
        for (row, (glyph, digits)) in rows.enumerated() {
            let button = NSButton()
            button.isBordered = false
            button.contentTintColor = .labelColor
            MenuBarItem.draw(glyph, digits, in: button)
            button.sizeToFit()
            // Right edges in line, as in a real menu bar: a change of width would show at the left.
            button.setFrameOrigin(NSPoint(x: 108 - button.frame.width, y: CGFloat(rows.count - 1 - row) * 34 + (34 - button.frame.height) / 2))
            sheet.addSubview(button)
        }
        Picture.write(sheet, to: file("menu bar item", dark))
    }
}
