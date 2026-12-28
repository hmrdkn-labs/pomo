import AppKit
import PomoUI
import Testing
@testable import PomoMacKit

@MainActor @Suite struct MenuBarItemTests {
    /// Everything to its left would move with it.
    @Test func isEquallyWideInEveryStateAtEverySecond() {
        let button = NSButton()
        var widths: Set<CGFloat> = []
        for second in 0..<6000 {
            let digits = Countdown.format(remainingMs: Int64(second) * 1000)
            for glyph in [Glyph.focus, .paused, .breakTime] {
                MenuBarItem.draw(glyph, digits, in: button)
                // The digits as drawn, and the whole button.
                widths.insert(button.attributedTitle.size().width)
                if second % 60 < 10 { widths.insert(-button.intrinsicContentSize.width) }
            }
        }
        #expect(widths.count == 2, "\(widths)")
    }

    @Test func everyShapeIsLeftToTheSystemToColour() throws {
        let button = NSButton()
        var shapes: Set<Data> = []
        for glyph in [Glyph.idle, .focus, .paused, .breakTime, .offline] {
            MenuBarItem.draw(glyph, "", in: button)
            let image = try #require(button.image)
            #expect(image.isTemplate)
            shapes.insert(try #require(image.tiffRepresentation))
        }
        #expect(shapes.count == 5, "each state has a shape of its own")
    }
}

@Suite struct PanelPlaceTests {
    private let size = CGSize(width: 300, height: 383)
    private let screen = CGRect(x: 1000, y: 0, width: 1440, height: 900)
    private let visible = CGRect(x: 1000, y: 0, width: 1440, height: 875)

    @MainActor @Test func opensUnderTheItemAndStaysInsideTheScreen() {
        let middle = TimerPanel.origin(of: size, under: CGRect(x: 1500, y: 876, width: 70, height: 24), on: screen, below: visible)
        #expect(middle == CGPoint(x: 1500, y: 487))
        let right = TimerPanel.origin(of: size, under: CGRect(x: 2400, y: 876, width: 30, height: 24), on: screen, below: visible)
        #expect(right.x == CGFloat(2132))
        // Hidden by the system: the item is on no screen.
        let hidden = TimerPanel.origin(of: size, under: .zero, on: screen, below: visible)
        #expect(hidden == CGPoint(x: 1008, y: 486))
    }
}

@MainActor @Suite struct TodayWordsTests {
    @Test func saysBlocksInWords() {
        #expect(PanelView.todayWords(Today(focusMs: 0, completedFocus: 0)) == "No focus yet")
        #expect(PanelView.todayWords(Today(focusMs: 600_000, completedFocus: 0)) == "10 min")
        #expect(PanelView.todayWords(Today(focusMs: 1_500_000, completedFocus: 1)) == "25 min, 1 block")
        #expect(PanelView.todayWords(Today(focusMs: 4_500_000, completedFocus: 3)) == "1 h 15 min, 3 blocks")
    }
}
