import PomoUI
import SwiftUI

// What the Lock Screen and the Dynamic Island show, without ActivityKit, WidgetKit or AppIntents, so it can be drawn on
// any platform. Between two updates only the system's timer text and timer bar move; everything else is true while it
// stands still. Colours are the dark ones in both appearances (`ActivityPalette`).

/// What the activity says about its block.
enum ActivityLook { case running, paused, over }

extension LiveActivityContent {
    func look(isStale: Bool) -> ActivityLook {
        if paused { return .paused }
        return isStale || endDate <= .now ? .over : .running
    }

    /// The block ended while the app was closed: there is nothing left to pause.
    public func isOver(isStale: Bool) -> Bool { look(isStale: isStale) == .over }

    /// Glyph, rule and island edge: `accent` or `break` while it runs, `muted` otherwise.
    public func tint(isStale: Bool) -> Color {
        look(isStale: isStale) == .running ? ActivityPalette.tint(for: kind) : ActivityPalette.muted
    }

    /// The whole activity as one sentence for VoiceOver.
    fileprivate func sentence(_ look: ActivityLook) -> Text {
        let rest = [label, source.map { Starter(source: $0).phrase }].compactMap { $0 }.map { ", \($0)" }.joined()
        switch look {
        case .running:
            return Text("\(kind.title), \(timerText) left\(rest)")
        case .paused:
            let left = Duration.seconds((remainingMs + 999) / 1000)
                .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
            return Text("\(kind.title) paused, \(left) left\(rest)")
        case .over:
            return Text("\(kind.title) done, ended \(Text(endDate, style: .time))\(rest)")
        }
    }

    fileprivate var timerText: Text { Text(timerInterval: interval, countsDown: true, showsHours: false) }
}

// MARK: Lock Screen and expanded island

/// The Lock Screen. `action` is the button; the view leaves it out when the block is over.
public struct LiveActivityLockScreen<Action: View>: View {
    var content: LiveActivityContent
    var isStale: Bool
    var action: Action

    public init(content: LiveActivityContent, isStale: Bool, @ViewBuilder action: () -> Action) {
        self.content = content; self.isStale = isStale; self.action = action()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space2) {
            HStack(spacing: Tokens.space3) {
                LiveActivityDigits(content: content, isStale: isStale)
                if !content.isOver(isStale: isStale) { action }
            }
            LiveActivityFoot(content: content, isStale: isStale)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 18)
        // The system cuts what is below 160 points; two lines of a larger text do not fit above it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// The time left in the large serif. It speaks for the whole activity, so everything around it but the button is
/// hidden from VoiceOver.
public struct LiveActivityDigits: View {
    var content: LiveActivityContent
    var isStale: Bool

    public init(content: LiveActivityContent, isStale: Bool) { self.content = content; self.isStale = isStale }

    public var body: some View {
        TimeLeft(content: content, look: content.look(isStale: isStale), alignment: .leading)
            .font(CountdownNumerals.Style.activity.font)
            .minimumScaleFactor(0.3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            // The digits have no descenders: their line is higher than what is seen.
            .frame(height: 52)
    }
}

/// Under the digits: the rule, then what the block is, who started it, and until when.
public struct LiveActivityFoot: View {
    var content: LiveActivityContent
    var isStale: Bool

    public init(content: LiveActivityContent, isStale: Bool) { self.content = content; self.isStale = isStale }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space2) {
            Rule(content: content, look: content.look(isStale: isStale), height: Tokens.rulePhoneSize)
            words
                .font(Tokens.smallFont)
                .foregroundStyle(ActivityPalette.ink)
                .lineLimit(1)
        }
        .accessibilityHidden(true)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// Two lines at most. The phase stands beside the label; when both do not fit, beside the signature. Without a
    /// label it stands beside the signature, or under it.
    @ViewBuilder private var words: some View {
        if let label = content.label {
            let name = Text(label).fontWeight(.semibold)
            ViewThatFits(in: .horizontal) {
                VStack(alignment: .leading, spacing: Tokens.space1) {
                    row(name, phase(full: true))
                    // No ideal width: a long name is cut, and does not push the phase off the first line.
                    signature.frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: Tokens.space1) {
                    name
                    signatureLine
                }
            }
        } else {
            ViewThatFits(in: .horizontal) {
                row(signature, phase(full: true))
                VStack(alignment: .leading, spacing: Tokens.space1) {
                    signature
                    ViewThatFits(in: .horizontal) { phase(full: true); phase(full: false) }
                }
            }
        }
    }

    /// The signature with as much of the phase as there is room for, at least its glyph; a long name keeps its ends.
    private var signatureLine: some View {
        ViewThatFits(in: .horizontal) {
            row(signature, phase(full: true))
            row(signature, phase(full: false))
            row(signature.frame(minWidth: 0, idealWidth: 150), phase(full: false))
            row(signature, LiveActivityGlyph(content: content, isStale: isStale).imageScale(.small))
        }
    }

    @ViewBuilder private var signature: some View {
        if let source = content.source {
            SignatureLine(source: source, style: .subheadline, color: ActivityPalette.ink)
        }
    }

