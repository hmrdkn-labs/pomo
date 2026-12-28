import PomoPhone
import PomoUI
import SwiftUI

struct StatsScreen: View {
    var stats: StatsViewModel
    var timer: TimerViewModel
    var openSettings: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView { StatsPage(stats: stats) }
                .background(Tokens.ground.ignoresSafeArea())
                .navigationTitle("Stats")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Settings", systemImage: "gearshape", action: openSettings)
                    }
                }
                .refreshable { await stats.load() }
        }
        .task { await stats.load() }
        .onChange(of: timer.today) { _, _ in Task { await stats.load() } }
        .onChange(of: timer.resyncCount) { _, _ in Task { await stats.load() } }
    }
}
