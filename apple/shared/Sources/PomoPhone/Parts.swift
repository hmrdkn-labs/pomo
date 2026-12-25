import PomoUI
import SwiftUI

/// The main action of a screen: 52 points high. `accent` when it starts a focus block, else `ink`.
struct MainButtonStyle: ButtonStyle {
    var startsFocus = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorSchemeContrast) private var contrast

    // A capsule at one line of text; with more lines the corners stay out of the words.
    private let shape = RoundedRectangle(cornerRadius: 26, style: .circular)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Tokens.bodyFont.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(isEnabled ? (startsFocus ? Tokens.onAccent : Tokens.ground) : Tokens.muted)
            .padding(Tokens.space2)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                if isEnabled {
                    shape.fill(startsFocus ? Tokens.accent : Tokens.ink)
                        .strokeBorder(Tokens.ink, lineWidth: contrast == .increased ? 2 : 0)
                } else {
                    GreyFill(shape: shape)
                }
            }
            .contentShape(shape)
            .modifier(Pressed(isPressed: configuration.isPressed))
    }
}

/// One of the quieter actions under the main one: grey, 44 points high, as wide as its share of the row.
struct QuietButtonStyle: ButtonStyle {
    private let shape = RoundedRectangle(cornerRadius: 22, style: .circular)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Tokens.smallFont.weight(.medium))
            .foregroundStyle(Tokens.ink)
            .fixedSize()
            .padding(Tokens.space2)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background { GreyFill(shape: shape) }
            .contentShape(shape)
            .modifier(Pressed(isPressed: configuration.isPressed))
    }
}

/// The grey under ink text; with Increase Contrast an outline on a plain ground instead.
private struct GreyFill: View {
    var shape: RoundedRectangle
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if contrast == .increased {
            shape.fill(Tokens.raised).strokeBorder(Tokens.ink, lineWidth: 1.5)
        } else {
            shape.fill(Tokens.line)
        }
    }
}

private struct Pressed: ViewModifier {
    var isPressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isPressed ? 0.7 : 1)
            .scaleEffect(isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : Tokens.press, value: isPressed)
    }
}

/// A heading with its total at the right, or under it when they do not fit beside each other.
struct SectionHead: View {
    var title: String
    var total: String?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.space3) {
                heading
                Spacer(minLength: 0)
                totalText
            }
            VStack(alignment: .leading, spacing: 0) {
                heading
                totalText
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var heading: some View { Text(title).font(Tokens.headingFont).foregroundStyle(Tokens.ink) }

    @ViewBuilder private var totalText: some View {
        if let total { Text(total).font(.numeral).foregroundStyle(Tokens.ink) }
    }
}

func blockCount(_ n: Int) -> String { n == 1 ? "1 block" : "\(n) blocks" }
