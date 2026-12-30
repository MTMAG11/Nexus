#if os(macOS)
import AppKit
import NexusCore
import SwiftUI

/// Newer versions of the Mac app. Nothing is replaced behind anybody's back: the file is loaded, held against what was signed, and shown (docs/updates.md).
@MainActor @Observable public final class DeskUpdates {
    public static let shared = DeskUpdates()
    public private(set) var book = UpdateBook()
    public private(set) var busy = false
    public private(set) var problem: String?
    public private(set) var file: URL?
    @ObservationIgnored private var home: URL?
    public var isOpen: Bool { ServicePlace.service != nil && !Updates.key(for: ServicePlace.service).isEmpty }
    public var release: Release? { book.release.flatMap { $0.build > build ? $0 : nil } }
    public var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
    private var build: Int { Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0 }
    private var system: String { let v = ProcessInfo.processInfo.operatingSystemVersion; return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)" }
    /// At the start, and when the settings are opened. Asks once a day at most, and stays silent when that fails.
    public func begin(_ home: URL) async { self.home = home; guard isOpen else { return }; book = .read(home); if book.isDue() { await look(); problem = nil } }
    public func look() async {
        guard let home, let s = ServicePlace.service, !busy else { return }; busy = true; problem = nil; defer { busy = false }
        do { book = try await Updates.check(at: s, product: "desk", build: build, system: system, home: home) } catch { problem = ServicePlace.say(error) }
    }
    func set(_ f: (inout UpdateBook) -> Void) { guard let home else { return }; f(&book); try? book.save(home) }
    func load() async {
        guard let home, let r = release, !busy else { return }; busy = true; problem = nil; defer { busy = false }
        do { let u = try await Updates.load(r, to: home.appendingPathComponent("Update")); file = u; NSWorkspace.shared.activateFileViewerSelecting([u]) } catch { problem = ServicePlace.say(error) }
    }
}

public struct UpdateSection: View {
    private let updates = DeskUpdates.shared
    public init() {}
    public var body: some View {
        if updates.isOpen {
            Section("Updates") {
                if let r = updates.release {
                    LabeledContent("Nexus Desk \(r.version)") { Button(updates.file == nil ? "Download" : "Show in Finder") { Task { await updates.load() } }.disabled(updates.busy) }
                    if let n = r.notes, !n.isEmpty { Text(n.map { "• " + $0 }.joined(separator: "\n")).font(.callout).foregroundStyle(.secondary) }
                    if updates.file != nil { Text("Downloaded and checked. Quit Nexus Desk, open the file and move the new copy to Applications. Your data stays where it is.").font(.callout) }
                } else {
                    LabeledContent(updates.book.isHeld ? "This version was taken back. A repaired one is on its way." : "Nexus Desk \(updates.version) is up to date") { Button("Check Now") { Task { await updates.look() } }.disabled(updates.busy) }
                }
                if let p = updates.problem { Label(p, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
                Toggle("Check once a day", isOn: Binding(get: { updates.book.automatic }, set: { v in updates.set { $0.automatic = v } }))
                Toggle("Try new versions early", isOn: Binding(get: { updates.book.beta }, set: { v in updates.set { $0.beta = v; $0.release = nil; $0.checked = nil }; Task { await updates.look() } }))
            }
        }
    }
}
#endif
