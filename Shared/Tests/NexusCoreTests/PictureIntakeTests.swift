#if canImport(ImageIO)
import XCTest
import ImageIO
import UniformTypeIdentifiers
@testable import NexusCore

final class PictureIntakeTests: XCTestCase {
    private func folder() -> URL { let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }
    /// Noise, which no GIF makes small.
    private func gif(_ side: Int, frames: Int, delay: Double) -> Data {
        let d = NSMutableData(), to = CGImageDestinationCreateWithData(d, UTType.gif.identifier as CFString, frames, nil)!; var seed: UInt32 = 7
        for _ in 0..<frames {
            let px = (0..<side * side * 4).map { n -> UInt8 in seed = seed &* 1_664_525 &+ 1_013_904_223; return n % 4 == 3 ? 255 : UInt8(seed >> 24) }
            let i = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: CGDataProvider(data: Data(px) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
            CGImageDestinationAddImage(to, i, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
        }
        CGImageDestinationFinalize(to); return d as Data
    }
    private func read(_ u: String) -> (frames: Int, seconds: Double) {
        let s = CGImageSourceCreateWithData(Data(base64Encoded: String(u[u.index(after: u.firstIndex(of: ",")!)...]))! as CFData, nil)!, n = CGImageSourceGetCount(s)
        return (n, (0..<n).reduce(0.0) { t, i in let g = (CGImageSourceCopyPropertiesAtIndex(s, i, nil) as! [CFString: Any])[kCGImagePropertyGIFDictionary] as? [CFString: Any]; return t + (g?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? 0) })
    }
    func testALargeGIFGoesOnMovingForAsLong() throws {
        let small = gif(40, frames: 3, delay: 0.1); XCTAssertEqual(PictureIntake.dataURL(from: small), "data:image/gif;base64," + small.base64EncodedString(), "a small one is left exactly as it is")
        let big = gif(700, frames: 12, delay: 0.1); XCTAssertGreaterThan(big.count, PictureIntake.mostGIF); let u = try XCTUnwrap(PictureIntake.dataURL(from: big)); XCTAssertTrue(u.hasPrefix("data:image/gif;")); XCTAssertTrue(AssetStore.isPicture(u))
        XCTAssertGreaterThan(read(u).frames, 1); XCTAssertEqual(read(u).seconds, 1.2, accuracy: 0.05); XCTAssertNil(PictureIntake.dataURL(from: Data("no picture".utf8)))
    }
    /// Room is made from what nothing shows, never from what something does, and not at all when it would not be enough.
    func testRoomIsMadeOnlyFromWhatNothingShows() throws {
        let f = folder(), old = Date().addingTimeInterval(-5 * 86_400); var ids: [String] = []
        for n in 0..<30 { let u = "data:image/gif;base64," + (Data("GIF89a\(n)-".utf8) + Data(count: 2_000_000)).base64EncodedString(); let r = AssetStore.store(u, in: f); if r == .full { break }; XCTAssertEqual(r, .stored); ids.append(AssetStore.id(of: u)); try FileManager.default.setAttributes([.modificationDate: old.addingTimeInterval(Double(n))], ofItemAtPath: f.appendingPathComponent(ids[n] + ".txt").path) }
        let new = "data:image/gif;base64," + (Data("GIF89a-new".utf8) + Data(count: 2_000_000)).base64EncodedString(); XCTAssertEqual(AssetStore.store(new, in: f), .full)
        XCTAssertFalse(AssetStore.makeRoom(for: new.utf8.count, in: f, keeping: Set(ids))); XCTAssertEqual(Set(AssetStore.ids(in: f)), Set(ids))
        let sent = "data:image/gif;base64," + Data("GIF89a-sent".utf8).base64EncodedString(); XCTAssertEqual(AssetStore.store(sent, in: f, owner: "someone"), .stored); try FileManager.default.setAttributes([.modificationDate: old.addingTimeInterval(-99)], ofItemAtPath: f.appendingPathComponent(AssetStore.id(of: sent) + ".txt").path)
        XCTAssertTrue(AssetStore.makeRoom(for: new.utf8.count, in: f, keeping: Set(ids.filter { $0 != ids[4] && $0 != ids[9] }))); XCTAssertEqual(AssetStore.store(new, in: f), .stored); let left = Set(AssetStore.ids(in: f))
        XCTAssertTrue(left.contains(AssetStore.id(of: sent)), "an account sent it"); XCTAssertFalse(left.contains(ids[4]), "the longest unused"); XCTAssertTrue(left.contains(ids[9]), "no more than was needed"); XCTAssertTrue(Set(ids).subtracting([ids[4]]).isSubset(of: left))
        try FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: f.appendingPathComponent(ids[9] + ".txt").path); XCTAssertFalse(AssetStore.makeRoom(for: new.utf8.count, in: f, keeping: Set(ids.filter { $0 != ids[9] })), "it came today")
    }
}
#endif
