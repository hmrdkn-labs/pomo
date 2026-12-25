import AppKit
import PomoUI
import SwiftUI

/// Owns the menu bar item, the panel under it and the Pomo window, and brings SwiftUI's windows to the front.
@MainActor
public final class PomoAppDelegate: NSObject, NSApplicationDelegate {
    public let env: AppEnvironment
    /// Nil until launch: AppKit makes no menu bar item before that.
    package private(set) var menuBar: MenuBarController?
    package private(set) var pomoWindow: PomoWindow?
    private lazy var timerMenu = TimerMenu(app: self)
    private var toggling = false
    private var showStatistics: (() -> Void)?
    private var showSettings: (() -> Void)?

    static let firstWindowKey = "firstWindowShown"
    static let statisticsId = "stats"

    /// SwiftUI makes the delegate itself, so a test sets here what it is made with.
    package static var makeEnvironment: @MainActor () -> AppEnvironment = { AppEnvironment() }

    public override init() {
        env = Self.makeEnvironment()
        super.init()
    }

    // MARK: Life of the app

    public func applicationDidFinishLaunching(_ notification: Notification) {
        env.applyDockPolicy()
        menuBar = MenuBarController(app: self)
        timerMenu.install()
        // Only once: opening at login or after an update stays quiet.
        guard !env.defaults.bool(forKey: Self.firstWindowKey) else { return }
        env.defaults.set(true, forKey: Self.firstWindowKey)
        openPomoWindow(intro: true)
    }

    public func applicationDidUpdate(_ notification: Notification) { timerMenu.install() }

    /// Opening Pomo again always shows a window, because the menu bar item may be hidden.
    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        let windows = sender.orderedWindows.filter { $0.styleMask.contains(.titled) && ($0.isVisible || $0.isMiniaturized) }
        if let window = windows.first(where: \.isVisible) ?? windows.first { bringToFront(window) } else { openPomoWindow() }
        return false
    }

    /// Closing the panel or a window leaves Pomo in the menu bar.
    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// A label still being edited is saved before the app goes.
    public func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard menuBar?.panel.surface.editing != nil || pomoWindow?.surface.editing != nil else { return .terminateNow }
        Task {
            await env.timer.commitLabel()
            sender.reply(toApplicationShouldTerminate: true)
        }
        // A Daemon that does not answer must not hold up quitting, or logging out.
        Task {
            try? await Task.sleep(for: .seconds(2))
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    // MARK: Commands

    func run(_ command: TimerCommand) {
        let timer = env.timer
        guard command.isEnabled(timer) else { return }
        switch command {
        case .toggle:
            // One press, one command: a second press waits for the answer to the first.
            guard !toggling, !timer.isFinishedLocally else { return }
            toggling = true
            Task {
                await timer.togglePause()
                toggling = false
            }
        case .extend: Task { await timer.extend() }
        case .skip: Task { await timer.skip() }
        case .reset: Task { await timer.reset() }
        case .stop: Task { await timer.stop() }
        case .focus, .shortBreak, .longBreak: timer.kindOverride = command.kind
        case .editLabel:
            // From another window it opens the Pomo window: that works even when the menu bar item is hidden.
            if let panel = menuBar?.panel, panel.isKeyWindow {
                panel.surface.editLabel(of: timer)
            } else {
                openPomoWindow()
                pomoWindow?.surface.editLabel(of: timer)
            }
        }
    }

    // MARK: Windows

    /// SwiftUI gives these only to views and commands; the menu commands hand them over at launch.
    func adopt(statistics: @escaping () -> Void, settings: @escaping () -> Void) {
        showStatistics = statistics
        showSettings = settings
    }

    public func openStatistics() { open(showStatistics, id: Self.statisticsId) }
    public func openSettings() { open(showSettings, id: "com_apple_SwiftUI_Settings") }

    /// An accessory app is not in front, so its new window would open behind the others and take no typing.
    private func open(_ show: (() -> Void)?, id: String) {
        menuBar?.panel.close()
        NSApp.activate(ignoringOtherApps: true)
        show?()
        Task {
            // SwiftUI may make the window a little later.
            for _ in 0..<20 {
                if let window = NSApp.windows.first(where: {
                    $0.identifier?.rawValue.hasPrefix(id) == true && ($0.isVisible || $0.isMiniaturized)
                }) { return bringToFront(window) }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    package func openPomoWindow(intro: Bool = false) {
        menuBar?.panel.close()
        if pomoWindow?.isVisible != true && pomoWindow?.isMiniaturized != true {
            let window = PomoWindow(app: self)
            window.surface.showsIntro = intro
            pomoWindow = window
            window.fill()
            window.center()
            bringToFront(window)
            window.surface.opened(env.timer)
        } else if let pomoWindow {
            bringToFront(pomoWindow)
        }
    }

    private func bringToFront(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }
}

/// The panel's content in an ordinary window: at the first launch, and when Pomo is opened again.
package final class PomoWindow: NSWindow, NSWindowDelegate {
    package let surface = PanelSurface()
    private let app: PomoAppDelegate

    init(app: PomoAppDelegate) {
        self.app = app
        super.init(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        title = "Pomo"
        titlebarAppearsTransparent = true
        backgroundColor = NSColor(Tokens.raised)
        isReleasedWhenClosed = false
        delegate = self
    }

    func fill() { show(PanelView(app: app, surface: surface), resizing: surface) }

    package func windowWillClose(_ notification: Notification) {
        surface.closed(app.env.timer)
        contentView = nil
    }

    package override func sendEvent(_ event: NSEvent) {
        if !event.isHeldReturn { super.sendEvent(event) }
    }
}

extension NSWindow {
    /// Shows `content` at its own size, and keeps the top edge in place when that size changes.
    package func show(_ content: some View, resizing surface: PanelSurface) {
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        surface.onResize = { [weak self] size in self?.resizeKeepingTop(to: size) }
        let size = host.fittingSize
        contentView = host
        resizeKeepingTop(to: size)
    }

    private func resizeKeepingTop(to size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        var frame = frameRect(forContentRect: CGRect(origin: .zero, size: size))
        guard frame.size != self.frame.size else { return }
        frame.origin = CGPoint(x: self.frame.minX, y: self.frame.maxY - frame.height)
        setFrame(frame, display: true)
    }
}

extension NSEvent {
    /// Return held down repeats, which would start a block and pause it at once.
    var isHeldReturn: Bool { type == .keyDown && isARepeat && (keyCode == 36 || keyCode == 76) }
}
