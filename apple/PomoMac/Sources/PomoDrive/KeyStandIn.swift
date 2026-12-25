import AppKit

/// macOS gives no window the keys while the screen is locked, and tests must not take them from the person at the Mac.
/// This answers in its place, inside this process only: the window that was asked to become key last is key. The
/// windows are there but not seen.
@MainActor
enum KeyStandIn {
    private(set) static var isOn = false
    private weak static var key: NSWindow?

    static func turnOn() {
        isOn = true
        swap(NSWindow.self, #selector(getter: NSWindow.isKeyWindow), #selector(getter: NSWindow.standIn_isKey))
        swap(NSWindow.self, #selector(NSWindow.makeKey), #selector(NSWindow.standIn_makeKey))
        swap(NSWindow.self, #selector(NSWindow.makeKeyAndOrderFront(_:)), #selector(NSWindow.standIn_makeKeyAndOrderFront(_:)))
        swap(NSWindow.self, #selector(NSWindow.close), #selector(NSWindow.standIn_close))
        swap(NSApplication.self, #selector(getter: NSApplication.keyWindow), #selector(getter: NSApplication.standIn_keyWindow))
        swap(NSApplication.self, #selector(NSApplication.target(forAction:to:from:)), #selector(NSApplication.standIn_target(forAction:to:from:)))
        swap(NSApplication.self, #selector(NSApplication.sendAction(_:to:from:)), #selector(NSApplication.standIn_sendAction(_:to:from:)))
        swap(NSApplication.self, #selector(NSApplication.activate(ignoringOtherApps:)), #selector(NSApplication.standIn_activate(ignoringOtherApps:)))
    }

    private static func swap(_ type: AnyClass, _ old: Selector, _ new: Selector) {
        guard let a = class_getInstanceMethod(type, old), let b = class_getInstanceMethod(type, new) else {
            fatalError("no \(old) in \(type)")
        }
        method_exchangeImplementations(a, b)
    }

    fileprivate static var current: NSWindow? { key }

    fileprivate static func give(to window: NSWindow?) {
        guard window !== key else { return }
        let old = key
        key = window
        old?.resignKey()
        // The old window may have closed itself or passed the keys on.
        if key === window { window?.becomeKey() }
    }
}

private extension NSWindow {
    @objc var standIn_isKey: Bool { KeyStandIn.current === self }

    @objc func standIn_makeKey() {
        if canBecomeKey { KeyStandIn.give(to: self) }
    }

    @objc func standIn_makeKeyAndOrderFront(_ sender: Any?) {
        alphaValue = 0
        orderFrontRegardless()
        if canBecomeKey { KeyStandIn.give(to: self) }
    }

    @objc func standIn_close() {
        standIn_close()  // the real one
        if KeyStandIn.current === self { KeyStandIn.give(to: nil) }
    }
}

private extension NSApplication {
    @objc var standIn_keyWindow: NSWindow? { KeyStandIn.current }
    /// AppKit starts at the key window it knows of; this starts at ours.
    @objc func standIn_target(forAction action: Selector, to target: Any?, from sender: Any?) -> Any? {
        if target != nil { return standIn_target(forAction: action, to: target, from: sender) }
        var next: NSResponder? = KeyStandIn.current?.firstResponder ?? KeyStandIn.current
        while let responder = next {
            if responder.responds(to: action) { return responder }
            next = responder.nextResponder
        }
        return standIn_target(forAction: action, to: target, from: sender)
    }

    @objc func standIn_sendAction(_ action: Selector, to target: Any?, from sender: Any?) -> Bool {
        let found = target ?? self.target(forAction: action, to: nil, from: sender)
        // The names are exchanged: this calls the real one.
        return standIn_sendAction(action, to: found, from: sender)
    }

    @objc func standIn_activate(ignoringOtherApps: Bool) {}
}
