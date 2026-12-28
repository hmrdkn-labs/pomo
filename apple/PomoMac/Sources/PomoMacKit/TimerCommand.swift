import PomoUI

/// What the Timer menu, the panel's buttons and their keys can do: one list, so they cannot disagree.
public enum TimerCommand: CaseIterable, Sendable {
    case toggle, extend, skip, reset, stop, focus, shortBreak, longBreak, editLabel

    /// Pressed with ⌘. Nil for `toggle`: Return does it, in the panel only.
    var key: String? {
        switch self {
        case .toggle: nil
        case .extend: "+"
        case .skip: "]"
        case .reset: "r"
        case .stop: "."
        case .focus: "1"
        case .shortBreak: "2"
        case .longBreak: "3"
        case .editLabel: "l"
        }
    }

    /// The block kind this command chooses.
    var kind: Kind? {
        switch self {
        case .focus: .focus
        case .shortBreak: .shortBreak
        case .longBreak: .longBreak
        default: nil
        }
    }

    @MainActor func menuTitle(_ timer: TimerViewModel) -> String {
        switch self {
        case .toggle:
            switch timer.countdown.status {
            case .idle: "Start"
            case .running: "Pause"
            case .paused: "Resume"
            }
        case .extend: "Add 5 Minutes"
        case .skip: "Skip"
        case .reset: "Reset"
        case .stop: "Stop"
        case .focus: "Focus"
        case .shortBreak: "Short Break"
        case .longBreak: "Long Break"
        case .editLabel: "Edit Label"
        }
    }

    @MainActor func isEnabled(_ timer: TimerViewModel) -> Bool {
        guard timer.isOnline else { return false }
        switch self {
        case .toggle: return !timer.isFinishedLocally
        case .editLabel: return true
        case .extend, .skip, .reset, .stop: return timer.isLive
        case .focus, .shortBreak, .longBreak: return !timer.isLive
        }
    }

    /// "Skip this block (⌘])": the tooltip of the button that does it.
    var tooltip: String {
        let words = switch self {
        case .toggle: "Start, pause or resume"
        case .extend: "Add 5 minutes"
        case .skip: "End this block early and go on to the next"
        case .reset: "Start this block again from its full time"
        case .stop: "Stop this block"
        case .focus, .shortBreak, .longBreak: "Choose what comes next"
        case .editLabel: "Change the label"
        }
        return "\(words) (\(key.map { "⌘\($0.uppercased())" } ?? "Return"))"
    }
}
