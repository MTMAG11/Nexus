import SwiftUI
import NexusCore

// The student's Google Calendar beside the school's, on the iPhone, the iPad and the Mac. Apart from Google Drive in everything. On no screen before the owner's project may ask
// for calendars (`GoogleApp.calendar`, docs/calendar.md).

/// Google's calendars for a screen: says when to draw anew, and asks Google now and then while the app is in front.
@MainActor @Observable public final class GoogleDays {
    public private(set) var version = 0
    @ObservationIgnored public private(set) var all: GoogleCalendars
    @ObservationIgnored private var loop: Task<Void, Never>?
    public init(_ text: String? = nil, file: URL = FileManager.default.temporaryDirectory.appendingPathComponent("none"), keep: @escaping @MainActor (String?) throws -> Void = { _ in }) { all = GoogleCalendars(text, file: file, keep: keep); all.changed = { [weak self] in self?.version += 1 } }
    /// Those of another account of this app.
    public func use(_ text: String?, file: URL, keep: @escaping @MainActor (String?) throws -> Void) {
        all.close(); all = GoogleCalendars(text, file: file, keep: keep); all.changed = { [weak self] in self?.version += 1 }; version += 1; if loop != nil { watch(true) }
    }
    public var isOn: Bool { _ = version; return GoogleApp.calendar != nil && all.isOn }
    public func events(from: Date, to: Date) -> [ExternalEvent] { isOn ? all.events(from: from, to: to) : [] }
    /// The page of an event at Google, where it can be changed.
    public func page(_ id: String, near: Date) -> URL? { events(from: near.addingTimeInterval(-172_800), to: near.addingTimeInterval(172_800)).first { $0.id == id }?.link.flatMap(URL.init(string:)) }
    /// True while the app is in front.
    public func watch(_ on: Bool) {
        loop?.cancel(); loop = nil; guard on else { return }
        loop = Task { [weak self] in while !Task.isCancelled { if let s = self, s.isOn { await s.all.refresh() }; try? await Task.sleep(for: .seconds(GoogleCalendars.pace)) } }
    }
}

/// Parts of a form: signing in, which calendars are shown, and stopping.
public struct GoogleCalendarParts: View {
    private var days: GoogleDays
    @State private var page = GooglePage()
    @State private var busy = false
    @State private var said: String?
    @State private var stops = false
    public init(_ days: GoogleDays) { self.days = days }
    public var body: some View {
        if GoogleApp.calendar != nil {
            let g = days.all, _ = days.version
            Section {
                if g.isOn {
                    ForEach(g.sources) { s in
                        Toggle(isOn: Binding { g.chosen.contains(s.id) } set: { on in var c = g.chosen; if on { c.insert(s.id) } else { c.remove(s.id) }; g.choose(c) }) {
                            HStack(spacing: 10) { Circle().fill(Self.color(s.colorHex)).frame(width: 10, height: 10).accessibilityHidden(true); Text(s.title) }
                        }.accessibilityIdentifier("google-calendar-\(s.title)")
                    }
                    if let w = g.words { Text(w).font(.footnote).foregroundStyle(.secondary) }
                    if g.trouble == .signedOut || g.trouble == .school { Button("Sign in again") { signIn() }.disabled(busy) }
                    Button("Stop showing Google Calendar", role: .destructive) { stops = true }.accessibilityIdentifier("google-calendar-stop")
                } else { Button(busy ? "Waiting for Google…" : "Show my Google Calendar") { signIn() }.disabled(busy).accessibilityIdentifier("google-calendar-start") }
                if let said { Text(said).font(.footnote).foregroundStyle(.secondary) }
            } header: { Text(g.email.map { "Google Calendar, \($0)" } ?? "Google Calendar") } footer: {
                Text(g.isOn ? "Nexus can only read these. They stay on this device, so your other devices have their own switch." : "Your Google events beside your classes and deadlines. Nexus can only read them, and it can be a different Google account than the one you sync with.")
            }
            .confirmationDialog("Stop showing Google Calendar?", isPresented: $stops, titleVisibility: .visible) { Button("Stop showing it", role: .destructive) { do { try g.leave(); said = nil } catch { said = error.localizedDescription } } } message: { Text("Nothing in your Google Calendar changes.") }
        }
    }
    private static func color(_ h: String) -> Color { let n = Int(h.dropFirst(), radix: 16) ?? 0x8B8D98; return Color(red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255) }
    private func signIn() {
        busy = true; said = nil
        Task { defer { busy = false }; do { try await days.all.signedIn(page.signIn(hint: days.all.email, for: .calendar)) } catch { said = (error as? StoreError)?.message ?? "Google Calendar couldn’t be reached. Try again." } }
    }
}
