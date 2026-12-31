import SwiftUI
import WebKit
import Network
import NexusCore

/// Schoology in this app's own web view, with the very extension Safari gets (from the .appex inside this app) running on it.
/// The student signs in on the school's page. The app never reads a password or a cookie, and says it is what it is to every site.
@MainActor @Observable final class SchoolBrowser: NSObject, WKNavigationDelegate, WKUIDelegate, WKWebExtensionControllerDelegate, WKWebExtensionTab, WKWebExtensionWindow {
    private(set) var book = PlaceBook(.standard)
    var place: Place? { book.place }
    private(set) var web: WKWebView?
    private(set) var url: URL?
    private(set) var title = ""
    private(set) var ground: UIColor?
    private(set) var loading = false
    private(set) var canGoBack = false
    /// Something has been drawn since this account was opened.
    private(set) var hasPage = false
    /// A page asked for elsewhere in the app is on its way: until it is here, the page before it would look like the answer.
    private(set) var fetching = false
    private(set) var problem: Problem?
    private(set) var extensionProblem: String?
    private(set) var files = Attachments(folder: SchoolBrowser.copies)
    /// This sign-in belongs to an account that is on this phone already.
    var twin: Place?
    /// Somebody else signed in where this account was. Its records stay its own, so the other person gets an account of their own.
    var stranger = false
    enum Problem: Equatable { case offline, unsent, page(String), file, google
        var words: String { switch self { case .offline: "No internet connection"; case .unsent: "The connection was lost. Look whether it arrived before you send it again."; case .page(let t): t; case .file: "The file could not be downloaded."; case .google: "Google does not allow signing in inside this app. Nexus works in Safari too." } } }
    enum Where { case workspace, page, signingIn }

    /// The screen asked for. Signing in ends on the school's own page, so it is opened once that is over.
    @ObservationIgnored private var wanted: String?
    @ObservationIgnored private var lost: URLRequest?
    /// What was sent last was a form. It is never sent a second time by the app itself: it could be somebody's work.
    @ObservationIgnored private var wasForm = false
    @ObservationIgnored private var hasAsked = false
    @ObservationIgnored private var controller: WKWebExtensionController?
    @ObservationIgnored private var context: WKWebExtensionContext?
    @ObservationIgnored private var watching: [NSKeyValueObservation] = []
    @ObservationIgnored private let line = NWPathMonitor()
    private static let firstRecords = UUID(uuidString: "6E657875-7300-4000-8000-000000000001")!
    private static let copies = FileManager.default.temporaryDirectory.appendingPathComponent("Attachments", isDirectory: true)

    /// Inside Nexus: the account, its sign-in and its data are the app's own, and the app answers what the extension asks of Nexus Desk elsewhere.
    @ObservationIgnored private var session: UUID?
    @ObservationIgnored private var answer: (([String: Any]) -> [String: Any])?
    @ObservationIgnored private var ports: [WKWebExtension.MessagePort] = []
    init(inside p: Place, session: UUID, answer: @escaping ([String: Any]) -> [String: Any]) {
        book = PlaceBook(only: p); self.session = session; self.answer = answer
        super.init(); watchTheLine(); Task { await open(p) }
    }
    /// Something changed in Nexus: the extension asks for it now instead of at its next round.
    /// Its background page sleeps when nothing happens, and one that sleeps hears nothing: it is woken first. Beginning again, it asks by itself.
    func tell() {
        context?.loadBackgroundContent { [weak self] _ in
            guard let self else { return }
            ports.removeAll { $0.isDisconnected }; for p in ports { p.sendMessage(["changed": true]) { _ in } }
        }
    }
    /// Somebody is listening.
    var tells: Bool { ports.contains { !$0.isDisconnected } }
    func wake() { context?.loadBackgroundContent { _ in } }
    func end() { shut() }

