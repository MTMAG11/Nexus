import SwiftUI
import WebKit
import NexusCore

/// A school's address. Tests use an invented school on this Mac ("lab"), only in debug builds.
struct SchoolSite: Equatable {
    var host: String
    var isLab: Bool { host == Self.labHost }
    static let labHost = "lab.schoology.com"
    static let lab = URL(string: "http://127.0.0.1:8765")!
    var origin: String { "https://" + host }
    var base: URL { isLab ? Self.lab : URL(string: origin)! }
    init(host: String) { self.host = host }
    /// What a student types: "school.schoology.com", or a whole address copied from the browser.
    init?(typed: String) {
        let t = typed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        #if DEBUG
        if t == "lab" { host = Self.labHost; return }
        #endif
        guard !t.isEmpty, let u = URL(string: t.contains("://") ? t : "https://" + t), u.scheme == "https", let h = u.host, h.hasSuffix(".schoology.com"), h != Self.labHost, SyncAccount(host: h, userId: "1").isValid else { return nil }
        host = h
    }
    /// The address to load for one of the school's own pages.
    func real(_ u: URL) -> URL { isLab && u.host == host ? URL(string: Self.lab.absoluteString + u.path + (u.query.map { "?" + $0 } ?? ""))! : u }
}

/// One signed-in web session: its own cookies, kept by WebKit on this phone, shared with no other account and never read by Nexus. The student signs
/// in on the school's own page. The page readers run where the page cannot see them.
@MainActor final class SchoolSession: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    let site: SchoolSite, web: WKWebView
    @Published private(set) var isLoading = false
    @Published private(set) var problem: SchoolProblem?
    @Published private(set) var user: SyncAccount?
    /// Google's own answer to signing in inside an app. It is respected, not worked around.
    @Published private(set) var refusedByGoogle = false
    @Published var file: URL?
    var openOutside: ((URL) -> Void)?
    private var waiting: [CheckedContinuation<Void, Error>] = []
    private static let world = WKContentWorld.world(name: "NexusReaders")
    private static let readers = ["util", "grades", "gpa", "gradebook", "report", "scope", "assignments", "parser", "scanner", "shared"]

    static func isSchool(_ u: URL?) -> Bool { guard let u, u.scheme == "https", let h = u.host?.lowercased() else { return false }; return h.hasSuffix(".schoology.com") }

    init(site: SchoolSite, session: UUID) {
        self.site = site
        let c = WKWebViewConfiguration(); c.websiteDataStore = WKWebsiteDataStore(forIdentifier: session); c.defaultWebpagePreferences.preferredContentMode = .mobile
        c.preferences.inactiveSchedulingPolicy = .none        // the page that reads is never on screen; iOS would slow it to a crawl
        web = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700), configuration: c)
        super.init()
        web.navigationDelegate = self; web.uiDelegate = self; web.allowsBackForwardNavigationGestures = true
    }
    func open(_ path: String) { problem = nil; web.load(URLRequest(url: site.base.appendingPathComponent(path), timeoutInterval: 30)) }
    func open(_ url: URL) { problem = nil; web.load(URLRequest(url: site.real(url), timeoutInterval: 30)) }
    /// Loads a page and waits for it.
    func arrive(_ path: String) async throws { try await withCheckedThrowingContinuation { waiting.append($0); open(path) } }
    /// Ends whatever is running, so nothing waits for a page that will not answer.
    func giveUp() { web.stopLoading(); web.load(URLRequest(url: URL(string: "about:blank")!)); finish(SchoolProblem.failed("Schoology took too long to answer.")) }
    private func finish(_ e: Error?) { let w = waiting; waiting = []; for c in w { if let e { c.resume(throwing: e) } else { c.resume() } } }

    private var isHome: Bool { web.url?.host == site.base.host && web.url?.path.hasPrefix("/login") != true }

    func run(_ mode: String, wantsGrades: Bool, known: [String: [String: Any]] = [:], seconds: Int = 0) async throws -> [String: Any] {
        guard isHome else { throw SchoolProblem.signedOut }
        for f in Self.readers { _ = try await web.evaluateJavaScript(try Self.script(f) + "\n;0", in: nil, contentWorld: Self.world) }
        let out = try await web.callAsyncJavaScript(try Self.script("reader"), arguments: ["args": ["origin": site.origin, "local": site.isLab, "mode": mode, "wantsGrades": wantsGrades, "known": known, "seconds": seconds]], in: nil, contentWorld: Self.world)
        guard let t = out as? String, let o = try JSONSerialization.jsonObject(with: Data(t.utf8)) as? [String: Any] else { throw SchoolProblem.failed("The page was not understood.") }
        return o
    }
    private static func script(_ n: String) throws -> String {
        guard let u = Bundle.main.url(forResource: n, withExtension: "js") else { throw StoreError("A part of the app is missing.") }
        return try String(contentsOf: u, encoding: .utf8)
    }
    private func whoIsHere() async { if isHome, let o = try? await run("who", wantsGrades: false), let id = o["user"] as? String, !id.isEmpty { user = SyncAccount(host: site.host, userId: id) } else { user = nil } }

    /// Removes the cookies and everything else the session kept.
    static func forget(_ id: UUID) async {
        for _ in 0..<20 { do { try await WKWebsiteDataStore.remove(forIdentifier: id); return } catch { try? await Task.sleep(for: .milliseconds(200)) } }   // a page may still be closing
    }

    // MARK: What pages may do

    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let u = a.request.url else { return .cancel }
        if u.scheme == "about" || u.scheme == "blob" { return .allow }
        guard u.scheme == "https" || (site.isLab && u.host == site.base.host) else { return .cancel }
        // While reading, a link that leaves the school opens in the browser. While signing in, the school's sign-in may live anywhere.
        if let openOutside, a.navigationType == .linkActivated, !Self.isSchool(u), u.host != site.base.host { openOutside(u); return .cancel }
        if site.isLab, u.host == site.host { w.load(URLRequest(url: site.real(u))); return .cancel }
        return .allow
    }
    func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        let attached = (r.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true
        return attached || !r.canShowMIMEType ? .download : .allow
    }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? { if a.targetFrame == nil { w.load(a.request) }; return nil }
    func webView(_ w: WKWebView, didStartProvisionalNavigation n: WKNavigation!) { isLoading = true }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        isLoading = false; finish(nil)
        if w.url?.host == "accounts.google.com" { Task { refusedByGoogle = (try? await w.evaluateJavaScript("document.documentElement.innerText.includes('disallowed_useragent') || location.pathname.includes('/signin/rejected')", in: nil, contentWorld: Self.world)) as? Bool == true } }
        Task { await whoIsHere() }
    }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { fail(e) }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { fail(e) }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { fail(SchoolProblem.failed("The page stopped. Try again.")) }
    private func fail(_ e: Error) {
        isLoading = false
        let n = e as NSError; if n.domain == NSURLErrorDomain && n.code == NSURLErrorCancelled || n.domain == "WebKitErrorDomain" && n.code == 102 { return }   // replaced by another page, or became a download
        problem = SchoolProblem(e); finish(e)
    }

    // MARK: Attachments

    private var saving: URL?
    func webView(_ w: WKWebView, navigationAction: WKNavigationAction, didBecome d: WKDownload) { d.delegate = self }
    func webView(_ w: WKWebView, navigationResponse: WKNavigationResponse, didBecome d: WKDownload) { d.delegate = self; isLoading = true }
    func download(_ d: WKDownload, decideDestinationUsing r: URLResponse, suggestedFilename name: String) async -> URL? {
        saving = try? AccountBook.newCopy(named: name.isEmpty ? "Attachment" : (name as NSString).lastPathComponent); return saving
    }
    func downloadDidFinish(_ d: WKDownload) { isLoading = false; file = saving }
    func download(_ d: WKDownload, didFailWithError e: Error, resumeData: Data?) { isLoading = false; problem = SchoolProblem(e) }
}

