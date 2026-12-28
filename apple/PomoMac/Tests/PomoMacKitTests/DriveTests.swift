import Foundation
import Testing
@testable import PomoMacKit

/// Starts the real scenes in their own process and reads what they say. `PomoDrive` ends by itself within a minute.
@Suite struct DriveTests {
    private final class Here {}

    private func drive(_ suite: String, _ part: String) async throws -> [String] {
        let process = Process()
        process.executableURL = Bundle(for: Here.self).bundleURL.deletingLastPathComponent().appendingPathComponent("PomoDrive")
        process.arguments = [suite, part]
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = await Task.detached { out.fileHandleForReading.readDataToEndOfFile() }.value
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
    }

    @Test(.timeLimit(.minutes(3))) func everyKeyWorksInTheRealWindows() async throws {
        let suite = "pomo-drive-\(UUID().uuidString)"
        // AppKit keeps the places of its windows under the program's own name.
        defer {
            for name in [suite, "PomoDrive"] {
                UserDefaults.standard.removePersistentDomain(forName: name)
                try? FileManager.default.removeItem(at: URL.libraryDirectory.appending(path: "Preferences/\(name).plist"))
            }
        }
        let first = try await drive(suite, "first")
        print(first.joined(separator: "\n"))
        let later = try await drive(suite, "later")
        print(later.joined(separator: "\n"))
        if first == ["skipped everything: no window server"] { return }
        #expect(first.filter { $0.hasPrefix("FAILED") } == [])
        #expect(first.contains("ok without it the window stays in front"), "the last step")
        #expect(later.contains("ok a later launch opens no window"))
        #expect(first.last == "end" && later.last == "end")
    }
}
