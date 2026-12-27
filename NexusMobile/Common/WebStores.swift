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
        letGo(id); gone.remove(id); gaveUp.remove(id)
        // A page may still be closing. One try can take WebKit twenty seconds, so it is the time that is limited and not the number of tries (2026-12-27:
        // seven minutes on a slow Mac). Nothing of the student's is left in the store by now; the rest goes on behind.
        let end = ContinuousClock.now + patience, work = Task { @MainActor in
            for _ in 0..<20 where held[id] == nil { do { try await erase(id); gone.insert(id); return } catch { try? await Task.sleep(for: .milliseconds(200)) } }
            gaveUp.insert(id)
        }
        while ContinuousClock.now < end, !gone.contains(id), !gaveUp.contains(id), !work.isCancelled { try? await Task.sleep(for: .milliseconds(20)); if Task.isCancelled { break } }
        gaveUp.remove(id); return gone.remove(id) != nil
    }
    static var patience: Duration = .seconds(5)
    /// WebKit's own removal; tests put a slow one in its place.
    static var erase: @MainActor (UUID) async throws -> Void = { try await WKWebsiteDataStore.remove(forIdentifier: $0) }
    private static var gone: Set<UUID> = [], gaveUp: Set<UUID> = []
}
