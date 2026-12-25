import SwiftUI

/// "started by *claude*", "started by *you*": who started a block. New York italic in full ink; italic is used for
/// nothing else, so italic means "signed". A long name is cut in its middle, never the words before it; at accessibility
/// text sizes the line wraps instead.
public struct SignatureLine: View {
    var starter: Starter
    var style: Font.TextStyle
    var color: Color?
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The size under a block in a list: 13 points on the Mac, 15 on iPhone.
    #if os(macOS)
    public static let listStyle: Font.TextStyle = .body
    #else
    public static let listStyle: Font.TextStyle = .subheadline
    #endif

    /// `color` replaces `ink` on a ground that does not follow the appearance (the Live Activity).
    public init(source: String, style: Font.TextStyle = SignatureLine.listStyle, color: Color? = nil) {
        self.init(starter: Starter(source: source), style: style, color: color)
    }

    public init(starter: Starter, style: Font.TextStyle = SignatureLine.listStyle, color: Color? = nil) {
        self.starter = starter; self.style = style; self.color = color
    }

    public var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                Text("started by \(Text(verbatim: starter.name).font(nameFont))")
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(verbatim: "started by ").fixedSize()
                    Text(verbatim: starter.name).font(nameFont).truncationMode(.middle)
                }
                .lineLimit(1)
            }
        }
        .font(.system(style, design: .serif).italic())
        .foregroundStyle(color ?? Tokens.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(starter.phrase)
    }

    private var nameFont: Font { .system(style, design: .serif, weight: .semibold).italic() }
}
