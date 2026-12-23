import SwiftUI

/// Type roles in Apple's text styles, so ordinary text is 13 points on the Mac and 17 on iPhone and follows Dynamic Type.
/// Our own sizes, the countdown and the figures, are in `spec/tokens.json`.
public enum TypeRole: Sendable {
    /// The state of the timer and headings: body size, semibold.
    case phase
    case body
    /// Captions and footers.
    case secondary
    /// Times and totals: New York, upright, equal-width digits.
    case numeral

    var textStyle: Font.TextStyle {
        switch self {
        case .phase, .body, .numeral: .body
        #if os(macOS)
        case .secondary: .subheadline
        #else
        case .secondary: .footnote
        #endif
        }
    }

    func font(weight: Font.Weight?) -> Font {
        switch self {
        case .phase: .system(textStyle, weight: weight ?? .semibold)
        case .body, .secondary: .system(textStyle, weight: weight ?? .regular)
        case .numeral: .system(textStyle, design: .serif, weight: weight ?? .regular).monospacedDigit()
        }
    }
}

public extension View {
    func pomoFont(_ role: TypeRole, weight: Font.Weight? = nil) -> some View {
        font(role.font(weight: weight))
    }

    /// A total in Statistics: New York at the `figure` size.
    func pomoFigure() -> some View {
        font(.system(size: Tokens.TypeSize.figure, weight: .medium, design: .serif).monospacedDigit())
    }

    /// No box: a 1 pt hairline underline under a plain field.
    func underlineField() -> some View {
        modifier(UnderlineField())
    }
}

private struct UnderlineField: ViewModifier {
    @Environment(\.pomoTheme) private var theme

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .padding(.vertical, Tokens.Spacing.s)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.hairline).frame(height: 1) }
    }
}

/// A 1 pt divider in the hairline colour.
public struct Hairline: View {
    @Environment(\.pomoTheme) private var theme
    public init() {}
    public var body: some View { Rectangle().fill(theme.hairline).frame(height: 1) }
}

/// The serif countdown: monospaced digits, left-aligned. It is as large as its token, and shrinks to the width it is
/// given instead of being cut. At its size it already fills an iPhone, so it does not grow with Dynamic Type.
public struct CountdownNumerals: View {
    public enum Style: Sendable {
        case popover, phone, activity

        /// Medium; bold in the Live Activity, which is read at a glance from further away.
        public var font: Font {
            switch self {
            case .popover: Self.digits(Tokens.TypeSize.countdownPopover, .medium)
            case .phone: Self.digits(Tokens.TypeSize.countdownPhone, .medium)
            case .activity: Self.digits(Tokens.TypeSize.countdownActivity, .bold)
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
    @Environment(\.pomoTheme) private var theme

    /// `spokenLabel` replaces the digits for VoiceOver ("24 minutes 59 seconds remaining"); `identifier` is the
    /// accessibility identifier of the text itself, so UI tests see a static text.
    public init(_ text: String, style: Style, color: Color? = nil, spokenLabel: String? = nil, identifier: String? = nil) {
        self.text = text; self.style = style; self.color = color
        self.spokenLabel = spokenLabel; self.identifier = identifier
    }

    public var body: some View {
        Text(text)
            .font(style.font)
            .foregroundStyle(color ?? theme.ink)
            .lineLimit(1)
            // Low enough for the longest block (48 hours, "2880:00") on a screen 320 points wide.
            .minimumScaleFactor(0.3)
            .accessibilityLabel(spokenLabel ?? text)
            .accessibilityIdentifier(identifier ?? "")
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
