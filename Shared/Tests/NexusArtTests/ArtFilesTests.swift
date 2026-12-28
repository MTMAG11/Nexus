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
    #if canImport(AppKit)
    /// A gallery can hold more moving pictures than a device can decode. Only so many play, and one that waited starts when another stops.
    @MainActor func testOnlySoManyFilmsPlayAtOnceAndTheNextTakesTheFreePlace() throws {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 400), styleMask: [], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
        let before = ArtSurface.playing, art = ArtLibrary.all, views = (0..<(ArtSurface.most + 3)).map { _ in ArtSurface(frame: NSRect(x: 0, y: 0, width: 50, height: 20)) }
        for (i, v) in views.enumerated() { w.contentView!.addSubview(v); v.show(art[i % art.count].name, nil, plays: true, focus: ArtFocus()) }
        XCTAssertEqual(ArtSurface.playing, ArtSurface.most)
        views[0].show(art[0].name, nil, plays: false, focus: ArtFocus()); XCTAssertEqual(ArtSurface.playing, ArtSurface.most, "one that waited took its place")
        for (i, v) in views.enumerated() { v.show(art[i % art.count].name, nil, plays: false, focus: ArtFocus()) }
        XCTAssertEqual(ArtSurface.playing, before, "all stopped"); w.close()
    }
    #endif
}
