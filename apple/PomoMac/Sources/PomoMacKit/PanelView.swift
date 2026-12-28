import AppKit
import Observation
import PomoUI
import SwiftUI

/// One place where the panel's content is shown (the panel, or the Pomo window) and what only that place knows.
@MainActor @Observable
public final class PanelSurface {
    /// The block whose label is being edited here. Another live block ends the editing by itself.
    package var editing: String?
    /// Bumped to put the cursor in the idle field.
    fileprivate var fieldRequests = 0
    /// Says where Pomo lives, under the content of the first window.
    package var showsIntro = false
    @ObservationIgnored var onResize: ((CGSize) -> Void)?

    public init() {}

    /// Opening while idle puts the cursor in the field; a live block's label stays text.
    func opened(_ timer: TimerViewModel) {
        later { [self] in
            if !timer.isLive { fieldRequests += 1 }
        }
    }

    /// SwiftUI drops a request for the cursor that comes before it has drawn the window for the first time.
    private func later(_ request: @escaping @MainActor () -> Void) {
        DispatchQueue.main.async { request() }
    }

    /// Puts the cursor in the label: the live block's, or the idle field.
    func editLabel(of timer: TimerViewModel) {
        later { [self] in
            if timer.isLive { editing = timer.block?.id } else { fieldRequests += 1 }
        }
    }

    func closed(_ timer: TimerViewModel) {
        finishEditing(of: timer)
        fieldRequests = 0
    }

    func finishEditing(of timer: TimerViewModel) {
        guard let blockId = editing else { return }
        editing = nil
        Task { await timer.commitLabel(of: blockId) }
    }
}

/// State, serif countdown, rule, label, one main action, the quiet ones, and today's total. 300 wide. Everything down
/// to the main button has one height in every state, so the button never moves.
public struct PanelView: View {
    var app: PomoAppDelegate
    var surface: PanelSurface
    @FocusState private var typing: Bool

    public init(app: PomoAppDelegate, surface: PanelSurface) { self.app = app; self.surface = surface }

    private var model: TimerViewModel { app.env.timer }
    private var paused: Bool { model.countdown.status == .paused }

