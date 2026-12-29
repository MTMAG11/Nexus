import Foundation
import NexusCore

// Schoology read on this device: the student signs in on the school's own page, which the program around the engine shows; the extension's page readers run in that session and
// their answers are filed here. The engine never sees a password or a cookie. It asks the program for two things: `school.run` (reader.js) and `school.page` (page.js).

/// Kept apart from the account: what is going on now.
struct SchoolRoom {
    /// The reading going on. One that another account, a sign-out or a new sign-in has overtaken no longer counts.
    var reading: UUID?
    var problem: SchoolProblem?, feedProblem: SchoolProblem?
    var lastRead: Date?, waitUntil: Date?
    var isUnfinished = false, gradesFailed = false
    /// Rises when "read my grades" is taken back, so that what was asked for the old yes is dropped.
    var takenBack = 0
    /// Rises when pages were filed.
    var pages = 0
}

/// Pages as they were last read, in the account's own folder. Everything here can be read again, so it is in no backup.
struct HostShelf {
    let folder: URL
    init(_ home: URL) { folder = home.appendingPathComponent("Pages", isDirectory: true) }
    private func file(_ n: String) -> URL { folder.appendingPathComponent(String(n.filter { $0.isLetter || $0.isNumber || $0 == "-" }.prefix(120)) + ".json") }
    func read(_ n: String) -> (page: Answer, at: Date)? { Self.open(file(n)) }
    private static func open(_ u: URL) -> (page: Answer, at: Date)? {
        guard let d = try? Data(contentsOf: u), let o = try? JSONSerialization.jsonObject(with: d) as? Answer, let p = o["page"] as? Answer, let at = (o["at"] as? NSNumber)?.doubleValue else { return nil }
        return (p, Date(timeIntervalSince1970: at))
    }
    func keep(_ p: Answer, _ n: String, at: Date) {
        try? FilePermissions.createPrivateDirectory(folder)
        if let d = try? JSONSerialization.data(withJSONObject: ["at": at.timeIntervalSince1970, "page": p]) { try? d.write(to: file(n), options: .atomic); FilePermissions.restrict(file(n)) }
    }
    private var files: [URL] { (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] }
    /// Grades, and what teachers said about handed-in work, which often names one. A line that a grade was posted goes too.
    func forgetGrades() {
        for u in files where ["grades-", "handed-"].contains(where: u.lastPathComponent.hasPrefix) { try? FileManager.default.removeItem(at: u) }
        if let k = read("notifications") { keep(Self.withoutGrades(k.page), "notifications", at: k.at) }
    }
    static func withoutGrades(_ p: Answer) -> Answer { var p = p; p["items"] = (p["items"] as? [Answer] ?? []).filter { $0["kind"] as? String != "grade" }; return p }
    /// Every folder that has been read: the course's number there, and what is in it.
    func materials() -> [(course: String, page: Answer)] {
        files.compactMap { u in let n = u.lastPathComponent; guard n.hasPrefix("materials-"), let p = Self.open(u) else { return nil }; return (String(n.dropFirst(10).prefix { $0.isNumber }), p.page) }
    }
}

extension Engine {
    var shelf: HostShelf? { home.map(HostShelf.init) }
    private var mark: URL? { home?.appendingPathComponent("reading-going-on") }
    var signedIn: Bool { book.current?.session != nil && book.current?.school != nil }
    var readsGrades: Bool { book.current?.readsGrades == true }

    /// Called whenever another account is opened: nothing of the one before may go on.
    func enterSchool() { let back = room.takenBack; room = SchoolRoom(); room.takenBack = back + 1; room.isUnfinished = mark.map { FileManager.default.fileExists(atPath: $0.path) } ?? false; room.lastRead = signedIn || book.current?.usesFeed == true ? data.syncRuns.last?.date : nil }

