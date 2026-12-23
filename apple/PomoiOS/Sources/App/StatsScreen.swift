import PomoUI
import SwiftUI

struct StatsScreen: View {
    var stats: StatsViewModel
    var timer: TimerViewModel

    var body: some View {
        ScrollView {
            StatsContent(stats: stats)
                .padding(.horizontal, Tokens.space5)
                .padding(.vertical, Tokens.space5)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Tokens.ground.ignoresSafeArea())
        .refreshable { await stats.load() }
        .task { await stats.load() }
        .onChange(of: timer.today) { _, _ in Task { await stats.load() } }
        .onChange(of: timer.resyncCount) { _, _ in Task { await stats.load() } }
    }
}
