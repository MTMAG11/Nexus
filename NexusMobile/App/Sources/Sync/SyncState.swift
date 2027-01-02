import SwiftUI
import NexusArt
import NexusCore

/// Sharing with the student's other devices: which folder, whether it is on, and how the last time went.
struct SyncState {
    var folderName: String?
    var isRunning = false
    var last: Date?
    var report: DeviceExchange.Report?
    var problem: String?
    /// The device this phone was set up from, once it has handed over the key.
    var partner: Device?
    var usesServer = false
    /// The account's keys are being changed: nothing is shared for that moment.
    var isChanging = false
    var isOn: Bool { folderName != nil }
    /// Something it wrote has been read.
    var foundPartner: Bool { partner.map { p in report?.seen.contains { $0.replica == p.replica } == true } ?? false }

    private static func bookmarkKey(_ id: UUID) -> String { "syncFolder-\(id.uuidString)" }
    static func forget(_ id: UUID) { UserDefaults.standard.removeObject(forKey: bookmarkKey(id)); UserDefaults.standard.removeObject(forKey: "syncLast-\(id.uuidString)"); UserDefaults.standard.removeObject(forKey: hintKey(id)); try? Secrets.write(nil, .server, id) }
    /// What the Mac called the folder, for whoever picks it here.
    private static func hintKey(_ id: UUID) -> String { "syncHint-\(id.uuidString)" }
    static func hint(_ id: UUID) -> String? { UserDefaults.standard.string(forKey: hintKey(id)) }
    static func setHint(_ n: String?, _ id: UUID) { UserDefaults.standard.set(n, forKey: hintKey(id)) }
    mutating func load(_ a: PhoneAccount) {
        last = UserDefaults.standard.object(forKey: "syncLast-\(a.id.uuidString)") as? Date
        let own = Self.server(a.id); usesServer = own != nil; folderName = Self.driveID(a.id) != nil ? SyncWay.drive.title : own?.name ?? Self.folder(a.id)?.lastPathComponent
    }
    /// A server of the student's own, in the folder's place.
    static func server(_ id: UUID) -> SyncServer? { Secrets.read(.server, id).flatMap(SyncServer.init(kept:)) }
    /// The optional Nexus account. It stands in the folder's place too: its server and key are kept as if they were the student's own.
    static func account(_ id: UUID) -> NexusAccount? { Secrets.read(.account, id).flatMap(NexusAccount.init(kept:)) }
    /// Which of the student's groups of devices in Google Drive this account shares with.
    static func driveID(_ id: UUID) -> UUID? { Secrets.read(.drive, id).flatMap(UUID.init(uuidString:)) }
    static func hasPlace(_ id: UUID) -> Bool { driveID(id) != nil || server(id) != nil || folder(id) != nil }
    static func folder(_ id: UUID) -> URL? {
        guard let b = UserDefaults.standard.data(forKey: bookmarkKey(id)) else { return nil }
        if let p = Launch.value("folder") { return URL(fileURLWithPath: p, isDirectory: true) }
        var stale = false
        guard let u = try? URL(resolvingBookmarkData: b, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? u.bookmarkData() { UserDefaults.standard.set(fresh, forKey: bookmarkKey(id)) }
        return u
    }
    static func remember(_ u: URL, _ id: UUID) throws { let b = try u.bookmarkData(); try Secrets.write(nil, .server, id); UserDefaults.standard.set(b, forKey: bookmarkKey(id)) }
    static func remember(_ s: SyncServer, _ id: UUID) throws { try Secrets.write(s.kept, .server, id); UserDefaults.standard.removeObject(forKey: bookmarkKey(id)) }
}

extension MobileModel {
    var pairingKey: PairingKey? { book.currentID.flatMap { Secrets.read(.pairing, $0) }.flatMap(PairingKey.init(text:)) }

    /// Changes go out a moment after the last one, not once per tap. One made during an exchange starts another.
    func syncSoon() { guard sync.isOn else { return }; exchange.soon { await self.syncDevices() } }

    var isJoining: Bool { introductions.request != nil }
    private var asDevice: Device { Device(replica: store?.replica ?? "", name: UIDevice.current.name) }

