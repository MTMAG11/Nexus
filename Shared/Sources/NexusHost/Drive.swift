import Foundation
import NexusCore

// Syncing through the student's own Google Drive on Windows and Android, and what was deleted lately. NexusCore's `DriveDevices` does the work; this says it in JSON.
// Windows: `drive.begin` gives the page, the program opens it in the browser and waits on 127.0.0.1, `drive.finish` takes the address that came back.
// Android: the system itself asks the student and hands out passes: `drive.google` takes the first, and the host call `google.pass` gets each one after it.
extension Engine {
    private var ref: UUID? { book.currentID.map { secret(.drive).flatMap(UUID.init(uuidString:)) ?? $0 } }
    var usesDrive: Bool { secret(.drive) != nil }
    var drive: DriveDevices? { ref.map(drives(_:)) }
    private func drives(_ r: UUID) -> DriveDevices {
        if let d = driveBook[r] { return d }; let host = self.host; var pass: DriveDevices.Pass?
        if googleBySystem { pass = { [weak self] () async throws -> (pass: String, ends: Date) in try await Engine.pass(host, "google.pass", await self?.emailOf(r) ?? "") } }
        let keeping: @CoreActor (String?) throws -> Void = { [weak self] (v: String?) in guard let self else { return }; try self.keep(v, .ring, r) }
        let d = DriveDevices(secret(.ring, r), pass: pass, keep: keeping); driveBook[r] = d; return d
    }
    private func emailOf(_ r: UUID) -> String { driveBook[r]?.email ?? "" }
    nonisolated static func pass(_ host: HostCalls, _ call: String, _ email: String) async throws -> (pass: String, ends: Date) {
        struct P: Decodable { var pass: String, ends: Double }
        return try await withCheckedThrowingContinuation { done in DispatchQueue.global(qos: .utility).async { do { let p = try JSONDecoder().decode(P.self, from: host.call(call, email, Data())); done.resume(returning: (p.pass, Date(timeIntervalSince1970: p.ends))) } catch HostCalls.Failure.failed { done.resume(throwing: DriveTrouble.away) } catch { done.resume(throwing: DriveTrouble.signedOut) } } }
    }
    private var offered: GoogleApp? { GoogleApp.here ?? googleApp }
    private var kindHere: String { AppPaths.replicaPrefix == "win" ? "windows" : "android" }
    private func need() throws -> DriveDevices { guard book.current?.kind != .sample, let d = drive else { throw StoreError("The sample student has no other devices.") }; return d }

