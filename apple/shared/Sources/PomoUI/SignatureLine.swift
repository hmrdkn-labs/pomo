import SwiftUI

/// "started by *claude*", "started by *you*": who started a block. New York italic in full ink; italic is used for
/// nothing else, so italic means "signed". A long name is cut in its middle, never the words before it.
public struct SignatureLine: View {
    var starter: Starter
    var style: Font.TextStyle
    var color: Color?
    @Environment(\.pomoTheme) private var theme

    /// The size under a block in a list: 13 points on the Mac, 15 on iPhone.
    #if os(macOS)
    public static let listStyle: Font.TextStyle = .body
    #else
    public static let listStyle: Font.TextStyle = .subheadline
    #endif

    /// `color` replaces `ink` on a ground that does not follow the appearance (the Live Activity).
    public init(source: String, style: Font.TextStyle = SignatureLine.listStyle, color: Color? = nil) {
        self.starter = Starter(source: source); self.style = style; self.color = color
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(verbatim: "started by ").fixedSize()
            Text(verbatim: starter.name).fontWeight(.semibold).truncationMode(.middle)
        }
        .font(.system(style, design: .serif).italic())
        .lineLimit(1)
        .foregroundStyle(color ?? theme.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(starter.phrase)
    }
}