    /// The first device makes the key. A phone that is waiting for an answer to a setup code gets the key from the device that showed it, and shares
    /// nothing until then.
    @discardableResult func startSync(folder: URL) -> Bool { startSync(folder.lastPathComponent) { try SyncState.remember(folder, $0) } }
    /// The same through a server of the student's own. It is asked first, so a wrong password is not kept.
    func startSync(server: SyncServer) async throws { try await server.check(); if !startSync(server.name, { try SyncState.remember(server, $0) }) { throw StoreError(sync.problem ?? "That could not be kept.") } }
    private func startSync(_ name: String, _ remember: (UUID) throws -> Void) -> Bool {
        guard let id = book.currentID else { return false }
        do {
            try remember(id)
            if !isJoining, pairingKey == nil { do { try Secrets.write(PairingKey().text, .pairing, id) } catch { SyncState.forget(id); throw error } }
            sync.folderName = name; sync.usesServer = SyncState.server(id) != nil; sync.problem = nil; watchJoining(); return true
        } catch { sync.problem = "The folder could not be kept. \(error.localizedDescription)"; return false }
    }
    /// What changes the themes and schedules published from here.
    var creator: CreatorKeep { let id = book.currentID; return CreatorKeep { id.flatMap { Secrets.read(.creator, $0) }.flatMap(CreatorPass.init(code:)) } write: { guard let id else { return }; try Secrets.write($0?.code, .creator, id) } }
    var nexusAccount: NexusAccount? { book.currentID.flatMap(SyncState.account) }
    /// Shares through the account from now on. What the devices used before is left; nothing here is lost.
    func enter(_ a: NexusAccount) async throws {
        guard let id = book.currentID, let school = data.syncLink?.account else { throw StoreError("Sign in to Schoology first, so Nexus knows whose work this is.") }
        let place = try a.place(for: school); try await a.schools(adding: school); if sync.isOn { await stopSync() }
        try Secrets.write(a.kept, .account, id); try Secrets.write(place.key.text, .pairing, id)
        do { try await startSync(server: place.server) } catch { try? Secrets.write(nil, .account, id); try? Secrets.write(nil, .pairing, id); throw error }
    }
    /// The account as it is from now on, with everything that follows from its key.
    private func keep(_ a: NexusAccount, _ school: SyncAccount, _ id: UUID) throws { let p = try a.place(for: school); try Secrets.write(a.kept, .account, id); try Secrets.write(p.key.text, .pairing, id); try Secrets.write(p.server.kept, .server, id) }
    /// This device's own key changes once a week, and one that was on its way when something broke off is settled.
    private func tend(_ school: SyncAccount, _ id: UUID) async throws {
        guard let a = SyncState.account(id), a.isDue() else { return }; guard !sync.isChanging else { throw CancellationError() }
        let t = try await a.tended(); guard book.currentID == id, SyncState.account(id) == a, !sync.isChanging else { throw CancellationError() }; try keep(t, school, id)
    }
    func newKeys(_ code: String) async throws {
        guard let id = book.currentID, let a = SyncState.account(id), let school = data.syncLink?.account else { return }; sync.isChanging = true; defer { sync.isChanging = false }; await exchange.stop()
        let t = try await a.newKeys(code) { try keep($0, school, id) }; try keep(t, school, id); try await t.schools(adding: school); sync.isChanging = false; await syncDevices()
    }
    // MARK: Google Drive

