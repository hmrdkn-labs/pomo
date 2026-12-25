import Foundation
import Testing
@testable import PomoPhone
@testable import PomoUI

@Suite struct ChosenDayTests {
    /// Seven days ending with day `last`; day n starts at n times 24 hours.
    private func week(endingWith last: Int) -> [DayBar] {
        (last - 6...last).map {
            DayBar(key: "day \($0)", date: Date(timeIntervalSince1970: Double($0) * 86_400), focusMs: 0)
        }
    }

    @Test func aDayThatLeavesTheWeekGivesWayToToday() {
        #expect(chosenDay(nil, in: week(endingWith: 20))?.key == "day 20")
        #expect(chosenDay("day 14", in: week(endingWith: 20))?.key == "day 14")
        #expect(chosenDay("day 14", in: week(endingWith: 21))?.key == "day 21")
    }

    @Test func aDayListsItsFinishedBlocksNewestFirst() throws {
        let day = StatsRange.dayMs
        func block(_ id: String, _ startedMs: Int64, outcome: String? = "completed") -> WeekBlock {
            WeekBlock(
                Block(id: id, kind: .focus, startedMs: startedMs, plannedMs: 1, phase: outcome == nil ? "running" : "ended", outcome: outcome),
                countedMs: 1, readAtMs: 0)
        }
        let blocks = [
            block("evening before", 20 * day - 1), block("midnight", 20 * day), block("skipped", 20 * day + 5, outcome: "skipped"),
            block("last", 21 * day - 1), block("next", 21 * day), block("live", 21 * day + 1, outcome: nil),
        ]
        let days = week(endingWith: 21)
        #expect(finishedBlocks(blocks, on: days[5]).map(\.id) == ["last", "skipped", "midnight"])
        #expect(finishedBlocks(blocks, on: days[6]).map(\.id) == ["next"])
    }
}
