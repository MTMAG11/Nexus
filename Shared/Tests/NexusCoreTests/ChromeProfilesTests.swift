import XCTest
@testable import NexusCore

final class ChromeProfilesTests: XCTestCase {
    func state(_ cache: String) -> Data { Data("{\"profile\":{\"info_cache\":\(cache),\"last_used\":\"Default\"}}".utf8) }

    lazy var two = ChromeProfiles.parse(localState: state("""
    {"Default":{"name":"Home","gaia_id":"","gaia_name":""},
     "Profile 1":{"name":"School","gaia_id":"123","gaia_name":"Sam Student","user_name":"sam@example.edu"}}
    """))

    func testListsNamesAndKeepsNoAccountIdOrAddress() {
        XCTAssertEqual(two.map(\.name), ["Home", "School"])
        XCTAssertEqual(two[1].directory, "Profile 1")
        XCTAssertNotEqual(two[1].account, "123")
        XCTAssertEqual(two[1].account?.count, 64)
        XCTAssertNil(two[1].detail)
        XCTAssertFalse("\(two)".contains("sam@example.edu"))
    }

    func testSameNamesAreToldApart() {
        let list = ChromeProfiles.parse(localState: state(#"{"Default":{"name":"Me"},"Profile 2":{"name":"Me","gaia_name":"Sam"}}"#))
        XCTAssertEqual(Set(list.map(\.title)), ["Me (Default)", "Me (Sam)"])
    }

    func testUnusableEntriesAndDamagedFilesAreIgnored() {
        let list = ChromeProfiles.parse(localState: state(#"{"../x":{"name":"a"},"-flag":{"name":"b"},"Guest Profile":{"name":"c"},"Profile 3":{"name":"d","is_ephemeral":true},"Profile 4":{"name":""}}"#))
        XCTAssertEqual(list, [])
        XCTAssertEqual(ChromeProfiles.parse(localState: Data("not json".utf8)), [])
        XCTAssertEqual(ChromeProfiles.parse(localState: Data("{}".utf8)), [])
    }

    func testRenamedSignedInProfileIsStillTheSameOne() {
        let chosen = ChromeSelection(two[1])
        var renamed = two; renamed[1].name = "Year 11"
        XCTAssertEqual(ChromeProfiles.resolve(chosen, in: renamed), .ready(renamed[1]))
    }

    func testDeletedReusedOrSignedOutProfilesAreNeverAssumed() {
        let chosen = ChromeSelection(two[1])
        XCTAssertEqual(ChromeProfiles.resolve(chosen, in: [two[0]]), .missing)
        var other = two[1]; other.account = "someone else"
        XCTAssertEqual(ChromeProfiles.resolve(chosen, in: [other]), .changed(other))
        other.account = nil
        XCTAssertEqual(ChromeProfiles.resolve(chosen, in: [other]), .changed(other))
        // Not signed in: the name is all there is, so a rename asks.
        let home = ChromeSelection(two[0])
        var renamed = two[0]; renamed.name = "Parents"
        XCTAssertEqual(ChromeProfiles.resolve(home, in: [renamed]), .changed(renamed))
    }

    func testOnlyWebAddressesAreRoutedAndTheArgumentsNameTheFolder() {
        XCTAssertTrue(ChromeProfiles.routes(URL(string: "https://school.schoology.com/assignment/1")!))
        for other in ["file:///tmp/x.html", "mailto:a@example.com", "javascript:alert(1)"] { XCTAssertFalse(ChromeProfiles.routes(URL(string: other)!), other) }
        XCTAssertEqual(ChromeProfiles.arguments(directory: "Profile 1", url: URL(string: "https://example.com/a?b=1")!),
                       ["--profile-directory=Profile 1", "https://example.com/a?b=1"])
    }
}