    /// The one this account shares with, or else the one a sign-in that was begun here would become.
    var drive: DriveDevices? { book.currentID.map { driveDevices(SyncState.driveID($0) ?? $0) } }
    var usesDrive: Bool { book.currentID.map { SyncState.driveID($0) != nil } ?? false }
    private func driveDevices(_ ref: UUID) -> DriveDevices { if let d = drives[ref] { return d }; let d = DriveDevices(Secrets.read(.ring, ref)) { try Secrets.write($0, .ring, ref) }; drives[ref] = d; return d }
    /// Shares through the student's Google Drive from now on. What was used before is left; nothing here is lost.
    func enterDrive() async throws {
        guard let id = book.currentID, let drive, drive.isIn else { return }; guard data.syncLink != nil else { throw StoreError("Open one of your Schoology accounts first.") }
        if sync.isOn, !usesDrive { await stopSync() }; try Secrets.write((SyncState.driveID(id) ?? id).uuidString, .drive, id); sync.folderName = SyncWay.drive.title; sync.usesServer = false; sync.problem = nil; await syncDevices()
    }
    /// The work of a Schoology account that is kept with the student's devices, also of a school they have left. No sign-in is needed to open it.
    func openKept(_ k: DeviceRing.Kept) async throws {
        guard let from = book.currentID else { return }; let ref = SyncState.driveID(from) ?? from; await exchange.stop()
        if data.syncLink == nil, let store { try store.mutate { try SharedSync.adopt(k.account, in: &$0, replica: store.replica, now: now) }; reload(); update { $0.school = k.account; if !k.name.isEmpty { $0.name = k.name } } }
        else if let known = book.accounts.first(where: { $0.school == k.account && $0.kind != .sample }) { use(known.id) }
        else {
            guard add(PhoneAccount(kind: .local, name: k.name.isEmpty ? k.account.host.replacingOccurrences(of: ".schoology.com", with: "") : k.name, school: k.account)) else { throw StoreError("It could not be opened.") }
            change { d in SharedSync.link(k.account, in: &d, replica: self.store!.replica, now: self.now); SchoolTime.guess(TimeZone.current.identifier, in: &d) }
        }
        guard let id = book.currentID, data.syncLink?.account == k.account else { throw StoreError("It could not be opened.") }
        try Secrets.write(ref.uuidString, .drive, id); sync.folderName = SyncWay.drive.title; sync.problem = nil; await syncDevices()
    }
    /// This account shares with them no longer. The phone stays one of them while another account here still does.
    func leaveDrive(_ id: UUID) async {
        guard let ref = SyncState.driveID(id) else { return }; try? Secrets.write(nil, .drive, id)
        guard !book.accounts.contains(where: { $0.id != id && SyncState.driveID($0.id) == ref }) else { return }; let d = driveDevices(ref); if d.trouble?.isOver == true { d.over() } else if d.isIn { await d.leave() }
    }
    /// Removed on another device, or all of it was deleted there: every account here that shared with them stops, and keeps what it has.
    private func driveOver(_ why: DriveDevices.Trouble) async {
        guard let id = book.currentID, let ref = SyncState.driveID(id) else { return }; for a in book.accounts where SyncState.driveID(a.id) == ref { try? Secrets.write(nil, .drive, a.id) }; driveDevices(ref).over(); sync = SyncState(); sync.problem = why.localizedDescription
        notice = Notice(text: why.news)
    }
    func eraseDrive() async throws { guard let id = book.currentID, let drive, let ref = SyncState.driveID(id) else { return }; await exchange.stop(); try await drive.erase(); for a in book.accounts where SyncState.driveID(a.id) == ref { try? Secrets.write(nil, .drive, a.id) }; sync = SyncState() }

    /// Stops here only, at once, and returns when an exchange that was running has really ended. What this phone put in the folder stays sealed
    /// there, for the student to delete.
    func stopSync() async {
        guard let id = book.currentID else { return }
        SyncState.forget(id); sync.folderName = nil; introductions.clear(); watchFolder(nil)
        await exchange.stop(); await leaveDrive(id)
        do { try Secrets.write(nil, .pairing, id); try Secrets.write(nil, .join, id); try Secrets.write(nil, .account, id) } catch { notice = Notice(text: "The pairing code could not be removed. \(error.localizedDescription)") }
        if book.currentID == id, !sync.isOn { sync = SyncState() }
    }

    // MARK: Set up from the Mac

    /// Reads what the Mac shows. Codes this phone has taken before are refused.
    func readSetup(_ text: String) throws -> SetupCode { try SetupCode(text: text, used: Set((UserDefaults.standard.stringArray(forKey: "setupsUsed") ?? []).compactMap(UUID.init(uuidString:)))) }
    /// The student is signed in here as the account the Mac named, and only now does the code count: it is used up, and the Mac is asked for the key.
    /// What this phone shared with before goes on until the answer is there. Answers false when this is not that account.
    func takeSetup(_ c: SetupCode) -> Bool {
        guard let id = book.currentID, let store, data.syncLink?.account == c.account else { return false }
        let ask = JoinRequest(c, me: asDevice); guard !ask.isOver(), store.replica != "" else { return false }       // signing in may have taken a while
        do { try Secrets.write(ask.text, .join, id) } catch { notice = Notice(text: "The code could not be kept. \(error.localizedDescription)"); return false }
        SyncState.setHint(c.folder, id); sync.partner = nil; sync.problem = nil; introductions.ask(ask)
        UserDefaults.standard.set(Array(((UserDefaults.standard.stringArray(forKey: "setupsUsed") ?? []) + [c.id.uuidString]).suffix(50)), forKey: "setupsUsed")
        if let p = c.place { _ = startSync(c.folder ?? p.name) { try SyncState.remember(p, $0) } }          // a computer at home that keeps the folder itself
        watchJoining(); return true
    }
    /// The folder this phone uses is the one the code names, so there is nothing to choose.
    func hasFolder(for c: SetupCode) -> Bool { sync.isOn && (c.folder == nil || c.folder == sync.folderName) }
    /// Only the folder is missing.
    var folderToChoose: String? { guard !sync.isOn, pairingKey != nil || isJoining, let id = book.currentID else { return nil }; return SyncState.hint(id) ?? "" }