    private static let width: CGFloat = 300
    private static let digitsHeight: CGFloat = 104
    private static let labelHeight: CGFloat = 38
    private static let rowHeight: CGFloat = 28
    /// From the state line to the main button.
    private static let upperHeight: CGFloat = 185

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if case let .offline(detail) = model.connection { offline(detail) } else { timer }
            }
            Hairline().padding(.top, Tokens.space4)
            today.padding(.top, Tokens.space3)
            links.padding(.top, Tokens.space3)
            if surface.showsIntro { intro.padding(.top, Tokens.space4) }
        }
        .padding(Tokens.space4)
        .frame(width: Self.width)
        .fixedSize()
        .background(Tokens.raised)
        .foregroundStyle(Tokens.ink)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { surface.onResize?($0) }
        .onChange(of: model.isLive) { _, live in if !live { typing = true } }
        .onChange(of: surface.fieldRequests, initial: true) { _, requests in if requests > 0 { typing = true } }
        .onChange(of: typing) { _, typing in if !typing { surface.finishEditing(of: model) } }
    }

    // MARK: Timer

    @ViewBuilder private var timer: some View {
        VStack(alignment: .leading, spacing: 0) {
            stateLine
            CountdownNumerals(
                countdownText, style: .popover, color: paused || !model.isOnline ? Tokens.muted : nil,
                spokenLabel: model.isLive ? model.accessibilityTime : "\(model.settings.minutes(for: model.effectiveKind)) minutes"
            )
            // Its own line is higher than the digits; a lower proposal would shrink them.
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: Self.digitsHeight)
            .padding(.leading, -Tokens.space1).padding(.trailing, -3)
            .padding(.top, Tokens.space2)
            ProgressRule(countdown: model.countdown, tint: model.countdown.tint, height: Tokens.rulePopoverSize)
                .padding(.top, Tokens.space1)
            Group { if model.isLive { liveLabel } else { idleField } }
                .frame(height: Self.labelHeight, alignment: model.isLive ? .topLeading : .bottomLeading)
                .padding(.top, Tokens.space3)
        }
        .frame(height: Self.upperHeight, alignment: .topLeading)

        mainButton.padding(.top, Tokens.space3)

        Group { if model.isLive { liveActions } else { kinds } }
            .frame(height: Self.rowHeight)
            .padding(.top, Tokens.space2)

        if let error = model.lastError {
            Text(error)
                .font(Tokens.smallFont).foregroundStyle(Tokens.danger)
                .lineLimit(1).help(error)
                .padding(.top, Tokens.space2)
        }
    }

    private var stateLine: some View {
        HStack(spacing: Tokens.space2) {
            Image(systemName: model.glyph.symbol)
                .imageScale(.small)
                .foregroundStyle(model.glyphTint)
                .accessibilityHidden(true)
            stateWords.font(Tokens.bodyFont).lineLimit(1)
        }
        .frame(height: 16)
        .accessibilityElement(children: .combine)
    }

    private var stateWords: Text {
        guard model.isOnline else { return Text("Getting the timer…") }
        let kind = model.countdown.kind?.title ?? Kind.focus.title
        switch model.countdown.status {
        case .idle: return Text("Ready").bold()
        case .paused: return Text("\(Text("Paused").bold()), \(kind)")
        case .running:
            guard !model.isFinishedLocally, let ends = model.countdown.endsMs else { return Text("\(Text(kind).bold()) finished") }
            let time = Date(timeIntervalSince1970: Double(ends) / 1000)
            return Text("\(Text(kind).bold()) until \(time, format: .dateTime.hour().minute())")
        }
    }

    private var countdownText: String {
        model.isLive ? model.display : Countdown.format(remainingMs: model.settings.plannedMs(for: model.effectiveKind))
    }

    // MARK: Label

    /// Writes go out with the block this field was drawn for: a key can still arrive after another block went live.
    private func draft(for blockId: String?) -> Binding<String> {
        Binding(get: { model.labelDraft }, set: { model.type($0, for: blockId) })
    }

    private var idleField: some View {
        TextField("Label", text: draft(for: nil), prompt: Text("What are you working on?").foregroundStyle(Tokens.muted))
            .font(Tokens.bodyFont)
            .underlineField()
            .focused($typing)
            .onSubmit { app.run(.toggle) }
    }

    /// Text until he asks to change it, so that nothing he types can rename a block an agent just started.
    private var liveLabel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if let id = model.block?.id, surface.editing == id {
                    TextField("Label", text: draft(for: id), prompt: Text("No label").foregroundStyle(Tokens.muted))
                        .textFieldStyle(.plain)
                        .overlay(alignment: .bottom) { Hairline() }
                        .focused($typing)
                        .onSubmit { surface.finishEditing(of: model) }
                        .onAppear { typing = true }
                        .id(id)
                } else {
                    Button { app.run(.editLabel) } label: {
                        Text(shownLabel).lineLimit(1).truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("\(shownLabel)\n\(TimerCommand.editLabel.tooltip)")
                    .accessibilityHint("Changes the label")
                }
            }
            .frame(height: 21)
            if let block = model.block { SignatureLine(source: block.source) }
        }
        .font(Tokens.titleFont.weight(.semibold))
    }

    private var shownLabel: String {
        let text = model.labelDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "No label" : text
    }

    // MARK: Actions

    private var mainTitle: String {
        switch model.countdown.status {
        case .idle: "Start \(model.effectiveKind.title.lowercased())"
        case .running: model.isFinishedLocally ? "Finishing…" : "Pause"
        case .paused: "Resume"
        }
    }

    private var mainButton: some View {
        Button(mainTitle) { app.run(.toggle) }
            .buttonStyle(MainButtonStyle(startsFocus: !model.isLive && model.effectiveKind == .focus, hint: globalKey))
            // While a field has the cursor, its own Return acts: one press, one command.
            .keyboardShortcut(typing ? nil : .defaultAction)
            .disabled(!TimerCommand.toggle.isEnabled(model))
            .help(TimerCommand.toggle.tooltip)
    }

    /// The shortcut that works from every app, when there is one and the system accepted it.
    private var globalKey: String? {
        app.env.shortcuts.errors[.toggle] == nil ? app.env.shortcuts.combos[.toggle]?.display : nil
    }

    private var liveActions: some View {
        HStack(spacing: Tokens.space2) {
            action(.extend, "+5 min").accessibilityLabel("Add 5 minutes")
            action(.skip, "Skip")
            action(.reset, "Reset")
            action(.stop, "Stop")
        }
    }

    private func action(_ command: TimerCommand, _ title: String) -> some View {
        smallButton(title) { app.run(command) }.help(command.tooltip)
    }

    private func smallButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).lineLimit(1).fixedSize().frame(maxWidth: .infinity) }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .font(Tokens.bodyFont)
    }

    private var kinds: some View {
        KindPicker(kind: Binding(get: { model.effectiveKind }, set: { model.kindOverride = $0 }))
            .disabled(!model.isOnline)
            .help("Focus ⌘1, short break ⌘2, long break ⌘3")
    }

    // MARK: Not reachable

    @ViewBuilder private func offline(_ detail: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            HStack(spacing: Tokens.space2) {
                Image(systemName: Glyph.offline.symbol).imageScale(.small).accessibilityHidden(true)
                Text("Pomo cannot reach its timer").font(Tokens.headingFont)
            }
            .frame(height: 16)
            Text("The part of Pomo that keeps the time did not answer. Press Try again. If that does not help, quit Pomo and open it again.")
                .font(Tokens.bodyFont)
                .fixedSize(horizontal: false, vertical: true)
            Text(detail)
                .font(Tokens.smallFont).foregroundStyle(Tokens.muted)
                .lineLimit(4).textSelection(.enabled).help(detail)
        }
        .frame(maxWidth: .infinity, minHeight: Self.upperHeight, maxHeight: Self.upperHeight, alignment: .topLeading)

        Button("Try again") { model.retry() }
            .buttonStyle(MainButtonStyle(startsFocus: false, hint: nil))
            .keyboardShortcut(.defaultAction)
            .padding(.top, Tokens.space3)
        Text("Pomo also keeps trying by itself.")
            .font(Tokens.smallFont).foregroundStyle(Tokens.muted)
            .frame(maxWidth: .infinity).frame(height: Self.rowHeight)
            .padding(.top, Tokens.space2)
    }

    // MARK: Below the line

    private var today: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Today").font(Tokens.headingFont)
            Spacer()
            Text(todayWords).font(.numeral)
        }
        .accessibilityElement(children: .combine)
    }

    private var todayWords: String {
        guard model.isOnline else { return "Not known yet" }
        return Self.todayWords(model.today)
    }

    static func todayWords(_ today: Today) -> String {
        let time = formatDuration(ms: today.focusMs)
        switch today.completedFocus {
        case 0: return today.focusMs < 30_000 ? "No focus yet" : time
        case 1: return "\(time), 1 block"
        default: return "\(time), \(today.completedFocus) blocks"
        }
    }

    private var links: some View {
        HStack(spacing: Tokens.space2) {
            smallButton("Statistics") { app.openStatistics() }.help("Open Statistics (⌘Y)")
            smallButton("Settings…") { app.openSettings() }.help("Open Settings (⌘,)")
            smallButton("Quit") { NSApp.terminate(nil) }.help("Quit Pomo (⌘Q)")
        }
    }

    private var intro: some View {
        Text("Pomo lives in the menu bar, at the top of the screen. Look for \(Image(systemName: Glyph.idle.symbol))")
            .font(Tokens.bodyFont)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("Pomo lives in the menu bar, at the top of the screen. Look for a circle.")
    }
}

