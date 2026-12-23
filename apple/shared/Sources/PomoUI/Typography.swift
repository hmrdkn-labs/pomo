import SwiftUI

/// The serif faces. Ordinary text is `Tokens.headingFont`, `bodyFont` and `smallFont`: Apple's text styles.
public extension Font {
    /// Times and totals in a line of text: New York, upright, equal-width digits.
    static let numeral = Font.system(.body, design: .serif).monospacedDigit()
    /// A total in Statistics.
    static let figure = Font.system(size: Tokens.figureSize, weight: .medium, design: .serif).monospacedDigit()
}

public extension View {
    /// No box: a 1 pt hairline underline under a plain field.
    func underlineField() -> some View {
        modifier(UnderlineField())
    }
}

private struct UnderlineField: ViewModifier {

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .padding(.vertical, Tokens.space2)
            .overlay(alignment: .bottom) { Rectangle().fill(Tokens.line).frame(height: 1) }
    }
}

/// A 1 pt divider in the hairline colour.
public struct Hairline: View {
    public init() {}
    public var body: some View { Rectangle().fill(Tokens.line).frame(height: 1) }
}

/// The serif countdown: monospaced digits, left-aligned. It is as large as its token, and shrinks to the width it is
/// given instead of being cut. At its size it already fills an iPhone, so it does not grow with Dynamic Type.
public struct CountdownNumerals: View {
    public enum Style: Sendable {
        case popover, phone, activity

        /// Medium; bold in the Live Activity, which is read at a glance from further away.
        public var font: Font {
            switch self {
            case .popover: Self.digits(Tokens.countdownPopoverSize, .medium)
            case .phone: Self.digits(Tokens.countdownPhoneSize, .medium)
            case .activity: Self.digits(Tokens.countdownActivitySize, .bold)
            }
        }

        private static func digits(_ size: CGFloat, _ weight: Font.Weight) -> Font {
            .system(size: size, weight: weight, design: .serif).monospacedDigit()
        }
    }

    var text: String
    var style: Style
    var color: Color?
    var spokenLabel: String?
    var identifier: String?

    /// `spokenLabel` replaces the digits for VoiceOver ("24 minutes 59 seconds remaining"); `identifier` is the
    /// accessibility identifier of the text itself, so UI tests see a static text.
    public init(_ text: String, style: Style, color: Color? = nil, spokenLabel: String? = nil, identifier: String? = nil) {
        self.text = text; self.style = style; self.color = color
        self.spokenLabel = spokenLabel; self.identifier = identifier
    }

    public var body: some View {
        Text(text)
            .font(style.font)
            .foregroundStyle(color ?? Tokens.ink)
            .lineLimit(1)
            // Low enough for the longest block (48 hours, "2880:00") on a screen 320 points wide.
            .minimumScaleFactor(0.3)
            .accessibilityLabel(spokenLabel ?? text)
            .accessibilityIdentifier(identifier ?? "")
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