    func schoolView() -> Answer {
        let a = book.current, p = room.problem ?? room.feedProblem
        return answer(["signedIn": signedIn, "feed": a?.usesFeed == true, "host": a?.school?.host, "user": a?.school?.userId, "session": a?.session, "grades": readsGrades, "reading": room.reading != nil, "unfinished": room.isUnfinished, "gradesFailed": room.gradesFailed,
                       "last": room.lastRead.map(readWords), "due": wantsReading, "pages": room.pages, "problem": p?.title, "problemText": p?.text, "signedOut": p == .signedOut, "offline": p == .offline,
                       "canSignIn": a.map { $0.kind != .sample } ?? true])
    }
    func readWords(_ d: Date) -> String { LocalDate(d, zone: zone) == today ? "Read at \(clock(d))" : "Read \(shortDay(LocalDate(d, zone: zone)))" }
    /// Whether opening the app is a reason to read again.
    private var wantsReading: Bool {
        guard signedIn || book.current?.usesFeed == true, room.reading == nil else { return false }
        if room.isUnfinished { return room.waitUntil.map { now >= $0 } ?? true }
        return room.lastRead.map { now.timeIntervalSince($0) > 1800 } ?? true
    }

    func replySchool(_ what: String, _ q: Ask) async throws -> Answer {
        switch what {
        case "school": return ["school": schoolView()]
        case "school.recent": return ["schools": (book.schools ?? []).map(schoolCard)]
        case "school.typed":
            guard let h = School.host(typed: q.text("text") ?? "") else { throw StoreError("That is not a Schoology address. It looks like yourschool.schoology.com.") }
            return ["school": schoolCard(School(host: h))]
        case "school.find":
            guard let w = SchoolSearch.words(q.text("text") ?? "") else { return ["schools": [Answer]()] }
            do { return ["schools": try await SchoolSearch.find(w, at: q.text("at").flatMap(URL.init(string:)) ?? URL(string: "https://app.schoology.com")!).map(schoolCard)] } catch { throw StoreError("The school search does not answer right now. Type your school’s address, or pick it on Schoology’s page.") }
        case "school.connect": return try await connect(q)
        case "school.read": try await readSchool(inBackground: q.flag("background") == true); return ["school": schoolView()]
        // What a first reading has found so far, said by the program while `school.run` still goes on.
        case "school.part":
            guard room.reading != nil, q.text("session") == book.current?.session, let t = q.text("reading"), let o = try? JSONSerialization.jsonObject(with: Data(t.utf8)) as? Answer, let host = book.current?.school?.host, var r = try? SchoolReading(answer: o, host: host, isPart: true) else { return [:] }
            r.isPart = true; try? fileReading(r, isGoingOn: true, asked: room.takenBack)
        case "school.signout": try await signOut()
        case "school.grades": try await setGrades(q.flag("on") ?? false, erase: q.flag("erase") ?? false)
        case "school.page": return try await page(q)
        case "feed.set": try await setFeed(q.text("link"))
        default: throw StoreError("Nexus does not know “\(what.prefix(40))”.")
        }
        return [:]
    }
    private func schoolCard(_ s: School) -> Answer { answer(["id": s.id, "name": s.name, "place": s.place, "host": s.host, "start": s.start, "elsewhere": s.elsewhere]) }

    // MARK: Signing in and out

