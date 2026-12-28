import Foundation
import SwiftUI
import Testing
@testable import PomoUI

@Suite struct TokensTests {
    /// `Tokens.swift` is what `spec/tokens.json` makes, and every pair in its `contrast` list is strong enough.
    @Test func theTokenFileAndTheSwiftMadeFromItAgree() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }  // file, PomoUITests, Tests, shared, apple -> repo root
        let check = Process(), output = Pipe()
        check.executableURL = root.appendingPathComponent("checks/lib/tokens-write")
        check.arguments = ["--check"]
        check.standardOutput = output
        check.standardError = output
        try check.run()
        let said = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        check.waitUntilExit()
        #expect(check.terminationStatus == 0, "\(said)")
    }

    /// The iPhone's launch screen is the empty ground, so nothing flashes before the first screen. An asset cannot
    /// read a token.
    @Test func theLaunchScreenIsTheGround() throws {
        var apple = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { apple.deleteLastPathComponent() }  // file, PomoUITests, Tests, shared -> apple
        func json(_ path: String) throws -> [String: Any] {
            let data = try Data(contentsOf: apple.appending(path: path))
            return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        }
        let tokens = try #require(json("../spec/tokens.json")["color"] as? [String: [String: String]])
        let asset = try #require(
            json("PomoiOS/Sources/App/Assets.xcassets/Ground.colorset/Contents.json")["colors"] as? [[String: Any]])
        var found: [String: String] = [:]
        for entry in asset {
            let color = try #require(entry["color"] as? [String: Any])
            #expect(color["color-space"] as? String == "srgb")
            let parts = try #require(color["components"] as? [String: String])
            found[entry["appearances"] == nil ? "light" : "dark"] = try "#" + ["red", "green", "blue"].map {
                try #require(parts[$0]).replacingOccurrences(of: "0x", with: "")
            }.joined()
        }
        #expect(found == tokens["ground"])
    }

    /// The Live Activity is dark in both appearances. Its colours are read off the main thread here, because the
    /// system may ask for them there first.
    @Test func activityColoursStayDarkInALightSystem() async {
        let pairs = [
            (ActivityPalette.ground, Tokens.ground), (ActivityPalette.ink, Tokens.ink), (ActivityPalette.muted, Tokens.muted),
            (ActivityPalette.line, Tokens.line), (ActivityPalette.tint(for: .focus), Tokens.accent),
            (ActivityPalette.tint(for: .shortBreak), Tokens.break),
        ]
        await MainActor.run {
            var light = EnvironmentValues(), dark = EnvironmentValues()
            light.colorScheme = .light
            dark.colorScheme = .dark
            for (fixed, token) in pairs {
                #expect(hex(fixed.resolve(in: light)) == hex(token.resolve(in: dark)))
                #expect(hex(fixed.resolve(in: light)) != hex(token.resolve(in: light)))
            }
        }
    }

    /// Red, green, blue and alpha in 256 steps, so the way a colour was made does not matter.
    private func hex(_ c: Color.Resolved) -> [Int] {
        [c.red, c.green, c.blue, c.opacity].map { Int(($0 * 255).rounded()) }
    }
}
