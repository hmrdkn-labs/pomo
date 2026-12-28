import Foundation

/// Who started a block, read from its `source` (`user` or `agent:<name>`).
public enum Starter: Hashable, Sendable {
    case you
    case agent(String)

    public init(source: String) {
        guard source.hasPrefix("agent:") else { self = .you; return }
        self = .agent(String(source.dropFirst("agent:".count)))
    }

    public var isAgent: Bool { self != .you }

    /// The name in the signature: "you", or the agent's name. An agent that calls itself "you" is told apart.
    public var name: String {
        switch self {
        case .you: "you"
        case .agent(""): "agent"
        case .agent("you"): "agent you"
        case let .agent(name): name
        }
    }

    /// The whole signature as one phrase: "started by claude".
    public var phrase: String { "started by \(name)" }
}

/// Focus time and completed focus blocks of everything one starter began, counted as the Daemon counts them.
public struct StarterTotal: Equatable, Sendable, Identifiable {
    public var starter: Starter
    public var focusMs: Int64
    public var completedFocus: Int
    public var id: Starter { starter }

    public init(starter: Starter, focusMs: Int64, completedFocus: Int) {
        self.starter = starter; self.focusMs = focusMs; self.completedFocus = completedFocus
    }
}

public extension Block {
    var starter: Starter { Starter(source: source) }

    /// The label as shown; a block without one says so.
    var displayLabel: String {
        let text = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? "No label" : text
    }

    /// How the block ended, in a word, when it did not run to its end.
    var endedEarlyWord: String? {
        switch outcome {
        case "skipped": "skipped"
        case "abandoned": "stopped"
        default: nil
        }
    }
}
