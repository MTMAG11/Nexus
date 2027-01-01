import EventKit
import SwiftUI
import NexusCore

// Schoolwork in the student's own calendar, on the iPhone, the iPad and the Mac. docs/calendar.md, "From Nexus to your calendar".

/// Both ways out, Apple's and Google's, each with its own switch. One for each account of the app.
@MainActor @Observable public final class CalendarExports {
    public private(set) var version = 0
    @ObservationIgnored public private(set) var apple: CalendarExporter
    @ObservationIgnored public private(set) var google: GoogleExport
    @ObservationIgnored public let store: EKEventStore
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var here: @MainActor () -> (data: AppData, now: Date, calendar: Calendar) = { (AppData(), Date(), .current) }
    public init(_ store: EKEventStore) { self.store = store; let none: @MainActor () -> (data: AppData, now: Date, calendar: Calendar) = { (AppData(), Date(), .current) }; apple = CalendarExporter(file: nil, here: none) { _ in throw ShelfTrouble.gone }; google = GoogleExport(nil, file: nil, here: none) { _ in } }
    /// Those of the account that is open now.
    public func use(folder: URL?, google text: String?, here: @escaping @MainActor () -> (data: AppData, now: Date, calendar: Calendar), keep: @escaping @MainActor (String?) throws -> Void) {
        apple.close(); google.exporter.close(); self.here = here; let store = store
        apple = CalendarExporter(file: folder?.appendingPathComponent("export-apple.json"), here: here) { id in AppleShelf(store, id) }
        google = GoogleExport(text, file: folder?.appendingPathComponent("export-google.json"), here: here, keep: keep)
        apple.changed = { [weak self] in self?.version += 1 }; google.exporter.changed = { [weak self] in self?.version += 1 }; version += 1; if loop != nil { watch(true) }
    }
    public var isOn: Bool { _ = version; return apple.isOn || google.isOn }
    var courses: [Course] { here().data.courses.filter { !$0.archived && $0.hidden != true }.sorted { ($0.nickname ?? $0.name) < ($1.nickname ?? $1.name) } }
    /// Something in Nexus changed.
    public func touch() { apple.soon(); if google.isOn { google.exporter.soon() } }
    /// All of it now, and when it is done: for a short visit in the background.
    public func run() async { await apple.run(); if google.isOn { await google.exporter.run() } }
    /// True while the app is in front. The days go on without anything being changed.
    public func watch(_ on: Bool) {
        loop?.cancel(); loop = nil; guard on else { return }
        loop = Task { [weak self] in try? await Task.sleep(for: .seconds(4)); while !Task.isCancelled { await self?.run(); try? await Task.sleep(for: .seconds(900)) } }
    }
}