/// Reads the school's own pages with the student's own session, in a page that is never shown.
struct WebSource: SchoolSource {
    var site: SchoolSite, session: UUID
    /// What is coming up, first: a real school's every folder and page takes minutes, and nobody should look at nothing meanwhile (2026-12-24).
    var soon = false
    var known: @MainActor () -> [String: [String: Any]] = { [:] }
    private var seconds: Int { soon ? 60 : 150 }
    func read(wantsGrades: Bool) async throws -> SchoolReading {
        let s = SchoolSession(site: site, session: session)
        return try await withThrowingTaskGroup(of: SchoolReading.self) { g in
            g.addTask { @MainActor in
                try await s.arrive("home")
                let o = try await s.run(soon ? "discover" : "full", wantsGrades: wantsGrades, known: known(), seconds: seconds)
                guard let id = o["user"] as? String, !id.isEmpty else { throw SchoolProblem.signedOut }
                switch o["status"] as? String {
                case "login": throw SchoolProblem.signedOut
                case "rate-limited": throw SchoolProblem.failed("Schoology asked to wait a while. What was read before is still here.")
                case "no-courses": throw SchoolProblem.failed("No courses were found on this account.")
                default: break
                }
                guard let p = o["payload"], !(p is NSNull) else { throw SchoolProblem.failed("The pages were not understood.") }
                var r = SchoolReading(account: SyncAccount(host: site.host, userId: id), work: try ExtensionImport.decode(JSONSerialization.data(withJSONObject: p)))
                r.more = o["more"] as? Bool == true
                if let g = o["grades"] { r.grades = try JSONDecoder().decode([String: SchoolReading.ReadGrade].self, from: JSONSerialization.data(withJSONObject: g)) }
                return r
            }
            g.addTask { @MainActor in try await Task.sleep(for: .seconds(seconds + 60)); s.giveUp(); throw SchoolProblem.failed("Schoology took too long to answer.") }
            defer { g.cancelAll() }
            return try await g.next()!
        }
    }
}

struct WebBox: UIViewRepresentable { let web: WKWebView; func makeUIView(context: Context) -> WKWebView { web }; func updateUIView(_ v: WKWebView, context: Context) {} }
