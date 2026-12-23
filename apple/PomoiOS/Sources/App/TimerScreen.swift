import PomoKit
import PomoUI
import SwiftUI

/// The Timer: phase line at the top margin, the serif countdown about a third of the way down, the rule, the label,
/// one primary action and four quiet text buttons.
struct TimerScreen: View {
    var timer: TimerViewModel
    var sync: SyncCoordinator
    @FocusState private var labelFocused: Bool

    private var tint: Color { timer.countdown.tint }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                switch timer.connection {
                case .connecting: ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
                case let .offline(message): offline(message)
                case .online: content
                }
            }
            .padding(.horizontal, Tokens.space5)
            .padding(.top, Tokens.space5)
            .padding(.bottom, Tokens.space5)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Tokens.ground.ignoresSafeArea())
        .onChange(of: timer.phaseName) { _, name in
            AccessibilityNotification.Announcement(name == "Completed" ? "Block completed" : name).post()
        }
    }

    // MARK: Timer

    @ViewBuilder private var content: some View {
        PhaseLine(
            glyph: timer.glyph, title: timer.phaseName, detail: timer.phaseDetail,
            byline: timer.sourceTag.map { String($0.prefix(1).uppercased() + $0.dropFirst()) }, tint: tint,
            titleIdentifier: "timer.phase", bylineIdentifier: "timer.source"
        )

        // Puts the numerals about a third of the way down the screen.
        Color.clear.frame(height: 0).containerRelativeFrame(.vertical) { length, _ in length * 0.14 }

        CountdownNumerals(
            countdownText, style: .phone, color: timer.countdown.status == .paused ? Tokens.muted : Tokens.ink,
            spokenLabel: timer.accessibilityTime, identifier: "timer.countdown")

        ProgressRule(countdown: timer.countdown, tint: tint, height: Tokens.rulePhoneSize)
            .padding(.top, Tokens.space3)

        labelField
            .padding(.top, Tokens.space5)

        if timer.countdown.status == .idle {
            Picker("Next block", selection: Binding(get: { timer.effectiveKind }, set: { timer.kindOverride = $0 })) {
                ForEach(Kind.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.top, Tokens.space4)
            if let last = timer.lastBlockSummary {
                Text(last).font(Tokens.smallFont).foregroundStyle(Tokens.muted)
                    .padding(.top, Tokens.space2)
            }
        }

        controls
            .padding(.top, Tokens.space4)

        if let error = timer.lastError {
            Text(error).font(Tokens.smallFont).foregroundStyle(Tokens.danger)
                .padding(.top, Tokens.space3)
        }
        footer
            .padding(.top, Tokens.space5)
    }

    /// Live: the remaining time. Idle: the length the next block will have.
    private var countdownText: String {
        timer.isLive ? timer.display : Countdown.format(remainingMs: timer.settings.plannedMs(for: timer.effectiveKind))
    }

    private var labelField: some View {
        TextField("What are you working on?", text: Bindable(timer).labelDraft)
            .focused($labelFocused)
            .submitLabel(.done)
            .onSubmit { Task { await timer.commitLabel() } }
            .onChange(of: labelFocused) { _, focused in if !focused { Task { await timer.commitLabel() } } }
            .font(Tokens.bodyFont)
            .underlineField()
            .frame(minHeight: 44)
            .accessibilityLabel("Label")
    }

    // MARK: Controls

    @ViewBuilder private var controls: some View {
        VStack(spacing: Tokens.space3) {
            switch timer.countdown.status {
            case .idle:
                primary(
                    "Start \(timer.effectiveKind.title.lowercased()) · \(timer.settings.minutes(for: timer.effectiveKind)) min",
                    timer.effectiveKind == .focus ? .focus : .ink
                ) {
                    labelFocused = false
                    await timer.start()
                }
            case .running:
                primary(timer.isFinishedLocally ? "Finishing…" : "Pause", .ink) { await timer.pause() }
                    .disabled(timer.isFinishedLocally)
            case .paused:
                primary("Resume", .ink) { await timer.resume() }
            }
            if timer.isLive {
                HStack(spacing: 0) {
                    quiet("+5 min") { await timer.extend(minutes: 5) }
                    quiet("Skip") { await timer.skip() }
                    quiet("Reset", muted: true) { await timer.reset() }
                    quiet("Stop", muted: true) { await timer.stop() }
                }
            }
        }
    }

    private func primary(_ title: String, _ tone: PomoPrimaryButtonStyle.Tone, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: { Text(title) }
            .buttonStyle(PomoPrimaryButtonStyle(tone: tone, height: 52))
    }

    private func quiet(_ title: String, muted: Bool = false, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: { Text(title) }
            .buttonStyle(PomoSecondaryButtonStyle(muted: muted, minHeight: 44))
    }

    // MARK: States and footer

    private func offline(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            PhaseLine(glyph: .offline, title: "Offline", tint: Tokens.danger)
            Text("The timer is not available").font(Tokens.bodyFont.weight(.semibold))
            Text(message).font(Tokens.smallFont).foregroundStyle(Tokens.muted)
            primary("Retry", .ink) { timer.retry() }
        }
        .padding(.top, Tokens.space6)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: Tokens.space1) {
            Hairline().padding(.bottom, Tokens.space2)
            // One line when it fits; at the largest Dynamic Type sizes the completed count drops to its own line.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Tokens.space2) {
                    todayTotal
                    completedCount(prefix: "· ").fixedSize()
                }
                VStack(alignment: .leading, spacing: Tokens.space1) {
                    todayTotal
                    completedCount(prefix: "")
                }
            }
            .accessibilityElement(children: .combine)
            Text(syncLine)
                .font(Tokens.smallFont)
                .foregroundStyle(sync.lastError == nil ? Tokens.muted : Tokens.danger)
        }
    }

    private var todayTotal: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.space2) {
            Text("Today").font(Tokens.smallFont).foregroundStyle(Tokens.muted)
            Text(formatDuration(ms: timer.today.focusMs)).font(.numeral).foregroundStyle(Tokens.ink)
        }
        .fixedSize()
    }

    private func completedCount(prefix: String) -> some View {
        Text("\(prefix)\(timer.today.completedFocus) completed").font(Tokens.smallFont).foregroundStyle(Tokens.muted)
    }

    private var syncLine: String {
        if sync.isSyncing { return "Syncing…" }
        if let e = sync.lastError { return "Sync problem: \(e)" }
        guard let ms = sync.lastSyncMs else { return "Not synced yet" }
        return "Synced \(Date(timeIntervalSince1970: Double(ms) / 1000).formatted(date: .omitted, time: .shortened))"
    }
}
