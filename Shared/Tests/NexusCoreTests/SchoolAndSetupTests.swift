import XCTest
#if canImport(Network)
import Network
#endif
#if canImport(CoreImage)
import CoreImage
#endif
@testable import NexusCore

final class SchoolAndSetupTests: XCTestCase {
    func testAddressesATypingStudentMightGive() {
        for (t, h) in ["myschool": "myschool.schoology.com", " https://MySchool.schoology.com/home?x=1 ": "myschool.schoology.com", "http://a-b.schoology.com": "a-b.schoology.com", "app.schoology.com/login": "app.schoology.com", "district.app.schoology.com": "district.app.schoology.com"] { XCTAssertEqual(School.host(typed: t), h, t) }
        for bad in ["", " ", "example.com", "schoology.com.evil.com", "evilschoology.com", "javascript:alert(1)", "schoology.com", "www.schoology.com", "a b", "-x", "x@evil.com", "user:pw@school.schoology.com", "ftp://a.schoology.com", ".schoology.com", "a..schoology.com", "https://evil.com#.schoology.com", "https://evil.com\\.schoology.com"] { XCTAssertNil(School.host(typed: bad), bad) }
    }
    /// In the shape Schoology's own page gets (seen 2026-12-24), with invented schools.
    func testReadingTheSearch() throws {
        let d = Data(#"""
        [{"id":"1001","title":"Alder High School","location":"Alder, OR 97000","login_type":"external_accounts","domain":"alder.schoology.com","login_url":"https://app.schoology.com/login/external_accounts/send/google_apps?school_nid=1001"},
         {"id":1002,"title":"Birch Middle","location":",  ","login_type":"schoology"},
         {"id":"1003","title":"Cedar Academy","location":"Cedar","login_type":"saml","login_url":"https://app.schoology.com/login/saml?school=1003"},
         {"id":"1004","title":"Dogwood County","location":"X","login_type":"saml","domain":"lms.dogwood.edu","login_url":"https://lms.dogwood.edu/login/saml"},
         {"id":"1005","title":"Evil","location":"","login_type":"saml","login_url":"https://evil.com/schoology.com"},
         {"id":"1001","title":"Twice","location":""},{"title":"No Schools Found"},{"id":"../x","title":"Bad"}]
        """#.utf8)
        let s = try SchoolSearch.read(d); XCTAssertEqual(s.map(\.name), ["Alder High School", "Birch Middle", "Cedar Academy", "Dogwood County", "Evil"])
        XCTAssertEqual(s[0].start, "https://alder.schoology.com/home"); XCTAssertEqual(s[0].host, "alder.schoology.com"); XCTAssertEqual(s[1].start, "https://app.schoology.com/login?&school=1002"); XCTAssertEqual(s[1].place, "")
        XCTAssertEqual(s[2].start, "https://app.schoology.com/login/saml?school=1003"); XCTAssertEqual(s[3].elsewhere, "lms.dogwood.edu"); XCTAssertEqual(s[4].start, "https://app.schoology.com/login?&school=1005", "only Schoology's own pages")
        XCTAssertEqual(try SchoolSearch.read(Data(#"[{"title":"No Schools Found"}]"#.utf8)), []); XCTAssertThrowsError(try SchoolSearch.read(Data("<!DOCTYPE html>".utf8)))
        XCTAssertNil(SchoolSearch.words(" al ")); XCTAssertEqual(SchoolSearch.words("  alder   high "), "alder high"); XCTAssertEqual(SchoolSearch.request("a&b +c").url?.query, "jq=a%26b%20%2Bc&limit=40")
    }
    #if canImport(Network)      // the small server below is Apple's
    /// Whatever the search answers with, nothing typed goes anywhere but to the address that was asked, and nothing unexpected becomes a school.
    func testTheSearchStaysWhereItWasSent() async throws {
        let s = try await OneAnswer(); defer { s.stop() }
        func ask() async -> Result<[School], Error> { do { return .success(try await SchoolSearch.find("alder", at: s.base)) } catch { return .failure(error) } }
        let good = #"[{"id":"1001","title":"Alder High School","location":"Alder"}]"#
        s.answer("200 OK", good); guard case .success(let all) = await ask() else { return XCTFail("a plain answer") }; XCTAssertEqual(all.map(\.name), ["Alder High School"])
        for code in ["301 Moved", "302 Found", "303 See Other", "307 Temporary", "308 Permanent"] {
            s.forget(); s.answer(code, good, "Location: \(s.base.absoluteString)/elsewhere?q=alder\r\n")
            if case .success = await ask() { XCTFail("followed \(code)") }; XCTAssertEqual(s.asked.count, 1, "\(code): \(s.asked)"); XCTAssertFalse(s.asked.contains { $0.contains("elsewhere") })
        }
        for (code, body) in [("200 OK", "<!DOCTYPE html><title>Log in</title>"), ("200 OK", ""), ("200 OK", #"{"error":"x"}"#), ("204 No Content", ""), ("401 Unauthorized", good), ("429 Too Many", good), ("500 Oops", good), ("200 OK", String(repeating: " ", count: 2_100_000) + good)] {
            s.answer(code, body); if case .success = await ask() { XCTFail("took \(code) \(body.prefix(20))") }
        }
        XCTAssertFalse(s.asked.isEmpty); XCTAssertFalse(s.heads.contains { $0.lowercased().contains("cookie:") })
    }
    #endif
    func testUsedSchoolsAreRemembered() {
        let name = "schools-\(UUID())", d = UserDefaults(suiteName: name)!; defer { d.removePersistentDomain(forName: name) }
        for i in 0..<8 { SchoolList.add(School(host: "s\(i).schoology.com"), d) }; SchoolList.add(School(host: "s5.schoology.com"), d); SchoolList.add(.onTheirPage, d)
        XCTAssertEqual(SchoolList.read(d).map(\.name), ["s5", "s7", "s6", "s4", "s3", "s2"]); SchoolList.remove(SchoolList.read(d)[0], d); XCTAssertEqual(SchoolList.read(d).first?.name, "s7")
        // Found 2026-12-24: signing in again, which knows only the address, put "lab" where "Alder High School" was.
        let alder = School(id: "1001", name: "Alder High School", place: "Alder", host: "lab.schoology.com", start: "https://lab.schoology.com/home"); SchoolList.add(alder, d); SchoolList.add(School(host: "s7.schoology.com"), d); SchoolList.add(School(host: "lab.schoology.com"), d)
        XCTAssertEqual(SchoolList.read(d).first, alder); XCTAssertEqual(SchoolList.read(d).filter { $0.host == alder.host }.count, 1)
        d.set(Data("junk".utf8), forKey: SchoolList.key); XCTAssertEqual(SchoolList.read(d), [])
    }

    private let me = SyncAccount(host: "demo.schoology.com", userId: "4242"), now = Date(timeIntervalSince1970: 1_800_000_000)
    /// A computer that keeps the folder itself puts the way there behind its code. A code without one is as it always was.
    func testACodeCanSayWhereTheFolderIs() throws {
        var c = SetupCode(account: .init(host: "test.schoology.com", userId: "7"), school: "Test", folder: "LAPTOP"); let plain = c.text; XCTAssertFalse(plain.contains("AT:")); XCTAssertNil(try SetupCode(text: plain).place)
        let way = try SyncServer(address: "http://192.168.1.5:47615/a/ http://laptop.local:47615/a/", user: "a", password: "0123456789abcdef0123456789abcdef01234567"); c.place = way; let t = c.text; XCTAssertTrue(t.hasPrefix(plain))
        let back = try SetupCode(text: t.replacingOccurrences(of: ":", with: ": \n")); XCTAssertEqual(back.place, way); XCTAssertEqual(back.secret, c.secret); XCTAssertEqual(way.name, "192.168.1.5"); XCTAssertTrue(try way.transport() is HomeTransport)
        c.place = try SyncServer(address: "https://files.example.org/me/", user: "x", password: "y"); XCTAssertEqual(try SetupCode(text: c.text).place, c.place)
        for bad in [String(t.dropLast(9)), plain + " NEXUS-AT:", plain + " NEXUS-AT:e30"] { XCTAssertEqual(problem(bad), .damaged, bad) }
        for a in ["http://8.8.8.8/a/", "http://192.168.1.5/a/ http://evil.example/a/", "ftp://192.168.1.5/a/", ""] { XCTAssertThrowsError(try SyncServer(address: a, user: "a", password: "0123456789abcdef0123456789abcdef01234567"), a) }
        XCTAssertThrowsError(try SyncServer(address: "http://10.0.0.1/a/ http://10.0.0.2/a/", user: "a", password: "short"), "a password somebody thought of")
        XCTAssertFalse(back.place!.address.contains(way.password))
    }
    /// No password goes over a home network. The same example is in the checks of the Windows program, which is the other side.
    func testWhatIsSaidToAComputerAtHomeIsSigned() throws {
        let key = HomeTransport.key(user: "ada", password: "0123456789abcdef0123456789abcdef01234567"), h = HomePass.sum(Data("sealed".utf8))
        XCTAssertEqual(HomePass.mac(key, ["place", String(repeating: "0", count: 32), "9.aa.bb"]), "d82be21673584ae32f04795577c9a6a1b75785bf9481390155ff9da49c6e1755"); XCTAssertEqual(HomePass.mac(key, ["ask", "9.aa.bb", "3", "MOVE", "/ada/.a.part", "/ada/a", h]), "5a6f9a532ec482e93faa065db43755e4edce1ee47bdd46a8eb6438247c22d3ea")
        let answer = "7f4828b450129fb0f81468e0b533c8a0308f92e3b5c9f6d1736cffc29e47e3ea", pass = HomePass(key: key, visit: "9.aa.bb"); XCTAssertTrue(pass.isFrom(3, 201, Data("sealed".utf8), answer))
        for (n, c, d, p) in [(4, 201, "sealed", answer), (3, 200, "sealed", answer), (3, 201, "Sealed", answer), (3, 201, "sealed", nil), (3, 201, "sealed", "")] as [(Int, Int, String, String?)] { XCTAssertFalse(pass.isFrom(n, c, Data(d.utf8), p)) }
        let a = pass.sign("PUT", "/ada/x", "", Data()), b = pass.sign("PUT", "/ada/x", "", Data()); XCTAssertNotEqual(a.header, b.header); XCTAssertFalse(a.header.contains("0123456789abcdef0123"))
    }
    private func problem(_ t: String, used: Set<UUID> = [], at: Date? = nil) -> SetupCode.Problem? { do { _ = try SetupCode(text: t, used: used, now: at ?? now); return nil } catch { return error as? SetupCode.Problem } }
    func testASetupCodeArrivesWhole() throws {
        let c = SetupCode(account: me, school: "Démo “High”", folder: "Nexus", now: now), back = try SetupCode(text: c.text, now: now); XCTAssertEqual(back, c); XCTAssertEqual(back.secret.count, 32); XCTAssertNotEqual(back.secret, SetupCode(account: me, school: "", folder: nil, now: now).secret)
        XCTAssertEqual(try SetupCode(text: " " + c.text.enumerated().map { $0.offset % 40 == 39 ? "\($0.element)\n" : "\($0.element)" }.joined(), now: now), c, "broken over lines by a message")
        XCTAssertNil(URL(string: c.text)?.host)
    }
    func testBadSetupCodesAreRefused() {
        let c = SetupCode(account: me, school: "Demo", folder: nil, now: now), t = c.text
        XCTAssertEqual(problem("https://evil.com"), .notOne); XCTAssertEqual(problem(""), .notOne); XCTAssertEqual(problem(String(t.dropLast(3))), .damaged); XCTAssertEqual(problem(String(t.prefix(60))), .damaged); XCTAssertEqual(problem(String(repeating: t, count: 40)), .notOne)
        for i in stride(from: 14, to: t.count, by: 7) { var x = Array(t); x[i] = x[i] == "A" ? "B" : "A"; XCTAssertNotNil(problem(String(x)), "a letter changed at \(i)") }
        XCTAssertEqual(problem(t.replacingOccurrences(of: ":2:", with: ":3:")), .newer); XCTAssertEqual(problem(t.replacingOccurrences(of: ":2:", with: ":1:")), .older, "the kind that had the key in it")
        XCTAssertNil(problem(t, at: now.addingTimeInterval(590))); XCTAssertEqual(problem(t, at: now.addingTimeInterval(800)), .expired); XCTAssertEqual(problem(t, at: now.addingTimeInterval(-3600)), .expired, "nor one from the future")
        XCTAssertEqual(problem(t, used: [c.id]), .used)
        XCTAssertEqual(problem(SetupCode(account: SyncAccount(host: "evil.com", userId: "1"), school: "x", folder: nil, now: now).text), .damaged); XCTAssertEqual(problem(SetupCode(account: SyncAccount(host: "a.schoology.com", userId: "1 OR 1"), school: "x", folder: nil, now: now).text), .damaged)
    }
    #if os(macOS)
    /// Drawn as Desk draws it, and read back from the picture.
    func testTheSquareCodeCanBeRead() throws {
        let c = SetupCode(account: me, school: String(repeating: "Long School ", count: 6), folder: "Nexus", now: now), f = CIFilter(name: "CIQRCodeGenerator")!
        f.setValue(Data(c.text.utf8), forKey: "inputMessage"); f.setValue("M", forKey: "inputCorrectionLevel"); let i = f.outputImage!.transformed(by: .init(scaleX: 6, y: 6))
        let found = CIDetector(ofType: CIDetectorTypeQRCode, context: nil)!.features(in: i.transformed(by: .init(translationX: 40, y: 40)).composited(over: CIImage(color: .white).cropped(to: i.extent.insetBy(dx: -40, dy: -40).offsetBy(dx: 40, dy: 40)))).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        XCTAssertEqual(try SetupCode(text: try XCTUnwrap(found.first), now: now), c)
    }
    #endif
}

#if canImport(Network)
/// A web server on this machine that says one thing and remembers what it was asked.
private final class OneAnswer: @unchecked Sendable {
    private let l: NWListener, q = DispatchQueue(label: "one-answer"); private var reply = Data(), lines: [String] = []
    var base: URL { URL(string: "http://127.0.0.1:\(l.port!.rawValue)")! }
    var heads: [String] { q.sync { lines } }
    var asked: [String] { heads.map { String($0.prefix { $0 != "\r" }) } }
    init() async throws {
        let p = NWParameters.tcp; p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any); l = try NWListener(using: p)
        l.newConnectionHandler = { [weak self] c in guard let self else { return }; c.start(queue: self.q); c.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { d, _, _, _ in self.lines.append(String(decoding: d ?? Data(), as: UTF8.self)); c.send(content: self.reply, isComplete: true, completion: .contentProcessed { _ in c.cancel() }) } }
        await withCheckedContinuation { (k: CheckedContinuation<Void, Never>) in l.stateUpdateHandler = { [l] s in if case .ready = s { l.stateUpdateHandler = nil; k.resume() } }; l.start(queue: q) }
    }
    func answer(_ status: String, _ body: String, _ head: String = "") { q.sync { reply = Data("HTTP/1.1 \(status)\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\n\(head)Connection: close\r\n\r\n\(body)".utf8) } }
    func forget() { q.sync { lines = [] } }
    func stop() { l.cancel() }
}
#endif
