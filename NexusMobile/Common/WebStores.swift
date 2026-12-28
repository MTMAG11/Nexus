import WebKit

/// The web stores that are in use, one for each account, held for as long as the app runs. Schoology's own sign-in is a cookie without a date: WebKit keeps
/// it only while something holds the store, so letting go of a page used to sign the student out before the next one opened (found on a real phone, 2026-12-25).
@MainActor enum WebStores {
    private static var held: [UUID: WKWebsiteDataStore] = [:]
    static func open(_ id: UUID) -> WKWebsiteDataStore { turns[id, default: 0] += 1; if let s = held[id] { return s }; let s = WKWebsiteDataStore(forIdentifier: id); held[id] = s; return s }
    /// How often each was asked for, to notice that somebody opened one while it was being emptied.
    private static var turns: [UUID: Int] = [:]
    /// Before a store is removed: WebKit removes none that somebody holds.
    static func letGo(_ id: UUID) { held[id] = nil }
    static var count: Int { held.count }
    /// Ends a session for good, with its cookies and files. It is emptied first: WebKit can say that a store is removed and still know its cookies when
    /// the same one is opened again (found by testSessionsStayApartAndEnd). Answers false when only the emptying worked, because a page still holds it.
    @discardableResult static func remove(_ id: UUID) async -> Bool {
        let store = open(id), mine = turns[id]; leave(id, true)      // written down first: an app that is closed meanwhile goes on with it the next time
        await empty(store)
        // Opened again meanwhile: it is somebody's now. Letting go of it would end their sign-in, and removing it would take their cookies.
        guard turns[id] == mine else { return false }
        letGo(id); gone.remove(id); gaveUp.remove(id)
        // A page may still be closing. One try can take WebKit twenty seconds, so it is the time that is limited and not the number of tries (2026-12-27:
        // seven minutes on a slow Mac). Nothing of the student's is left in the store by now; the rest goes on behind.
        let end = ContinuousClock.now + patience, work = Task { @MainActor in
            // Quick refusals too: tried for a minute and a half, with longer and longer pauses, and again when the app next starts.
            for n in 0..<20 where held[id] == nil { do { try await erase(id); leave(id, false); gone.insert(id); return } catch { try? await Task.sleep(for: pause * min(n + 1, 30)) } }
            gaveUp.insert(id)
        }
        while ContinuousClock.now < end, !gone.contains(id), !gaveUp.contains(id), !work.isCancelled { try? await Task.sleep(for: .milliseconds(20)); if Task.isCancelled { break } }
        gaveUp.remove(id); return gone.remove(id) != nil
    }
    static var patience: Duration = .seconds(5)
    static var pause: Duration = .milliseconds(450)
    /// Emptied stores WebKit would not take away yet. Only ids that were removed on purpose; one that an account uses again is taken off the list by `finish`.
    static var leftovers: [UUID] { (UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap(UUID.init) }
    private static let key = "stores-to-remove"
    private static func leave(_ id: UUID, _ yes: Bool) { let had = leftovers, now = had.filter { $0 != id } + (yes ? [id] : []); if now != had { UserDefaults.standard.set(now.map(\.uuidString), forKey: key) } }
    /// When the app starts, before any page needs a store. `used`: the sessions accounts have now. Those are never removed, whatever was once begun.
    static func finish(keeping used: Set<UUID>) async {
        for id in leftovers where used.contains(id) { leave(id, false) }
        guard !leftovers.isEmpty else { return }
        // Asked to remove a store before anything else has started WebKit, it ends the app (build 57). Making a store starts it.
        _ = WKWebsiteDataStore.nonPersistent()
        for id in leftovers where held[id] == nil {
            leave(id, false)                                // off the list first: whatever goes wrong here happens once and not at every start
            if (try? await erase(id)) == nil, held[id] == nil { leave(id, true) }
        }
    }
    static var empty: @MainActor (WKWebsiteDataStore) async -> Void = { await $0.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) }
    /// WebKit's own removal; tests put a slow one in its place.
    static var erase: @MainActor (UUID) async throws -> Void = { try await WKWebsiteDataStore.remove(forIdentifier: $0) }
    private static var gone: Set<UUID> = [], gaveUp: Set<UUID> = []
}
