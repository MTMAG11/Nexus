import XCTest
import NexusCore
@testable import NexusArt

final class ArtFilesTests: XCTestCase {
    func testEveryArtworkHasItsFilmAndBothStills() {
        for a in ArtLibrary.all { for k in [ArtFiles.Kind.film, .still, .wide] { XCTAssertNotNil(ArtFiles.url(a.name, k), a.name + k.rawValue) } }
        XCTAssertNil(ArtFiles.url("../secret", .still)); XCTAssertNil(ArtFiles.url("nothing-here", .still))
    }
    /// A whole library asked for at once, as a grid does: every picture arrives, and nothing waits for ever.
    func testAWholeLibraryAskedForAtOnceArrives() {
        let all = expectation(description: "all"); all.expectedFulfillmentCount = ArtLibrary.all.count * 2
        for a in ArtLibrary.all { for k in [ArtFiles.Kind.still, .wide] { Task { let i = await ArtStills.load(a.name, k); XCTAssertNotNil(i, a.name); all.fulfill() } } }
        wait(for: [all], timeout: 40)
    }
}
