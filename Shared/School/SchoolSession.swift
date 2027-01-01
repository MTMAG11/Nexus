import SwiftUI
import WebKit
import NexusCore

/// One way of getting schoolwork. The app does not know which it is using: a signed-in page, the calendar link, or invented data for tests. The
/// official API would be another, if a school ever grants it.
@MainActor protocol SchoolSource {
    func read(wantsGrades: Bool) async throws -> SchoolReading
    /// The calendar link and the signed-in pages fail separately, and one that works does not hide that the other did not.
    var isFeed: Bool { get }
}
extension SchoolSource { var isFeed: Bool { false } }

/// A school's address. Tests use an invented school on this Mac ("lab"), only in debug builds.
struct SchoolSite: Equatable {
    var host: String
    #if DEBUG
    var isLab: Bool { host == Self.labHost }
    #else
    var isLab: Bool { false }
    #endif
    static let labHost = "lab.schoology.com"
    static let lab = URL(string: "http://127.0.0.1:\(SchoolFolders.labPort)")!
    var origin: String { "https://" + host }
    var base: URL { isLab ? Self.lab : URL(string: origin)! }
    init(host: String) { self.host = host }
    /// The address to load for one of the school's own pages.
    func real(_ u: URL) -> URL { isLab && u.host == host ? URL(string: Self.lab.absoluteString + u.path + (u.query.map { "?" + $0 } ?? ""))! : u }
}

