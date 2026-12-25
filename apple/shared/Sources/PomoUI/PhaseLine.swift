import SwiftUI

/// Phase glyph and name, with an optional trailing byline ("by claude"). Phase is never colour
/// alone: the glyph and the name both show. The detail goes under the name when one line is too short for both.
public struct PhaseLine: View {
    public var glyph: Glyph
    public var title: String
    public var detail: String?
    public var byline: String?
    public var tint: Color
    public var titleIdentifier: String?
    public var bylineIdentifier: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        glyph: Glyph, title: String, detail: String? = nil, byline: String? = nil, tint: Color,
        titleIdentifier: String? = nil, bylineIdentifier: String? = nil
    ) {
        self.glyph = glyph; self.title = title; self.detail = detail; self.byline = byline; self.tint = tint
        self.titleIdentifier = titleIdentifier; self.bylineIdentifier = bylineIdentifier
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            line(withDetail: true)
            VStack(alignment: .leading, spacing: 0) {
                line(withDetail: false)
                detailText
            }
            .minimumScaleFactor(0.5)
        }
        .lineLimit(1)
        // 200 ms cross-fade of glyph and colour on a phase change; an instant swap with Reduce Motion.
        .animation(reduceMotion ? nil : Tokens.enter, value: glyph)
        .animation(reduceMotion ? nil : Tokens.enter, value: title)
    }

    private func line(withDetail: Bool) -> some View {
        HStack(spacing: Tokens.space2) {
            Image(systemName: glyph.symbol)
                .font(Tokens.bodyFont)
                .imageScale(.small)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            // One space apart, as words of one sentence.
            HStack(alignment: .firstTextBaseline, spacing: Tokens.space1) {
                Text(title)
                    .font(Tokens.headingFont)
                    .foregroundStyle(Tokens.ink)
                    .accessibilityIdentifier(titleIdentifier ?? "")
                if withDetail { detailText }
            }
            Spacer(minLength: Tokens.space2)
            if let byline {
                Text(byline)
                    .font(Tokens.smallFont)
                    .foregroundStyle(Tokens.muted)
                    .accessibilityIdentifier(bylineIdentifier ?? "")
            }
        }
    }

    @ViewBuilder private var detailText: some View {
        if let detail { Text(detail).font(Tokens.bodyFont).foregroundStyle(Tokens.ink) }
    }
}
