import PomoUI
import SwiftUI

/// The four panes of Apple's Settings window. Use it inside `Settings { }`, which turns the tabs into a toolbar and
/// takes the window's title from the pane.
public struct SettingsView: View {
    enum Pane: String { case timer, general, shortcuts, devices }

    private let settings: PomoSettings
    private let shortcuts: ShortcutsModel
    private let devices: DevicesViewModel
    private let general: GeneralPane
    @AppStorage private var pane: Pane

    public init(env: AppEnvironment) {
        self.init(settings: env.settings, shortcuts: env.shortcuts, devices: env.devices,
                  general: GeneralPane(settings: env.settings, dataFolder: env.launcher.home,
                                       applyDockPolicy: { env.applyDockPolicy() }),
                  defaults: env.defaults)
    }

    /// `defaults` keeps the pane used last.
    init(settings: PomoSettings, shortcuts: ShortcutsModel, devices: DevicesViewModel, general: GeneralPane,
         defaults: UserDefaults? = nil) {
        self.settings = settings; self.shortcuts = shortcuts; self.devices = devices; self.general = general
        _pane = AppStorage(wrappedValue: .timer, "settingsPane", store: defaults)
    }

    public var body: some View {
        TabView(selection: $pane) {
            TimerPane(settings: settings)
                .tabItem { Label("Timer", systemImage: "timer") }.tag(Pane.timer)
            general
                .tabItem { Label("General", systemImage: "gearshape") }.tag(Pane.general)
            ShortcutsPane(model: shortcuts)
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }.tag(Pane.shortcuts)
            DevicesPane(model: devices)
                .tabItem { Label("Devices", systemImage: "macbook.and.iphone") }.tag(Pane.devices)
        }
    }
}

/// A grouped form in Apple's colours: every pane is equally wide and as high as its rows, up to what a 13-inch
/// screen has room for. A longer one scrolls.
struct SettingsForm<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var appeared = false

    var body: some View {
        AtMost(height: 620, appeared: appeared) { Form { content }.formStyle(.grouped) }
            .frame(width: 500)
            // Before they are on screen, switches measure higher than they are, and the window then stays one change
            // behind: a row added later is cut off. Measuring once more puts it right.
            .task { appeared = true }
    }
}

/// The small grey words under a group of rows.
struct SettingsNote: View {
    var text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Self.inset)
    }

    /// Apple's inset of a row, so that the words start under the row's text. From macOS 26 a footer has it by itself.
    private static var inset: CGFloat { if #available(macOS 26, *) { 0 } else { 10 } }
}

/// Gives its one child the height it asks for, but never more than `height`.
private struct AtMost: Layout {
    var height: CGFloat
    /// Not read: a new value makes SwiftUI measure again.
    var appeared: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: ideal.width, height: min(ideal.height, height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

extension View {
    /// Runs `action` when the window around this view posts one of `names`. SwiftUI keeps the Settings window's views
    /// after it closes, so `onDisappear` alone misses that.
    func onWindow(_ names: Notification.Name..., perform action: @escaping @MainActor () -> Void) -> some View {
        background(WindowObserver(names: names, action: action).accessibilityHidden(true))
    }
}

private struct WindowObserver: NSViewRepresentable {
    var names: [Notification.Name]
    var action: @MainActor () -> Void

    func makeNSView(context: Context) -> Probe { Probe(names: names, action: action) }
    func updateNSView(_ view: Probe, context: Context) { view.action = action }

    final class Probe: NSView {
        let names: [Notification.Name]
        var action: @MainActor () -> Void

        init(names: [Notification.Name], action: @escaping @MainActor () -> Void) {
            self.names = names; self.action = action
            super.init(frame: .zero)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not used") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            for name in names {
                NotificationCenter.default.addObserver(self, selector: #selector(posted), name: name, object: window)
            }
        }

        @objc private func posted() { action() }
    }
}
