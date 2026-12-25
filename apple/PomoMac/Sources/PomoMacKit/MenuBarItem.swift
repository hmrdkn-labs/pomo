import AppKit
import PomoUI
import SwiftUI

/// How the menu bar item looks: a one-colour shape for the state, and `mm:ss` beside it while a block is live. The
/// shape stands in a box of one width and the digits have equal width, so nothing beside it moves while time passes.
@MainActor
package enum MenuBarItem {
    /// 16 for the shape, 5 between it and the digits.
    private nonisolated static let box = NSSize(width: 21, height: 16)
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)

    static func draw(_ timer: TimerViewModel, in button: NSButton) {
        draw(timer.glyph, timer.menuTitle, in: button)
        button.setAccessibilityLabel(spoken(timer))
    }

    package static func draw(_ glyph: Glyph, _ digits: String, in button: NSButton) {
        button.image = image(for: glyph, wide: !digits.isEmpty)
        button.imagePosition = digits.isEmpty ? .imageOnly : .imageLeading
        button.imageHugsTitle = true
        // Without a colour of its own the text follows the menu bar.
        button.attributedTitle = NSAttributedString(string: digits, attributes: [.font: font])
    }

    /// The shape as a template image, so the system colours it for any menu bar.
    private nonisolated static func image(for glyph: Glyph, wide: Bool) -> NSImage {
        let symbol = NSImage(systemSymbolName: glyph.symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .regular)) ?? NSImage()
        let size = symbol.size
        let scale = min(1, box.height / max(size.width, size.height, 1))
        let drawn = NSSize(width: size.width * scale, height: size.height * scale)
        let image = NSImage(size: wide ? box : NSSize(width: box.height, height: box.height), flipped: false) { _ in
            symbol.draw(in: NSRect(
                x: (box.height - drawn.width) / 2, y: (box.height - drawn.height) / 2,
                width: drawn.width, height: drawn.height))
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func spoken(_ timer: TimerViewModel) -> String {
        switch timer.connection {
        case .offline: "Pomo, timer not reachable"
        case .connecting: "Pomo, getting the timer"
        case .online: timer.isLive ? "Pomo, \(timer.phaseName), \(timer.accessibilityTime)" : "Pomo, ready"
        }
    }
}
