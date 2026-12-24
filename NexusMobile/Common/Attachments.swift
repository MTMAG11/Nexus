import SwiftUI
import WebKit

/// Files a school page hands over, each followed on its own: two at once cannot be taken for each other, and closing the page ends them all and
/// leaves nothing half done behind. Used by Nexus Mobile and Enhanced Schoology.
@MainActor @Observable final class Attachments: NSObject, WKDownloadDelegate {
    /// What arrived while this page was open, in the order it arrived.
    private(set) var files: [URL] = []
    /// The one being looked at. A file that arrives meanwhile joins the row and does not take its place.
    var shown: URL?
    private(set) var isSaving = false
    @ObservationIgnored var failed: (Error) -> Void = { _ in }
    /// Where the copies go: a folder of the app's own, emptied at every start.
    @ObservationIgnored private let folder: URL
    private struct Going { var download: WKDownload, to: URL? }
    @ObservationIgnored private var going: [ObjectIdentifier: Going] = [:]
    @ObservationIgnored private var closed = false

    init(folder: URL) { self.folder = folder }
    func take(_ d: WKDownload) {
        guard !closed else { d.cancel { _ in }; return }
        d.delegate = self; going[ObjectIdentifier(d)] = Going(download: d, to: nil); isSaving = true
    }
    /// The page is being left, or its account is.
    func close() {
        closed = true; shown = nil
        for g in going.values { g.download.cancel { _ in }; Self.discard(g.to) }
        going = [:]; isSaving = false
    }
    /// Only a name, whatever the server calls it, and one that can be opened.
    nonisolated static func name(_ suggested: String) -> String {
        let n = (suggested as NSString).lastPathComponent.unicodeScalars.filter { $0.value >= 32 && $0 != ":" && $0 != "/" }.map(String.init).joined().trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !n.allSatisfy({ $0 == "." }) else { return "Attachment" }
        guard n.utf8.count > 200 else { return n }
        let e = (n as NSString).pathExtension; return String((n as NSString).deletingPathExtension.prefix(40)) + (e.isEmpty || e.count > 10 ? "" : "." + e)
    }
    private static func discard(_ u: URL?) { if let u { try? FileManager.default.removeItem(at: u.deletingLastPathComponent()) } }

    func download(_ d: WKDownload, decideDestinationUsing r: URLResponse, suggestedFilename n: String) async -> URL? {
        guard going[ObjectIdentifier(d)] != nil else { return nil }
        let own = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do { try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]) } catch { over(d); failed(error); return nil }
        let to = own.appendingPathComponent(Self.name(n)); going[ObjectIdentifier(d)]?.to = to; return to
    }
    func downloadDidFinish(_ d: WKDownload) { if let u = over(d) { files.append(u); if shown == nil { shown = u } } }
    func download(_ d: WKDownload, didFailWithError e: Error, resumeData: Data?) {
        guard going[ObjectIdentifier(d)] != nil else { return }       // ended here on purpose
        Self.discard(over(d)); failed(e)
    }
    @discardableResult private func over(_ d: WKDownload) -> URL? { let g = going.removeValue(forKey: ObjectIdentifier(d)); isSaving = !going.isEmpty; return g?.to }
}