    private func view(_ full: Bool) async throws -> Answer {
        if full { try? await openOnly() }
        guard offered != nil, book.current != nil, let d = drive else { return ["offered": false, "could": offered != nil] }      // could: the first screen, where there is no account yet
        var members: [DeviceRing.Member] = [], schools: [DeviceRing.Kept] = [], why: String?
        if full, d.isIn { do { members = try await d.members(); schools = try await d.schools() } catch { why = Self.say(error) } }
        return answer(["offered": true, "signed": d.isSignedIn, "in": d.isIn, "on": usesDrive, "email": d.email, "trouble": d.trouble.map { "\($0)" }, "words": d.words ?? why, "code": full ? d.unseenCode : nil, "moveTo": d.canMoveTo, "calendar": googleDays?.email, "school": data.syncLink.map { $0.account.host.replacingOccurrences(of: ".schoology.com", with: "") }, "joined": d.joined.map(\.name),
                       "members": members.map { ["id": $0.id, "name": $0.name, "kind": $0.kind, "me": $0.isMe, "seen": $0.seen] }, "schools": schools.filter { $0.account != data.syncLink?.account }.map { ["id": $0.account.scope, "name": $0.name.isEmpty ? $0.account.host : $0.name] }])
    }
    static func say(_ e: Error) -> String { (e as? StoreError)?.message ?? (e as? DriveTrouble)?.message ?? (e as? DriveDevices.Trouble)?.localizedDescription ?? "Google Drive couldn’t be reached. Your changes are safe here and it’ll try again." }
    private func said(_ s: RingMeeting.Step) -> Answer {
        switch s { case .waiting: ["step": "waiting"]; case .compare(let d, let w): ["step": "compare", "digits": d, "with": w]; case .agreed(let d, let w): ["step": "agreed", "digits": d, "with": w]; case .refused: ["step": "refused"]; case .elsewhere: ["step": "elsewhere"]; case .over: ["step": "over"] }
    }
    /// Shares through the Drive from now on. What was used before is left; nothing here is lost.
    private func enterDrive() async throws {
        guard let id = book.currentID, let r = ref, data.syncLink != nil else { return }; if !usesDrive, book.current?.folder != nil { try await stopSharing() }
        try keep(r.uuidString, .drive, id); try edit(id) { $0.folder = "drive:"; $0.folderName = "Google Drive" }; sharingProblem = nil; try? await shareNow()
    }
    private func join(_ d: DriveDevices) async throws { try await d.join(name: device, kind: kindHere, isEmpty: isEmpty) { [weak self] in if let self, !self.usesDrive, self.drive?.isIn == true { try? await self.arrived() } } }
    private func signed(_ l: GoogleLogin) async throws -> Answer {
        let d = try need(), there = try await d.signedIn(l); if let to = d.canMoveTo { return ["there": false, "in": true, "moveTo": to] }; if d.isIn { try? await shareNow(); return ["there": true, "in": true] }
        if there { try await join(d); return ["there": true, "in": false] }
        let code = try await d.make(name: device, kind: kindHere); try await enterDrive(); return ["there": false, "in": true, "code": code]
    }
    /// This account shares with them no longer. The device stays one of them while another account here still does.
    func leaveDrive(_ id: UUID) async {
        guard let r = secret(.drive, id).flatMap(UUID.init(uuidString:)) else { return }; try? keep(nil, .drive, id)
        guard !book.accounts.contains(where: { $0.id != id && secret(.drive, $0.id) == r.uuidString }) else { return }; let d = drives(r); if d.trouble?.isOver == true { d.over() } else if d.isIn { await d.leave() }
    }
    /// Removed on another device, or deleted for all: every account here that shared with them stops, and keeps what it has.
    func driveOver(_ why: DriveDevices.Trouble) {
        guard let r = ref else { return }; for a in book.accounts where secret(.drive, a.id) == r.uuidString { try? keep(nil, .drive, a.id); try? edit(a.id) { $0.folder = nil; $0.folderName = nil; $0.last = nil } }
        drives(r).over(); report = nil; sharingProblem = why.localizedDescription
    }
    /// On a device that has nothing yet there is only one thing to do with the one Schoology account that is kept: open it. Signing in to Google would seem to have done nothing otherwise.
    private func openOnly() async throws {
        guard book.current?.kind != .sample, let d = drive, d.isIn, isEmpty else { return }; let all = try await d.schools(); guard all.count == 1, isEmpty else { return }; try await openKept(all[0].account.scope)
    }
    private var isEmpty: Bool { book.current != nil && data.syncLink == nil && data.tasks.isEmpty && data.courses.isEmpty }
    /// Where a device goes on once it is one of them.
    private func arrived() async throws { if isEmpty { try? await openOnly() } else { try await enterDrive() } }
    private func openKept(_ scope: String) async throws {
        let d = try need(); guard let r = ref, let k = try await d.schools().first(where: { $0.account.scope == scope }) else { throw StoreError("That account is not there any more.") }
        if data.syncLink == nil, let store { await exchange.stop(); try store.mutate { try SharedSync.adopt(k.account, in: &$0, replica: store.replica, now: now) }; if let id = book.currentID { try edit(id) { $0.school = k.account } }; reload() }
        else if let there = book.accounts.first(where: { $0.school == k.account && $0.kind != .sample }) { try await use(there.id) }
        else {
            var a = HostAccount(kind: .shared, name: k.name.isEmpty ? k.account.host.replacingOccurrences(of: ".schoology.com", with: "") : k.name); a.school = k.account; try await add(a)
            try store?.mutate(stamping: false) { $0.syncLink = SyncLink(account: k.account, now: now); $0.preferences.onboardingDone = true }; reload()
        }
        guard let id = book.currentID else { return }; try keep(r.uuidString, .drive, id); try await enterDrive()
    }

