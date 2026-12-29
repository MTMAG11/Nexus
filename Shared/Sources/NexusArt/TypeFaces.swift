import SwiftUI
import CoreText
import NexusCore

/// The typefaces Nexus brings, the same files the extension reads (SIL Open Font License, `Type/OFL.txt`). A theme names one by its
/// key, never by a font name, so nothing unexpected can load. Each is opened the first time a look needs it.
public enum TypeFaces {
    static let files = ["pixel": "pixelify-sans", "display": "bricolage-grotesque", "tech": "space-grotesk", "soft": "nunito", "story": "fraunces"]
    nonisolated(unsafe) private static var opened: [String: CTFontDescriptor?] = [:]
    private static let lock = NSLock()

    /// Whether a theme's key names one of these. SwiftUI's `fontDesign` replaces such a face with the system's, so it is left out around them.
    public static func has(_ key: String) -> Bool { files[key] != nil }
    static func descriptor(_ key: String) -> CTFontDescriptor? {
        guard let file = files[key] else { return nil }
        lock.lock(); defer { lock.unlock() }
        if let had = opened[key] { return had }
        let u = Bundle.module.bundleURL, found = [Bundle.module.resourceURL ?? u, u].map { $0.appendingPathComponent("Type/\(file).ttf") }.first { FileManager.default.fileExists(atPath: $0.path) }
        let d = found.flatMap { CTFontManagerCreateFontDescriptorsFromURL($0 as CFURL) as? [CTFontDescriptor] }?.first
        opened[key] = .some(d); return d
    }
    /// The packaged typeface at a size and weight (100 to 900), or nil when the key is one the system provides.
    public static func ct(_ key: String, size: CGFloat, weight: Double) -> CTFont? {
        guard let d = descriptor(key) else { return nil }
        let axis = 0x7767_6874                                                      // 'wght'
        let v = CTFontDescriptorCreateCopyWithAttributes(d, [kCTFontVariationAttribute: [axis: key == "pixel" ? min(weight, 500) : weight]] as CFDictionary)
        return CTFontCreateWithFontDescriptor(v, size, nil)
    }
    public static func font(_ key: String, size: CGFloat, weight: Double) -> Font? { ct(key, size: size, weight: weight).map { Font($0) } }
}
