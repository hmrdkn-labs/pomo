import Foundation
import Testing
@testable import PomoUI

@Suite struct StarterTests {
    @Test(arguments: [
        ("user", "you", false), ("agent:claude", "claude", true), ("agent:", "agent", true),
        ("agent:you", "agent you", true),  // an agent cannot sign as the reader
    ])
    func nameComesFromTheSource(source: String, name: String, isAgent: Bool) {
        let starter = Starter(source: source)
        #expect(starter.name == name)
        #expect(starter.isAgent == isAgent)
        #expect(starter.phrase == "started by \(name)")
    }

    @Test func aBlockSaysWhenItHasNoLabelOrEndedEarly() {
        func block(_ label: String?, _ outcome: String?) -> Block {
            Block(id: "b", kind: .focus, label: label, plannedMs: 1, outcome: outcome)
        }
        #expect(block(nil, nil).displayLabel == "No label")
        #expect(block("  ", nil).displayLabel == "No label")
        #expect(block("Email", nil).displayLabel == "Email")
        #expect(block(nil, "completed").endedEarlyWord == nil)
        #expect(block(nil, "skipped").endedEarlyWord == "skipped")
        #expect(block(nil, "abandoned").endedEarlyWord == "stopped")
    }
}