    /// Nil: not one of these.
    func driveAnswer(_ what: String, _ q: Ask) async throws -> Answer? {
        switch what {
        // What was deleted lately, here or on another device.
        case "deleted": return ["items": Deleted.list(data).map { ["id": $0.id, "kind": $0.kind.rawValue, "title": $0.title, "when": shortDay(LocalDate($0.at, zone: zone))] }]
        case "deleted.restore": if let id = q.text("id") { try change("Restored") { Deleted.restore(id, in: &$0) } }; return [:]
        default: guard what == "drive" || what.hasPrefix("drive.") else { return nil } }
        do {
            switch what {
            case "drive": return try await view(q.flag("full") ?? false)
            /// The program's own numbers at Google, from its build. Without them nothing of this is shown.
            case "drive.offer": googleApp = q.text("client").flatMap { $0.isEmpty ? nil : GoogleApp(client: $0, secret: q.text("secret")) }; googleApp?.calendars = q.flag("calendars"); googleBySystem = q.flag("system") ?? false
            case "drive.begin":
                guard let a = offered else { throw StoreError("Google Drive isn’t offered yet.") }; guard let back = q.text("redirect"), let u = URL(string: back), u.host == "127.0.0.1", u.scheme == "http" else { throw StoreError("The sign-in could not be started.") }
                let s = GoogleSignIn(a, redirect: back, hint: q.flag("other") == true ? nil : try need().hint); signingIn = s; return ["page": s.page.absoluteString]
            case "drive.finish": guard let s = signingIn, let u = q.text("back").flatMap(URL.init(string:)) else { throw StoreError(GoogleSignIn.closedText) }; signingIn = nil; return try await signed(s.finish(u))
            case "drive.google": guard let a = offered, let p = q.text("pass"), !p.isEmpty else { throw StoreError(GoogleSignIn.closedText) }; return try await signed(GoogleLogin(app: a, pass: p, ends: Date(timeIntervalSince1970: q.number("ends") ?? 0)))
            case "drive.enter": if try need().isIn { guard data.syncLink != nil else { throw StoreError("Open one of your Schoology accounts first.") }; try await enterDrive() }
            case "drive.back": await drive?.back()
            case "drive.join": try await join(need())
            case "drive.step": let d = try need(); var o = said(try await d.joining()); o["numbers"] = d.numbers.map { ["digits": $0.digits, "with": $0.with] }; if d.isIn { o["in"] = true; if !usesDrive { try await arrived() } }; return o
            case "drive.agree": drive?.agreeHere(q.text("digits")) { [weak self] in if let self, !self.usesDrive, self.drive?.isIn == true { try? await self.arrived() } }
            case "drive.stop": await drive?.stopJoining()
            case "drive.recover": try await need().recover(q.text("code") ?? "", name: device, kind: kindHere); try await arrived()
            case "drive.over": let c = try await need().startOver(name: device, kind: kindHere); try await enterDrive(); return ["code": c]
            /// Asked again and again while the program is in front of the student, on every screen: whether a new device wants in, and the digits it shows too.
            case "drive.tend":
                guard book.current != nil, book.current?.kind != .sample, let d = drive, d.isIn else { return ["wait": 10] }; if await d.tend() { Task { try? await self.shareNow() } }
                return answer(["wait": Int(d.wait), "ask": d.prompt.flatMap { $0.saidYes ? nil : ["name": $0.name, "digits": $0.digits] }])
            /// The digits come back with the answer, so that it is about the question that was on the screen.
            case "drive.yes":
                let d = try need(); guard let p = d.prompt, p.digits == q.text("digits") else { throw StoreError("That device isn’t asking anymore.") }
                guard await d.letIn() else { throw StoreError("That didn’t work. Press Try again on the other device.") }; Task { try? await self.shareNow() }; return ["name": p.name]
            case "drive.no": if let d = drive, d.prompt?.digits == q.text("digits") { await d.keepOut() }
            case "drive.seen": drive?.seen()
            case "drive.remove": if let id = q.text("id") { let d = try need(); try await d.remove(id); try? await shareNow(); return answer(["code": d.unseenCode]) }
            // The student has the recovery code now.
            case "drive.kept": drive?.codeSeen()
            // To the Google account just signed in to, or not after all.
            case "drive.move": let all = try await need().move(); try? await shareNow(); return ["all": all]
            case "drive.stay": drive?.stay()
            case "drive.code": return ["code": try await need().newCode()]
            case "drive.rename": if let n = q.text("name")?.trimmingCharacters(in: .whitespaces), !n.isEmpty { try await need().rename(n) }
            case "drive.restore": try await need().restore(); try? await shareNow()
            case "drive.leave": if usesDrive { try await stopSharing() } else { await drive?.leave() }
            case "drive.erase": await exchange.stop(); let d = try need(); try await d.erase(); driveOver(.erased); sharingProblem = nil
            case "drive.open": if let s = q.text("id") { try await openKept(s) }
            default: return nil
            }
            return [:]
        } catch let e as StoreError { throw e } catch { throw StoreError(Self.say(error)) }
    }
}
