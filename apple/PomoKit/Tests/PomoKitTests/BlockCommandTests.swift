import Foundation
import Testing
import PomoCoreFFI
import PomoLive
import PomoUI
@testable import PomoKit

struct EngineHostTests {
    @Test(.timeLimit(.minutes(1))) func twentyCallersAtOnceOpenTheCoreOnce() async throws {
        let dir = try TempDir(); defer { dir.remove() }
        let opened = Collector<String>()
        let host = EngineHost {
            opened.add("open")
            try await Task.sleep(for: .milliseconds(50))
            return try await makeEngine("phone", in: dir)
        }
        let engines = try await withThrowingTaskGroup(of: PomoEngine.self) { group in
            for _ in 0..<20 { group.addTask { try await host.engine() } }
            return try await group.reduce(into: [PomoEngine]()) { $0.append($1) }
        }
        #expect(opened.all.count == 1)
        #expect(engines.count == 20 && engines.allSatisfy { $0 === engines[0] })
    }

    @Test(.timeLimit(.minutes(1))) func afterAFailureTheNextCallOpensAgain() async throws {
        let dir = try TempDir(); defer { dir.remove() }
        let opened = Collector<String>()
        let host = EngineHost {
            opened.add("open")
            if opened.all.count == 1 { throw APIError(status: 500, code: "internal", message: "locked") }
            return try await makeEngine("phone", in: dir)
        }
        await #expect(throws: APIError.self) { try await host.engine() }
        let engine = try await host.engine()
        #expect(try await host.engine() === engine)
        #expect(opened.all.count == 2)
    }
}

/// A real Core, and fakes for what shows its Timer outside the app.
private struct Phone {
    let engine: PomoEngine
    let outside = FakeOutside()
    let mirror: TimerMirror
    private let events = Collector<CoreEvent>()

    init(in dir: TempDir) async throws {
        let engine = try await makeEngine("phone", in: dir)
        self.engine = engine
        mirror = outside.mirror { try? await engine.api.status() }
        _ = engine.hub.subscribe { [events] in events.add($0) }
    }

    /// Starts a block and returns its id.
    func start(plannedMs: Int64 = ms(25)) async throws -> String {
        let timer = try await engine.api.send(.start(kind: .focus, plannedMs: plannedMs, label: nil, project: nil), source: nil).timer
        return try #require(timer.block?.id)
    }

    @discardableResult
    func press(_ action: BlockAction, _ blockId: String) async throws -> Bool {
        try await engine.perform(action, blockId: blockId, then: mirror)
    }

    /// The pauses and resumes written so far. Events arrive in order, so a label closes the list.
    func written() async throws -> [String] {
        let mark = UUID().uuidString
        _ = try await engine.api.send(.label(blockId: nil, label: mark), source: nil)
        #expect(await eventually { events.all.contains { $0.payloadJson.contains(mark) } })
        #expect(events.all.allSatisfy { $0.source == "user" })
        return events.all.map(\.eventType).filter { $0 == "timer.paused" || $0 == "timer.resumed" }
    }

    /// The Timer is in `status` and everything outside the app says so.
    func expect(_ status: TimerStatus, _ comment: Comment? = nil) async throws {
        let timer = try await engine.api.status().timer
        #expect(timer.status == status, comment)
        #expect(outside.shows(timer), comment)
    }
}

struct BlockCommandTests {
    @Test(.timeLimit(.minutes(1))) func pressingTwiceChangesNothingMore() async throws {
        let dir = try TempDir(); defer { dir.remove() }
        let phone = try await Phone(in: dir)
        let id = try await phone.start()

        #expect(try await phone.press(.pause, id))
        try await phone.expect(.paused)
        #expect(try await !phone.press(.pause, id))
        try await phone.expect(.paused)
        #expect(try await phone.press(.resume, id))
        try await phone.expect(.running)
        #expect(try await !phone.press(.resume, id))
        try await phone.expect(.running)
        #expect(try await phone.written() == ["timer.paused", "timer.resumed"])
    }

    @Test(.timeLimit(.minutes(1))) func pressesAtTheSameMomentPauseOnce() async throws {
        let dir = try TempDir(); defer { dir.remove() }
        let phone = try await Phone(in: dir)
        for round in 1...20 {
            let id = try await phone.start()
            let changed = try await withThrowingTaskGroup(of: Bool.self) { group in
                for _ in 0..<8 { group.addTask { try await phone.press(.pause, id) } }
                return try await group.reduce(0) { $0 + ($1 ? 1 : 0) }
            }
            #expect(changed == 1)
            try await phone.expect(.paused, "round \(round)")
        }
        #expect(try await phone.written() == Array(repeating: "timer.paused", count: 20))
    }

    /// Pause, resume, pause, and both buttons of an older block, in every order.
    @Test(.timeLimit(.minutes(1))) func everyOrderOfArrivalEndsWhereTheLastPressSays() async throws {
        let dir = try TempDir(); defer { dir.remove() }
        let phone = try await Phone(in: dir)
        let old = try await phone.start()
        let orders = Set(permutations(["pause", "resume", "pause", "old pause", "old resume"]))
        #expect(orders.count == 60)
        var written: [String] = []
        for order in orders {
            let id = try await phone.start()
            var paused = false
            for press in order {
                try await phone.press(press.hasSuffix("pause") ? .pause : .resume, press.hasPrefix("old") ? old : id)
                if press == "pause", !paused { paused = true; written.append("timer.paused") }
                if press == "resume", paused { paused = false; written.append("timer.resumed") }
                try await phone.expect(paused ? .paused : .running, "\(press) in \(order)")
            }
        }
        #expect(try await phone.written() == written)
    }

    @Test(.timeLimit(.minutes(1))) func pauseAndResumeAtOnceLeaveEverythingAgreeing() async throws {
        let dir = try TempDir(); defer { dir.remove() }
        let phone = try await Phone(in: dir)
        for round in 1...20 {
            let id = try await phone.start()
            try await withThrowingTaskGroup(of: Void.self) { group in
                for action in [BlockAction.pause, .resume, .pause] { group.addTask { try await phone.press(action, id) } }
                try await group.waitForAll()
            }
            let status = try await phone.engine.api.status().timer.status
            try await phone.expect(status, "round \(round)")
        }
    }

    @Test(.timeLimit(.minutes(1))) func aBlockThatIsOverIsLeftAloneAndClearedAway() async throws {
        let dir = try TempDir(); defer { dir.remove() }
        let phone = try await Phone(in: dir)
        let id = try await phone.start(plannedMs: 300)
        await phone.mirror.reconcile()
        try await phone.expect(.running)
        #expect(await eventually { (try? await phone.engine.api.status().timer.status) == .idle })
        for action in [BlockAction.pause, .resume] {
            #expect(try await !phone.press(action, id))
            try await phone.expect(.idle)
        }
        #expect(try await phone.written().isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func anIdleTimerStaysIdle() async throws {
        let dir = try TempDir(); defer { dir.remove() }
        let phone = try await Phone(in: dir)
        let id = try await phone.start()
        _ = try await phone.engine.api.send(.stop, source: nil)
        for action in [BlockAction.pause, .resume] {
            #expect(try await !phone.press(action, id))
            try await phone.expect(.idle)
        }
        #expect(try await phone.written().isEmpty)
    }
}

private func permutations(_ items: [String]) -> [[String]] {
    guard !items.isEmpty else { return [[]] }
    return items.indices.flatMap { i in
        var rest = items
        let first = rest.remove(at: i)
        return permutations(rest).map { [first] + $0 }
    }
}