/// One signed-in web session: its own cookies, kept by WebKit on this device, shared with no other account and never read by Nexus. The student signs
/// in on the school's own page. The page readers run where the page cannot see them.
@MainActor final class SchoolSession: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let site: SchoolSite, web: WKWebView
    @Published private(set) var isLoading = false
    @Published private(set) var problem: SchoolProblem?
    @Published private(set) var user: SyncAccount?
    /// Google's own answer to signing in inside an app. It is respected, not worked around.
    @Published private(set) var refusedByGoogle = false
    let files = Attachments(folder: SchoolFolders.copies)
    /// The school is not known until its page is reached: chosen on Schoology's page, or by a printed code.
    private let hostIsOpen: Bool
    /// The one that is reading right now, so that taking back "read my grades" reaches it.
    private(set) static weak var reading: SchoolSession?
    var openOutside: ((URL) -> Void)?
    /// What a first reading has found so far.
    var part: ((String) -> Void)?
    private final class Parts: NSObject, WKScriptMessageHandler {
        weak var owner: SchoolSession?
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { if let t = m.body as? String { owner?.part?(t) } }
    }
    private var waiting: [CheckedContinuation<Void, Error>] = []
    private static let world = WKContentWorld.world(name: "NexusReaders")
    private static let readers = ["util", "grades", "gpa", "gradebook", "report", "scope", "assignments", "parser", "scanner", "shared", "course"]

    /// A document the school keeps with Google. The session that signed in to the school has the school's Google account; the Google apps often have one's own,
    /// and then say "You need permission" (seen 2026-12-27).
    static func isSchoolsGoogle(_ u: URL?) -> Bool { guard let u, u.scheme == "https", let h = u.host?.lowercased() else { return false }; return ["docs.google.com", "drive.google.com", "sites.google.com", "forms.gle"].contains(h) }
    static func isSchool(_ u: URL?) -> Bool { guard let u, u.scheme == "https", let h = u.host?.lowercased() else { return false }; return h.hasSuffix(".schoology.com") }

    init(site: SchoolSite, session: UUID, hostIsOpen: Bool = false) {
        self.site = site; self.hostIsOpen = hostIsOpen
        let c = WKWebViewConfiguration(); c.websiteDataStore = WebStores.open(session); 
        #if os(iOS)
        c.defaultWebpagePreferences.preferredContentMode = .mobile
        #endif
        c.preferences.inactiveSchedulingPolicy = .none        // the page that reads is never on screen; iOS would slow it to a crawl
        let parts = Parts(); c.userContentController.add(parts, contentWorld: Self.world, name: "part")
        web = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700), configuration: c)
        super.init()
        parts.owner = self
        web.navigationDelegate = self; web.uiDelegate = self; web.allowsBackForwardNavigationGestures = true
        files.failed = { [weak self] e in self?.problem = SchoolProblem(e) }
    }
    func open(_ path: String) { problem = nil; web.load(URLRequest(url: site.base.appendingPathComponent(path), timeoutInterval: 30)) }
    func open(_ url: URL) { problem = nil; web.load(URLRequest(url: site.real(url), timeoutInterval: 30)) }
    /// Loads a page and waits until it is there. A school that signs in elsewhere may first pass through several pages by itself, each of which
    /// looks finished for a moment: only a page that stays, or asks for something, means that nobody is signed in.
    func arrive(_ path: String) async throws {
        if let stopped { throw stopped }
        try await withCheckedThrowingContinuation { waiting.append($0); open(path) }
        let end = Date().addingTimeInterval(25)
        // WebKit gives the next page's address while the one before is still there: after another site's sign-in, asking then found nobody.
        while isLoading || !isHome {
            if let e = stopped ?? problem { throw e }
            if isHome, Date() >= end { throw SchoolProblem.failed("Schoology took too long to answer.") }
            let still = Date().timeIntervalSince(moved)
            guard Date() < end, isLoading || still < 4 else { throw SchoolProblem.signedOut }
            if !isLoading, still > 1, await asksForSomething() { throw SchoolProblem.signedOut }
            try await Task.sleep(for: .milliseconds(200))
        }
    }
    private var moved = Date()
    private func asksForSomething() async -> Bool { (try? await web.evaluateJavaScript("[...document.querySelectorAll('input')].some((i) => !['hidden','submit','button'].includes(i.type) && i.offsetParent)", in: nil, contentWorld: Self.world)) as? Bool == true }
    /// The page is being left: nothing goes on behind it.
    func close() { files.close(); web.stopLoading(); endAll(CancellationError()) }
    /// Grades are not to be read any more, also not by the reading that is going on.
    static func refuseGrades() { guard let r = reading else { return }; r.web.evaluateJavaScript("globalThis.nexusNoGrades = true; 0", in: nil, in: world) { _ in } }
    /// Ends whatever is running, so nothing waits for a page that will not answer.
    func giveUp() { web.stopLoading(); web.load(URLRequest(url: URL(string: "about:blank")!)); let e = SchoolProblem.failed("Schoology took too long to answer."); stopped = e; endAll(e); finish(e) }
    private var stopped: SchoolProblem?
    private func finish(_ e: Error?) { let w = waiting; waiting = []; for c in w { if let e { c.resume(throwing: e) } else { c.resume() } } }

    private var isHome: Bool { guard let u = web.url, u.host == site.base.host || hostIsOpen && Self.isSchool(u) else { return false }; return !["/login", "/register"].contains { u.path.hasPrefix($0) } }
    /// The school whose page this is.
    private var here: SchoolSite { if hostIsOpen, Self.isSchool(web.url), let h = web.url?.host { return SchoolSite(host: h) }; return site }

    #if DEBUG
    private static let keepsShapes = true
    #else
    private static let keepsShapes = false
    #endif
    func run(_ mode: String, wantsGrades: Bool, known: [String: [String: Any]] = [:], seconds: Int = 0, whole: Bool = false, report: Any? = nil) async throws -> [String: Any] {
        if let stopped { throw stopped }
        guard isHome else { throw SchoolProblem.signedOut }
        if mode != "who" { Self.reading = self }
        for f in Self.readers { _ = try await web.evaluateJavaScript(try Self.script(f) + "\n;0", in: nil, contentWorld: Self.world) }
        let out = try await answer(try Self.script("reader"), ["args": ["origin": here.origin, "local": here.isLab, "mode": mode, "wantsGrades": wantsGrades, "known": known, "seconds": seconds, "whole": whole, "parts": part != nil, "shapes": Self.keepsShapes, "report": report ?? NSNull()]])
        guard let t = out as? String, let o = try JSONSerialization.jsonObject(with: Data(t.utf8)) as? [String: Any] else { throw SchoolProblem.failed("The page was not understood.") }
        #if DEBUG
        if let s = o["shapes"] as? [String], !s.isEmpty { try? s.joined(separator: "\n\n").write(to: SchoolFolders.notes.appendingPathComponent("page-shapes.txt"), atomically: true, encoding: .utf8) }
        #endif
        return o
    }
    private var hasReaders = false
    /// One page the student looks at now (page.js).
    func page(_ kind: String, _ url: String, _ preview: String = "", user: String) async throws -> String {
        guard isHome else { throw SchoolProblem.signedOut }
        if !hasReaders { for f in Self.readers { _ = try await web.evaluateJavaScript(try Self.script(f) + "\n;0", in: nil, contentWorld: Self.world) }; hasReaders = true }
        guard let t = try await answer(try Self.script("page"), ["args": ["origin": here.origin, "local": here.isLab, "kind": kind, "url": url, "preview": preview, "user": user]]) as? String else { throw SchoolProblem.failed("The page was not understood.") }
        return t
    }
    /// WebKit never answers for a script whose page was replaced, so giving up has to answer in its place (found 2026-12-24: the time limit waited too).
    private var asked: [UUID: CheckedContinuation<Any?, Error>] = [:]      // several at once: who is here, and what there is to read
    private func answer(_ script: String, _ arguments: [String: Any]) async throws -> Any? {
        let mine = UUID()
        return try await withCheckedThrowingContinuation { c in
            asked[mine] = c
            web.callAsyncJavaScript(script, arguments: arguments, in: nil, in: Self.world) { r in MainActor.assumeIsolated { self.asked.removeValue(forKey: mine)?.resume(with: r.map { $0 as Any? }) } }
        }
    }
    private func endAll(_ e: Error) { let all = asked.values; asked = [:]; for c in all { c.resume(throwing: e) } }
    private static func script(_ n: String) throws -> String {
        guard let u = Bundle.main.url(forResource: n, withExtension: "js") else { throw StoreError("A part of the app is missing.") }
        return try String(contentsOf: u, encoding: .utf8)
    }
    #if DEBUG
    /// For tests: so many questions about who is here go unanswered first, as on a phone with no room to spare.
    static var unanswered = 0
    #endif
    /// Asked once for every page that is done. An answer that names nobody is an answer; no answer is not, and is asked for again while the page is
    /// still there: one lost answer left a student signed in at the school and not here (seen 2026-12-27 on a slow machine).
    private func whoIsHere() async {
        let page = moved
        for wait in [0.4, 1, 2, 4, 0] {
            guard isHome else { user = nil; return }
            do {
                #if DEBUG
                if Self.unanswered > 0 { Self.unanswered -= 1; throw SchoolProblem.failed("test") }
                #endif
                let o = try await run("who", wantsGrades: false)
                guard page == moved else { return }        // the page that came after asks for itself
                if let id = o["user"] as? String, !id.isEmpty { user = SyncAccount(host: here.host, userId: id) } else { user = nil }
                return
            } catch {
                guard page == moved, stopped == nil, wait > 0 else { break }
                try? await Task.sleep(for: .seconds(wait))
                guard page == moved else { return }
            }
        }
        if page == moved { user = nil }
    }

    /// Removes the cookies and everything else the session kept.
    static func forget(_ id: UUID) async {
        await WebStores.remove(id)
    }

    // MARK: What pages may do

    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let u = a.request.url else { return .cancel }
        if u.scheme == "about" || u.scheme == "blob" { return .allow }
        // Schoology's own page sends a chosen school to its http address: the same place, but only ever sealed.
        if u.scheme == "http", !site.isLab, let h = u.host, h.hasSuffix(".schoology.com"), var c = URLComponents(url: u, resolvingAgainstBaseURL: false) { c.scheme = "https"; c.port = nil; if a.targetFrame?.isMainFrame != false, let s = c.url { w.load(URLRequest(url: s)) }; return .cancel }
        guard u.scheme == "https" || (site.isLab && ["127.0.0.1", "localhost"].contains(u.host)) else { return .cancel }
        // While reading, a link that leaves the school opens in the browser. While signing in, the school's sign-in may live anywhere.
        if let openOutside, a.navigationType == .linkActivated, !Self.isSchool(u), !Self.isSchoolsGoogle(u), u.host != site.base.host { openOutside(u); return .cancel }
        if site.isLab, u.host == site.host { w.load(URLRequest(url: site.real(u))); return .cancel }
        return .allow
    }
    func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        let attached = (r.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true
        return attached || !r.canShowMIMEType ? .download : .allow
    }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? { if a.targetFrame == nil { w.load(a.request) }; return nil }
    func webView(_ w: WKWebView, didStartProvisionalNavigation n: WKNavigation!) { isLoading = true; hasReaders = false; moved = Date() }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        isLoading = false; moved = Date(); finish(nil)
        if w.url?.host == "accounts.google.com" { Task { refusedByGoogle = (try? await w.evaluateJavaScript("document.documentElement.innerText.includes('disallowed_useragent') || location.pathname.includes('/signin/rejected')", in: nil, contentWorld: Self.world)) as? Bool == true } }
        Task { await whoIsHere() }
    }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { fail(e) }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { fail(e) }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { endAll(SchoolProblem.failed("The page stopped. Try again.")); fail(SchoolProblem.failed("The page stopped. Try again.")) }
    private func fail(_ e: Error) {
        isLoading = false
        let n = e as NSError; if n.domain == NSURLErrorDomain && n.code == NSURLErrorCancelled || n.domain == "WebKitErrorDomain" && n.code == 102 { return }   // replaced by another page, or became a download
        problem = SchoolProblem(e); finish(e)
    }

    func webView(_ w: WKWebView, navigationAction: WKNavigationAction, didBecome d: WKDownload) { isLoading = false; files.take(d) }
    func webView(_ w: WKWebView, navigationResponse: WKNavigationResponse, didBecome d: WKDownload) { isLoading = false; files.take(d) }
    /// Only Schoology's own page may ask for the camera, for its sign-in by printed code. iOS asks the person as well.
    func webView(_ w: WKWebView, decideMediaCapturePermissionsFor o: WKSecurityOrigin, initiatedBy f: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision { 
        #if os(iOS)
        type == .camera && o.protocol == "https" && o.host.hasSuffix(".schoology.com") ? .grant : .deny
        #else
        .deny
        #endif
    }
    // What a page asks in a box of its own, such as "Submit this assessment?". Without an answer WebKit says no by itself, and the page goes no further.
    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo) async { _ = await PageQuestion.ask(m, from: f, in: w, cancel: false) }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo) async -> Bool { await PageQuestion.ask(m, from: f, in: w, cancel: true) }
    #if os(macOS)
    /// Choosing files to hand in. Only what is picked here reaches the page.
    func webView(_ w: WKWebView, runOpenPanelWith p: WKOpenPanelParameters, initiatedByFrame f: WKFrameInfo) async -> [URL]? {
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = p.allowsMultipleSelection; panel.canChooseDirectories = p.allowsDirectories; panel.canChooseFiles = true
        let r = await withCheckedContinuation { c in if let window = w.window { panel.beginSheetModal(for: window) { c.resume(returning: $0) } } else { panel.begin { c.resume(returning: $0) } } }
        return r == .OK ? panel.urls : nil
    }
    #endif
}

