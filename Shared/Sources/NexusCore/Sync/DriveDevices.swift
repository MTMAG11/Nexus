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
    private var kept: Kept?, drive: DriveTransport?, host = RingHost(), guests: [RingGuest] = [], last: Task<Void, Never>?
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
    private func forget() { drive = nil; present = nil; host = RingHost(); guests = []; numbers = []; prompt = nil; trouble = nil; moving = nil; movedTo = nil; told = []; kept = nil; try? keep(nil) }

    // MARK: Becoming one of them

    /// The first device. The text is the recovery code, to be written down.
    public func make(name: String, kind: String) async throws -> String { try await alone { let m = try await DeviceRing.make(self.folder(), name: name, kind: kind); try self.hold(m.ring); return m.code } }
    public func recover(_ code: String, name: String, kind: String) async throws { try await alone { try self.hold(await DeviceRing.recover(code, self.folder(), name: name, kind: kind)) } }
    /// For a student who has neither another device nor the code: what is there is deleted, and this device begins anew.
    public func startOver(name: String, kind: String) async throws -> String { guard !isIn else { throw StoreError("This device is one of them.") }; try await alone { try await DeviceRing.clear(self.folder()) }; return try await make(name: name, kind: kind) }
    /// The digits one of the student's devices should show too.
    public struct Number: Equatable, Identifiable, Sendable { public var digits: String, with: String; public var id: String { digits + with } }
    /// One for each device that is answering this one. Usually that is one.
    public private(set) var numbers: [Number] = []
    /// As many of the student's devices can answer at once, so the question is on whichever one they have in their hand.
    static let doors = 3
    /// Asks to be let in. While a question is open already it goes on with that one, so that leaving the screen and coming back never asks the other devices twice.
    ///
    /// `isEmpty`: nothing of the student's is on this device yet. Then the yes on the other device is enough. Otherwise this one is asked too, because somebody who got into the
    /// Google account could answer in the other device's place, and would be given the work that is here. What is on the other devices is safe either way: each gives its keys only after its own yes.
    /// `then` is called once this device is one of them, wherever the student is by then: being let in is not yet sharing.
    public func join(name: String, kind: String, isEmpty: Bool = false, then: @escaping @CoreActor () async -> Void = {}) async throws {
        if isIn { return }; if !guests.isEmpty { _ = try await joining(); if !guests.isEmpty || isIn { return } }
        let group = RingBox.random(16); guests = (0..<Self.doors).map { _ in RingGuest(name: name, kind: kind, group: group) }; agreedTo = []; trusts = isEmpty; numbers = []; _ = try await joining(); if isEmpty { finish(then) }
    }
    /// One look, every second or two while the screen is open. Afterwards `isIn` says whether it went all the way.
    public func joining() async throws -> RingMeeting.Step {
        if let looking { return try await looking.value }; let t = Task { @CoreActor in try await self.lookOnce() }; looking = t; defer { looking = nil }; return try await t.value
    }
    /// The look that is on its way. Whoever wants one meanwhile gets its answer: two at once would undo each other's.
    private var looking: Task<RingMeeting.Step, Error>?
    private var agreedTo: Set<String> = [], trusts = false
    private func lookOnce() async throws -> RingMeeting.Step {
        guard let first = guests.first?.n else { return .over }; let t = try folder(); var end = RingMeeting.Step.over, left: [RingGuest] = [], shown: [Number] = [], yes: Number?
        let seen = try await t.names(); for var g in guests {
            var r = try await g.step(t, seen: seen); if case .compare(let d, _) = r.step, trusts || agreedTo.contains(d) { g.agree(); r = try await g.step(t, seen: seen) }
            guard guests.first?.n == first else { await g.stop(t); continue }
            if let made = r.ring { try hold(made); for o in guests where o.n != g.n { await o.stop(t) }; guests = []; numbers = []; agreedTo = []; return r.step }
            switch r.step { case .refused, .over, .elsewhere: end = r.step; continue; case .compare(let d, let w): shown.append(Number(digits: d, with: w)); case .agreed(let d, let w): shown.append(Number(digits: d, with: w)); yes = Number(digits: d, with: w); case .waiting: break }; left.append(g)
        }
        guard guests.first?.n == first else { return .waiting }; guests = left; numbers = shown; if left.isEmpty { return end }
        if let yes { return .agreed(yes.digits, with: yes.with) }; return shown.first.map { .compare($0.digits, with: $0.with) } ?? .waiting
    }
    /// The student compared the digits here. It may be pressed while a look is on its way, so it is noted beside it. Nil: the only ones there are.
    public func agreeHere(_ digits: String? = nil, then: @escaping @CoreActor () async -> Void = {}) { guard let d = digits ?? (numbers.count == 1 ? numbers[0].digits : nil), numbers.contains(where: { $0.digits == d }) else { return }; agreedTo.insert(d); finish(then) }
    /// Goes on after the student said yes, also when they leave the screen before the other device has answered.
    private func finish(_ then: @escaping @CoreActor () async -> Void) { let mine = guests.first?.n; Task { @CoreActor [weak self] in
        while let self, !self.guests.isEmpty { _ = try? await self.joining(); try? await Task.sleep(for: .seconds(2 * DriveTransport.second)) }
        if mine != nil, self?.isIn == true { await then() }
    } }
    public func stopJoining() async { let all = guests; guests = []; numbers = []; agreedTo = []; if let t = try? folder() { for g in all { await g.stop(t) } } }

    // MARK: Letting one in

    /// A new device wants in: its name, and the digits it shows too. There is one question at a time.
    public struct Prompt: Equatable, Identifiable, Sendable { public var id: String, name: String, digits: String; public var saidYes = false }
    public private(set) var prompt: Prompt?
    private var settled: Set<String> = [], tending = false, refusals = 0, looked = Date.distantPast, woke = Date.distantPast
    /// How long to wait before the next `tend`.
    /// Often while somebody stands at the door, and in the first minutes after the app was opened, which is what a new device asks for. An app that is merely left open
    /// asks Google less: every question wakes a phone's radio.
    public var wait: Double { Self.pause(busy: host.isBusy, awake: Date().timeIntervalSince(woke)) }
    public nonisolated static func pause(busy: Bool, awake: TimeInterval) -> Double { busy ? 2 : awake < 180 ? 8 : 24 }
    /// How long without a look means that the app was away.
    static let away = 45.0
    /// Called again and again while the app is in front of the student: sees who asks, and has the digits ready, so that one press is all it takes. Nothing but a one-time key is given before
    /// that press. True when a device has just been let in, which is the time for an exchange.
    public func tend() async -> Bool {
        let now = Date(); if now.timeIntervalSince(looked) > Self.away { woke = now }; looked = now
        guard isIn, trouble == nil, !tending, let t = try? folder() else { return false }; tending = true; defer { tending = false }; let was = refusals
        guard let names = try? await t.names() else { return false }; var h = host; await h.look(t, names); if h.isBusy, h.isOutdated { await h.stop(t); prompt = nil }; guard was == refusals else { return false }; host = h
        if !host.isBusy {
            guard let c = host.callers.first(where: { !settled.contains($0.group) }) else { prompt = nil; return false }
            do { try await alone { let r = try await self.look().ring; guard was == self.refusals else { return }; var h = self.host; try await h.answer(c.id, as: r, self.folder()); self.host = h } } catch { return false }; group = c.group; begun = Date(); return false
        }
        if prompt?.saidYes == true { h.agree() }; guard let r = try? ring(), let s = try? await h.step(as: r, t, seen: names), was == refusals else { return false }; host = h
        switch s {
        case .compare(let d, let w): if prompt?.digits != d { prompt = Prompt(id: group, name: w, digits: d) }; return false
        case .agreed: settled.insert(group); admitted = group; prompt = nil; seen(); return true
        case .refused, .over, .elsewhere: prompt = nil; return false
        case .waiting:
            // Nobody is there any more, and another device asks: that one is next.
            if Date().timeIntervalSince(begun) > 20, host.callers.contains(where: { $0.group != group && !settled.contains($0.group) }) { await h.stop(t); if was == refusals { host = h } }; return false
        }
    }
    private var group = "", admitted = "", begun = Date()
    /// The student pressed yes: the same digits are on the new device. True when it is in.
    public func letIn() async -> Bool { guard let id = prompt?.id else { return false }; prompt?.saidYes = true; for _ in 0..<20 { _ = await tend(); if prompt == nil { return admitted == id }; try? await Task.sleep(for: .seconds(0.5 * DriveTransport.second)) }; prompt?.saidYes = false; return false }
    /// Not the student's, or other digits. All of its questions are answered with no, so that it asks on no other device either.
    public func keepOut() async {
        guard let p = prompt else { return }; settled.insert(p.id); prompt = nil; refusals += 1; guard let t = try? folder() else { host = RingHost(); return }
        var h = host; let more = h.callers.filter { $0.group == p.id }; host = RingHost(); await h.stop(t); for c in more { await h.refuse(c.id, t) }; host = h
    }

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
