import AppKit
import PomoUI
import SwiftUI

/// The menu bar item and the panel it opens.
@MainActor
package final class MenuBarController {
    package let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    package let panel: TimerPanel
    private let timer: TimerViewModel
    private var lastStatus: TimerStatus = .idle

    init(app: PomoAppDelegate) {
        timer = app.env.timer
        panel = TimerPanel(app: app)
        panel.item = item.button
        item.button?.target = self
        item.button?.action = #selector(clicked)
        update()
    }

    @objc private func clicked() {
        if panel.isVisible { panel.close() } else { panel.open() }
    }

    /// Draws the item again whenever something it shows has changed.
    private func update() {
        withObservationTracking {
            if let button = item.button { MenuBarItem.draw(timer, in: button) }
            announce(timer.countdown.status)
        } onChange: { [weak self] in
            Task { @MainActor in self?.update() }
        }
    }

    private func announce(_ status: TimerStatus) {
        defer { lastStatus = status }
        guard timer.isOnline, status != lastStatus else { return }
        if status == .paused { AccessibilityNotification.Announcement("Paused, \(timer.accessibilityTime)").post() }
        if status == .running, lastStatus == .paused { AccessibilityNotification.Announcement("Resumed").post() }
    }
}

/// The panel under the menu bar item. It takes typing without bringing Pomo to the front, so the app he works in stays
/// the active one. It closes on Escape (every `NSPanel` does), ⌘W, a click elsewhere or a second click on the item.
package final class TimerPanel: NSPanel, NSWindowDelegate {
    package let surface = PanelSurface()
    weak var item: NSStatusBarButton?
    private let app: PomoAppDelegate
    private var clicksElsewhere: Any?
    private var isClosing = false

    init(app: PomoAppDelegate) {
        self.app = app
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Pomo"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
        delegate = self
    }

    package override var canBecomeKey: Bool { true }

    // MARK: Opening and closing

    package func open() {
        guard !isVisible else { return }
        // Made anew each time, so that it always opens with the cursor where it belongs.
        show(PanelView(app: app, surface: surface), resizing: surface)
        contentView?.wantsLayer = true
        contentView?.layer?.cornerRadius = Tokens.surfaceRadius
        contentView?.layer?.cornerCurve = .continuous
        contentView?.layer?.masksToBounds = true
        placeUnderItem()
        makeKeyAndOrderFront(nil)
        surface.opened(app.env.timer)
        invalidateShadow()
        // After the click has let go of the item.
        DispatchQueue.main.async { [weak self] in
            guard let self, isVisible else { return }
            item?.highlight(true)
        }
        // Clicks on the menu bar and in other apps do not always take the typing away from the panel.
        clicksElsewhere = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closeForClick() }
        }
    }

    package override func close() {
        guard isVisible, !isClosing else { return }
        isClosing = true
        defer { isClosing = false }
        if let clicksElsewhere { NSEvent.removeMonitor(clicksElsewhere) }
        clicksElsewhere = nil
        surface.closed(app.env.timer)
        super.close()
        contentView = nil
        item?.highlight(false)
    }

    package func windowDidResignKey(_ notification: Notification) { closeForClick() }

    /// A press on the item itself is left to the item: closing here would make it open the panel again.
    private func closeForClick() {
        if NSEvent.pressedMouseButtons != 0, let place = itemFrame, place.contains(NSEvent.mouseLocation) { return }
        close()
    }

    private var itemFrame: NSRect? {
        guard let item, let window = item.window else { return nil }
        return window.convertToScreen(item.convert(item.bounds, to: nil))
    }

    private func placeUnderItem() {
        let place = itemFrame ?? .zero
        // The middle of the item says which screen; its own `window.screen` is nil while the system hides it.
        let middle = NSPoint(x: place.midX, y: place.midY)
        let screen = NSScreen.screens.first { NSMouseInRect(middle, $0.frame, false) } ?? NSScreen.main
        guard let screen else { return }
        setFrameOrigin(Self.origin(of: frame.size, under: place, on: screen.frame, below: screen.visibleFrame))
    }

    /// Under the item, with its left edge, and always inside the screen.
    static func origin(of size: NSSize, under item: NSRect, on screen: NSRect, below visible: NSRect) -> NSPoint {
        let edge: CGFloat = 8, gap: CGFloat = 6
        let x = min(max(item.minX, visible.minX + edge), visible.maxX - edge - size.width)
        // In a full-screen app the menu bar slides over the content, so the item's own bottom edge counts.
        let top = screen.intersects(item) ? item.minY : visible.maxY
        return NSPoint(x: x, y: max(top - gap - size.height, visible.minY + edge))
    }

    // MARK: Keys

    package override func sendEvent(_ event: NSEvent) {
        if !event.isHeldReturn { super.sendEvent(event) }
    }

    // A window without a title bar refuses ⌘W by itself.
    package override func performClose(_ sender: Any?) { close() }

    package override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        item.action == #selector(performClose(_:)) || super.validateUserInterfaceItem(item)
    }
}
