import XCTest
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
    func testUsedSchoolsAreRemembered() {
        let name = "schools-\(UUID())", d = UserDefaults(suiteName: name)!; defer { d.removePersistentDomain(forName: name) }
        for i in 0..<8 { SchoolList.add(School(host: "s\(i).schoology.com"), d) }; SchoolList.add(School(host: "s5.schoology.com"), d); SchoolList.add(.onTheirPage, d)
        XCTAssertEqual(SchoolList.read(d).map(\.name), ["s5", "s7", "s6", "s4", "s3", "s2"]); SchoolList.remove(SchoolList.read(d)[0], d); XCTAssertEqual(SchoolList.read(d).first?.name, "s7")
        // Found 2026-12-24: signing in again, which knows only the address, put "lab" where "Alder High School" was.
        let alder = School(id: "1001", name: "Alder High School", place: "Alder", host: "lab.schoology.com", start: "https://lab.schoology.com/home"); SchoolList.add(alder, d); SchoolList.add(School(host: "s7.schoology.com"), d); SchoolList.add(School(host: "lab.schoology.com"), d)
        XCTAssertEqual(SchoolList.read(d).first, alder); XCTAssertEqual(SchoolList.read(d).filter { $0.host == alder.host }.count, 1)
        d.set(Data("junk".utf8), forKey: SchoolList.key); XCTAssertEqual(SchoolList.read(d), [])
    }

    private let me = SyncAccount(host: "demo.schoology.com", userId: "4242"), key = PairingKey(), now = Date(timeIntervalSince1970: 1_800_000_000)
    private func problem(_ t: String, used: Set<UUID> = [], at: Date? = nil) -> SetupCode.Problem? { do { _ = try SetupCode(text: t, used: used, now: at ?? now); return nil } catch { return error as? SetupCode.Problem } }
    func testASetupCodeArrivesWhole() throws {
        let c = SetupCode(account: me, school: "Démo “High”", key: key, folder: "Nexus", now: now), back = try SetupCode(text: c.text, now: now); XCTAssertEqual(back, c); XCTAssertEqual(back.key, key)
        XCTAssertEqual(try SetupCode(text: " " + c.text.enumerated().map { $0.offset % 40 == 39 ? "\($0.element)\n" : "\($0.element)" }.joined(), now: now), c, "broken over lines by a message")
        XCTAssertNil(URL(string: c.text)?.host); XCTAssertNil(try SetupCode(text: SetupCode(account: me, school: "", key: nil, folder: nil, now: now).text, now: now).key)
    }
    func testBadSetupCodesAreRefused() {
        let c = SetupCode(account: me, school: "Demo", key: key, folder: nil, now: now), t = c.text
        XCTAssertEqual(problem("https://evil.com"), .notOne); XCTAssertEqual(problem(""), .notOne); XCTAssertEqual(problem(String(t.dropLast(3))), .damaged); XCTAssertEqual(problem(String(t.prefix(60))), .damaged); XCTAssertEqual(problem(String(repeating: t, count: 40)), .notOne)
        for i in stride(from: 14, to: t.count, by: 7) { var x = Array(t); x[i] = x[i] == "A" ? "B" : "A"; XCTAssertNotNil(problem(String(x)), "a letter changed at \(i)") }
        XCTAssertEqual(problem(t.replacingOccurrences(of: ":1:", with: ":2:")), .newer)
        XCTAssertNil(problem(t, at: now.addingTimeInterval(590))); XCTAssertEqual(problem(t, at: now.addingTimeInterval(800)), .expired); XCTAssertEqual(problem(t, at: now.addingTimeInterval(-3600)), .expired, "nor one from the future")
        XCTAssertEqual(problem(t, used: [c.id]), .used)
        XCTAssertEqual(problem(SetupCode(account: SyncAccount(host: "evil.com", userId: "1"), school: "x", key: nil, folder: nil, now: now).text), .damaged); XCTAssertEqual(problem(SetupCode(account: SyncAccount(host: "a.schoology.com", userId: "1 OR 1"), school: "x", key: nil, folder: nil, now: now).text), .damaged)
    }
    #if os(macOS)
    /// Drawn as Desk draws it, and read back from the picture.
    func testTheSquareCodeCanBeRead() throws {
        let c = SetupCode(account: me, school: String(repeating: "Long School ", count: 6), key: key, folder: "Nexus", now: now), f = CIFilter(name: "CIQRCodeGenerator")!
        f.setValue(Data(c.text.utf8), forKey: "inputMessage"); f.setValue("M", forKey: "inputCorrectionLevel"); let i = f.outputImage!.transformed(by: .init(scaleX: 6, y: 6))
        let found = CIDetector(ofType: CIDetectorTypeQRCode, context: nil)!.features(in: i.transformed(by: .init(translationX: 40, y: 40)).composited(over: CIImage(color: .white).cropped(to: i.extent.insetBy(dx: -40, dy: -40).offsetBy(dx: 40, dy: 40)))).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        XCTAssertEqual(try SetupCode(text: try XCTUnwrap(found.first), now: now), c)
    }
    #endif
}
