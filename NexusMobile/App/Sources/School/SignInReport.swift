#if DEBUG
import WebKit

/// For finding out on a real phone why a sign-in did not last: `-signin-report` prints, for each account, how long what the school and its sign-in
/// service left is meant to stay. Names and dates only, never a value, and the sites only by kind.
@MainActor enum SignInReport {
    static func run(_ m: MobileModel) async {
        for (n, a) in m.book.accounts.enumerated() {
            guard let w = a.webSession else { print("account \(n + 1): no web session kept"); continue }
            print("account \(n + 1):")
            // A store that no page has used yet answers with nothing.
            let c = WKWebViewConfiguration(); c.websiteDataStore = WebStores.open(w); let page = WKWebView(frame: .zero, configuration: c); page.loadHTMLString("<p>", baseURL: nil); try? await Task.sleep(for: .seconds(2)); defer { page.stopLoading() }
            for c in await c.websiteDataStore.httpCookieStore.allCookies().sorted(by: { $0.name < $1.name }) { print("  " + line(c)) }
        }
        print("end of sign-in report")
    }
    static func line(_ c: HTTPCookie) -> String {
        let d = c.domain.lowercased(), kind = d.hasSuffix("schoology.com") ? "Schoology" : d.hasSuffix("google.com") ? "Google" : "other site"
        return "\(kind)  \(c.name.replacing(/[0-9a-f]{16,}/, with: "…").prefix(40))  \(c.expiresDate.map { "until " + $0.formatted(.iso8601.year().month().day()) } ?? "until the app is closed")"
    }
}
#endif
