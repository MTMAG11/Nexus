import WebKit

/// The web stores that are in use, one for each account, held for as long as the app runs. Schoology's own sign-in is a cookie without a date: WebKit keeps
/// it only while something holds the store, so letting go of a page used to sign the student out before the next one opened (found on a real phone, 2026-12-25).
@MainActor enum WebStores {
    private static var held: [UUID: WKWebsiteDataStore] = [:]
    static func open(_ id: UUID) -> WKWebsiteDataStore { if let s = held[id] { return s }; let s = WKWebsiteDataStore(forIdentifier: id); held[id] = s; return s }
    /// Before a store is removed: WebKit removes none that somebody holds.
    static func letGo(_ id: UUID) { held[id] = nil }
    static var count: Int { held.count }
    /// Ends a session for good, with its cookies and files. It is emptied first: WebKit can say that a store is removed and still know its cookies when
    /// the same one is opened again (found by testSessionsStayApartAndEnd). Answers false when only the emptying worked, because a page still holds it.
    @discardableResult static func remove(_ id: UUID) async -> Bool {
        await open(id).removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        letGo(id)
        for _ in 0..<20 { do { try await WKWebsiteDataStore.remove(forIdentifier: id); return true } catch { try? await Task.sleep(for: .milliseconds(200)) } }      // a page may still be closing
        return false
    }
}
