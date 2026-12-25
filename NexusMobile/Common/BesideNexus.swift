import Foundation
import NexusCore

/// The extension where it runs beside Nexus and not inside it: in Safari, and in Nexus for Schoology. It is answered from the copy Nexus leaves here and
/// what it says is queued for Nexus (`ExtensionShelf`); nothing else is reachable. Without Nexus, or without a folder for both, the extension is told that
/// nobody is there and works by itself, as it always did.
enum BesideNexus {
    private static let one = NSLock()                                // where pictures lie is told to the whole process
    static let nobody: [String: Any] = ["ok": false, "error": "Nexus is not on this phone."]
    static func answer(_ asked: Any?) -> [String: Any] {
        one.lock(); defer { one.unlock() }
        var lab = LabHost(); AppPaths.productName = "Nexus"
        guard let asked, JSONSerialization.isValidJSONObject(asked), let raw = try? JSONSerialization.data(withJSONObject: asked),
              let shelf = ExtensionShelf(group: Bundle.main.object(forInfoDictionaryKey: "NexusGroup") as? String, part: Bundle.main.object(forInfoDictionaryKey: "NexusPart") as? String),
              let out = try? JSONEncoder().encode(shelf.answer(lab.seen(raw))), let o = try? JSONSerialization.jsonObject(with: lab.said(out)) as? [String: Any] else { return nobody }
        return o
    }
}
