import PomoUI
import SwiftUI

/// The Timer: phase, countdown over its rule, what the block is and who started it, one main action with the quieter
/// ones under it, and today's blocks. The app puts it in a scroll view on `ground`.
public struct TimerPage<SettingsButton: View>: View {
    var timer: TimerViewModel
    var syncProblem: String?
    var settingsButton: SettingsButton
    @FocusState private var focusedField: LabelOwner?
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone

    /// `syncProblem` is one sentence, only while the other devices cannot be reached.
    public init(timer: TimerViewModel, syncProblem: String?, @ViewBuilder settingsButton: () -> SettingsButton) {
        self.timer = timer; self.syncProblem = syncProblem; self.settingsButton = settingsButton()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch timer.connection {
            case .connecting: LateSpinner()
            case let .offline(message): offline(message)
            case .online: content
            }
        }
        .padding(.horizontal, Tokens.space5)
        .padding(.bottom, Tokens.space5)
        .foregroundStyle(Tokens.ink)
        .onChange(of: timer.phaseName) { _, name in
            AccessibilityNotification.Announcement(name == "Completed" ? "Block completed" : name).post()
        }
        .onChange(of: focusedField) { left, _ in
            if let left { Task { await timer.commitLabel(of: left.blockId) } }
        }
    }

    @ViewBuilder private var content: some View {
        top(PhaseLine(
            glyph: timer.glyph, title: timer.phaseName, detail: phaseDetail, tint: timer.countdown.tint,
            titleIdentifier: "timer.phase"))

        DigitsOverRule(gap: Tokens.space3) {
            digits
            ProgressRule(countdown: timer.countdown, tint: timer.countdown.tint, height: Tokens.rulePhoneSize)
        }

        labelSlot
            .padding(.vertical, Tokens.space4)

        mainButton

        Group {
            if timer.isLive { quietButtons } else { kindPicker }
        }
        .frame(minHeight: 44)
        .padding(.top, Tokens.space3)

        if let error = timer.lastError {
            sentence(error, Tokens.danger).padding(.top, Tokens.space3)
        }

        SectionHead(
            title: "Today",
            total: "\(formatDuration(ms: timer.today.focusMs)), \(blockCount(timer.today.completedFocus))")
            .padding(.top, Tokens.space6)
            .padding(.bottom, Tokens.space2)
        SignedBlockList(blocks: timer.todayBlocks)

        if let syncProblem {
            sentence(syncProblem, Tokens.muted).padding(.top, Tokens.space4)
        }
    }

    // MARK: Phase and time

    /// At least 44 points, and always room for two lines of its own text, so nothing below moves with the phase.
    private func top(_ phase: PhaseLine) -> some View {
        ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                Text(verbatim: " ").font(Tokens.headingFont)
                Text(verbatim: " ").font(Tokens.bodyFont)
            }
            .hidden()
            HStack(spacing: Tokens.space2) {
                phase
                settingsButton.padding(.trailing, -Tokens.space2)  // where a top bar has its button
            }
        }
        .frame(minHeight: 44)
    }

    private var phaseDetail: String? {
        guard timer.countdown.status == .running, !timer.isFinishedLocally, let end = timer.countdown.endsMs else {
            return timer.phaseDetail
        }
        return "until \(clockTime(ms: end, timeZone: timeZone, locale: locale))"
    }

    /// Live: the time left. Idle: the length the next block will have. Digits stand on one line, and `00:00` keeps
    /// their room, so a time that is wider and therefore smaller moves nothing.
    private var digits: some View {
        ZStack(alignment: .leadingLastTextBaseline) {
            CountdownNumerals("00:00", style: .phone).hidden()
            CountdownNumerals(
                timer.isLive
                    ? timer.display : Countdown.format(remainingMs: timer.settings.plannedMs(for: timer.effectiveKind)),
                style: .phone, color: timer.countdown.status == .paused ? Tokens.muted : Tokens.ink,
                spokenLabel: timer.isLive ? timer.accessibilityTime : nil, identifier: "timer.countdown")
        }
        // The large digits have empty edges of their own; their ink stands on the margin.
        .padding(.horizontal, -Tokens.space1)
    }

    // MARK: Label

    /// As high as a label with its signature in every state, so the main button never moves. Only a label that wraps
    /// at an accessibility size makes it higher.
    private var labelSlot: some View {
        let owner = LabelOwner(blockId: timer.block?.id)
        let editable = timer.block.map { !$0.starter.isAgent } ?? true
        return ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                Text(verbatim: " ").font(Self.labelFont)
                SignatureLine(starter: .you, style: .body)
            }
            .hidden()
            if let block = timer.block {
                VStack(alignment: .leading, spacing: 0) {
                    if editable {
                        labelField(owner, font: Self.labelFont)
                            .overlay(alignment: .bottom) { if focusedField == owner { underline } }
                    } else {
                        Text(verbatim: block.displayLabel).font(Self.labelFont).modifier(LabelLines())
                    }
                    SignatureLine(starter: block.starter, style: .body)
                        .accessibilityIdentifier("timer.source")
                }
            } else {
                labelField(owner, font: Tokens.bodyFont)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { if timer.block == nil { underline } }
        .contentShape(Rectangle())
        .onTapGesture { if editable { focusedField = owner } }
    }

    private static var labelFont: Font { Tokens.titleFont.weight(.semibold) }

    private var underline: some View { Rectangle().fill(Tokens.muted).frame(height: 1) }

    /// The identity is the block's: a block that starts elsewhere brings a new field, and the keyboard goes.
    private func labelField(_ owner: LabelOwner, font: Font) -> some View {
        let isFocused = focusedField == owner
        // A live block already has its kind: a break is not something you are working on.
        let placeholder = owner.blockId == nil ? "What are you working on?" : "Add a label"
        return ZStack(alignment: .leading) {
            // A field cannot shrink, wrap or end in "…" as the label does, so outside editing the words are a text.
            Text(verbatim: timer.labelDraft.isEmpty ? placeholder : timer.labelDraft)
                .font(font)
                .foregroundStyle(timer.labelDraft.isEmpty ? Tokens.muted : Tokens.ink)
                .modifier(LabelLines())
                .opacity(isFocused && !timer.labelDraft.isEmpty ? 0 : 1)
                .accessibilityHidden(true)
            TextField("", text: Binding(
                get: { timer.labelDraft }, set: { timer.edit(label: $0, of: owner.blockId) }))
                .textFieldStyle(.plain)
                .font(font)
                .foregroundStyle(isFocused ? Tokens.ink : .clear)
                .tint(Tokens.ink)
                .focused($focusedField, equals: owner)
                .submitLabel(.done)
                .onSubmit { Task { await timer.commitLabel(of: owner.blockId) } }
                .accessibilityLabel("Label")
                .accessibilityHint(placeholder)
        }
        .id(owner)
    }

    // MARK: Buttons

    @ViewBuilder private var mainButton: some View {
        switch timer.countdown.status {
        case .idle:
            Button("Start \(timer.effectiveKind.title.lowercased())") {
                focusedField = nil
                Task { await timer.start() }
            }
            .buttonStyle(MainButtonStyle(startsFocus: timer.effectiveKind == .focus))
        case .running:
            Button(timer.isFinishedLocally ? "Finishing…" : "Pause") { Task { await timer.pause() } }
                .buttonStyle(MainButtonStyle())
                .disabled(timer.isFinishedLocally)
        case .paused:
            Button("Resume") { Task { await timer.resume() } }
                .buttonStyle(MainButtonStyle())
        }
    }

    private var kindPicker: some View {
        Picker("Next block", selection: Binding(get: { timer.effectiveKind }, set: { timer.kindOverride = $0 })) {
            ForEach(Kind.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    private var quietButtons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.space2) { extend; skip; reset; stop }
            VStack(spacing: Tokens.space2) {
                HStack(spacing: Tokens.space2) { extend; skip }
                HStack(spacing: Tokens.space2) { reset; stop }
            }
            VStack(spacing: Tokens.space2) { extend; skip; reset; stop }
        }
        .buttonStyle(QuietButtonStyle())
    }

    private var extend: some View { Button("+5 min") { Task { await timer.extend(minutes: 5) } } }
    private var skip: some View { Button("Skip") { Task { await timer.skip() } } }
    private var reset: some View { Button("Reset") { Task { await timer.reset() } } }
    private var stop: some View { Button("Stop") { Task { await timer.stop() } } }

    // MARK: Other states

    private func offline(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            top(PhaseLine(glyph: .offline, title: "Offline", tint: Tokens.danger))
            VStack(alignment: .leading, spacing: Tokens.space1) {
                Text("The timer is not available").font(Tokens.titleFont.weight(.semibold))
                sentence(message, Tokens.muted)
            }
            Button("Retry") { timer.retry() }
                .buttonStyle(MainButtonStyle())
        }
    }

    private func sentence(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(Tokens.smallFont)
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Whose label a field edits: a block's, or with nil the next block's.
private struct LabelOwner: Hashable {
    var blockId: String?
}

/// One line that shrinks a little and then ends in "…"; at accessibility sizes as many lines as it needs.
private struct LabelLines: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        if typeSize.isAccessibilitySize {
            content.fixedSize(horizontal: false, vertical: true)
        } else {
            content.lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}

/// Nothing for a second, then a spinner: opening is nearly always faster than that.
private struct LateSpinner: View {
    @State private var isLate = false

    var body: some View {
        ProgressView()
            .opacity(isLate ? 1 : 0)
            .frame(maxWidth: .infinity)
            .padding(.top, 80)
            .task {
                try? await Task.sleep(for: .seconds(1))
                isLate = true
            }
    }
}

/// The digits with the rule a fixed distance under the line they stand on, whatever size they have shrunk to.
/// Below that line a font keeps room for letters like "g", which digits do not need.
private struct DigitsOverRule: Layout {
    var gap: CGFloat

    private func ruleTop(_ subviews: Subviews, width: CGFloat?) -> CGFloat {
        subviews[0].dimensions(in: ProposedViewSize(width: width, height: nil))[.lastTextBaseline] + gap
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let digits = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let rule = subviews[1].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(
            width: proposal.width ?? digits.width, height: ruleTop(subviews, width: proposal.width) + rule.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let size = ProposedViewSize(width: bounds.width, height: nil)
        subviews[0].place(at: bounds.origin, proposal: size)
        subviews[1].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + ruleTop(subviews, width: bounds.width)), proposal: size)
    }
}
