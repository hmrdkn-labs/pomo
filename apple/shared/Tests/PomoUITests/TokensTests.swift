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

    /// The Live Activity is dark in both appearances.
    @Test func activityColoursStayDarkInALightSystem() {
        var light = EnvironmentValues(), dark = EnvironmentValues()
        light.colorScheme = .light
        dark.colorScheme = .dark
        for (fixed, token) in [
            (ActivityPalette.ground, Tokens.ground), (ActivityPalette.ink, Tokens.ink), (ActivityPalette.muted, Tokens.muted),
            (ActivityPalette.line, Tokens.line), (ActivityPalette.tint(for: .focus), Tokens.accent),
            (ActivityPalette.tint(for: .shortBreak), Tokens.break),
        ] {
            #expect(fixed.resolve(in: light) == token.resolve(in: dark))
            #expect(fixed.resolve(in: light) != token.resolve(in: light))
        }
    }
}
