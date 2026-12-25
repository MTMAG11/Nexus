import SwiftUI

@main struct EnhancedApp: App {
    @State private var browser = SchoolBrowser()
    var body: some Scene { WindowGroup { RootView().environment(browser) } }
}

