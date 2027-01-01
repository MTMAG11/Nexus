import Foundation

/// The student's devices through their own Google Drive, as the apps use it: signing in, the first device, letting others in, taking them off, and where an exchange goes.
/// One for each group of devices, whichever Schoology accounts it holds. What it has to remember is one text, which the app keeps with its other secrets.
@CoreActor public final class DriveDevices {
    struct Kept: Codable { var login: GoogleLogin, ring: DeviceRing?, joined: [DeviceRing.Peer]? }
    /// What stops an exchange for good, or until the student does something.
    public enum Trouble: LocalizedError, Equatable {
        case signIn, school, emptied, removed, erased, moved, newer
        /// This device does not belong to them any more: the app stops sharing and keeps everything.
        public var isOver: Bool { self == .removed || self == .erased }
        /// Said wherever the student is, because syncing would stop without a word otherwise.
        public var news: String { self == .erased ? "Syncing stopped. It was deleted on another device." : "Syncing stopped. This device was removed on another one." }
        public var errorDescription: String? {
            switch self {
            case .signIn: DriveTrouble.signedOut.message
            case .school: DriveTrouble.school.message
            case .emptied: "Nexus’s folder in your Google Drive is empty. Everything is still on this device."
            case .removed: "This device was removed from your devices on another one. Everything on it stayed."
            case .erased: "Syncing was deleted for all your devices on another one. Everything on this device stayed."
            case .moved: "Your devices sync through another Google account now. Sign in to it here too. Everything is still on this device."
            case .newer: DeviceRing.newerText
            }
        }
    }
    public typealias Pass = @Sendable () async throws -> (pass: String, ends: Date)
    private var kept: Kept?, drive: DriveTransport?, host = RingHost(), guest: RingGuest?, last: Task<Void, Never>?
    private let keep: @CoreActor (String?) throws -> Void, pass: Pass?
    public private(set) var trouble: Trouble?
    /// Where the devices went, when another one moved them to another Google account.
    public private(set) var movedTo: String?
    /// The trouble in words, with that account's name.
    public var words: String? { if trouble == .moved, let movedTo { return "Your devices sync through \(movedTo) now. Sign in to it here too. Everything is still on this device." }; return trouble?.localizedDescription }
    /// Which account Google's page should offer first.
    public var hint: String? { !isIn ? nil : trouble == .moved ? movedTo : email }
    /// Another Google account the student signed in to, which has no devices yet: the question is whether to move there.
    public var canMoveTo: String? { moving?.login.email }
    private var moving: (login: GoogleLogin, place: DriveTransport)?
    public init(_ text: String?, pass: Pass? = nil, keep: @escaping @CoreActor (String?) throws -> Void) { kept = text.flatMap { try? JSONDecoder().decode(Kept.self, from: Data($0.utf8)) }; self.pass = pass; self.keep = keep }

