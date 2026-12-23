import SwiftUI

public extension Kind {
    /// `accent` for focus, `break` for a break.
    var tint: Color { self == .focus ? Tokens.accent : Tokens.break }
}

public extension Countdown {
    /// Rule and glyph colour: the kind's own while it runs, `muted` while paused, `ink` when idle.
    var tint: Color {
        switch status {
        case .idle: Tokens.ink
        case .paused: Tokens.muted
        case .running: (kind ?? .focus).tint
        }
    }
}

public extension Color {
    /// The colour as it is in one appearance, whatever the appearance around it.
    func fixed(_ scheme: ColorScheme) -> Color {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        return Color(resolve(in: environment))
    }
}

/// The Live Activity and Dynamic Island are dark in both appearances. The system asks for some of their colours
/// outside any view, so they are fixed here instead of following a colour scheme set on a view.
public enum ActivityPalette {
    public static let ground = Tokens.ground.fixed(.dark)
    public static let ink = Tokens.ink.fixed(.dark)
    public static let muted = Tokens.muted.fixed(.dark)
    public static let line = Tokens.line.fixed(.dark)

    public static func tint(for kind: Kind) -> Color { kind.tint.fixed(.dark) }
}
