import AppKit
import SwiftUI
import NexusCore

/// Sends web links to the browser the student chose. With a Chrome profile chosen, a link never goes anywhere else without being
/// asked first: if the profile cannot be found, Nexus says so and waits.
@MainActor
enum BrowserRouter {
    static let directoryKey = "browserProfileDirectory", nameKey = "browserProfileName", accountKey = "browserProfileAccount"
    static let chromeID = "com.google.Chrome"

    /// Where Chrome keeps its profile list. Debug builds may point at an isolated copy for tests.
    static var testDirectory: String? {
        #if DEBUG
        return ProcessInfo.processInfo.environment["NEXUSDESK_CHROME_USERDATA"]
        #else
        return nil
        #endif
    }
    private static var userDataDirectory: URL {
        testDirectory.map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Google/Chrome")
    }

    static var chromeURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: chromeID) }

    static func profiles() -> [ChromeProfile] {
        guard chromeURL != nil, let data = try? Data(contentsOf: userDataDirectory.appendingPathComponent("Local State")) else { return [] }
        return ChromeProfiles.parse(localState: data).filter {
            FileManager.default.fileExists(atPath: userDataDirectory.appendingPathComponent($0.directory).path)
        }
    }

    static var selection: ChromeSelection? {
        let d = UserDefaults.standard
        guard let directory = d.string(forKey: directoryKey), !directory.isEmpty else { return nil }
        let account = d.string(forKey: accountKey).flatMap { $0.isEmpty ? nil : $0 }
        return ChromeSelection(directory: directory, name: d.string(forKey: nameKey) ?? directory, account: account)
    }

    /// nil is the Mac's default browser.
    static func select(_ profile: ChromeProfile?) {
        let d = UserDefaults.standard
        d.set(profile?.directory, forKey: directoryKey)
        d.set(profile?.name, forKey: nameKey)
        d.set(profile?.account, forKey: accountKey)
    }

    /// Why a chosen profile cannot be used right now, in words; nil when links will open in it (or in the default browser).
    static func problem() -> String? {
        guard let chosen = selection else { return nil }
        guard chromeURL != nil else { return "Google Chrome isn’t installed, so links can’t open in “\(chosen.name)”." }
        switch ChromeProfiles.resolve(chosen, in: profiles()) {
        case .ready: return nil
        case .missing: return "The Chrome profile “\(chosen.name)” can’t be found. It may have been deleted."
        case .changed(let now): return "The Chrome profile “\(chosen.name)” has changed (it now reads “\(now.name)”). Choose it again to keep using it."
        }
    }

    static func open(_ url: URL, settings: @escaping () -> Void) {
        guard ChromeProfiles.routes(url), let chosen = selection else { NSWorkspace.shared.open(url); return }
        if let why = problem() { ask(why, url: url, settings: settings); return }
        send(url, directory: chosen.directory) { ask("Chrome couldn’t be opened: \($0)", url: url, settings: settings) }
    }

    /// Hands the address to Chrome itself. A running Chrome takes it over and uses that profile's window, opening one if needed.
    private static func send(_ url: URL, directory: String, failed: @escaping @MainActor (String) -> Void) {
        guard let app = chromeURL else { failed("Google Chrome isn’t installed."); return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true      // otherwise a running Chrome is only brought forward and the address is lost
        configuration.arguments = ChromeProfiles.arguments(directory: directory, url: url, userDataDirectory: testDirectory)
        #if DEBUG
        // Flags the isolated test copy of Chrome needs (mock keychain, a debugging port); only with a test profile directory.
        if testDirectory != nil, let extra = ProcessInfo.processInfo.environment["NEXUSDESK_CHROME_ARGS"] {
            configuration.arguments = extra.split(separator: " ").map(String.init) + configuration.arguments
        }
        #endif
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { _, error in
            if let message = error?.localizedDescription { Task { @MainActor in failed(message) } }
        }
    }

    private static func ask(_ why: String, url: URL, settings: () -> Void) {
        let alert = NSAlert()
        alert.messageText = "This link wasn’t opened"
        alert.informativeText = why
        alert.addButton(withTitle: "Browser Settings…")
        alert.addButton(withTitle: "Copy Link")
        alert.addButton(withTitle: "Open in Default Browser")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        switch alert.runModal() {
        case .alertFirstButtonReturn: settings()
        case .alertSecondButtonReturn:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url.absoluteString, forType: .string)
        case .alertThirdButtonReturn: NSWorkspace.shared.open(url)
        default: break
        }
    }

    /// A harmless page, written to this Mac, that shows which profile Nexus asked for.
    static func test(settings: @escaping () -> Void) {
        let name = selection?.name ?? "your default browser"
        let safe = name.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        let page = """
        <!doctype html><meta charset="utf-8"><title>Nexus Desk test page</title>
        <body style="font: 17px -apple-system, sans-serif; margin: 4rem auto; max-width: 32rem">
        <h1>Nexus Desk opened this page</h1><p>Links are set to open in <b>\(safe)</b>. Check the profile picture at the top of this window.</p>
        """
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("nexus-browser-test.html")
        do { try Data(page.utf8).write(to: file, options: .atomic) } catch { return }
        guard let chosen = selection else { NSWorkspace.shared.open(file); return }
        if let why = problem() { ask(why, url: file, settings: settings); return }
        send(file, directory: chosen.directory) { ask("Chrome couldn’t be opened: \($0)", url: file, settings: settings) }
    }
}

private struct BrowserRouting: ViewModifier {
    let model: AppModel
    func body(content: Content) -> some View {
        content.environment(\.openURL, OpenURLAction { url in
            BrowserRouter.open(url) { model.showBrowserSettings() }
            return .handled
        })
    }
}

extension View {
    func browserRouting(_ model: AppModel) -> some View { modifier(BrowserRouting(model: model)) }
}
