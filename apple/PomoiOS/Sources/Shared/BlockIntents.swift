import AppIntents
import PomoLive

// Compiled into the app and the widget extension: the extension draws the buttons, and the system runs `perform` in the
// app's process, which it starts in the background when needed.

/// Where the app puts what the buttons do. Set in `PomoApp.init`, because no scene may ever appear.
@MainActor
enum BlockIntentHandler {
    static var perform: (BlockAction, String) async throws -> Void = { _, _ in }
}

struct PauseBlockIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause"
    static let isDiscoverable = false
    static let openAppWhenRun = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Block") var blockId: String

    init() {}
    init(blockId: String) { self.blockId = blockId }

    @MainActor func perform() async throws -> some IntentResult {
        try await BlockIntentHandler.perform(.pause, blockId)
        return .result()
    }
}

struct ResumeBlockIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Resume"
    static let isDiscoverable = false
    static let openAppWhenRun = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Block") var blockId: String

    init() {}
    init(blockId: String) { self.blockId = blockId }

    @MainActor func perform() async throws -> some IntentResult {
        try await BlockIntentHandler.perform(.resume, blockId)
        return .result()
    }
}
