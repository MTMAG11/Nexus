import SwiftUI
import WebKit
import NexusCore

private struct Web: UIViewRepresentable { let web: WKWebView; func makeUIView(context: Context) -> PageHolder { PageHolder(web) }; func updateUIView(_ v: PageHolder, context: Context) {} }

/// Holds the page, and keeps it in the window behind everything while its tab is away. WebKit has a fault: a page that changes something after it has left
/// the window asks for a frame it never gets, and WebKit's timer then runs at the screen's rate for as long as the app is open (165 wake-ups a second on
/// a real phone, 2026-12-28). In the window it gets its frames, and it is told that nobody looks, so nothing on it plays.
final class PageHolder: UIView {
    private let web: WKWebView
    private let aside = UIView()
    init(_ web: WKWebView) { self.web = web; super.init(frame: .zero); aside.isUserInteractionEnabled = false; aside.accessibilityElementsHidden = true; aside.clipsToBounds = true; take(self) }
    required init?(coder: NSCoder) { nil }
    deinit { let a = aside; Task { @MainActor in a.removeFromSuperview() } }
    private func take(_ v: UIView) { web.frame = v.bounds; web.autoresizingMask = [.flexibleWidth, .flexibleHeight]; v.addSubview(web) }
    private func tell(_ away: Bool) { web.evaluateJavaScript("document.documentElement.toggleAttribute('data-nexus-away', \(away)); document.dispatchEvent(new Event('visibilitychange')); 0") { _, _ in } }
    override func willMove(toWindow w: UIWindow?) {
        super.willMove(toWindow: w)
        guard w == nil, let last = window, web.superview === self else { return }
        aside.frame = convert(bounds, to: last); last.insertSubview(aside, at: 0); take(aside); tell(true)
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { take(self); aside.removeFromSuperview(); tell(false) }
    }
}

/// Schoology's page with what may lie over it. Used by the app of its own and by Nexus with Schoology inside.
struct SchoolWebPage: View {
    @Environment(SchoolBrowser.self) private var browser
    var ground: Color
    var body: some View {
        ZStack {
            if let w = browser.web { Web(web: w).id(ObjectIdentifier(w)).ignoresSafeArea(.container, edges: .horizontal) }
            if !browser.hasPage {
                Group {
                    if let p = browser.problem { ContentUnavailableView { Label("Schoology did not open", systemImage: "wifi.slash") } description: { Text(p.words) } actions: { Button("Try again") { browser.again() }.buttonStyle(.borderedProminent) } }
                    else { VStack(spacing: 12) { ProgressView(); Text("Opening Schoology").foregroundStyle(.secondary) }.accessibilityElement(children: .combine) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity).background(ground)
            }
            else if browser.fetching { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(ground).accessibilityLabel("Opening the page").transition(.opacity) }
        }
        .overlay(alignment: .top) { if browser.loading, browser.hasPage { ProgressView().progressViewStyle(.linear).frame(height: 2).accessibilityLabel("Loading") } }
        .overlay(alignment: .bottom) { if browser.hasPage, let p = browser.problem { PageProblem(problem: p) } else if browser.files.isSaving { Label("Getting the file", systemImage: "arrow.down.circle").font(.footnote).padding(.horizontal, 12).padding(.vertical, 8).background(.regularMaterial, in: Capsule()).padding(8) } }
    }
}

private struct PageProblem: View {
    @Environment(SchoolBrowser.self) private var browser
    var problem: SchoolBrowser.Problem
    var body: some View {
        HStack(spacing: 12) {
            Text(problem.words).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            switch problem {
            case .offline, .page: Button("Try again") { browser.again() }.font(.subheadline.weight(.semibold))
            case .google: if let u = browser.place?.base { Button("Open Safari") { UIApplication.shared.open(u) }.font(.subheadline.weight(.semibold)) }
            case .file, .unsent: EmptyView()
            }
            Button { browser.dismissProblem() } label: { Image(systemName: "xmark").frame(width: 32, height: 32) }.accessibilityLabel("Close")
        }.padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 6).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)).padding(10).accessibilityIdentifier("notice")
    }
}
