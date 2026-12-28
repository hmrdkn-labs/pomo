import PomoMacKit
import SwiftUI

@main
struct PomoMacApp: App {
    @NSApplicationDelegateAdaptor(PomoAppDelegate.self) private var app

    init() { Updates.start() }

    var body: some Scene { PomoScenes(app: app) }
}
