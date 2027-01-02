import Foundation
import NexusCore

// The optional Nexus service on Windows and Android: the account, feedback, and what others published. NexusCore does the work; this says it in JSON.
// Nothing here is asked of the service before the student uses it, and nothing at all while there is no address (`NexusService.home`, or a test address).
extension Engine {
    var service: NexusService? { NexusService(ProcessInfo.processInfo.environment["NEXUS_SERVICE"] ?? book.service) }
    private func open() throws -> NexusService { guard let s = service else { throw StoreError("There is no Nexus service yet.") }; return s }
    var nexusAccount: NexusAccount? { secret(.account).flatMap(NexusAccount.init(kept:)) }
    private func mine() throws -> NexusAccount { guard let a = nexusAccount else { throw StoreError("This device has no Nexus account.") }; return a }
    private var kind: String { AppPaths.replicaPrefix == "win" ? "windows" : "android" }
    /// Never the computer's own name: it often has a person's in it, and the service can read this one.
    private var plainName: String { AppPaths.replicaPrefix == "win" ? "Windows PC" : "Android" }
    private func place() -> URL { home ?? root }

    private func updatesView(_ q: Ask, _ b: UpdateBook) -> Answer {
        let new = b.release.flatMap { $0.build > Int(q.number("build") ?? 0) ? $0 : nil }
        return answer(["open": service != nil && !Updates.key(for: service).isEmpty, "automatic": b.automatic, "beta": b.beta, "due": b.isDue(), "checked": b.checked?.timeIntervalSince1970, "held": b.isHeld,
                       "version": new?.version, "url": new?.url, "size": new.map { $0.size }, "notes": new?.notes ?? []])
    }
    /// Nil: not one of these.
    func serviceAnswer(_ what: String, _ q: Ask) async throws -> Answer? {
        switch what {
        case "service": return answer(["open": service != nil, "address": book.service ?? "", "account": nexusAccount != nil])
        case "service.try":
            let t = (q.text("address") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty { book.service = nil } else { guard let s = NexusService(t) else { throw StoreError("That is not an address that can be used.") }; _ = try await s.ask("GET", "/v1/health"); book.service = t }
            try saveBook()

        // The account
        case "nexus": return try await accountView()
        case "nexus.make":
            let r = try await NexusAccount.make(at: open(), name: plainName, kind: kind); do { try await enter(r.account) } catch { try? await r.account.erase(); throw error }; try? await shareNow(); return ["code": r.code]
        case "nexus.enter":
            let t = (q.text("code") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let a = NexusAccount.isLink(t) ? try await NexusAccount.join(t, at: ProcessInfo.processInfo.environment["NEXUS_SERVICE"] ?? book.service, name: plainName, kind: kind) : try await NexusAccount.recover(t, at: open(), name: plainName, kind: kind)
            do { try await enter(a) } catch { try? await a.leave(); throw error }; try? await shareNow()
        case "nexus.link": return try await sure(q) { let l = try await $0.linkCode(); return ["code": l.text, "until": l.until.timeIntervalSince1970] }
        case "nexus.remove": if let id = q.text("id") { return try await sure(q) { try await $0.remove(id); return [:] } }
        case "nexus.rename": if let n = q.text("name")?.trimmingCharacters(in: .whitespaces), !n.isEmpty { try await mine().rename(n) }
        case "nexus.renew": return try await sure(q) { ["code": try await $0.newRecoveryCode()] }
        case "nexus.keys": try await newKeys(q.text("recovery") ?? "")
        case "nexus.leave": let a = try mine(); try? await a.leave(); try await stopSharing()
        case "nexus.erase": return try await sure(q) { try await $0.erase(); try await self.stopSharing(); return [:] }

        // Feedback
        case "feedback":
            var l = Feedback.sent(place()); if !l.isEmpty, let s = service, let fresh = try? await Feedback.check(at: s, home: place()) { l = fresh }
            return ["kinds": Feedback.Kind.allCases.map { ["id": $0.rawValue, "name": $0.title] }, "facts": note(q).facts, "promise": Feedback.promise, "warning": Feedback.warning, "sent": l.map { answer(["id": $0.id, "text": $0.text, "state": $0.state, "reply": $0.reply.isEmpty ? nil : $0.reply, "gone": $0.status == "gone"]) }]
        case "feedback.send":
            // The same draft, sent again because the answer got lost, stays one.
            var f = draft ?? note(q); let n = note(q); f.platform = n.platform; f.about = n.about; f.version = n.version
            f.kind = q.text("kind").flatMap(Feedback.Kind.init) ?? .bug; f.text = q.text("text") ?? ""; f.contact = q.text("contact") ?? ""; f.pictures = q.texts("pictures").prefix(3).compactMap { Data(base64Encoded: $0) }; draft = f
            try await f.send(to: open(), facts: q.flag("facts") ?? true, home: place()); draft = nil
        case "feedback.back": if let x = Feedback.sent(place()).first(where: { $0.id == q.text("id") }) { try await Feedback.takeBack(x, at: open(), home: place()) }

        // Newer versions. The program says which build it is and what it runs on; that stays here, the service is only asked for the list.
        case "updates": return updatesView(q, UpdateBook.read(root))
        case "updates.set": var b = UpdateBook.read(root); if let on = q.flag("automatic") { b.automatic = on }; if let on = q.flag("beta") { b.beta = on; b.release = nil; b.checked = nil }; try b.save(root); return updatesView(q, b)
        case "updates.check": return updatesView(q, try await Updates.check(at: open(), product: kind, build: Int(q.number("build") ?? 0), system: q.text("system") ?? "0", home: root))
        case "updates.load":
            guard let r = UpdateBook.read(root).release, r.build > Int(q.number("build") ?? 0) else { throw StoreError("There is no newer version.") }
            return ["path": try await Updates.load(r, to: root.appendingPathComponent("Update")).path]
        case "notices": return ["notices": (try? await ServiceNotice.now(at: open(), product: kind))?.map { ["title": $0.title, "text": $0.text, "level": $0.level] } ?? []]

        // From others
        case "community.themes":
            func seen(_ t: Community.Theme, _ head: String? = nil) -> Answer { var o = lookView(t.spec); o["id"] = t.id; o["name"] = t.name; o["by"] = t.by; o["license"] = t.license; o["rev"] = t.rev; o["badges"] = t.badges; o["from"] = t.from; if let head { o["head"] = head }; return o }
            let text = q.text("text") ?? "", tag = q.text("tag") ?? "", base = q.text("base") ?? ""
            // Asked for nothing in particular, it opens with a few rows, each with its name on the first of it.
            if text.isEmpty, tag.isEmpty, base.isEmpty, !q.has("after") { let l = try await Community.shelves(at: open()); shown = l.flatMap(\.items); return ["themes": l.flatMap { s in s.items.enumerated().map { seen($1, $0 == 0 ? s.title : nil) } }, "tags": Community.tags] }
            let r = try await Community.themes(at: open(), text, dark: base.isEmpty ? nil : base == "dark", tag: tag, after: q.text("after") ?? ""); shown = (q.has("after") ? shown : []) + r.items
            return answer(["themes": r.items.map { seen($0) }, "next": r.next, "tags": Community.tags])
        case "community.take":
            guard let t = shown.first(where: { $0.id == q.text("id") }) else { throw StoreError("That theme is not here any more.") }; var d = data; try d.take(t); try change("Theme: \(t.name)") { _ = try? $0.take(t) }; if let s = service { Task { await Community.used(t.id, at: s) } }
        case "community.schools":
            schools = try await Community.schools(at: open(), q.text("text") ?? "")
            return ["schools": schools.map { s in answer(["id": s.id, "rev": s.rev, "name": s.plan.title, "place": "\(s.plan.school.city), \(s.plan.school.region)", "year": s.plan.year, "days": s.plan.days.count == 1 ? "Same every day" : "\(s.plan.days.count) day types", "used": s.used, "over": s.isOver, "into": s.plan.target(in: data.timetables, today: today)?.name, "updated": LocalDate(s.updated).map { span($0, $0) },
                "plan": s.plan.lines(locale).map { ["day": $0.day, "blocks": $0.blocks.map { ["name": $0.name, "time": $0.time] }] as Answer }, "off": s.plan.closed.map { "\($0.name) (\(span($0.start, $0.end)))" }.joined(separator: ", ")]) }]
        case "community.school":
            guard let s = schools.first(where: { $0.id == q.text("id") }) else { throw StoreError("That school is not here any more.") }
            let into = q.flag("beside") == true ? nil : s.plan.target(in: data.timetables, today: today)?.id; try change(into == nil ? "Class times added" : "Class times changed") { [today, now] in $0.take(s.plan, into: into, today: today, now: now) }; if let at = service { Task { await Community.used(s.id, at: at) } }
        case "community.report": if let id = q.text("id") { try await Community.report(id, rev: q.int("rev") ?? 1, reason: q.text("reason") ?? "other", contact: q.text("contact") ?? "", at: open()) }
        case "community.words":
            let from = q.text("id").flatMap { id in data.presets.first { $0.presetID == id && $0.deletedAt == nil } }.flatMap(Community.origin), m = q.has("id") ? try? await me() : nil, name = q.text("id").flatMap { id in data.presets.first { $0.presetID == id }?.name }
            return answer(["reasons": Community.reasons.map { ["id": $0.id, "name": $0.text] }, "licenses": Community.licenses.map { ["id": $0.id, "name": $0.text] }, "tags": Community.tags, "name": m.map { $0.waiting.isEmpty ? $0.name : $0.waiting }, "from": from?.words, "license": from.map { $0.license == "CC0" ? "" : $0.license }, "mine": mine(m, themes: true), "again": m?.items.first { $0.isTheme && $0.canChange && $0.title == name }?.id])
        case "community.entry":
            let e = try await Community.entry(q.text("id") ?? "", at: open(), as: published()); entry = e
            return answer(["id": e.id, "tags": e.tags, "license": e.license, "name": e.school?.name, "part": e.school?.part, "city": e.school?.city, "region": e.school?.region, "source": e.school?.source])
        case "community.offer":
            guard let t = timetable else { throw StoreError("There are no class times yet.") }
            let all = mine(try? await me(), themes: false)
            return ["mine": all, "again": all.count == 1 ? all[0]["id"] ?? "" : "", "off": t.exceptions.filter { $0.kind == .closed }.map { answer(["id": $0.id.uuidString, "name": $0.name.isEmpty ? "No school" : $0.name, "when": span($0.start, $0.end), "on": SchoolPlan.looksShared($0)]) }]
        case "community.share":
            guard let t = timetable else { throw StoreError("There are no class times yet.") }
            var s = SchoolPlan.School(); s.name = q.text("name") ?? ""; s.part = q.text("part") ?? ""; s.city = q.text("city") ?? ""; s.region = q.text("region") ?? ""; s.source = q.text("source") ?? ""
            guard let p = try SchoolPlan(t, school: s, closed: Set(q.texts("off").compactMap(UUID.init(uuidString:))))?.checked() else { throw StoreError(t.end == nil ? "Set the last day of school first." : "A schedule with two different weeks can’t be shared yet.") }; try await Community.publish(p, again: again(q), at: open(), as: creator.own()); entry = nil
        case "community.publish":
            guard let p = data.presets.first(where: { $0.presetID == q.text("id") && $0.deletedAt == nil }) else { throw StoreError("Only a theme of your own can be published.") }
            guard q.flag("own") == true else { throw StoreError("Check the box that says it’s yours first.") }
            try await Community.publish(p, name: q.text("by") ?? "", tags: q.texts("tags"), license: q.text("license") ?? "CC BY", again: again(q), at: open(), as: creator.own()); entry = nil

        // What was published from here
        case "community.me":
            guard let p = creator.read(), let m = try await me() else { return ["has": false] }
            return answer(["has": true, "code": p.code, "name": m.waiting.isEmpty ? m.name : m.waiting, "waits": !m.waiting.isEmpty, "denied": m.isDenied, "badges": m.badges, "quiet": m.isQuiet, "problem": m.problem, "items": m.items.map { ["id": $0.id, "theme": $0.isTheme, "name": $0.title, "state": $0.state, "why": $0.why, "down": $0.isDown, "asked": $0.asked] }])
        case "community.name": _ = try await Community.rename(q.text("name") ?? "", at: open(), as: published())
        case "community.quiet": _ = try await Community.quiet(q.flag("on") == true, at: open(), as: published())
        case "community.back": if let id = q.text("id") { try await Community.withdraw(.init(id: id, isTheme: q.flag("theme") == true), at: open(), as: published()) }
        case "community.again": if let id = q.text("id") { try await Community.askAgain(.init(id: id, isTheme: q.flag("theme") == true), q.text("text") ?? "", at: open(), as: published()) }
        case "community.restore":
            guard let p = CreatorPass(code: q.text("code") ?? "") else { throw StoreError("That isn’t a creator code.") }; guard try await Community.me(at: open(), as: p) != nil else { throw StoreError("Nobody published with that code.") }; try creator.write(p)
        case "community.leave": try await Community.leave(at: open(), as: published()); try creator.write(nil)
        default: return nil
        }
        return [:]
    }

    private var creator: CreatorKeep { let id = book.currentID; return CreatorKeep { self.secret(.creator, id).flatMap(CreatorPass.init(code:)) } write: { guard let id else { throw StoreError("Sign in first.") }; try self.keep($0?.code, .creator, id) } }
    /// One's own that can be changed, for the form they are sent with.
    private func mine(_ m: Community.Me?, themes: Bool) -> [Answer] { (m?.items ?? []).filter { $0.isTheme == themes && $0.canChange }.map { ["id": $0.id, "name": $0.title] } }
    /// The one the form was filled from: changed elsewhere since, the service says so.
    private func again(_ q: Ask) throws -> Community.Entry? { guard let id = q.text("again"), !id.isEmpty else { return nil }; guard let e = entry, e.id == id else { throw StoreError("Open it again and then send it.") }; return e }
    private func me() async throws -> Community.Me? { guard let p = creator.read() else { return nil }; return try await Community.me(at: open(), as: p) }
    private func published() throws -> CreatorPass { guard let p = creator.read() else { throw StoreError("Nothing was published from here.") }; return p }
    private func note(_ q: Ask) -> Feedback {
        var f = Feedback(product: kind, version: q.text("version") ?? ""); f.platform = q.text("system") ?? ""; f.about = ["theme": lookKind, "language": locale.identifier(.bcp47)]; return f
    }
    /// Shares through the account from now on. What the devices used before is left; nothing here is lost.
    private func enter(_ a: NexusAccount) async throws {
        guard let id = book.currentID, book.current?.kind != .sample || ProcessInfo.processInfo.environment["NEXUS_SERVICE"] != nil, let school = data.syncLink?.account else { throw StoreError("Sign in to Schoology first, so Nexus knows whose work this is.") }
        let p = try a.place(for: school); try await a.schools(adding: school); if book.current?.folder != nil { try await stopSharing() }
        try keep(a.kept, .account, id); try keep(p.key.text, .pairing, id); try edit(id) { $0.folder = p.server.address; $0.folderName = "Nexus account" }; sharingProblem = nil
    }
    /// What the service only does for somebody who has the recovery code: `prove` in the answer asks for it, and it comes back as `recovery` with the same question.
    private func sure(_ q: Ask, _ work: (NexusAccount) async throws -> Answer) async throws -> Answer {
        let a = try mine(); if let c = q.text("recovery"), !c.isEmpty { try await a.prove(c) }; do { return try await work(a) } catch where NexusAccount.needsCode(error) { return ["prove": true] }
    }
    /// The account as it is from now on, with everything that follows from its key.
    private func keep(_ a: NexusAccount, _ school: SyncAccount, _ id: UUID) throws { let p = try a.place(for: school); try keep(a.kept, .account, id); try keep(p.key.text, .pairing, id); try edit(id) { $0.folder = p.server.address } }
    /// This device's own key changes once a week, and one that was on its way when something broke off is settled.
    func tend(_ school: SyncAccount, _ id: UUID) async throws {
        guard let a = nexusAccount, a.isDue() else { return }; guard !isChanging else { throw CancellationError() }
        let t = try await a.tended(); guard book.currentID == id, nexusAccount == a, !isChanging else { throw CancellationError() }; try keep(t, school, id)
    }
    private func newKeys(_ code: String) async throws {
        let a = try mine(); guard let id = book.currentID, let school = book.current?.school ?? data.syncLink?.account else { return }; isChanging = true; defer { isChanging = false }; await exchange.stop()
        let t = try await a.newKeys(code) { try keep($0, school, id) }; try keep(t, school, id); try await t.schools(adding: school); isChanging = false; try? await shareNow()
    }
    private func accountView() async throws -> Answer {
        guard let a = nexusAccount else { return answer(["open": service != nil, "on": false, "first": data.syncLink == nil || (book.current?.kind == .sample && ProcessInfo.processInfo.environment["NEXUS_SERVICE"] == nil) ? "Sign in to Schoology first, so Nexus knows whose work this is." : nil, "other": book.current?.folderName]) }
        do {
            let r = try await a.members()
            return answer(["open": true, "on": true, "room": "\(max(1, r.bytes * 10 / 1_000_000)) of \(r.limit * 10 / 1_000_000)", "devices": r.devices.sorted { $0.isMe && !$1.isMe }.map { ["id": $0.id, "name": $0.name, "kind": $0.kind, "seen": LocalDate($0.seen).map(shortDay) ?? "", "me": $0.isMe] }])
        } catch let e as NexusService.Refused where ["signed-out", "stale"].contains(e.code) { try await stopSharing(); sharingProblem = e.code == "stale" ? e.message : "This device was taken off the account on another device. Everything here stayed."; return answer(["open": true, "on": false, "problem": sharingProblem]) }
        catch { return answer(["open": true, "on": true, "problem": (error as? StoreError)?.message ?? "The Nexus service could not be reached."]) }
    }
}