/// Reads the school's own pages with the student's own session, in a page that is never shown.
struct WebSource: SchoolSource {
    var site: SchoolSite, session: UUID
    /// What is coming up, first: a real school's every folder and page takes minutes, and nobody should look at nothing meanwhile (2026-12-24).
    var soon = false
    var known: @MainActor () -> [String: [String: Any]] = { [:] }
    /// In the background iOS gives half a minute for everything.
    var atMost: Int?
    /// The grade report, once per reading however many rounds it takes.
    @MainActor final class Said { var report: Any? }
    var said = Said()
    /// Told what was found while a first reading is still going on.
    var part: (@MainActor (SchoolReading) -> Void)?
    /// With the extension inside this app, what is read here is read for both.
    #if NEXUS_ONE
    static let handsOver = true
    #else
    static let handsOver = false
    #endif
    private var seconds: Int { atMost ?? (soon ? 60 : 150) }
    func read(wantsGrades: Bool) async throws -> SchoolReading {
        let s = SchoolSession(site: site, session: session)
        // Being stopped has to reach the page: a script that is running would otherwise keep everybody waiting.
        return try await withTaskCancellationHandler { try await all(s, wantsGrades) } onCancel: { Task { @MainActor in s.giveUp() } }
    }
    private func all(_ s: SchoolSession, _ wantsGrades: Bool) async throws -> SchoolReading {
        try await withThrowingTaskGroup(of: SchoolReading.self) { g in
            g.addTask { @MainActor in
                if let part { s.part = { t in
                    guard let o = try? JSONSerialization.jsonObject(with: Data(t.utf8)) as? [String: Any], let id = o["user"] as? String, let p = o["payload"], let d = try? JSONSerialization.data(withJSONObject: p), let w = try? ExtensionImport.decode(d) else { return }
                    var r = SchoolReading(account: SyncAccount(host: site.host, userId: id), work: w); r.isPart = true; part(r)
                } }
                try await s.arrive("home")
                let o = try await s.run(soon ? "discover" : "full", wantsGrades: wantsGrades, known: known(), seconds: seconds, whole: Self.handsOver, report: wantsGrades ? said.report : nil)
                let r = try SchoolReading(answer: o, host: site.host, isPart: soon); if let p = r.report { said.report = p }
                return r
            }
            g.addTask { @MainActor in try await Task.sleep(for: .seconds(seconds + (atMost == nil ? 60 : 4))); s.giveUp(); throw SchoolProblem.failed("Schoology took too long to answer.") }
            defer { g.cancelAll() }
            return try await g.next()!
        }
    }
}

