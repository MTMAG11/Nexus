import SwiftUI
import WebKit

@main struct EnhancedApp: App {
    @State private var browser = SchoolBrowser()
    var body: some Scene { WindowGroup { RootView().environment(browser) } }
}

/// Schoology in this app's own web view, with the very extension Safari gets (from the .appex inside this app) running on it.
/// The student signs in on the school's page. The app never reads a password or a cookie, and says it is what it is to every site.
@MainActor @Observable final class SchoolBrowser: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, WKWebExtensionControllerDelegate, WKWebExtensionTab, WKWebExtensionWindow {
    private(set) var web: WKWebView?
    private(set) var school: URL?
    private(set) var url: URL?
    private(set) var ground: UIColor?
    private(set) var loading = false
    private(set) var canGoBack = false
    private(set) var problem: String?
    private(set) var extensionProblem: String?
    var file: URL?
    /// The screen asked for. Signing in ends on the school's own page, so it is opened once that is over.
    @ObservationIgnored private var wanted: String?
    @ObservationIgnored private var controller: WKWebExtensionController?
    @ObservationIgnored private var context: WKWebExtensionContext?
    @ObservationIgnored private var watching: [NSKeyValueObservation] = []
    private static let key = "school"

    override init() {
        super.init()
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        if a.contains("-reset") { UserDefaults.standard.removeObject(forKey: Self.key) }
        if a.contains("-original") { Task { try? await Task.sleep(for: .seconds(6)); showOriginal() } }
        if a.contains("-lab") { Task { if a.contains("-reset") { await forget() }; await open(school: URL(string: "http://127.0.0.1:8765")!) }; return }
        #endif
        if let s = UserDefaults.standard.string(forKey: Self.key).flatMap(URL.init) { Task { await open(school: s) } }
    }
    /// "myschool", "myschool.schoology.com" or a whole address. Only Schoology.
    static func address(_ typed: String) -> URL? {
        var t = typed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(); if let r = t.range(of: "://") { t = String(t[r.upperBound...]) }
        t = String(t.prefix { $0 != "/" }); if !t.contains(".") { t += ".schoology.com" }
        guard t.hasSuffix(".schoology.com"), t.wholeMatch(of: /[a-z0-9][a-z0-9.-]*/) != nil, t.count > 14 else { return nil }; return URL(string: "https://" + t)
    }
    func open(school s: URL) async {
        school = s; UserDefaults.standard.set(s.absoluteString, forKey: Self.key)
        let c = WKWebViewConfiguration(); c.websiteDataStore = .default()
        do {
            let e = try await WKWebExtension(appExtensionBundle: Bundle(url: Bundle.main.builtInPlugInsURL!.appendingPathComponent("NexusSafari.appex"))!)
            let x = WKWebExtensionContext(for: e); x.uniqueIdentifier = "nexus"                        // the same storage every time
            for p in e.requestedPermissions { x.setPermissionStatus(.grantedExplicitly, for: p) }
            for m in e.allRequestedMatchPatterns { x.setPermissionStatus(.grantedExplicitly, for: m) } // Schoology's addresses, and nothing else
            #if DEBUG
            x.isInspectable = true
            #endif
            let set = WKWebExtensionController.Configuration(identifier: UUID(uuidString: "6E657875-7300-4000-8000-000000000001")!); set.defaultWebsiteDataStore = c.websiteDataStore
            let k = WKWebExtensionController(configuration: set); k.delegate = self; try k.load(x)
            controller = k; context = x; c.webExtensionController = k
            extensionProblem = (e.errors + x.errors).map(\.localizedDescription).joined(separator: "\n"); if extensionProblem?.isEmpty == true { extensionProblem = nil }
        } catch { extensionProblem = error.localizedDescription }       // Schoology still opens, as the school made it
        c.userContentController.addUserScript(WKUserScript(source: "document.documentElement.setAttribute('data-nexus-app','')", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700), configuration: c); w.navigationDelegate = self; w.uiDelegate = self; w.allowsBackForwardNavigationGestures = true
        #if DEBUG
        w.isInspectable = true
        #endif
        watching = [w.observe(\.url) { [weak self] v, _ in Task { @MainActor in self?.url = v.url; self?.changed(.URL) } }, w.observe(\.themeColor) { [weak self] v, _ in Task { @MainActor in self?.ground = v.themeColor } },
                    w.observe(\.isLoading) { [weak self] v, _ in Task { @MainActor in self?.loading = v.isLoading; self?.changed(.loading) } }, w.observe(\.canGoBack) { [weak self] v, _ in Task { @MainActor in self?.canGoBack = v.canGoBack } }]
        web = w; controller?.didOpenWindow(self); controller?.didFocusWindow(self); controller?.didOpenTab(self); controller?.didActivateTab(self, previousActiveTab: nil)
        show("home")
    }
    private func changed(_ p: WKWebExtension.TabChangedProperties) { controller?.didChangeTabProperties(p, for: self) }
    /// A screen of the extension's, by its own address: /home#nexus/<view>.
    func show(_ view: String) {
        guard let school, let web else { return }; problem = nil; wanted = view
        let to = URL(string: school.absoluteString + "/home#nexus/" + view)!
        web.load(URLRequest(url: to))      // on the home page already: only the part after # changes, and nothing is loaded again
    }
    /// The page exactly as the school made it.
    func showOriginal() { guard let school, let web else { return }; wanted = nil; web.load(URLRequest(url: school.appendingPathComponent("home"))) }
    var view: String? { guard url?.path.hasPrefix("/home") == true, let f = url?.fragment, f.hasPrefix("nexus/") else { return nil }; return String(f.dropFirst(6).prefix { $0 != "?" }) }
    /// Signs out by removing this app's own web data. What the extension recorded stays, filed under the account it belongs to.
    func forget() async { web?.stopLoading(); await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) }
    func leave() async { await forget(); UserDefaults.standard.removeObject(forKey: Self.key); watching = []; web = nil; school = nil; url = nil }

    // MARK: Pages
    private func ours(_ u: URL) -> Bool { u.host == school?.host || u.host?.hasSuffix(".schoology.com") == true }
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let u = a.request.url, let s = u.scheme else { return .cancel }
        if ["about", "blob", "data"].contains(s) { return .allow }
        guard s == "https" || u.host == "127.0.0.1" else { return .cancel }
        // Tapped links that leave Schoology open in the browser. A school's sign-in may live anywhere, so other steps are let through.
        if a.navigationType == .linkActivated, !ours(u), let here = w.url, ours(here), !here.path.hasPrefix("/login") { await UIApplication.shared.open(u); return .cancel }
        return .allow
    }
    func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        let attached = (r.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true
        return attached || !r.canShowMIMEType ? .download : .allow
    }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url { if ours(u) { w.load(a.request) } else if u.scheme == "https" { UIApplication.shared.open(u) } }; return nil
    }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        problem = nil
        guard let v = wanted, let u = w.url, ours(u) || u.host == school?.host, !u.path.hasPrefix("/login") else { return }
        wanted = nil; if view == nil, u.path.hasPrefix("/home") { show(v); wanted = nil }
    }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
        let n = e as NSError; if n.code == NSURLErrorCancelled || n.domain == "WebKitErrorDomain" && n.code == 102 { return }
        problem = n.code == NSURLErrorNotConnectedToInternet ? "No connection." : e.localizedDescription
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { w.reload() }
    func webView(_ w: WKWebView, navigationAction: WKNavigationAction, didBecome d: WKDownload) { d.delegate = self }
    func webView(_ w: WKWebView, navigationResponse: WKNavigationResponse, didBecome d: WKDownload) { d.delegate = self }
    @ObservationIgnored private var saving: URL?
    func download(_ d: WKDownload, decideDestinationUsing r: URLResponse, suggestedFilename n: String) async -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        saving = dir.appendingPathComponent((n as NSString).lastPathComponent); return saving
    }
    func downloadDidFinish(_ d: WKDownload) { file = saving }
    func download(_ d: WKDownload, didFailWithError e: Error, resumeData: Data?) { problem = "The file could not be downloaded." }
    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo) async { _ = await ask(m, cancel: false) }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo) async -> Bool { await ask(m, cancel: true) }
    private func ask(_ m: String, cancel: Bool) async -> Bool {
        guard let v = web?.window?.rootViewController else { return false }
        return await withCheckedContinuation { c in
            let a = UIAlertController(title: nil, message: m, preferredStyle: .alert); if cancel { a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in c.resume(returning: false) }) }
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in c.resume(returning: true) }); (v.presentedViewController ?? v).present(a, animated: true)
        }
    }

    // MARK: What the extension sees: one window with one tab
    func webExtensionController(_ c: WKWebExtensionController, openWindowsFor x: WKWebExtensionContext) -> [any WKWebExtensionWindow] { [self] }
    func webExtensionController(_ c: WKWebExtensionController, focusedWindowFor x: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { self }
    func tabs(for x: WKWebExtensionContext) -> [any WKWebExtensionTab] { [self] }
    func activeTab(for x: WKWebExtensionContext) -> (any WKWebExtensionTab)? { self }
    func window(for x: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { self }
    func webView(for x: WKWebExtensionContext) -> WKWebView? { web }
    func isSelected(for x: WKWebExtensionContext) -> Bool { true }
}
