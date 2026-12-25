import PomoUI
import SwiftUI

/// The Statistics window: the week as true time at the left, its figures in words beside it. It reads by itself
/// whenever the week may have changed.
public struct StatsView: View {
    var stats: StatsViewModel
    var timer: TimerViewModel
    /// Stops the clock of the picture at a moment.
    var fixedNowMs: Int64?
    @State private var reloader = StatsReloader()

    public init(stats: StatsViewModel, timer: TimerViewModel) { self.stats = stats; self.timer = timer }

    /// On a large screen the parts stay together in the middle: wider, a block would be a slab, not a line of a day.
    private static let weekWidth: CGFloat = 1100
    private static let height: CGFloat = 1000
    private static let columnWidth: CGFloat = 184

    public var body: some View {
        let phase = StatsPhase(stats)
        HStack(alignment: .top, spacing: Tokens.space4) {
            main(phase)
                .frame(maxWidth: Self.weekWidth, maxHeight: .infinity)
                .accessibilityElement(children: .contain)
            if hasColumn(phase) {
                StatsColumn(stats: stats, timer: timer, reload: reload)
                    .frame(width: Self.columnWidth + StatsColumn.margin)
                    .accessibilityElement(children: .contain)
            }
        }
        .padding(.leading, Tokens.space1)  // the hours of the picture bring their own margin
        .frame(maxHeight: Self.height)
        .frame(minWidth: 720, maxWidth: .infinity, minHeight: 440, maxHeight: .infinity)
        .background(Tokens.ground)
        .foregroundStyle(Tokens.ink)
        .toolbarBackground(Tokens.ground, for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
        .onAppear(perform: reload)
        .onChange(of: StatsReloadKey(timer)) { reload() }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            reload()
        }
    }

    // Not a `.task`: its cancellation would reach the Daemon client as an error.
    private func reload() {
        Task { await reloader.reload { await stats.load() } }
    }

    @ViewBuilder private func main(_ phase: StatsPhase) -> some View {
        switch phase {
        case .loading:
            StatsWaiting()
        case let .failed(reason):
            StatsFailure(reason: reason, isReading: stats.isLoading, retry: reload)
        case .week:
            WeekPicture(blocks: stats.weekBlocks, density: .full, nowMs: fixedNowMs)
                .padding(.top, Tokens.space1)
        }
    }

    /// An empty week has no figures: its one sentence stands in the middle. While loading the place is kept, so the
    /// week appears where it stays.
    private func hasColumn(_ phase: StatsPhase) -> Bool {
        let isLive = timer.isOnline && timer.isLive
        switch phase {
        case .loading: return true
        case .failed: return isLive
        case let .week(oldBecause): return isLive || oldBecause != nil || !StatsSummary(stats).isEmpty
        }
    }
}

/// The first read. It takes a moment only when the Daemon has to start, so it says nothing before that.
private struct StatsWaiting: View {
    @State private var isSlow = false

    var body: some View {
        ProgressView { Text("Reading your blocks").font(Tokens.bodyFont).foregroundStyle(Tokens.muted) }
            .controlSize(.small)
            .opacity(isSlow ? 1 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task {
                try? await Task.sleep(for: .milliseconds(400))
                isSlow = true
            }
    }
}

private struct StatsFailure: View {
    var reason: String
    var isReading: Bool
    var retry: () -> Void

    var body: some View {
        VStack(spacing: Tokens.space2) {
            Text("Your blocks could not be read").font(Tokens.headingFont).accessibilityAddTraits(.isHeader)
            Text(verbatim: reason).foregroundStyle(Tokens.muted).textSelection(.enabled).lineLimit(6)
            Text("Try again. If that does not help, quit Pomo and open it again.")
                .foregroundStyle(Tokens.muted)
            Button("Try again", action: retry)
                .controlSize(.large)
                .disabled(isReading)
                .padding(.top, Tokens.space2)
        }
        .font(Tokens.bodyFont)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 380)
        .padding(Tokens.space4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