    private func row(_ leading: some View, _ trailing: some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.space3) {
            ZStack { leading }.frame(maxWidth: .infinity, alignment: .leading)
            trailing.fixedSize()
        }
    }

    private func phase(full: Bool) -> some View {
        let end = Text(content.endDate, style: .time)
        let words = switch content.look(isStale: isStale) {
        case .running: full ? Text("\(content.kind.title) until \(end)") : Text("until \(end)")
        case .paused: Text(content.phaseName)
        case .over: Text("ended \(end)")
        }
        return HStack(alignment: .firstTextBaseline, spacing: Tokens.space1) {
            LiveActivityGlyph(content: content, isStale: isStale).imageScale(.small)
            words
        }
    }
}

/// The look of Pause and Resume: 44 points round, filled; an outline on the dimmed Always-On screen.
public struct LiveActivityButtonLabel: View {
    var paused: Bool
    @Environment(\.isLuminanceReduced) private var dimmed

    public init(paused: Bool) { self.paused = paused }

    public var body: some View {
        Image(systemName: paused ? "play.fill" : "pause.fill")
            .font(.system(.title3))
            .foregroundStyle(dimmed ? ActivityPalette.ink : ActivityPalette.ground)
            .frame(width: 44, height: 44)
            .background {
                if dimmed { Circle().strokeBorder(ActivityPalette.ink, lineWidth: 1) } else { Circle().fill(ActivityPalette.ink) }
            }
            .contentShape(Circle())
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityLabel(paused ? "Resume" : "Pause")
    }
}

// MARK: Compact and smallest island

public struct LiveActivityGlyph: View {
    var content: LiveActivityContent
    var isStale: Bool

    public init(content: LiveActivityContent, isStale: Bool) { self.content = content; self.isStale = isStale }

    public var body: some View {
        let glyph: Glyph = switch content.look(isStale: isStale) {
        case .running: content.kind.isBreak ? .breakTime : .focus
        case .paused: .paused
        case .over: .idle
        }
        Image(systemName: glyph.symbol)
            .foregroundStyle(content.tint(isStale: isStale))
            .accessibilityHidden(true)
    }
}

/// The time at the right of the camera. The island does not grow with the text size, so neither does this.
public struct LiveActivityCompactTime: View {
    var content: LiveActivityContent
    var isStale: Bool

    public init(content: LiveActivityContent, isStale: Bool) { self.content = content; self.isStale = isStale }

    public var body: some View {
        TimeLeft(content: content, look: content.look(isStale: isStale), alignment: .trailing)
            .font(Tokens.smallFont.weight(.bold).monospacedDigit())
            .minimumScaleFactor(0.5)
            .dynamicTypeSize(.large)
    }
}

/// The circle of 36.7 points that is left when two activities run.
public struct LiveActivityMinimal: View {
    var content: LiveActivityContent
    var isStale: Bool

    public init(content: LiveActivityContent, isStale: Bool) { self.content = content; self.isStale = isStale }

    public var body: some View {
        let look = content.look(isStale: isStale)
        VStack(spacing: 2) {
            TimeLeft(content: content, look: look, alignment: .center)
                .font(.system(.caption2, weight: .bold).monospacedDigit().width(.condensed))
                .minimumScaleFactor(0.5)
            switch look {
            case .running: Rule(content: content, look: look, height: Tokens.rulePopoverSize).frame(width: 20)
            case .paused: LiveActivityGlyph(content: content, isStale: isStale).font(.system(.caption2)).imageScale(.small)
            case .over: EmptyView()
            }
        }
        .frame(maxWidth: 30)
        .dynamicTypeSize(.large)
    }
}

// MARK: Parts

/// Digits that count by themselves while the block runs, frozen ones while it is paused, "Done" after it.
private struct TimeLeft: View {
    var content: LiveActivityContent
    var look: ActivityLook
    var alignment: Alignment

    var body: some View {
        Group {
            switch look {
            case .running:
                // Timer text takes all the room it is given. The hidden digits, as many as there will ever be before
                // the next update, give it no more than it needs.
                Text(content.frozenDisplay).hidden().overlay(alignment: alignment) { content.timerText }
            case .paused:
                Text(content.frozenDisplay)
            case .over:
                Text("Done")
            }
        }
        .lineLimit(1)
        .foregroundStyle(ActivityPalette.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.sentence(look))
    }
}

/// Full at the start and shortening from the right. The system moves it while the block runs; paused it stands still
/// at what is left, and after the block it is empty.
private struct Rule: View {
    var content: LiveActivityContent
    var look: ActivityLook
    var height: CGFloat

    var body: some View {
        Group {
            if look == .running {
                ProgressView(timerInterval: content.interval, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                    .progressViewStyle(.linear)
                    .tint(ActivityPalette.tint(for: content.kind))
                    .frame(height: height)
            } else {
                RuleBar(
                    fraction: look == .paused ? content.remainingFraction(at: 0) : 0, tint: ActivityPalette.muted,
                    track: ActivityPalette.line, height: height)
            }
        }
        .accessibilityHidden(true)
    }
}
