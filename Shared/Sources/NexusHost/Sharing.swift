import Foundation
import NexusCore

// Sharing with the student's other devices through a folder of sealed files, as on the Mac and the iPhone: `DeviceExchange` does the work, this says when and with whom.
extension Engine {
    private var key: PairingKey? { secret(.pairing).flatMap(PairingKey.init(text:)) }
    private var me: Device { Device(replica: store?.replica ?? "", name: device) }
    private var isJoining: Bool { introductions.request != nil }

    func transport(_ a: HostAccount) throws -> SyncTransport {
        guard let f = a.folder else { throw StoreError("Choose the folder your devices share.") }
        if f == "drive:" { guard let s = a.school ?? data.syncLink?.account, let p = drive?.place(for: s) else { throw StoreError(DriveTrouble.away.message) }; return p }
        if let n = nexusAccount, let s = a.school ?? data.syncLink?.account, let p = try? n.place(for: s), p.server.address == f { return try p.server.transport() }
        if f.hasPrefix("host:") { return HostTransport(host: host, folder: String(f.dropFirst(5))) }
        if f.hasPrefix("https://") || f.hasPrefix("http://") {
            let login = secret(.folder, a.id).map { $0.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init) } ?? []
            return try SyncServer(address: f, user: login.first ?? "", password: login.count > 1 ? login[1] : "").transport()
        }
        return FolderTransport(folder: URL(fileURLWithPath: f, isDirectory: true))
    }
    func sharingView() -> Answer {
        let a = book.current
        return answer(["on": a?.folder != nil, "folder": a?.folderName, "last": a?.last.map { LocalDate($0, zone: zone) == today ? clock($0) : shortDay(LocalDate($0, zone: zone)) }, "problem": sharingProblem, "words": report?.text, "running": exchange.isBusy, "joining": isJoining,
                       "wantsFolder": a?.folder == nil && (isJoining || key != nil), "linked": data.syncLink != nil, "school": data.syncLink?.account.host,
                       "devices": report?.seen.map(\.name) ?? [], "gives": home.map { DeviceExchange.sharesGrades(home: $0) }, "takes": home.map { DeviceExchange.takesGrades(home: $0) }, "partner": partner?.name])
    }
    /// `folder` is a path, `host:` and whatever the program knows it by, or a WebDAV address with `user` and `password`, which are kept with the secrets and nowhere else.
    func beginSharing(_ q: Ask) throws {
        guard let a = book.current, a.kind != .sample else { throw StoreError("The sample student has no other devices.") }
        guard let f = q.text("folder"), !f.isEmpty else { throw StoreError("Choose a folder.") }
        if f.hasPrefix("http") { _ = try SyncServer(address: f, user: q.text("user") ?? "", password: q.text("password") ?? ""); try keep("\(q.text("user") ?? "")\n\(q.text("password") ?? "")", .folder, a.id) }
        // The first device makes the key. One that waits for an answer to a setup code gets it from the device that showed the code, and shares nothing until then.
        if !isJoining, key == nil { try keep(PairingKey().text, .pairing, a.id) }
        try edit(a.id) { $0.folder = f; $0.folderName = q.text("name") ?? URL(fileURLWithPath: f).lastPathComponent }; sharingProblem = nil
    }
    func stopSharing() async throws {
        guard let id = book.currentID else { return }
        introductions.clear(); try edit(id) { $0.folder = nil; $0.folderName = nil; $0.last = nil }; await exchange.stop(); await leaveDrive(id)
        for s in [Secret.pairing, .join, .folder, .account] { try keep(nil, s, id) }; report = nil; sharingProblem = nil; partner = nil
    }
    func shareNow() async throws {
        guard let a = book.current, let store, let home, a.folder != nil else { return }
        guard data.syncLink != nil else { throw StoreError("There is no Schoology account here yet, so there is nothing the other devices would know this by.") }
        guard key != nil || usesDrive else { if isJoining { return }; throw StoreError("This device no longer has the key your devices share. Stop here, then set it up again.") }
        var failure: Error?
        await exchange.run({
            guard let account = self.data.syncLink?.account else { throw CancellationError() }
            if self.usesDrive, let d = self.drive {
                let p = try await d.ready(for: account, name: a.name); guard self.book.currentID == a.id else { throw CancellationError() }; await self.watch.begins(p.place, mine: DeviceExchange.name(store.replica))
                return try await DeviceExchange(account: account, key: p.key, name: self.device).run(store, via: p.place, home: home)
            }
            try await self.tend(account, a.id)
            guard self.book.currentID == a.id, let b = self.book.current, let key = self.key else { throw CancellationError() }
            let t = try self.transport(b); await self.watch.begins(t, mine: DeviceExchange.name(store.replica))
            return try await DeviceExchange(account: account, key: key, name: self.device).run(store, via: t, home: home)          // by the real clock, as the stamps are, also when a test stops the engine's
        }, done: { r in
            guard self.book.currentID == a.id else { return }
            switch r {
            case .success(let r): self.report = r; self.sharingProblem = nil; if self.usesDrive, let n = self.drive?.news() { self.news = n }; let at = self.now; try? self.edit(a.id) { $0.last = at }; if r.changed { self.reload() }
            case .failure(let e):
                failure = e; if let t = e as? DriveDevices.Trouble, t.isOver { self.driveOver(t); return }
                self.sharingProblem = self.usesDrive ? Self.say(e) : (e as? StoreError)?.message ?? "The folder could not be reached. Changes are kept here and sent next time."
            }
        })
        if failure != nil { throw StoreError(sharingProblem ?? "") }
    }
    /// A look at names and times is cheap; an exchange follows only when something is different, or after a minute anyway.
    func lookForNews() async -> Bool {
        guard let a = book.current, a.folder != nil, key != nil || usesDrive, !exchange.isDue, let store, let t = try? transport(a) else { return false }
        return await watch.hasNews(t, mine: DeviceExchange.name(store.replica), anywayAfter: 60, now: now, between: 5)
    }

    // MARK: Adding a device

    /// The code another device shows. On a new device this makes the account that the code names.
    func join(_ q: Ask) async throws {
        let c: SetupCode
        do { c = try SetupCode(text: q.text("code") ?? "", used: Set(book.usedCodes.compactMap(UUID.init(uuidString:))), now: now) } catch let p as SetupCode.Problem { throw StoreError(p.text) }
        if data.syncLink?.account != c.account {
            if let there = book.accounts.first(where: { $0.school == c.account && $0.kind != .sample }) { try await use(there.id) }
            else {
                var a = HostAccount(kind: .shared, name: c.school.isEmpty ? c.account.host : c.school); a.school = c.account; try await add(a)
                try store?.mutate(stamping: false) { $0.syncLink = SyncLink(account: c.account, now: now); $0.preferences.onboardingDone = true }; reload()
            }
        }
        guard let id = book.currentID else { return }
        let r = JoinRequest(c, me: me, now: now); try keep(r.text, .join, id); introductions.ask(r); partner = nil; sharingProblem = nil
        book.usedCodes = Array((book.usedCodes + [c.id.uuidString]).suffix(50)); try saveBook()
        if let p = c.place { try keep("\(p.user)\n\(p.password)", .folder, id); await exchange.stop(); try edit(id) { $0.folder = p.address; $0.folderName = c.folder ?? p.name }; return }
        if let f = c.folder, book.current?.folder == nil { try edit(id) { $0.folderName = f } }        // what the other device calls it, for whoever picks it here
    }
    /// With `address`, `user` and `password` when this computer keeps the folder for the others: then they need nothing but the code.
    func newCode(_ q: Ask) throws -> Answer {
        guard let account = data.syncLink?.account, let a = book.current, a.folder != nil, key != nil else { throw StoreError("Share with a folder first. Then another device can join.") }
        var c = SetupCode(account: account, school: a.name, folder: a.folderName, now: now); if let at = q.text("address") { c.place = try SyncServer(address: at, user: q.text("user") ?? "", password: q.text("password") ?? "") }
        introductions.show(c, now: now); return ["code": c.text, "until": c.until.timeIntervalSince1970]
    }
    /// One look for a device that asks, or for the answer to what was asked here. Called every few seconds while a code is on a screen.
    func joiningRound() async throws -> Answer {
        guard let a = book.current, a.folder != nil, introductions.isExpecting(now) else { return ["waiting": false] }
        let news = try await introductions.round(with: key, as: me, via: transport(a), now: now)
        switch news {
        case .nothing: return ["waiting": true]
        case .gave: try await shareNow(); return answer(["waiting": introductions.isExpecting(now), "gave": introductions.offers.last?.joined?.name])
        case .key(let k, let from): try keep(k.text, .pairing, a.id); try keep(nil, .join, a.id); partner = from; report = nil; try await shareNow(); return ["waiting": false, "joined": from.name]
        case .taken: try leftOut(a.id, Introductions.takenText)
        case .over: try leftOut(a.id, Introductions.overText)
        }
        return ["waiting": false]
    }
    private func leftOut(_ id: UUID, _ why: String) throws { try keep(nil, .join, id); if key == nil { try edit(id) { $0.folder = nil; $0.folderName = nil } }; sharingProblem = why; throw StoreError(why) }
    func shutOut() async throws {
        guard let a = book.current, let store, let home else { return }
        introductions.clear(); await exchange.stop()
        try await DeviceExchange.shutOut(from: store, via: transport(a), home: home); try keep(PairingKey().text, .pairing, a.id); report = nil; reload(); try await shareNow()
    }
}