    override init() {
        answer = { BesideNexus.answer($0) }
        super.init()
        try? FileManager.default.removeItem(at: Self.copies)        // copies of attachments from last time
        watchTheLine()
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        if a.contains("-reset"), TestCopy.mayErase { Task { await eraseEverything(); start(a) }; return }
        start(a); return
        #else
        if let p = place { Task { await open(p) } }
        #endif
    }
    private func watchTheLine() {
        line.pathUpdateHandler = { [weak self] p in let on = p.status == .satisfied; Task { @MainActor in if on, self?.problem == .offline { self?.again() } } }; line.start(queue: .global(qos: .utility))
    }
    #if DEBUG
    private func start(_ a: [String]) {
        if let i = a.firstIndex(of: "-at"), a.indices.contains(i + 1) { Task { while !hasPage { try? await Task.sleep(for: .milliseconds(200)) }; original(a[i + 1]) } }      // a page to begin on
        if a.contains("-lab"), place == nil { let p = book.add(School(id: "1001", name: "Alder High School", place: "Alder, OR 97000", host: Place.labHost, start: "https://lab.schoology.com/home")); Task { await open(p) } }
        else if let p = place { Task { await open(p) } }
    }
    private func eraseEverything() async { for p in book.all { await erase(p) }; SchoolList.read(.standard).forEach { SchoolList.remove($0, .standard) }; await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) }
    #endif

    // MARK: Accounts
    func add(_ s: School) async { await open(book.add(s)) }
    func change(to id: UUID) async { guard id != place?.id || web == nil else { return }; book.open(id); if let p = place { await open(p) } }
    /// Ends the session here. What the extension recorded for this account stays, for when the person signs in again.
    func signOut() async { guard let p = place else { return }; shut(); await forget(p); await open(p) }
    /// Takes an account off this phone with everything recorded for it.
    func remove(_ p: Place) async {
        let wasOpen = p.id == place?.id; if wasOpen { shut() }
        await erase(p); book.remove(p.id); if wasOpen, let n = place { await open(n) }
    }
    /// The same person twice would record everything twice: the older one is used, and the empty newer one goes.
    func use(_ t: Place) async { guard let p = place, p.id != t.id else { return }; shut(); await erase(p); book.remove(p.id); book.open(t.id); await open(t) }
    /// The stranger's sign-in ends here, and begins again in an account of its own.
    func addStranger() async { guard let p = place else { return }; let s = p.school; shut(); await forget(p); await add(s) }
    private func store(_ p: Place) -> WKWebsiteDataStore { if let session { return WebStores.open(session) }; return p.isFirst ? .default() : WebStores.open(p.id) }
    private func forget(_ p: Place) async { await store(p).removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) }
    private func erase(_ p: Place) async {
        await forget(p)
        if let (k, x) = try? await nexus(for: p) { if let r = await k.dataRecord(ofTypes: WKWebExtensionController.allExtensionDataTypes, for: x) { await k.removeData(ofTypes: WKWebExtensionController.allExtensionDataTypes, from: [r]) }; try? k.unload(x) }
        if !p.isFirst { await WebStores.remove(p.id) }          // the emptied store goes too, instead of being held until the app closes
    }
    private func shut() {
        files.close(); web?.stopLoading(); watching = []
        if let controller, let context { try? controller.unload(context) }
        ports = []; controller = nil; context = nil; web = nil; url = nil; title = ""; ground = nil; problem = nil; extensionProblem = nil; twin = nil; stranger = false; hasPage = false; fetching = false; canGoBack = false; loading = false; wanted = nil; lastView = nil; lost = nil; wasForm = false; hasAsked = false
    }

    private func nexus(for p: Place) async throws -> (WKWebExtensionController, WKWebExtensionContext) {
        let own = Bundle.main.url(forResource: "Built", withExtension: nil)
        let e = if let own { try await WKWebExtension(resourceBaseURL: own) } else { try await WKWebExtension(appExtensionBundle: Bundle(url: Bundle.main.builtInPlugInsURL!.appendingPathComponent("NexusSafari.appex"))!) }
        let x = WKWebExtensionContext(for: e); x.uniqueIdentifier = "nexus"                        // the same storage every time
        for q in e.requestedPermissions { x.setPermissionStatus(.grantedExplicitly, for: q) }
        for m in e.allRequestedMatchPatterns { x.setPermissionStatus(.grantedExplicitly, for: m) } // Schoology's addresses, and nothing else
        #if DEBUG
        x.isInspectable = true
        #endif
        let set = WKWebExtensionController.Configuration(identifier: p.isFirst ? Self.firstRecords : p.id); set.defaultWebsiteDataStore = store(p)
        let k = WKWebExtensionController(configuration: set); k.delegate = self; try k.load(x)
        extensionProblem = (e.errors + x.errors).map(\.localizedDescription).joined(separator: "\n"); if extensionProblem?.isEmpty == true { extensionProblem = nil }
        return (k, x)
    }
    private func open(_ p: Place) async {
        shut(); files = Attachments(folder: Self.copies); files.failed = { [weak self] _ in self?.problem = .file }
        let c = WKWebViewConfiguration(); c.websiteDataStore = store(p)
        do { let (k, x) = try await nexus(for: p); guard place?.id == p.id, web == nil else { try? k.unload(x); return }; controller = k; context = x; c.webExtensionController = k }
        catch { extensionProblem = error.localizedDescription }       // Schoology still opens, as the school made it
        c.userContentController.addUserScript(WKUserScript(source: "document.documentElement.setAttribute('data-nexus-app','\(session == nil ? "" : "one")')", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700), configuration: c); w.navigationDelegate = self; w.uiDelegate = self; w.allowsBackForwardNavigationGestures = true
        w.isOpaque = false; w.backgroundColor = .clear; w.scrollView.keyboardDismissMode = .interactive
        #if DEBUG
        w.isInspectable = true
        #endif
        watching = [w.observe(\.url) { [weak self] v, _ in Task { @MainActor in self?.url = v.url; self?.noteView(); self?.changed(.URL) } }, w.observe(\.themeColor) { [weak self] v, _ in Task { @MainActor in self?.ground = v.themeColor } },
                    w.observe(\.title) { [weak self] v, _ in Task { @MainActor in self?.title = v.title ?? "" } },
                    w.observe(\.isLoading) { [weak self] v, _ in Task { @MainActor in self?.loading = v.isLoading; if !v.isLoading { self?.fetching = false }; self?.changed(.loading) } }, w.observe(\.canGoBack) { [weak self] v, _ in Task { @MainActor in self?.canGoBack = v.canGoBack } }]
        web = w; controller?.didOpenWindow(self); controller?.didFocusWindow(self); controller?.didOpenTab(self); controller?.didActivateTab(self, previousActiveTab: nil)
        // Nobody has signed in here yet: begin where that school signs in. The common address alone would ask for the school again.
        if p.user == nil, p.school.hostIsOpen, !p.school.start.isEmpty, let u = URL(string: p.school.start) { wanted = first; hasAsked = true; w.load(URLRequest(url: u)) } else if let u = next { next = nil; visit(u) } else { show(first) }
    }
    private func changed(_ p: WKWebExtension.TabChangedProperties) { controller?.didChangeTabProperties(p, for: self) }

    // MARK: Going somewhere
    /// Inside Nexus the day has its own tab, so this one opens on the courses instead of saying the same again.
    private var first: String { session == nil ? "home" : "courses" }
    /// A screen of the extension's, by its own address: /home#nexus/<view>.
    func show(_ view: String) {
        guard let place, let web else { return }; problem = nil; wanted = view
        web.load(URLRequest(url: URL(string: place.base.absoluteString + "/home#nexus/" + view)!))      // on the home page already: only the part after # changes, and nothing is loaded again
    }
    /// The page of one assignment or course, asked for elsewhere in the app. Before there is a page, it is the first one.
    /// Always at the address the student is signed in at: the same page elsewhere would ask who they are.
    func visit(_ page: URL) {
        var u = page
        if let base = place?.base, page.host != base.host, isSchoology(page), var c = URLComponents(url: page, resolvingAgainstBaseURL: false) { c.scheme = base.scheme; c.host = base.host; c.port = base.port; u = c.url ?? page }
        guard let web else { next = u; return }; wanted = nil; problem = nil; fetching = u.path != web.url?.path || u.query != web.url?.query; web.load(URLRequest(url: u))
    }
    @ObservationIgnored private var next: URL?
    /// One of Schoology's pages exactly as the school made it.
    func original(_ path: String = "home") { guard let place, let web else { return }; wanted = nil; problem = nil; web.load(URLRequest(url: place.base.appendingPathComponent(path))) }
    func again() { guard let web else { return }; problem = nil; if let r = lost { lost = nil; web.load(r) } else if web.url == nil { show(first) } else if wasForm, let u = web.url { web.load(URLRequest(url: u)) } else { web.reload() } }
    /// One of a course's own pages is open. Its button for this has no room on a phone, so the app's menu has it.
    var isCourse: Bool { at == .page && url?.path.range(of: #"^/course/\d+"#, options: .regularExpression) != nil }
    /// What it opens stands in the course's top, which the app hides: that comes back first, and with it the school's own button.
    func courseNotifications() { web?.evaluateJavaScript("document.documentElement.setAttribute('data-nexus-told', ''); scrollTo(0, 0); document.querySelector('#center-top .notification-settings')?.click(); 0", in: nil, in: .page) { _ in } }
    func dismissProblem() { problem = nil }
    var view: String? { guard url?.path.hasPrefix("/home") == true, let f = url?.fragment, f.hasPrefix("nexus/") else { return nil }; return String(f.dropFirst(6).prefix { $0 != "?" }) }
    var at: Where { if view != nil { return .workspace }; guard let url, isHere(url) else { return .signingIn }; return .page }
    private func isSchoology(_ u: URL?) -> Bool { guard let h = u?.host else { return false }; return h == place?.base.host || h.hasSuffix(".schoology.com") }
    /// A page of the signed-in school, not one that asks who one is.
    private func isHere(_ u: URL?) -> Bool { guard let u, isSchoology(u) else { return false }; return !["/login", "/register", "/idp"].contains { u.path.hasPrefix($0) } }

    // MARK: Pages
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let u = a.request.url, let s = u.scheme else { return .cancel }
        if ["about", "blob", "data"].contains(s) { return .allow }
        // Nexus's own frames on Schoology's pages, and no other extension address. Never as the page itself.
        if let own = context?.baseURL, s == own.scheme, u.host == own.host { return a.targetFrame?.isMainFrame == false ? .allow : .cancel }
        if ["mailto", "tel"].contains(s) { if a.navigationType == .linkActivated { await UIApplication.shared.open(u) }; return .cancel }
        // Schoology's own page sends a chosen school to its http address: the same place, but only ever sealed.
        if s == "http", place?.isLab != true, let h = u.host, h.hasSuffix(".schoology.com"), var c = URLComponents(url: u, resolvingAgainstBaseURL: false) { c.scheme = "https"; c.port = nil; if a.targetFrame?.isMainFrame != false, let t = c.url { w.load(URLRequest(url: t)) }; return .cancel }
        guard s == "https" || place?.isLab == true && ["127.0.0.1", "localhost"].contains(u.host) else { return .cancel }
        // Tapped links that leave Schoology open in the browser. A school's sign-in may live anywhere, so other steps are let through.
        if a.navigationType == .linkActivated, a.targetFrame?.isMainFrame != false, !isSchoology(u), isHere(w.url) { await UIApplication.shared.open(u); return .cancel }
        if a.targetFrame?.isMainFrame == true { wasForm = (a.request.httpMethod ?? "GET") != "GET"; lost = wasForm ? nil : a.request }
        return .allow
    }
    func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        let attached = (r.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true
        return attached || !r.canShowMIMEType ? .download : .allow
    }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url { if isSchoology(u) || !isHere(w.url) { w.load(a.request) } else if u.scheme == "https" { UIApplication.shared.open(u) } }; return nil
    }
    func webView(_ w: WKWebView, didCommit n: WKNavigation!) { hasPage = true; fetching = false; problem = nil; if showsMenu { menu() } }
    /// Schoology's own header over its pages, for whoever looks for something only it has.
    var showsMenu = false { didSet { menu() } }
    private func menu() { web?.evaluateJavaScript("document.documentElement.toggleAttribute('data-nexus-menu', \(showsMenu)); 0", in: nil, in: .defaultClient) { _ in } }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        lost = nil
        if w.url?.host == "accounts.google.com" { Task { if (try? await w.evaluateJavaScript("document.documentElement.innerText.includes('disallowed_useragent') || location.pathname.includes('/signin/rejected')", in: nil, contentWorld: .defaultClient)) as? Bool == true { problem = .google } } }
        guard let u = w.url, let p = place else { return }
        guard isHere(u) else {
            // Signed out at the common address, which asks for the school first: it is known, so begin at its own form.
            if !hasAsked, p.school.hostIsOpen, u.path.hasPrefix("/login"), URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.contains(where: { $0.name == "school" }) != true, let s = URL(string: p.school.start), !p.school.start.isEmpty { hasAsked = true; w.load(URLRequest(url: s)) }
            if wanted == nil { wanted = lastView }       // signed out on a screen of the extension's: that is where signing in again leads
            return
        }
        hasAsked = false; Task { await meet(p, w) }
        guard let v = wanted else { return }
        wanted = nil; if view(of: u) == nil { show(v); wanted = nil }
    }
    private var lastView: String?
    private func noteView() { if isHere(url) { lastView = view } }
    private func view(of u: URL) -> String? { u.path.hasPrefix("/home") && u.fragment?.hasPrefix("nexus/") == true ? u.fragment : nil }
    /// Who is signed in, from what Schoology's page says of itself, and the school's own address when it was not known.
    private func meet(_ p: Place, _ w: WKWebView) async {
        let ask = "(() => { const u = window.siteNavigationUiProps?.props?.user; const n = u && [u.name, u.nameDisplay, u.name_display, u.displayName].find((x) => typeof x === 'string' && x.trim()); return u && u.uid ? JSON.stringify([String(u.uid), n || '']) : ''; })()"
        guard let t = try? await w.evaluateJavaScript(ask) as? String, let a = try? JSONDecoder().decode([String].self, from: Data(t.utf8)), a.count == 2, a[0].allSatisfy(\.isNumber), !a[0].isEmpty, web === w, place?.id == p.id else { return }
        if p.user != nil, p.user != a[0] { stranger = true; return }
        let isNew = p.user == nil, name = a[1].split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(80)
        book.change(p.id) { q in q.user = a[0]; q.name = name.isEmpty ? q.name : String(name); if q.school.hostIsOpen, let h = w.url?.host, h != School.common, let own = School.host(typed: h), own == h { q.school = School(id: q.school.id.allSatisfy(\.isNumber) ? q.school.id : h, name: q.school.id.allSatisfy(\.isNumber) ? q.school.name : School(host: h).name, place: q.school.place, host: h, start: "https://\(h)/home") } }
        if isNew, let q = place { SchoolList.add(q.school, .standard); twin = book.twin(of: q) }
    }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { fail(e) }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { fail(e) }
    private func fail(_ e: Error) {
        let n = e as NSError; if n.domain == NSURLErrorDomain && n.code == NSURLErrorCancelled || n.domain == "WebKitErrorDomain" && n.code == 102 { return }
        problem = wasForm ? .unsent : [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed].contains(n.code) ? .offline : .page(e.localizedDescription)
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { if wasForm, let u = w.url { w.load(URLRequest(url: u)) } else { w.reload() } }
    func webView(_ w: WKWebView, navigationAction: WKNavigationAction, didBecome d: WKDownload) { lost = nil; files.take(d) }
    func webView(_ w: WKWebView, navigationResponse: WKNavigationResponse, didBecome d: WKDownload) { lost = nil; files.take(d) }
    /// Only Schoology's own page may ask for the camera, for its sign-in by printed code. iOS asks the person as well.
    func webView(_ w: WKWebView, decideMediaCapturePermissionsFor o: WKSecurityOrigin, initiatedBy f: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision { o.protocol == "https" && o.host.hasSuffix(".schoology.com") ? .prompt : .deny }

    // MARK: What a page asks the person
    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo) async { _ = await ask(m, cancel: false) }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo) async -> Bool { await ask(m, cancel: true) != nil }
    func webView(_ w: WKWebView, runJavaScriptTextInputPanelWithPrompt m: String, defaultText t: String?, initiatedByFrame f: WKFrameInfo) async -> String? { await ask(m, cancel: true, text: t ?? "") }
    private func ask(_ m: String, cancel: Bool, text: String? = nil) async -> String? {
        guard var v = web?.window?.rootViewController else { return nil }
        while let up = v.presentedViewController, !up.isBeingDismissed { v = up }
        guard !(v is UIAlertController) else { return nil }        // one question at a time; WebKit waits for an answer
        return await withCheckedContinuation { c in
            let a = UIAlertController(title: nil, message: m, preferredStyle: .alert); if let text { a.addTextField { $0.text = text } }
            if cancel { a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in c.resume(returning: nil) }) }
            a.addAction(UIAlertAction(title: "OK", style: .default) { [weak a] _ in c.resume(returning: a?.textFields?.first?.text ?? "") }); v.present(a, animated: true)
        }
    }

    // MARK: What the extension says to Nexus
    private struct NobodyHome: LocalizedError { var errorDescription: String? { "Nexus is not part of this app." } }
    func webExtensionController(_ c: WKWebExtensionController, sendMessage m: Any, toApplicationWithIdentifier id: String?, for x: WKWebExtensionContext, replyHandler: @escaping (Any?, (any Error)?) -> Void) {
        guard x === context, let answer, let m = m as? [String: Any] else { return replyHandler(nil, NobodyHome()) }
        replyHandler(answer(m), nil)
    }
    func webExtensionController(_ c: WKWebExtensionController, connectUsing p: WKWebExtension.MessagePort, for x: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        guard x === context, answer != nil else { return completionHandler(NobodyHome()) }
        ports.append(p); completionHandler(nil)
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