/// The main action: `accent` when the press starts a focus block, `ink` otherwise. `hint` is the shortcut that works
/// from every app.
struct MainButtonStyle: ButtonStyle {
    var startsFocus: Bool
    var hint: String?
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Tokens.headingFont)
            .frame(maxWidth: .infinity, minHeight: 32)
            .overlay(alignment: .trailing) {
                if let hint {
                    Text(hint).font(Tokens.bodyFont).padding(.trailing, Tokens.space3 + 2).accessibilityHidden(true)
                }
            }
            .foregroundStyle(startsFocus ? Tokens.onAccent : Tokens.raised)
            .background((startsFocus ? Tokens.accent : Tokens.ink).opacity(configuration.isPressed ? 0.8 : 1), in: Capsule())
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Capsule())
            .contentShape(.focusEffect, Capsule())
            .animation(Tokens.press, value: configuration.isPressed)
    }
}

/// Apple's segmented control, straight from AppKit: SwiftUI's makes all parts as wide as the widest and then stands
/// out of the panel. Here each part has the width of its words.
private struct KindPicker: NSViewRepresentable {
    @Binding var kind: Kind

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            labels: Kind.allCases.map(\.title), trackingMode: .selectOne,
            target: context.coordinator, action: #selector(Coordinator.choose))
        control.controlSize = .large
        control.segmentDistribution = .fillProportionally
        #if compiler(>=6.2)
        if #available(macOS 26, *) { control.borderShape = .capsule }
        #endif
        // Apple writes white on it in both appearances. By itself it is the system's blue, louder than the red.
        control.selectedSegmentBezelColor = NSColor(Tokens.muted.fixed(.light))
        control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        control.setAccessibilityLabel("Block kind")
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.kind = $kind
        control.isEnabled = context.environment.isEnabled
        control.selectedSegment = Kind.allCases.firstIndex(of: kind) ?? 0
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSSegmentedControl, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? nsView.fittingSize.width, height: proposal.height ?? nsView.fittingSize.height)
    }

    func makeCoordinator() -> Coordinator { Coordinator(kind: $kind) }

    @MainActor final class Coordinator: NSObject {
        var kind: Binding<Kind>
        init(kind: Binding<Kind>) { self.kind = kind }
        @objc func choose(_ sender: NSSegmentedControl) { kind.wrappedValue = Kind.allCases[sender.selectedSegment] }
    }
}
