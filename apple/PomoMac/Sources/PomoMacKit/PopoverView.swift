import AppKit
import PomoUI
import SwiftUI

/// The menu bar popover: phase line, serif countdown, rule, label, one primary action, a row of quiet actions,
/// and today's total. Width 300, padding 20.
public struct PopoverView: View {
    var env: AppEnvironment
    @Environment(\.openWindow) private var openWindow

    public init(env: AppEnvironment) { self.env = env }

    private var model: TimerViewModel { env.timer }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            switch model.connection {
            case .online: timerBody
            case .connecting: connecting
            case let .offline(message): offline(message)
            }
            footer
        }
        .padding(20)
        .frame(width: 300)
        .background(Tokens.raised)
        .foregroundStyle(Tokens.ink)
    }

    // MARK: Timer

    private var phaseTint: Color { model.countdown.tint }

    private var timerBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            PhaseLine(
                glyph: model.glyph,
                title: model.phaseName,
                detail: model.phaseDetail,
                byline: model.sourceByline,
                tint: phaseTint,
                bylineIdentifier: "popover.source"
            )
            .accessibilityElement(children: .combine)
            .accessibilityLabel(phaseAccessibility)

            CountdownNumerals(
                countdownText, style: .popover, color: countdownColor,
                spokenLabel: model.isLive ? model.accessibilityTime : "\(model.settings.minutes(for: model.effectiveKind)) minutes",
                identifier: "popover.countdown"
            )
            .padding(.top, Tokens.space1)

            ProgressRule(countdown: model.countdown, tint: phaseTint, height: Tokens.rulePopoverSize)
                .padding(.top, Tokens.space3)

            TextField("What are you working on?", text: Binding(get: { model.labelDraft }, set: { model.labelDraft = $0 }))
                .font(Tokens.bodyFont)
                .underlineField()
                .onSubmit { Task { await model.commitLabel() } }
                .accessibilityLabel("Label")
                .padding(.top, Tokens.space4)

            controls
                .padding(.top, Tokens.space4)

            if let e = model.lastError {
                Text(e).font(Tokens.smallFont).foregroundStyle(Tokens.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Tokens.space2)
            }
        }
    }

    private var countdownText: String {
        model.isLive ? model.display : Countdown.format(remainingMs: model.settings.plannedMs(for: model.effectiveKind))
    }

    private var countdownColor: Color {
        model.countdown.status == .paused ? Tokens.muted : Tokens.ink
    }

    private var phaseAccessibility: String {
        guard model.isLive else { return "Ready, \(model.effectiveKind.title)" }
        let base = "\(model.phaseName), \(model.accessibilityTime)"
        return model.sourceTag.map { "\(base), \($0)" } ?? base
    }

    @ViewBuilder private var controls: some View {
        VStack(spacing: Tokens.space3) {
            if model.isLive {
                let paused = model.countdown.status == .paused
                Button {
                    Task { await model.togglePause() }
                } label: {
                    Text(paused ? "Resume" : "Pause")
                }
                .buttonStyle(PomoPrimaryButtonStyle(tone: .ink, height: 44))
                .keyboardShortcut(.defaultAction)
                .accessibilityLabel(paused ? "Resume" : "Pause")

                HStack(spacing: 0) {
                    quietButton("hourglass.badge.plus", "+5", "Add 5 minutes") { await model.extend() }
                    quietButton("forward.end", "Skip", "Skip") { await model.skip() }
                    quietButton("arrow.counterclockwise", "Reset", "Reset", muted: true) { await model.reset() }
                    quietButton("stop", "Stop", "Stop", muted: true) { await model.stop() }
                }
            } else {
                Picker("Block kind", selection: Binding(get: { model.effectiveKind }, set: { model.kindOverride = $0 })) {
                    ForEach(Kind.allCases, id: \.self) { Text(Self.pickerTitle($0)).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
                .accessibilityLabel("Block kind")

                Button {
                    Task { await model.start() }
                } label: {
                    Text("Start \(model.effectiveKind.title.lowercased()) · \(model.settings.minutes(for: model.effectiveKind)) min")
                }
                .buttonStyle(PomoPrimaryButtonStyle(tone: model.effectiveKind == .focus ? .focus : .ink, height: 44))
                .keyboardShortcut(.defaultAction)
                .accessibilityLabel("Start \(model.effectiveKind.title)")
            }
        }
    }

    static func pickerTitle(_ kind: Kind) -> String {
        switch kind {
        case .focus: "Focus"
        case .shortBreak: "Short"
        case .longBreak: "Long"
        }
    }

    private func quietButton(_ symbol: String, _ title: String, _ label: String, muted: Bool = false, action: @escaping () async -> Void) -> some View {
        Button {
            Task { await action() }
        } label: {
            HStack(spacing: Tokens.space1) {
                Image(systemName: symbol).imageScale(.small)
                Text(title)
            }
        }
        .buttonStyle(PomoSecondaryButtonStyle(muted: muted))
        .accessibilityLabel(label)
        .help(label)
    }

    // MARK: Connection states

    private var connecting: some View {
        VStack(spacing: Tokens.space3) {
            ProgressView().controlSize(.small)
            Text("Connecting to the Pomo daemon…").font(Tokens.smallFont).foregroundStyle(Tokens.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 140)
    }

    private func offline(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            PhaseLine(glyph: .offline, title: "Offline", tint: Tokens.danger)
            Text("The Pomo daemon is not running")
                .font(Tokens.bodyFont.weight(.semibold))
            Text(message)
                .font(Tokens.smallFont).foregroundStyle(Tokens.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button { model.retry() } label: { Text("Retry") }
                .buttonStyle(PomoPrimaryButtonStyle(tone: .ink, height: 44))
                .accessibilityLabel("Retry connecting to the daemon")
        }
        .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
    }

    // MARK: Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            Hairline()
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: Tokens.space2) {
                        Text("Today").font(Tokens.smallFont).foregroundStyle(Tokens.muted)
                        Text(model.isOnline ? formatDuration(ms: model.today.focusMs) : "—")
                            .font(.numeral).foregroundStyle(Tokens.ink)
                    }
                    if model.isOnline, let last = model.lastBlockSummary {
                        Text(last).font(Tokens.smallFont).foregroundStyle(Tokens.muted)
                    }
                }
                .accessibilityElement(children: .combine)
                Spacer()
                HStack(spacing: Tokens.space1) {
                    footerButton("chart.bar", "Statistics") { open("stats") }
                    footerButton("gearshape", "Settings") { open("settings") }
                    footerButton("power", "Quit Pomo") { NSApplication.shared.terminate(nil) }
                }
            }
        }
    }

    private func footerButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).foregroundStyle(Tokens.ink).frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }

    private func open(_ id: String) {
        openWindow(id: id)
        NSApp.activate(ignoringOtherApps: true)
    }
}