    public var isSignedIn: Bool { kept != nil }
    public var isIn: Bool { kept?.ring != nil }
    public var email: String? { kept?.login.email }
    public var name: String? { kept?.ring?.name }
    /// Devices that came in since the student last looked. One they do not know is a reason to remove it.
    public var joined: [DeviceRing.Peer] { (kept?.joined ?? []).filter { j in others.contains(j.id) && present?.contains(j.id) != false } }
    /// Who was there when the list was last made. A device that left by itself is not there any more.
    private var present: Set<String>?
    /// The other devices this one knows of.
    public var others: Set<String> { Set((kept?.ring?.peers ?? []).map(\.id)) }
    /// Who came in since this was last asked, in words, or nothing. A device that got in with the recovery code is seen nowhere else, so it is said on every screen.
    public func news() -> String? { defer { told = [] }; return ([arrivals()].compactMap { $0 } + told).joined(separator: " ").nonEmpty }
    private var told: [String] = []
    func arrivals() -> String? { defer { fresh = [] }; let names = Set(fresh.filter { others.contains($0.id) }.map(\.name)).sorted(); return names.isEmpty ? nil : "\(names.formatted()) can now sync with your devices." }
    private var fresh: [DeviceRing.Peer] = []
    /// Who asks to be let in. One that was let in, stopped or refused is gone from here at once, not when Google has been told.
    public var callers: [RingHost.Caller] { host.callers.filter { !settled.contains($0.id) } }
    private var settled: Set<String> = [], answered = ""
    /// Whether one of them is being answered right now.
    public var isAnswering: Bool { host.isBusy }
    private func store(_ k: Kept?) throws { try keep(k.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) }); kept = k }
    private func hold(_ r: DeviceRing) throws { guard var k = kept else { throw CancellationError() }; k.ring = r; try store(k) }
    private func folder() throws -> DriveTransport {
        guard let k = kept else { throw StoreError("Sign in to Google first.") }; if let drive { return drive }; let was = k.login.email
        let keeper = GoogleKeeper(k.login, other: pass) { [weak self] l in Task { @CoreActor in guard let self, var k = self.kept, k.login.email == was else { return }; var l = l; l.email = k.login.email; k.login = l; try? self.store(k) } }
        let t = DriveTransport(k.login.app, keeper); drive = t; return t
    }
    private func ring() throws -> DeviceRing { guard let r = kept?.ring else { throw StoreError("This device isn’t syncing through Google Drive yet.") }; return r }
    /// One after the other, exchanges included: each changes what the devices know of one another.
    private func alone<T: Sendable>(_ work: @escaping @CoreActor () async throws -> T) async throws -> T {
        let before = last, t = Task { @CoreActor () async throws -> T in await before?.value; return try await work() }; last = Task { _ = try? await t.value }
        do { return try await t.value } catch { if error as? DriveTrouble == .signedOut { trouble = .signIn } else if error as? DriveTrouble == .school { trouble = .school }; throw error }
    }

    // MARK: Google

    /// The student signed in to Google. True when there are devices of theirs in that Drive already.
    public func signedIn(_ l: GoogleLogin) async throws -> Bool {
        var l = l; let t = DriveTransport(l.app, GoogleKeeper(l)); l.email = await t.email()
        // Another Google account has another folder. Either the other devices are there already, or this one may take them there; nothing changes before the student says so.
        moving = nil
        if isIn, let was = email, let now = l.email, was != now {
            guard let r = kept?.ring else { throw CancellationError() }
            if try await !r.isHere(t) {
                guard try await !DeviceRing.isThere(t) else { throw StoreError("\(now) already has other Nexus devices in it. To join them, stop syncing on this device first and then sign in. Nothing on it gets lost.") }
                moving = (l, t); return false
            }
            if let was = try? folder() { try? await r.left(was, for: now) }        // in case the one that moved was broken off before it could say so
        }
        if l.email == nil { l.email = email }; drive = nil; trouble = nil; try store(Kept(login: l, ring: kept?.ring, joined: kept?.joined)); return try await DeviceRing.isThere(folder())
    }
    /// Takes the devices and everything they keep to the account just signed in to. False when the old one could not be opened any more, so that only what this device has is there until the others follow.
    public func move() async throws -> Bool {
        try await alone {
            guard let (l, new) = self.moving, let to = l.email else { throw StoreError("Sign in to the other Google account first.") }; let r = try self.ring(), old = try self.folder(); var all = true, n: DeviceRing
            do { n = try await r.move(from: old, to: new, called: to) { try self.hold($0) } }
            catch let e as DriveTrouble where e == .signedOut || e == .school { all = false; n = try await self.ring().move(from: nil, to: new, called: to) { try self.hold($0) } }
            catch is DeviceRing.Occupied { throw StoreError("\(to) already has other Nexus devices in it.") }
            try self.store(Kept(login: l, ring: n, joined: self.kept?.joined)); self.drive = nil; self.moving = nil; self.trouble = nil; self.movedTo = nil; return all
        }
    }
    public func stay() { moving = nil }
    /// Not after all. Nothing was begun, so nothing is left.
    public func back() async { await stopJoining(); if !isIn { forget() } }
    private func forget() { drive = nil; present = nil; host = RingHost(); guest = nil; trouble = nil; moving = nil; movedTo = nil; told = []; kept = nil; try? keep(nil) }

    // MARK: Becoming one of them

    /// The first device. The text is the recovery code, to be written down.
    public func make(name: String, kind: String) async throws -> String { try await alone { let m = try await DeviceRing.make(self.folder(), name: name, kind: kind); try self.hold(m.ring); return m.code } }
    public func recover(_ code: String, name: String, kind: String) async throws { try await alone { try self.hold(await DeviceRing.recover(code, self.folder(), name: name, kind: kind)) } }
    /// For a student who has neither another device nor the code: what is there is deleted, and this device begins anew.
    public func startOver(name: String, kind: String) async throws -> String { guard !isIn else { throw StoreError("This device is one of them.") }; try await alone { try await DeviceRing.clear(self.folder()) }; return try await make(name: name, kind: kind) }
    /// Asks to be let in. While a question is open already it goes on with that one, so that leaving the screen and coming back never asks the other devices twice.
    public func join(name: String, kind: String) async throws { if isIn { return }; if guest != nil { _ = try await joining(); if guest != nil || isIn { return } }; guest = RingGuest(name: name, kind: kind); _ = try await joining() }
    /// One look, every second or two while the screen is open. Afterwards `isIn` says whether it went all the way.
    public func joining() async throws -> RingMeeting.Step {
        if let looking { return try await looking.value }; let t = Task { @CoreActor in try await self.lookOnce() }; looking = t; defer { looking = nil }; return try await t.value
    }
    /// The look that is on its way. Whoever wants one meanwhile gets its answer: two at once would undo each other's.
    private var looking: Task<RingMeeting.Step, Error>?
    private func lookOnce() async throws -> RingMeeting.Step {
        guard var g = guest else { return .over }; let t = try folder(), r = try await g.step(t); guard guest?.n == g.n else { await g.stop(t); return .waiting }; guest = g; if guestAgreed { guest?.agree() }
        if let made = r.ring { try hold(made); guest = nil; guestAgreed = false }; if r.step == .refused || r.step == .over { guest = nil; guestAgreed = false }; return r.step
    }
    private var guestAgreed = false, hostAgreed = false
    /// The student compared the digits here. It may be pressed while a look is on its way, so it is noted beside it.
    /// `then` is called once this device is one of them, wherever the student is by then: being let in is not yet sharing.
    public func agreeHere(then: @escaping @CoreActor () async -> Void = {}) { if guest != nil { guestAgreed = true; guest?.agree(); finish(then) } else { hostAgreed = true; host.agree() } }
    /// Goes on after the student said yes, also when they leave the screen before the other device has answered.
    private func finish(_ then: @escaping @CoreActor () async -> Void) { Task { @CoreActor [weak self] in
        while let self, self.guest != nil, self.guestAgreed { _ = try? await self.joining(); try? await Task.sleep(for: .seconds(2 * DriveTransport.second)) }
        if self?.isIn == true { await then() }
    } }
    public func stopJoining() async { guard let g = guest else { return }; guest = nil; guestAgreed = false; if let t = try? folder() { await g.stop(t) } }

    // MARK: Letting one in

    public func lookForCallers() async throws { guard isIn, !host.isBusy else { return }; let t = try folder(), names = try await t.names(); var h = host; await h.look(t, names); if !host.isBusy { host = h } }
    public func answer(_ id: String) async throws { try await alone { let r = try await self.look().ring; var h = self.host; try await h.answer(id, as: r, self.folder()); self.hostAgreed = false; self.host = h; self.answered = id } }
    public func answering() async throws -> RingMeeting.Step { let r = try ring(); var h = host; let s = try await h.step(as: r, folder()); host = h; if hostAgreed { host.agree() }; if !host.isBusy { hostAgreed = false }; return s }
    public func stopAnswering() async { settled.insert(answered); guard let t = try? folder() else { return }; var h = host; await h.stop(t); host = h; hostAgreed = false }
    public func refuse(_ id: String) async { settled.insert(id); guard let t = try? folder() else { return }; var h = host; await h.refuse(id, t); host = h }

    // MARK: Those who are in

    private func look() async throws -> DeviceRing.Look {
        let l = try await ring().look(folder()) { try self.hold($0) }
        switch l.standing { case .fine: break; case .emptied: trouble = .emptied; case .removed: trouble = .removed; case .erased: trouble = .erased; case .moved: trouble = .moved; movedTo = l.to; case .newer: trouble = .newer }
        if let t = trouble, l.standing != .fine { throw t }; trouble = nil
        if !l.gone.isEmpty { told.append("\(l.gone.map(\.name).formatted()) was removed on another device.") }; if l.isRecoded { told.append("Your recovery code was changed on another device. The old one doesn’t work any more.") }
        if var k = kept { k.ring = l.ring; if !l.new.isEmpty { fresh += l.new; k.joined = Array(((k.joined ?? []) + l.new).suffix(10)) }; try store(k) }
        if !host.isBusy { var h = host; try await h.look(folder(), l.names); host = h }; return l
    }
    public func members() async throws -> [DeviceRing.Member] { try await alone { let l = try await self.look().ring.list(self.folder()); self.present = Set(l.map(\.id)); return l } }
    /// The Schoology accounts that are kept there, also of a school the student has left.
    public func schools() async throws -> [DeviceRing.Kept] { try await alone { try await self.look().ring.schools(self.folder()) } }
    public func seen() { if var k = kept { k.joined = nil; try? store(k) } }
    /// Takes a device off. The others go on by themselves.
    public func remove(_ id: String) async throws { try await alone { let r = try await self.look().ring; try self.hold(await r.removing([id], self.folder()) { try self.hold($0) }); if var k = self.kept, k.joined?.contains(where: { $0.id == id }) == true { k.joined?.removeAll { $0.id == id }; try self.store(k) } } }
    public func newCode() async throws -> String { try await alone { let n = try await self.look().ring.newCode(self.folder()) { try self.hold($0) }; try self.hold(n.ring); return n.code } }
    /// A recovery code the student has not seen yet: taking a device off changes it. `codeSeen` once it is on the screen.
    public var unseenCode: String? { kept?.ring?.code }
    public func codeSeen() { if let r = kept?.ring, r.code != nil { try? hold(r.codeSeen()) } }
    public func rename(_ n: String) async throws { try await alone { try self.hold(await self.look().ring.renamed(n, self.folder())) } }
    /// The Drive was emptied, and the student wants it back: from what this device has.
    public func restore() async throws { try await alone { try await self.ring().restore(self.folder()); self.trouble = nil } }
    /// Forgotten here even when Google cannot be reached: the others can remove it then.
    public func leave() async { _ = try? await alone { try await self.ring().leave(self.folder()) }; forget() }
    /// Deletes it for all devices. What each has stays on it.
    public func erase() async throws { try await alone { try await self.ring().erase(self.folder()) }; forget() }
    /// This device was removed, or everything was deleted: nothing of it is kept. What to say stays in `trouble` until the next sign-in.
    public func over() { let t = trouble; forget(); trouble = t }

    // MARK: Exchanges

    /// Before every exchange: takes new keys, sees who is new and who asks, and gives the place and key of this Schoology account.
    public func ready(for a: SyncAccount, name: String) async throws -> (place: SyncTransport, key: PairingKey) {
        try await alone { let r = try await self.look().ring, t = try self.folder(); try await r.adding(a, name: name, t); return r.space(for: a, in: t) }
    }
    /// The same place without asking anybody, for a glance at whether something moved.
    public func place(for a: SyncAccount) -> SyncTransport? { guard let r = kept?.ring, let t = try? folder() else { return nil }; return r.space(for: a, in: t).place }
}
