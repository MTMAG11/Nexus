import WebKit

/// The web stores that are in use, one for each account, held for as long as the app runs. Schoology's own sign-in is a cookie without a date: WebKit keeps
/// it only while something holds the store, so letting go of a page used to sign the student out before the next one opened (found on a real phone, 2026-12-25).
@MainActor enum WebStores {
    private static var held: [UUID: WKWebsiteDataStore] = [:]
    static func open(_ id: UUID) -> WKWebsiteDataStore { if let s = held[id] { return s }; let s = WKWebsiteDataStore(forIdentifier: id); held[id] = s; return s }
    /// Before a store is removed: WebKit removes none that somebody holds.
    static func letGo(_ id: UUID) { held[id] = nil }
}
