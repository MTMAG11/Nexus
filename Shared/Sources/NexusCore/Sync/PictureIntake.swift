#if canImport(ImageIO)
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Takes a picture of the student's into the library, the same way on every device: smaller, without what the camera noted about it, and a moving one still
/// moving. Most GIFs are larger than what may be kept, so they are made narrower, and only then given fewer frames; how long they last stays the same.
public enum PictureIntake {
    public enum Refused: Error, Equatable { case notAPicture, full }
    static let mostGIF = 2_000_000, widest = 1600, mostFrames = 600

    public static func dataURL(from raw: Data) -> String? {
        guard raw.count < 60_000_000, let s = CGImageSourceCreateWithData(raw as CFData, nil), CGImageSourceGetCount(s) > 0 else { return nil }
        if raw.starts(with: Array("GIF8".utf8)) {
            if raw.count < mostGIF { return "data:image/gif;base64," + raw.base64EncodedString() }
            if CGImageSourceGetCount(s) > 1, let g = shrunk(s) { return "data:image/gif;base64," + g.base64EncodedString() }
        }
        guard let i = picture(s, 0, widest), let j = encode(UTType.jpeg, 1, { CGImageDestinationAddImage($0, i, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary) }) else { return nil }
        return "data:image/jpeg;base64," + j.base64EncodedString()
    }
    /// Stores it and says what it is called. When there is no room, pictures that nothing shows any more make some; `inUse` are never touched.
    public static func keep(_ raw: Data, in folder: URL = AssetStore.assetsFolder, inUse: Set<String>) throws -> String {
        guard let u = dataURL(from: raw) else { throw Refused.notAPicture }
        var r = AssetStore.store(u, in: folder); if r == .full, AssetStore.makeRoom(for: u.utf8.count, in: folder, keeping: inUse) { r = AssetStore.store(u, in: folder) }
        switch r { case .stored, .already: return AssetStore.id(of: u); case .full: throw Refused.full; case .refused: throw Refused.notAPicture }
    }

    private static func picture(_ s: CGImageSource, _ n: Int, _ side: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(s, n, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side] as CFDictionary)
    }
    private static func encode(_ t: UTType, _ n: Int, _ body: (CGImageDestination) -> Void) -> Data? {
        let d = NSMutableData(); guard let to = CGImageDestinationCreateWithData(d, t.identifier as CFString, n, nil) else { return nil }
        body(to); return CGImageDestinationFinalize(to) ? d as Data : nil
    }
    private static func delay(_ s: CGImageSource, _ n: Int) -> Double {
        let g = (CGImageSourceCopyPropertiesAtIndex(s, n, nil) as? [CFString: Any])?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let d = g?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? g?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.1; return d < 0.02 ? 0.1 : d
    }
    private static func shrunk(_ s: CGImageSource) -> Data? {
        let count = min(CGImageSourceGetCount(s), mostFrames), delays = (0..<count).map { delay(s, $0) }
        for (side, step) in [(640, 1), (480, 1), (480, 2), (360, 2), (300, 3), (240, 4)] {
            let kept = Array(stride(from: 0, to: count, by: step))
            let out = encode(.gif, kept.count) { d in
                CGImageDestinationSetProperties(d, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
                for n in kept { autoreleasepool { if let i = picture(s, n, side) { CGImageDestinationAddImage(d, i, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delays[n..<min(n + step, count)].reduce(0, +)]] as CFDictionary) } } }
            }
            if let out, out.count < mostGIF { return out }
        }
        return nil
    }
}
#endif
