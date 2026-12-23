import SwiftUI

/// Made from spec/tokens.json by checks/lib/tokens-write. Do not edit.
public enum Tokens {
    public static let ground = Color(light: 0xf5f0e6ff, dark: 0x14110fff)
    public static let raised = Color(light: 0xfffdf8ff, dark: 0x1e1a17ff)
    public static let ink = Color(light: 0x1b1613ff, dark: 0xf3ede2ff)
    public static let muted = Color(light: 0x6f655bff, dark: 0xa39789ff)
    public static let line = Color(
        light: 0x1b161320, dark: 0xf3ede226, strong: (0x6f655bff, 0xa39789ff))
    public static let accent = Color(light: 0xd63a22ff, dark: 0xff6a4dff)
    public static let onAccent = Color(light: 0xffffffff, dark: 0x14110fff)
    public static let `break` = Color(light: 0x4d5b6bff, dark: 0x8fa3b8ff)
    public static let danger = Color(light: 0xa12a1bff, dark: 0xe5806cff)
    public static let displayFont = Font.largeTitle
    public static let titleFont = Font.title2
    public static let headingFont = Font.headline
    public static let bodyFont = Font.body
    public static let smallFont = Font.subheadline
    public static let space1: CGFloat = 4
    public static let space2: CGFloat = 8
    public static let space3: CGFloat = 12
    public static let space4: CGFloat = 16
    public static let space5: CGFloat = 24
    public static let space6: CGFloat = 40
    public static let controlRadius: CGFloat = 10
    public static let surfaceRadius: CGFloat = 14
    public static let countdownPopoverSize: CGFloat = 110
    public static let countdownPhoneSize: CGFloat = 144
    public static let countdownActivitySize: CGFloat = 56
    public static let figureSize: CGFloat = 28
    public static let rulePopoverSize: CGFloat = 3
    public static let rulePhoneSize: CGFloat = 4
    public static let press = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.1)
    public static let enter = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.2)
}

#if os(macOS)
    private typealias PlatformColor = NSColor
#else
    private typealias PlatformColor = UIColor
#endif

extension Color {
    fileprivate init(light: UInt32, dark: UInt32, strong: (light: UInt32, dark: UInt32)? = nil) {
        let strong = strong ?? (light, dark)
        #if os(macOS)
            self.init(
                nsColor: NSColor(name: nil) { @Sendable appearance in
                    let best = appearance.bestMatch(from: [
                        .aqua, .darkAqua, .accessibilityHighContrastAqua,
                        .accessibilityHighContrastDarkAqua,
                    ])
                    switch best {
                    case .darkAqua: return NSColor(rgba: dark)
                    case .accessibilityHighContrastAqua: return NSColor(rgba: strong.light)
                    case .accessibilityHighContrastDarkAqua: return NSColor(rgba: strong.dark)
                    default: return NSColor(rgba: light)
                    }
                })
        #else
            self.init(
                uiColor: UIColor { @Sendable traits in
                    let pair = traits.accessibilityContrast == .high ? strong : (light, dark)
                    return UIColor(rgba: traits.userInterfaceStyle == .dark ? pair.1 : pair.0)
                })
        #endif
    }
}

extension PlatformColor {
    nonisolated fileprivate convenience init(rgba: UInt32) {
        self.init(
            red: CGFloat(rgba >> 24) / 255, green: CGFloat(rgba >> 16 & 0xFF) / 255,
            blue: CGFloat(rgba >> 8 & 0xFF) / 255, alpha: CGFloat(rgba & 0xFF) / 255)
    }
}
