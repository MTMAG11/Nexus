import SwiftUI

@main struct EnhancedApp: App {
    @State private var browser = SchoolBrowser()
    var body: some Scene { WindowGroup { RootView().environment(browser).task { await WebStores.finish(keeping: Set(browser.book.all.map(\.id))) } } }
}