    // MARK: Adding and removing devices

    func newCode() throws -> SetupCode {
        guard let a = data.syncLink?.account, pairingKey != nil else { throw StoreError("This phone no longer has the key your devices share. Stop here, then set it up again.") }
        let c = SetupCode(account: a, school: a.host.replacingOccurrences(of: ".schoology.com", with: ""), folder: sync.folderName)
        introductions.show(c); watchJoining(); return c
    }
    func arrived(_ c: SetupCode) -> Device? { introductions.joined(c).flatMap { d in sync.report?.seen.first { $0.replica == d.replica } } }
    func removeOtherDevices() async {
        guard let id = book.currentID, let store, let home else { return }
        introductions.clear(); await exchange.stop()
        do {
            try await inFolder(id) { try await DeviceExchange.shutOut(from: store, via: $0, home: home) }
            try Secrets.write(PairingKey().text, .pairing, id); sync.report = nil; sync.problem = nil; reload()
        } catch { sync.problem = "The folder could not be cleared, so the other devices still share. Try again."; return }
        await syncDevices()
    }
    /// The folder outside this app, open for as long as `work` takes.
    private func inFolder<T>(_ id: UUID, _ work: @MainActor (SyncTransport) async throws -> T) async throws -> T {
        if transport == nil, SyncState.driveID(id) != nil { guard let a = data.syncLink?.account, let p = drive?.place(for: a) else { throw StoreError("Google Drive couldn’t be reached.") }; return try await work(p) }
        if transport == nil, let s = SyncState.server(id) { return try await work(s.transport()) }
        guard let folder = SyncState.folder(id) else { throw StoreError("The folder was not found. Choose it again.") }
        let open = folder.startAccessingSecurityScopedResource(); defer { if open { folder.stopAccessingSecurityScopedResource() } }
        return try await work(transport ?? FolderTransport(folder: folder))
    }
    /// Takes up a question that was still open when the app was closed.
    func resumeJoining(_ id: UUID) { introductions.clear(); introductions.ask(Secrets.read(.join, id).flatMap(JoinRequest.init(text:))); watchJoining() }
    func watchJoining() { if sync.isOn, introductions.isExpecting() { introductions.watch { [weak self] in await self?.lookForDevices() ?? false } } }
    private func lookForDevices() async -> Bool {
        guard let id = book.currentID, sync.isOn, data.syncLink != nil else { return false }
        if introductions.isExpecting() {
            do {
                let news = try await inFolder(id) { try await introductions.round(with: pairingKey, as: asDevice, via: $0) }
                // The key belongs to the account that asked, whichever is open by now.
                if case .key(let k, _) = news { try Secrets.write(k.text, .pairing, id); try Secrets.write(nil, .join, id) }
                guard book.currentID == id else { return false }
                switch news {
                case .nothing: sync.problem = nil
                case .gave: await syncDevices()
                case .key(_, let from): sync.partner = from; sync.report = nil; sync.problem = nil; await syncDevices()
                case .taken: leftOut(id, Introductions.takenText)
                case .over: leftOut(id, Introductions.overText)
                }
            } catch { if book.currentID == id { sync.problem = (error as? StoreError)?.localizedDescription ?? "The folder could not be reached. It is tried again." } }
        } else { await syncDevices() }
        return sync.isOn && (introductions.isExpecting() || introductions.unseen(sync.report?.seen ?? []) || sync.partner != nil && !sync.foundPartner && sync.problem == nil)
    }
    /// The code led nowhere. A phone that shared before goes on as it was; a new one is back at the start.
    private func leftOut(_ id: UUID, _ why: String) {
        try? Secrets.write(nil, .join, id)
        if pairingKey == nil { SyncState.forget(id); sync.folderName = nil }
        sync.problem = why
    }

