import AppKit
import PomoUI

/// The Timer menu. AppKit's, because it asks for each item's title and state at the moment of a click or a key;
/// SwiftUI's menu commands kept the state of the launch.
@MainActor
final class TimerMenu: NSObject, NSMenuItemValidation {
    private unowned let app: PomoAppDelegate
    private let item = NSMenuItem(title: "Timer", action: nil, keyEquivalent: "")
    private static let groups: [[TimerCommand]] = [
        [.toggle], [.extend, .skip, .reset, .stop], [.focus, .shortBreak, .longBreak], [.editLabel],
    ]

    init(app: PomoAppDelegate) {
        self.app = app
        super.init()
        let menu = NSMenu(title: "Timer")
        for (index, group) in Self.groups.enumerated() {
            if index > 0 { menu.addItem(.separator()) }
            for command in group { menu.addItem(menuItem(command, key: command.key)) }
        }
        // ⌘+ without Shift, the way people press it.
        let plain = menuItem(.extend, key: "=")
        plain.isHidden = true
        plain.allowsKeyEquivalentWhenHidden = true
        menu.addItem(plain)
        item.submenu = menu
    }

    private func menuItem(_ command: TimerCommand, key: String?) -> NSMenuItem {
        let item = NSMenuItem(title: command.menuTitle(app.env.timer), action: #selector(choose), keyEquivalent: key ?? "")
        item.target = self
        item.representedObject = command
        return item
    }

    /// Puts the menu before Window. SwiftUI owns the main menu and may have made it anew.
    func install() {
        guard let main = NSApp.mainMenu, main.index(of: item) < 0 else { return }
        item.menu?.removeItem(item)
        let window = NSApp.windowsMenu.map(main.indexOfItem(withSubmenu:)) ?? -1
        main.insertItem(item, at: window < 0 ? main.numberOfItems : window)
    }

    @objc private func choose(_ sender: NSMenuItem) {
        if let command = sender.representedObject as? TimerCommand { app.run(command) }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let command = item.representedObject as? TimerCommand else { return true }
        item.title = command.menuTitle(app.env.timer)
        return command.isEnabled(app.env.timer)
    }
}