/// Parts of a form: both calendars, each on its own.
public struct CalendarExportParts: View {
    private var all: CalendarExports, ask: () async -> Void, settings: () -> Void
    @State private var page = GooglePage()
    @State private var busy = false
    @State private var said: String?
    /// `ask` asks the system for the calendars; `settings` opens its settings, where a no can be taken back.
    public init(_ all: CalendarExports, ask: @escaping () async -> Void, settings: @escaping () -> Void) { self.all = all; self.ask = ask; self.settings = settings }
    public var body: some View {
        let _ = all.version, a = all.apple, g = all.google
        Section {
            if a.isOn {
                Picker("Calendar", selection: Binding { a.calendarID ?? "" } set: { id in if let c = AppleShelf.choices(all.store).first(where: { $0.id == id }) { work { await a.start(c.id, title: c.title) } } }) {
                    let list = AppleShelf.choices(all.store); ForEach(list) { c in Text(c.account.isEmpty ? c.title : "\(c.title) (\(c.account))").tag(c.id) }
                    if let id = a.calendarID, !list.contains(where: { $0.id == id }) { Text(a.calendarTitle ?? "Calendar").tag(id) }
                }.disabled(busy).accessibilityIdentifier("export-apple-calendar")
                ExportChoices(all: all, x: a, name: "Apple Calendar") { out in _ = await a.stop(takeOut: out) }
            } else {
                Button(busy ? "One moment…" : "Add my schoolwork to Apple Calendar") { work { if !AppleShelf.isAllowed { await ask() }; if AppleShelf.isAllowed { let c = try AppleShelf.own(all.store); await a.start(c.id, title: c.title) } else { settings() } } }.disabled(busy).accessibilityIdentifier("export-apple-start")
            }
        } header: { Text("Nexus to Apple Calendar") } footer: { if !a.isOn { Text("Your deadlines show up in your own calendar and move when your teacher moves them. Nexus makes a calendar called Nexus for them, and never touches your other events.") } else if let l = a.last { Text("Updated \(l, format: .relative(presentation: .named)).") } }
        if GoogleApp.calendar != nil {
            Section {
                if g.isOn {
                    LabeledContent("Account", value: g.email ?? "Google")
                    if g.exporter.trouble?.contains("sign in again") == true { Button("Sign in again") { signIn() }.disabled(busy) }
                    ExportChoices(all: all, x: g.exporter, name: "Google Calendar") { out in try await g.leave(takeOut: out) }
                } else { Button(busy ? "Waiting for Google…" : "Add my schoolwork to Google Calendar") { signIn() }.disabled(busy).accessibilityIdentifier("export-google-start") }
            } header: { Text("Nexus to Google Calendar") } footer: { if !g.isOn { Text("Nexus makes its own calendar in your Google account. Google only lets it change that one, so your other events are safe.") } else if let l = g.exporter.last { Text("Updated \(l, format: .relative(presentation: .named)).") } }
        }
        if let said { Section { Text(said).font(.footnote).foregroundStyle(.secondary) } }
    }
    private func signIn() { work { try await all.google.signedIn(page.signIn(hint: all.google.email, for: .export), zone: TimeZone.current.identifier) } }
    private func work(_ body: @escaping () async throws -> Void) { busy = true; said = nil; Task { defer { busy = false }; do { try await body() } catch { said = (error as? StoreError)?.message ?? error.localizedDescription } } }
}

/// What goes there, and stopping.
private struct ExportChoices: View {
    var all: CalendarExports, x: CalendarExporter, name: String, stop: (Bool) async throws -> Void
    @State private var stops = false
    @State private var said: String?
    private func set(_ change: (inout CalendarExportSettings) -> Void) { var s = x.settings; change(&s); x.set(s) }
    var body: some View {
        let s = x.settings
        if let w = x.words { Text(w).font(.footnote).foregroundStyle(.secondary)
            if x.standing == .other { Button("Add from this device instead") { Task { await x.takeOver() } } }; if x.standing == .emptied { Button("Put it back") { Task { await x.takeOver() } } } }
        DisclosureGroup("What goes in") {
            ForEach(CalendarExportSettings.Kind.allCases, id: \.self) { k in Toggle(k.label, isOn: Binding { s.kinds.contains(k) } set: { on in set { if on { $0.kinds.insert(k) } else { $0.kinds.remove(k) } } }).accessibilityIdentifier("export-\(k.rawValue)") }
            Picker("Deadlines", selection: Binding { s.allDay } set: { v in set { $0.allDay = v } }) { Text("At their time").tag(false); Text("All day").tag(true) }
        }
        if !all.courses.isEmpty {
            DisclosureGroup("Classes") { ForEach(all.courses) { c in Toggle(c.nickname.flatMap { $0.isEmpty ? nil : $0 } ?? c.name, isOn: Binding { !s.without.contains(c.id) } set: { on in set { if on { $0.without.remove(c.id) } else { $0.without.insert(c.id) } } }) } }
        }
        if x.takenOut > 0, x.standing == .fine { Button("Put back \(x.takenOut) I deleted there") { Task { await x.takeOver() } } }
        Button("Stop adding to \(name)", role: .destructive) { stops = true }.accessibilityIdentifier("export-stop")
            .confirmationDialog("Stop adding to \(name)?", isPresented: $stops, titleVisibility: .visible) { Button("Take my schoolwork out", role: .destructive) { end(true) }; Button("Leave it there") { end(false) } } message: { Text("Your own events stay either way.") }
        if let said { Text(said).font(.footnote).foregroundStyle(.secondary) }
    }
    private func end(_ out: Bool) { Task { do { try await stop(out); said = nil } catch { said = (error as? StoreError)?.message ?? error.localizedDescription } } }
}