    /// While the app is open: something the Mac wrote appears by itself, without closing and opening the app.
    func lookForNews() {
        guard let id = book.currentID, let store, sync.isOn, !exchange.isDue, pairingKey != nil || usesDrive, UIApplication.shared.applicationState == .active else { return }
        watchFolder(SyncState.server(id) == nil && !usesDrive ? SyncState.folder(id) : nil)
        Task { if (try? await inFolder(id) { await self.watch.hasNews($0, mine: DeviceExchange.name(store.replica), anywayAfter: 60) }) == true, book.currentID == id, !exchange.isDue { await syncDevices() } }
    }
    /// Watched only while the app is open; nil ends it.
    func watchFolder(_ folder: URL?) {
        guard transport == nil, folderWatch?.folder != folder else { return }
        folderWatch?.end(); let news = watch; folderWatch = folder.map { FolderWatch($0) { Task { @MainActor in news.stirred() } } }
    }
    /// A change made just before leaving the app is sent before iOS puts it to sleep.
    func finishSharing() {
        guard sync.isOn, exchange.isDue else { return }
        var pass = UIBackgroundTaskIdentifier.invalid
        func over() { guard pass != .invalid else { return }; UIApplication.shared.endBackgroundTask(pass); pass = .invalid }
        pass = UIApplication.shared.beginBackgroundTask { Task { @MainActor in await self.exchange.stop(); over() } }
        Task { await syncDevices(); over() }
    }
    func syncDevices() async {
        guard let id = book.currentID, let store, let home, SyncState.hasPlace(id), data.syncLink != nil else { return }
        guard pairingKey != nil || usesDrive else { if !isJoining { sync.problem = "This phone no longer has the key your devices share. Stop here, then set it up again." }; return }
        sync.isRunning = true
        let kinds = await reminders.kinds; if book.currentID == id { try? store.mutate(stamping: false) { DeviceSync.announce(kinds, in: &$0, replica: store.replica, now: Date()) } }
        await exchange.run({
            guard let account = self.data.syncLink?.account else { throw CancellationError() }; try await self.tend(account, id)
            if let d = self.drive, self.usesDrive {
                let p = try await d.ready(for: account, name: self.book.current?.name ?? account.host); guard self.book.currentID == id else { throw CancellationError() }; await self.watch.begins(p.place, mine: DeviceExchange.name(store.replica))
                return try await DeviceExchange(account: account, key: p.key, name: self.asDevice.name).run(store, via: p.place, home: home)
            }
            guard let key = self.pairingKey, SyncState.hasPlace(id), self.book.currentID == id else { throw CancellationError() }
            return try await self.inFolder(id) { await self.watch.begins($0, mine: DeviceExchange.name(store.replica)); return try await DeviceExchange(account: account, key: key, name: self.asDevice.name).run(store, via: $0, home: home) }
        }, done: { result in
            guard self.book.currentID == id else { return }
            switch result {
            case .success(let r):
                self.sync.report = r; let at = Launch.now ?? Date(); self.sync.last = at; self.sync.problem = nil; UserDefaults.standard.set(at, forKey: "syncLast-\(id.uuidString)")
                if r.changed { withAnimation { self.reload() } }
                if self.usesDrive, let news = self.drive?.news() { self.notice = Notice(text: news) }
            case .failure(let e):
                if let t = e as? DriveDevices.Trouble, t.isOver { Task { await self.driveOver(t) }; return }
                self.sync.problem = (e as? StoreError)?.localizedDescription ?? (e as? DriveDevices.Trouble)?.localizedDescription ?? (e as? DriveTrouble)?.message ?? "The folder could not be reached. Changes are kept here and sent next time."
            }
        })
        if !exchange.isBusy { sync.isRunning = false }
    }
    func shareGrades(_ on: Bool) {
        guard let home else { return }
        do { try DeviceExchange.shareGrades(on, home: home) } catch { notice = Notice(text: "Your answer about grades could not be saved. \(error.localizedDescription)"); return }
        Task { await syncDevices() }
    }
    func acceptGrades(_ on: Bool) {
        guard let home else { return }
        do { try DeviceExchange.acceptGrades(on, home: home) } catch { notice = Notice(text: "\(error.localizedDescription)") }
        reload(); Task { await syncDevices() }
    }
}
