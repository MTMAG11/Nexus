import AppIntents
import SwiftUI
import WidgetKit
import NexusCore

// What only a Mac's widgets need; the widgets themselves are in Shared/Widgets, the same as on iPhone.

extension Color {
    init(hex: String) {
        let v = UInt64(hex.drop { $0 == "#" }.prefix(6), radix: 16) ?? 0x808080
        self.init(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
}
extension Glance {
    /// The one folder this extension may read, beside Desk's data and not the data itself. Its own home is a sandbox, so the student's is asked for.
    static var macFolder: URL? {
        guard let home = getpwuid(getuid())?.pointee.pw_dir, let name = Bundle.main.object(forInfoDictionaryKey: "NexusData") as? String else { return nil }
        return URL(fileURLWithPath: String(cString: home)).appendingPathComponent("Library/Application Support/\(name)/Glance", isDirectory: true)
    }
}
/// A tick on a widget. The widget cannot change the student's data: it leaves a note, and Desk files it.
struct TickWork: AppIntent {
    static var title: LocalizedStringResource = "Mark done"; static var isDiscoverable = false
    @Parameter(title: "Work") var work: String
    init() {}; init(work: String) { self.work = work }
    func perform() async throws -> some IntentResult { if let f = Glance.macFolder { try Glance.leaveTick(work, f) }; return .result() }
}