    /// After the student signed in on the school's page: `host` and `user` are what the page said, `session` is the program's name for the web session.
    private func connect(_ q: Ask) async throws -> Answer {
        guard let host = q.text("host"), School.host(typed: host) == host, let user = q.text("user"), let session = q.text("session"), !session.isEmpty else { throw StoreError("Schoology did not say who is signed in.") }
        let who = SyncAccount(host: host, userId: user); guard who.isValid else { throw StoreError("Schoology did not say who is signed in.") }
        await exchange.stop(); room.reading = nil; room.takenBack += 1
        var old: String?, zoneName = SystemZone.current.identifier
        if let there = book.accounts.first(where: { $0.school == who && $0.kind != .sample }) {
            if there.id != book.currentID { try await use(there.id) }
            if there.session != session { old = there.session }
        } else if let c = book.current, c.kind == .local, c.school == nil, data.syncLink == nil {
            try change { d in SharedSync.link(who, in: &d, replica: self.store!.replica, now: Date()) }
        } else {
            var a = HostAccount(kind: .school, name: q.text("name").flatMap { $0.isEmpty ? nil : $0 } ?? host.replacingOccurrences(of: ".schoology.com", with: "")); a.school = who
            try await add(a); if data.preferences.schoolTimeZone != nil { zoneName = "" }
            try change { d in SharedSync.link(who, in: &d, replica: self.store!.replica, now: Date()); if !zoneName.isEmpty { SchoolTime.guess(zoneName, in: &d) }; d.preferences.onboardingDone = true }
        }
        // Someone else signed in where another account used to: the sign-in is theirs now, and the other account has none.
        for a in book.accounts where a.session == session && a.id != book.currentID { try edit(a.id) { $0.session = nil } }
        let grades = q.flag("grades") ?? false
        try edit(book.currentID) { $0.school = who; $0.session = session; $0.readsGrades = grades; if $0.kind == .local { $0.kind = .school; if let n = q.text("name"), !n.isEmpty { $0.name = n } } }
        if !grades { shelf?.forgetGrades() }
        if let s = q.o["school"] as? Answer, let d = try? JSONSerialization.data(withJSONObject: ["id": s["id"] ?? "", "name": s["name"] ?? "", "place": s["place"] ?? "", "host": s["host"] ?? "", "start": s["start"] ?? ""]), let known = try? JSONDecoder().decode(School.self, from: d), School.isKnown(known) {
            book.schools = Array(([known] + (book.schools ?? []).filter { $0.id != known.id }).prefix(6)); try saveBook()
        }
        room.problem = nil; room.isUnfinished = true; reload()
        if let old { forget(old) }
        return ["id": book.currentID?.uuidString ?? ""]
    }
    private func forget(_ session: String) { let h = host; DispatchQueue.global(qos: .utility).async { _ = try? h.call("school.forget", session, Data()) } }
    /// Ends the web session. What was read stays until the account is removed.
    private func signOut() async throws {
        guard let s = book.current?.session else { return }
        room.reading = nil; room.takenBack += 1; try edit(book.currentID) { $0.session = nil }; room.problem = .signedOut; forget(s); revision += 1
    }
    /// Stops or starts reading grades. What was recorded is kept unless the student asks for it to be erased.
    private func setGrades(_ on: Bool, erase: Bool) async throws {
        try edit(book.currentID) { $0.readsGrades = on }
        guard !on else { room.isUnfinished = true; return }
        room.takenBack += 1; room.pages += 1; shelf?.forgetGrades()
        guard erase, let home else { return }
        try DeviceExchange.shareGrades(false, home: home)
        let folder = home.appendingPathComponent("Grades")
        guard GradeShare.erase(in: folder), DeviceExchange.eraseExtensionGrades(home: home) else { throw StoreError("Your grades could not be erased. The file could not be removed.") }
        for i in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] { try FileManager.default.removeItem(at: i) }
        try store?.mutate { d in for i in d.assignments.indices { d.assignments[i].school?.grade = nil; d.assignments[i].school?.gradeAt = nil } }
        reload()
    }
    /// The private calendar link every student has: titles and due dates, without signing in. Nil takes it away; what came from it stays.
    private func setFeed(_ link: String?) async throws {
        guard let a = book.current, a.kind != .sample else { throw StoreError("Start with your own account first.") }
        guard let link, !link.trimmingCharacters(in: .whitespaces).isEmpty else { try keep(nil, .feed, a.id); try edit(a.id) { $0.usesFeed = nil }; room.feedProblem = nil; return }
        guard let u = FeedFetcher.normalize(link) else { throw StoreError("That is not a calendar link. It begins with https:// or webcal://.") }
        let text = try await (feedFetch ?? { try await FeedFetcher.fetch($0) })(u); guard book.currentID == a.id else { return }
        let r = SchoolReading(feed: try ICalParser.parse(text, now: now, localZone: zone))
        try keep(u.absoluteString, .feed, a.id); try edit(a.id) { $0.usesFeed = true }; try fileReading(r, asked: room.takenBack); room.feedProblem = nil; room.lastRead = now
    }

    // MARK: Reading

    /// Asks the program, which may take minutes, without holding up anything else.
    private func hostAsk(_ op: String, _ name: String, _ o: Answer) async throws -> Answer {
        let h = host, d = try JSONSerialization.data(withJSONObject: o)
        let out: Data = try await withCheckedThrowingContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                do { done.resume(returning: try h.call(op, name, d)) } catch HostCalls.Failure.failed(let why) { done.resume(throwing: SchoolProblem.failed(why.isEmpty ? "Schoology did not answer." : why)) } catch { done.resume(throwing: SchoolProblem.failed("This device cannot open Schoology.")) }
            }
        }
        guard let a = try JSONSerialization.jsonObject(with: out) as? Answer else { throw SchoolProblem.failed("The page was not understood.") }
        switch a["problem"] as? String {
        case nil: return a
        case "login": throw SchoolProblem.signedOut
        case "offline": throw SchoolProblem.offline
        case "other": throw SchoolProblem.otherAccount
        case "closed": throw SchoolProblem.failed("Your school does not show this.")
        case "nobody": throw SchoolProblem.failed("Schoology did not say whose page this is.")
        case "stopped": throw CancellationError()
        default: throw SchoolProblem.failed(a["text"] as? String ?? "Schoology did not answer.")
        }
    }

    /// Reads Schoology and files what it says. What is here already stays readable whatever happens. In the background it reads what comes up first, once, and a failure is left for
    /// the next opening to find: nobody is there to sign in.
    func readSchool(inBackground: Bool) async throws {
        guard let a = book.current, a.kind != .sample, room.reading == nil else { return }
        guard signedIn || a.usesFeed == true else { if a.school != nil, a.kind == .school { room.problem = .signedOut }; return }
        let mine = UUID(); room.reading = mine; revision += 1; defer { if room.reading == mine { room.reading = nil }; revision += 1 }
        let mark = mark; if !inBackground, let mark { try? Data().write(to: mark) }
        func holds() -> Bool { room.reading == mine && book.currentID == a.id }
        var web: SchoolProblem?, feed: SchoolProblem?, more = false, noGrades = false, report: Any?
        if let session = a.session, let who = a.school {
            // A first reading takes minutes. What is coming up is there first, and every round is kept.
            let first = !data.assignments.contains { $0.sources[SyncSource.browserExtension.rawValue] != nil }
            var modes: [(String, Int)] = inBackground ? [("discover", 14)] : [("full", 150)]; if !inBackground, first { modes.insert(("discover", 60), at: 0) }
            reading: for (mode, seconds) in modes {
                for round in 1...4 {
                    do {
                        let asked = room.takenBack, grades = readsGrades
                        let o = try await hostAsk("school.run", session + "\n" + who.host, ["mode": mode, "wantsGrades": grades, "known": SchoolReading.known(data), "seconds": seconds, "whole": false, "parts": !inBackground && mode == "full" && first, "report": grades ? report ?? NSNull() : NSNull(), "user": who.userId])
                        guard holds() else { return }
                        let r = try SchoolReading(answer: o, host: who.host, isPart: mode == "discover"); if let p = r.report { report = p }
                        try fileReading(r, asked: asked); web = nil; room.lastRead = now; room.problem = nil
                        more = r.more; noGrades = r.gradesFailed && readsGrades
                        if r.wait { room.waitUntil = now.addingTimeInterval(600) }
                        if !r.more || r.wait || inBackground || mode == "discover" || round == 4 { break }
                    } catch {
                        guard holds() else { return }
                        web = SchoolProblem(error); more = mode == "full" ? false : more
                        if web == .signedOut || web == .otherAccount || web == .offline { break reading }       // the next way in is the same door
                        break
                    }
                }
            }
        }
        if a.usesFeed == true, let link = secret(.feed, a.id).flatMap(FeedFetcher.normalize) {
            do { let t = try await (feedFetch ?? { try await FeedFetcher.fetch($0) })(link); guard holds() else { return }; try fileReading(SchoolReading(feed: try ICalParser.parse(t, now: now, localZone: zone)), asked: room.takenBack); room.lastRead = now } catch { guard holds() else { return }; feed = SchoolProblem(error) }
        }
        if !inBackground, !more, web == nil, let mark { try? FileManager.default.removeItem(at: mark) }
        room.isUnfinished = more || inBackground && mark.map { FileManager.default.fileExists(atPath: $0.path) } == true; room.gradesFailed = noGrades
        if !inBackground { room.problem = web; room.feedProblem = feed }
    }
    /// Files a reading by what the account says now, not by what it said when the reading began.
    private func fileReading(_ r: SchoolReading, isGoingOn: Bool = false, asked: Int) throws {
        guard let store, let home, let a = book.current else { return }
        let grades = readsGrades && asked == room.takenBack             // taken back meanwhile, and perhaps given again: these were read for the old yes
        if let who = r.account, who != a.school { throw SchoolProblem.otherAccount }
        defer { reload() }
        try r.file(into: store, readsGrades: grades, isGoingOn: isGoingOn, now: now, calendar: calendar)
        if grades, !r.grades.isEmpty, let who = r.account { try SchoolReading.record(r.grades, account: who, in: home, now: now) }
        if let s = r.seen, r.account != nil {
            let shelf = HostShelf(home)
            for (k, v) in s["materials"] as? Answer ?? [:] { if let p = v as? Answer { shelf.keep(p, "materials-" + k, at: now) } }
            if grades { for (k, v) in s["reports"] as? Answer ?? [:] { if let p = v as? Answer { shelf.keep(p, "grades-" + k, at: now) } } }
            room.pages += 1
        }
    }

    // MARK: One page

    /// Where a page is, and the name it is kept by. Only the school's own address is ever asked.
    private func place(_ kind: String, _ q: Ask) throws -> (name: String?, kind: String, url: String, preview: String) {
        guard let host = data.syncLink?.account.host ?? book.current?.school?.host else { throw SchoolProblem.signedOut }
        let base = "https://" + host, number = q.id("course").flatMap(course)?.sections.first
        func given() throws -> String { guard let u = q.text("url").flatMap(URL.init(string:)), u.scheme == "https", u.host == host, u.user == nil, u.port == nil else { throw StoreError("This is not a page of your school.") }; return u.absoluteString }
        func n() throws -> String { guard let number else { throw StoreError("This course is no longer here.") }; return number }
        if q.text("url") != nil, ["feed", "members", "messages", "notifications"].contains(kind) { return (nil, kind, try given(), "") }       // the next page of a list
        switch kind {
        case "materials": let f = q.text("folder").flatMap { $0.allSatisfy(\.isNumber) && !$0.isEmpty ? $0 : nil }; return ("materials-\(try n())" + (f.map { "-\($0)" } ?? ""), kind, "\(base)/course/\(try n())/materials" + (f.map { "?f=\($0)" } ?? ""), "")
        case "grades": return ("grades-\(try n())", kind, "\(base)/course/\(try n())/student_grades", "")
        case "feed": return number == nil ? ("updates-home", kind, "\(base)/home/feed?page=0", "") : ("updates-\(try n())", kind, "\(base)/course/\(try n())/feed?page=0", "")
        case "members": return ("members-\(try n())", kind, "\(base)/course/\(try n())/members", "")
        case "messages": return ("messages", kind, base + "/messages", "")
        case "notifications": return ("notifications", kind, base + "/home/notifications", "")
        case "assignment":
            guard let r = q.refs.first, case .assignment(let id) = r, let a = data.assignments.first(where: { $0.id == id }), let s = a.schoologyID, let u = a.url.flatMap({ URL(string: $0) }), u.host == host else { throw StoreError("This is no longer here.") }
            return ("work-\(s)", kind, u.absoluteString, a.details)
        case "submission": let u = try given(); return ("handed-" + (u.split(separator: "/").first { $0.allSatisfy(\.isNumber) }.map(String.init) ?? "0"), kind, u, "")
        case "discussion": let u = try given(); return ("talk-" + (URL(string: u)?.path.split(separator: "/").last.map(String.init) ?? ""), kind, u, "")
        case "whole", "target": return (nil, kind, try given(), "")
        default: throw StoreError("There is no such page.")
        }
    }
    /// A page: with `kept`, only what was read before; otherwise what the school says now, unless that was asked less than five minutes ago.
    private func page(_ q: Ask) async throws -> Answer {
        let kind = q.text("kind") ?? "", graded = ["grades", "submission"].contains(kind)
        guard !graded || readsGrades else { return ["off": true] }
        let p = try place(kind, q), kept = p.name.flatMap { shelf?.read($0) }
        func out(_ page: Answer?, _ at: Date?, _ problem: SchoolProblem? = nil) -> Answer {
            answer(["page": page.map { dress($0, kind) }, "read": at.map(readWords), "fresh": at.map { now.timeIntervalSince($0) < 300 } ?? false, "problem": problem?.title, "problemText": problem?.text, "signedOut": problem == .signedOut, "url": p.url])
        }
        if q.flag("kept") == true { return out(kept?.page, kept?.at) }
        if let kept, now.timeIntervalSince(kept.at) < 300, q.flag("force") != true { return out(kept.page, kept.at) }
        guard signedIn, let a = book.current, let session = a.session, let who = a.school else { return out(kept?.page, kept?.at, a_isShared ? nil : .signedOut) }
        let asked = room.takenBack
        func holds() -> Bool { book.currentID == a.id && book.current?.session == session && (!graded || readsGrades && asked == room.takenBack) }
        do {
            let o = try await hostAsk("school.page", session + "\n" + who.host, ["kind": p.kind, "url": p.url, "preview": p.preview, "user": who.userId])
            guard holds() else { return ["off": true] }                 // asked at the moment of keeping: the permission may be gone
            guard o["found"] as? Bool != false || kind == "feed" && (o["unread"] as? NSNumber)?.intValue == 0 else { throw SchoolProblem.failed("This page is not one Nexus can read.") }
            if let n = p.name { shelf?.keep(o, n, at: now) }
            return out(o, now)
        } catch {
            guard holds() else { return ["off": true] }
            let e = SchoolProblem(error); if e == .signedOut || e == .otherAccount { room.problem = e }; return out(kept?.page, kept?.at, e)
        }
    }
    private var a_isShared: Bool { book.current?.kind == .shared || book.current?.kind == .sample }
    /// What the core knows about the things on a page: work that is listed gets its mark and its day, a time its words.
    private func dress(_ page: Answer, _ kind: String) -> Answer {
        var p = page; if kind == "notifications", !readsGrades { p = HostShelf.withoutGrades(p) }
        guard var items = p["items"] as? [Answer] else { return p }
        if kind == "materials" {
            let by = Dictionary((work + filed).compactMap { e -> (String, WorkEntry)? in guard case .assignment(let id) = e.id, let s = data.assignments.first(where: { $0.id == id })?.schoologyID else { return nil }; return (s, e) }, uniquingKeysWith: { a, _ in a })
            for i in items.indices { if let w = items[i]["work"] as? String, let e = by[w] { items[i]["row"] = row(e) } }
        } else if kind == "feed" { for i in items.indices { if let at = (items[i]["at"] as? NSNumber)?.doubleValue { let d = Date(timeIntervalSince1970: at > 1e11 ? at / 1000 : at); items[i]["when"] = dayName(LocalDate(d, zone: zone)) + ", " + clock(d) } } }
        p["items"] = items; return p
    }
    /// Materials whose title says what was typed. Work is found as work.
    func foundMaterials(_ t: String) -> [Answer] {
        let words = t.split(separator: " ").map(String.init); guard words.joined().count > 1, let shelf else { return [] }
        let known = Set(data.assignments.filter { $0.deletedAt == nil }.compactMap(\.schoologyID)); var out: [Answer] = [], seen = Set<String>()
        for (number, page) in shelf.materials() {
            guard let c = data.courses.first(where: { $0.sections.contains(number) }), c.hidden != true else { continue }
            for i in page["items"] as? [Answer] ?? [] {
                guard let title = i["title"] as? String, let url = i["url"] as? String, (i["work"] as? String).map({ !known.contains($0) }) ?? true, words.allSatisfy({ title.localizedStandardContains($0) }), seen.insert(url).inserted else { continue }
                out.append(answer(["title": title, "sub": name(c), "kind": i["kind"] as? String == "folder" ? "Folder" : "Material", "url": url, "folder": i["folder"], "in": c.id.uuidString, "materialKind": i["kind"], "color": ink(c.colorHex)]))
            }
        }
        return Array(out.sorted { ($0["title"] as? String ?? "") < ($1["title"] as? String ?? "") }.prefix(20))
    }
}