#if os(iOS)
struct WebBox: UIViewRepresentable { let web: WKWebView; func makeUIView(context: Context) -> WKWebView { web }; func updateUIView(_ v: WKWebView, context: Context) {} }
#else
struct WebBox: NSViewRepresentable { let web: WKWebView; func makeNSView(context: Context) -> WKWebView { web }; func updateNSView(_ v: WKWebView, context: Context) {} }
#endif

/// A page's own question, in the system's box, with the page's address on it so nobody takes it for Nexus asking.
@MainActor enum PageQuestion {
    static func ask(_ text: String, from f: WKFrameInfo, in w: WKWebView, cancel: Bool) async -> Bool {
        let who = f.securityOrigin.host
        #if os(iOS)
        guard var top = w.window?.rootViewController else { return false }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        return await withCheckedContinuation { c in
            let a = UIAlertController(title: who, message: text, preferredStyle: .alert)
            if cancel { a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in c.resume(returning: false) }) }
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in c.resume(returning: true) })
            top.present(a, animated: true)
        }
        #else
        guard let window = w.window else { return false }
        let a = NSAlert(); a.messageText = who; a.informativeText = text; a.addButton(withTitle: "OK"); if cancel { a.addButton(withTitle: "Cancel") }
        return await a.beginSheetModal(for: window) == .alertFirstButtonReturn
        #endif
    }
}
