import PomoUI

/// What the main part of the Statistics window shows.
enum StatsPhase: Equatable {
    /// Nothing has been read yet: neither a week nor an empty week may be claimed.
    case loading
    /// Nothing could be read, and there are no older numbers.
    case failed(String)
    /// The week, as read last. `oldBecause` is why newer numbers could not be read.
    case week(oldBecause: String?)

    @MainActor init(_ stats: StatsViewModel) {
        if !stats.days.isEmpty {
            self = .week(oldBecause: stats.error)
        } else if let error = stats.error {
            self = .failed(error)
        } else {
            self = .loading
        }
    }
}

/// The words and lengths of the column beside the week.
struct StatsSummary: Equatable {
    struct Row: Equatable, Identifiable {
        var id: String
        var name: String
        var focusMs: Int64
        /// Length of the bar, as a part of the largest in its section.
        var share: Double
    }

    struct StarterRow: Equatable, Identifiable {
        var starter: Starter
        /// "21 blocks"; nil when none of them was finished.
        var blocks: String?
        var focusMs: Int64
        var share: Double
        var id: Starter { starter }
    }

    /// Nil when the week has nothing to count.
    var totalMs: Int64?
    /// "31 blocks, streak 4 days"; without the parts that are zero.
    var note: String?
    var starters: [StarterRow]
    /// Rows by name, the largest first. Without a label: "No label".
    var labels: [Row]
    /// Empty unless a block of the week has a project.
    var projects: [Row]

    var isEmpty: Bool { totalMs == nil }

    @MainActor init(_ stats: StatsViewModel) {
        totalMs = stats.weekFocusMs > 0 || stats.weekCompletedFocus > 0 ? stats.weekFocusMs : nil
        let parts = [
            Self.count(stats.weekCompletedFocus, "block"),
            Self.count(stats.streakDays, "day").map { "streak \($0)" },
        ].compactMap(\.self)
        note = parts.isEmpty ? nil : parts.joined(separator: ", ")
        let most = stats.weekStarters.map(\.focusMs).max() ?? 0
        starters = stats.weekStarters.map {
            StarterRow(
                starter: $0.starter, blocks: Self.count($0.completedFocus, "block"), focusMs: $0.focusMs,
                share: Self.share($0.focusMs, of: most))
        }
        labels = Self.rows(stats.labels, unnamed: "No label")
        projects = stats.projects.contains { !$0.key.isEmpty } ? Self.rows(stats.projects, unnamed: "No project") : []
    }

    /// "1 block", "2 blocks"; nil for none.
    private static func count(_ n: Int, _ word: String) -> String? {
        n > 0 ? "\(n) \(word)\(n == 1 ? "" : "s")" : nil
    }

    private static func share(_ ms: Int64, of most: Int64) -> Double { most > 0 ? Double(ms) / Double(most) : 0 }

    private static func rows(_ groups: [StatGroup], unnamed: String) -> [Row] {
        let most = groups.map(\.focusMs).max() ?? 0
        return groups.map {
            Row(id: $0.key, name: $0.key.isEmpty ? unnamed : $0.key, focusMs: $0.focusMs, share: share($0.focusMs, of: most))
        }
    }
}

/// The live block, as the top of the column says it.
struct StatsNow: Equatable {
    enum End: Equatable {
        case until(ms: Int64)
        case paused
    }

    var time: String
    var spokenTime: String
    /// The label, or the kind of a break.
    var title: String
    var source: String
    var end: End

    /// Nil without a live block, and while the Daemon is out of reach: then nobody knows what runs.
    @MainActor init?(_ timer: TimerViewModel) {
        guard timer.isOnline, let block = timer.block else { return nil }
        switch timer.countdown.status {
        case .idle: return nil
        case .paused: end = .paused
        case .running: end = .until(ms: timer.countdown.endsMs ?? timer.nowMs)
        }
        time = timer.display
        spokenTime = timer.accessibilityTime
        title = block.kind.isBreak ? block.kind.title : block.displayLabel
        source = block.source
    }
}
