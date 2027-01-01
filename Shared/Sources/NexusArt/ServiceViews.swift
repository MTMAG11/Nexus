import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import NexusCore
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// What the iPhone, the iPad and the Mac show of the optional Nexus service: the account, feedback, and what others published. Written as parts of a form, so that each app's
// own settings, colors and type carry them. None of it appears before the service has an address (`NexusService.home`, or a test address typed in here).

public enum ServicePlace {
    private static let key = "serviceAddress"
    /// The test address, in the private beta.
    public static var typed: String { get { UserDefaults.standard.string(forKey: key) ?? "" } set { let t = newValue.trimmingCharacters(in: .whitespacesAndNewlines); if t.isEmpty { UserDefaults.standard.removeObject(forKey: key) } else { UserDefaults.standard.set(t, forKey: key) } } }
    static var address: String { ProcessInfo.processInfo.environment["NEXUS_SERVICE"] ?? typed }
    public static var service: NexusService? { NexusService(address) }
    static func say(_ e: Error) -> String { (e as? StoreError)?.message ?? e.localizedDescription }
    @MainActor static func copy(_ t: String, until: Date? = nil) {
        #if canImport(UIKit)
        UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: t]], options: until.map { [.expirationDate: $0] } ?? [:])
        #else
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(t, forType: .string)
        #endif
    }
}

private struct OnAccent: EnvironmentKey { static let defaultValue: Color? = nil }
public extension EnvironmentValues {
    /// What is written on the accent, when the app's theme says.
    var onAccent: Color? { get { self[OnAccent.self] } set { self[OnAccent.self] = newValue } }
}
/// The same in a row, as wide as its words.
struct SmallMainButton: View {
    @Environment(\.onAccent) private var ink
    var title: String, act: () -> Void
    init(_ t: String, _ act: @escaping () -> Void) { title = t; self.act = act }
    var body: some View { Button(action: act) { if let ink { Text(title).foregroundStyle(ink) } else { Text(title) } }.buttonStyle(.borderedProminent) }
}
/// The one button that matters on a sheet.
struct MainButton: View {
    @Environment(\.onAccent) private var ink
    var title: String, act: () -> Void
    init(_ t: String, _ act: @escaping () -> Void) { title = t; self.act = act }
    var body: some View { Button(action: act) { if let ink { label.foregroundStyle(ink) } else { label } }.buttonStyle(.borderedProminent) }
    private var label: some View { Text(title).frame(maxWidth: .infinity, minHeight: 30) }
}

/// What an app tells the account's part of its settings, and does for it.
@MainActor public struct AccountDoor {
    public var account: NexusAccount?, name: String, kind: String, status: String, isTrouble: Bool
    /// What the devices share through now, when it is not an account.
    public var other: String?
    /// What has to be done first, if anything.
    public var first: String?
    public var enter: (NexusAccount) async throws -> Void, leave: () async throws -> Void, now: () async -> Void
    /// Changes the account's key with the recovery code; every other device is out then.
    public var newKeys: (String) async throws -> Void
    /// The camera, on a device that has one: a view that hands over what it read.
    public var scanner: ((@escaping (String) -> Void) -> AnyView)?
    public init(account: NexusAccount?, name: String, kind: String, status: String, isTrouble: Bool, other: String?, first: String?, enter: @escaping (NexusAccount) async throws -> Void, leave: @escaping () async throws -> Void, now: @escaping () async -> Void, newKeys: @escaping (String) async throws -> Void) {
        self.account = account; self.name = name; self.kind = kind; self.status = status; self.isTrouble = isTrouble; self.other = other; self.first = first; self.enter = enter; self.leave = leave; self.now = now; self.newKeys = newKeys
    }
}

/// What is shown over the settings: a recovery code, or a code for one more device. It belongs to the screen, not to a part of the form, because that part is another one
/// as soon as there is an account, and what it showed would go with it.
@MainActor @Observable public final class AccountCards {
    struct Shown: Identifiable { var id: String { code }; var code: String, isNew: Bool }
    struct Link: Identifiable { var id: String { text }; var text: String, until: Date }
    var recovery: Shown?
    /// Called once the student said that they kept the code.
    var seen: () -> Void = {}
    var link: Link?
    public init() {}
}
public extension View {
    func accountCards(_ c: AccountCards) -> some View {
        @Bindable var c = c
        return sheet(item: $c.recovery, onDismiss: { c.seen(); c.seen = {} }) { RecoveryCode(code: $0.code, isNew: $0.isNew) }.background { Color.clear.sheet(item: $c.link) { LinkCode(text: $0.text, until: $0.until) } }
    }
}

/// What everybody should know now, such as sync being slow for an hour. Nothing nearly always.
struct ServiceNotices: View {
    var product: String
    @State private var all: [ServiceNotice] = []
    var body: some View {
        Section { ForEach(all) { n in Label { VStack(alignment: .leading, spacing: 2) { Text(n.title); if !n.text.isEmpty { Text(n.text).font(.footnote).foregroundStyle(.secondary) } } } icon: { Image(systemName: n.level == "info" ? "info.circle" : "exclamationmark.triangle") } } }
            .task { if let s = ServicePlace.service { all = (try? await ServiceNotice.now(at: s, product: product == "mac" ? "desk" : ["iphone", "ipad"].contains(product) ? "mobile" : product)) ?? [] } }
    }
}
/// The parts of a form for the Nexus account: nothing yet, or the devices in it.
public struct AccountSections: View {
    var door: AccountDoor, cards: AccountCards
    @State private var code = ""
    @State private var problem: String?
    @State private var busy = false
    @State private var devices: [NexusAccount.Member] = []
    @State private var room = ""
    @State private var asks: Ask?
    @State private var naming = false
    @State private var named = ""
    @State private var scanning = false
    @State private var switching: (() -> Void)?
    @State private var proving: ((String) async throws -> Void)?
    @State private var proof = ""
    private enum Ask: Identifiable { case remove(NexusAccount.Member), renew, keys, leave, erase; var id: String { switch self { case .remove(let m): m.id; case .renew: "renew"; case .keys: "keys"; case .leave: "leave"; case .erase: "erase" } } }
    public init(_ door: AccountDoor, cards: AccountCards) { self.door = door; self.cards = cards }
    public var body: some View { ServiceNotices(product: door.kind); if let a = door.account { inside(a) } else { outside } }
    /// What the service only does for somebody who has the recovery code: it is asked for when it is needed, and holds for ten minutes.
    private func sure(_ a: NexusAccount, _ work: @escaping () async throws -> Void) { run { do { try await work() } catch where NexusAccount.needsCode(error) { proof = ""; proving = { try await a.prove($0); try await work() } } } }
    private func run(_ work: @escaping () async throws -> Void) { problem = nil; busy = true; Task { do { try await work() } catch { problem = ServicePlace.say(error) }; busy = false } }

    @ViewBuilder private var outside: some View {
        Section {
            if let f = door.first { Text(f) } else {
                Button("Make an account") { changing { guard let s = ServicePlace.service else { throw StoreError("There is no Nexus service yet.") }; let r = try await NexusAccount.make(at: s, name: door.name, kind: door.kind); do { try await door.enter(r.account) } catch { try? await r.account.erase(); throw error }; cards.recovery = .init(code: r.code, isNew: true); await door.now() } }.disabled(busy).accessibilityIdentifier("account-make")
                TextField("Code", text: $code, prompt: Text("Device or recovery code"), axis: .vertical).lineLimit(1...4).font(.system(.footnote, design: .monospaced)).autocorrectionDisabled().accessibilityIdentifier("account-code")
                    #if canImport(UIKit)
                    .textInputAutocapitalization(.never)
                    #endif
                if let eye = door.scanner { Button("Scan a code") { scanning = true }.accessibilityIdentifier("account-scan").sheet(isPresented: $scanning) { NavigationStack { eye { t in guard scanning, NexusAccount.isLink(t) else { return }; scanning = false; code = t; changing(use) }.ignoresSafeArea(edges: .bottom).navigationTitle("Point at the code").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { scanning = false } } } } } }
                Button("Use this code") { changing(use) }.disabled(busy || code.trimmingCharacters(in: .whitespaces).count < 20).accessibilityIdentifier("account-use")
            }
            if let problem { Text(problem).foregroundStyle(.red).accessibilityIdentifier("account-problem") }
        } header: { Text("Nexus account") } footer: { Text("Keeps your tasks, schedule and looks the same on all your devices. No name, email or password, and only your devices can read it.") }
        .confirmationDialog("Share through the account from now on?", isPresented: Binding { switching != nil } set: { if !$0 { switching = nil } }, titleVisibility: .visible) { Button("Use the account") { switching?(); switching = nil } } message: { Text("It takes the place of “\(door.other ?? "")”. Nothing here is lost. Your other devices need the account too.") }
    }
    private func changing(_ work: @escaping () async throws -> Void) { if door.other != nil { switching = { run(work) } } else { run(work) } }
    private func use() async throws {
        let t = code.trimmingCharacters(in: .whitespacesAndNewlines), a: NexusAccount
        if NexusAccount.isLink(t) { a = try await NexusAccount.join(t, at: ServicePlace.address, name: door.name, kind: door.kind) }
        else { guard let s = ServicePlace.service else { throw StoreError("There is no Nexus service yet.") }; a = try await NexusAccount.recover(t, at: s, name: door.name, kind: door.kind) }
        do { try await door.enter(a) } catch { try? await a.leave(); throw error }; code = ""; await door.now()
    }

    @ViewBuilder private func inside(_ a: NexusAccount) -> some View {
        Section {
            Text(door.status).foregroundStyle(door.isTrouble ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)).accessibilityIdentifier("account-status")
            ForEach(devices) { m in
                HStack { Image(systemName: Self.symbol(m.kind)).accessibilityHidden(true); VStack(alignment: .leading, spacing: 1) { Text(m.name.isEmpty ? "A device" : m.name); Text(m.isMe ? "This device" : Self.last(m.seen)).font(.footnote).foregroundStyle(.secondary) }; Spacer()
                    if m.isMe { Button("Rename") { named = m.name; naming = true }.buttonStyle(.borderless).accessibilityIdentifier("account-rename")
                        .alert("Name this device", isPresented: $naming) { TextField("Name", text: $named); Button("Cancel", role: .cancel) {}; Button("Save") { let n = named.trimmingCharacters(in: .whitespaces); if !n.isEmpty { run { try await a.rename(n); await look(a) } } } } }
                    if !m.isMe { Button("Remove", role: .destructive) { asks = .remove(m) }.buttonStyle(.borderless).accessibilityLabel("Remove \(m.name)") } }
            }
            Button("Add a device") { sure(a) { let l = try await a.linkCode(); cards.link = .init(text: l.text, until: l.until) } }.accessibilityIdentifier("account-add")
            Button("Sync now") { run { await door.now(); await look(a) } }.disabled(busy).accessibilityIdentifier("account-now")
            if let problem { Text(problem).foregroundStyle(.red).accessibilityIdentifier("account-problem") }
        } header: { Text("Your devices") } footer: { if !room.isEmpty { Text(room) } }
        .task(id: a.device) { await look(a) }
        Section("Nexus account") {
            Button("New recovery code") { asks = .renew }.accessibilityIdentifier("account-renew")
                .alert("Your recovery code", isPresented: Binding { proving != nil } set: { if !$0 { proving = nil } }) {
                    TextField("Recovery code", text: $proof).autocorrectionDisabled(); Button("Cancel", role: .cancel) {}
                    Button("Continue") { let t = proof, work = proving; proof = ""; run { try await work?(t) } }
                } message: { Text("Only somebody who has it may do this.") }
            Button("Change the keys") { proof = ""; asks = .keys }.accessibilityIdentifier("account-keys")
            Button("Leave on this device") { asks = .leave }.accessibilityIdentifier("account-leave")
            Button("Delete the account", role: .destructive) { asks = .erase }.accessibilityIdentifier("account-erase")
        }
        PublishedSection(a)
        .confirmationDialog(title, isPresented: Binding { asks != nil } set: { if !$0 { asks = nil } }, titleVisibility: .visible, presenting: asks) { q in
            switch q {
            case .remove(let m): Button("Remove", role: .destructive) { sure(a) { try await a.remove(m.id); await look(a) } }
            case .renew: Button("Make a new one") { sure(a) { cards.recovery = .init(code: try await a.newRecoveryCode(), isNew: false) } }
            case .keys: Button("Change the keys") { proof = ""; proving = { try await door.newKeys($0) } }
            case .leave: Button("Leave") { run { try? await a.leave(); try await door.leave() } }
            case .erase: Button("Delete", role: .destructive) { sure(a) { try await a.erase(); try await door.leave() } }
            }
        } message: { q in
            switch q {
            case .remove: Text("It gets nothing new from then on. What it already has stays on it.")
            case .renew: Text("The one you have now stops working.")
            case .keys: Text("For a device that was lost or stolen. Every other device is taken off and needs a new code. The recovery code stays the same.")
            case .leave: Text("Everything here stays, and your other devices go on.")
            case .erase: Text("The sealed copy and everything you published are deleted. What is on your devices stays on them. This cannot be undone.")
            }
        }
    }
    private var title: String { switch asks { case .remove(let m): "Remove “\(m.name)”?"; case .renew: "Make a new recovery code?"; case .keys: "Change the keys of the account?"; case .leave: "Leave the account on this device?"; case .erase: "Delete your Nexus account?"; case nil: "" } }
    private func look(_ a: NexusAccount) async {
        do { let r = try await a.members(); devices = r.devices.sorted { $0.isMe && !$1.isMe }; room = "\(max(0.1, Double(r.bytes) / 1e6).formatted(.number.precision(.fractionLength(1)))) MB of \(r.limit / 1_000_000) MB used." }
        catch let e as NexusService.Refused where ["signed-out", "stale"].contains(e.code) { try? await door.leave(); problem = e.code == "stale" ? e.message : "This device was taken off the account on another device. Everything here stayed." } catch { problem = ServicePlace.say(error) }
    }
    private static func last(_ day: String) -> String { let d = LocalDate(day), t = LocalDate(Date(), zone: TimeZone(identifier: "UTC")!); guard let d else { return "" }; return d >= t ? "Used today" : d.adding(days: 1) == t ? "Used yesterday" : "Last used \(d.instant(minute: 720, in: .current).formatted(.dateTime.month(.abbreviated).day()))" }
    static func symbol(_ kind: String) -> String { ["mac": "macbook", "iphone": "iphone", "ipad": "ipad", "extension": "globe", "windows": "pc", "android": "candybarphone"][kind] ?? "display" }
}

/// Shown once. Nobody has it afterwards but the student.
private struct RecoveryCode: View {
    var code: String, isNew: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var kept = false
    @State private var copied = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Your recovery code").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text("\(isNew ? "" : "This is a new one, and the old one doesn’t work any more. ")You need it if you lose all your devices. We don’t have it and can’t send it to you again, so keep it somewhere safe.").fixedSize(horizontal: false, vertical: true)
            Text(code).font(.system(.title3, design: .monospaced)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).padding(14).frame(maxWidth: .infinity, alignment: .leading).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10)).privacySensitive().accessibilityIdentifier("recovery-code")
            HStack { Button(copied ? "Copied" : "Copy") { ServicePlace.copy(code); copied = true }; ShareLink("Save or print", item: "Nexus recovery code\n\n\(code)\n\nIt gets your Nexus things back if you lose all your devices. Keep it to yourself.") }.buttonStyle(.bordered)
            Toggle("I have kept this code", isOn: $kept).accessibilityIdentifier("recovery-kept")
            MainButton("Done") { dismiss() }.disabled(!kept).accessibilityIdentifier("recovery-done")
        }
        .padding(24).presentationDetents([.fraction(0.66), .large]).interactiveDismissDisabled(!kept)
        #if os(macOS)
        .frame(width: 440)
        #endif
    }
}
private struct LinkCode: View {
    var text: String, until: Date
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text("Add a device").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                TimelineView(.periodic(from: .now, by: 1)) { t in
                    let left = Int(max(0, until.timeIntervalSince(t.date)))
                    if left > 0 {
                        VStack(spacing: 12) {
                            if let i = SetupCode.square(text) { Image(decorative: i, scale: 1).interpolation(.none).resizable().scaledToFit().frame(maxWidth: 260).padding(12).background(.white, in: RoundedRectangle(cornerRadius: 12)).accessibilityElement().accessibilityLabel("Code for one device. Copy it below instead of scanning.") }
                            Text("Works once, for \(left / 60):\(String(format: "%02d", left % 60)).").monospacedDigit().foregroundStyle(.secondary)
                            Button(copied ? "Copied" : "Copy the code") { ServicePlace.copy(text, until: until); copied = true }.buttonStyle(.bordered).accessibilityIdentifier("link-copy")
                        }
                    } else { Text("This code has expired. Close this and make another.") }
                }
                Text("On the other device open Settings, then Devices, and scan or paste it. Whoever has it can read what your devices share, so give it to nobody.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }.padding(24).frame(maxWidth: .infinity)
        }.privacySensitive()
        #if os(macOS)
        .frame(width: 400, height: 520)
        #endif
    }
}

/// Where the service is being tried out. Leaves when it is public.
public struct ServiceAddressSection: View {
    @State private var typed = ServicePlace.typed
    @State private var said = ""
    var changed: () -> Void
    public init(changed: @escaping () -> Void = {}) { self.changed = changed }
    public var body: some View {
        Section {
            TextField("https://", text: $typed).autocorrectionDisabled().accessibilityIdentifier("service-address")
                #if canImport(UIKit)
                .textInputAutocapitalization(.never).keyboardType(.URL)
                #endif
            Button("Use this address") { ServicePlace.typed = typed; Task { if typed.isEmpty { said = "Removed." } else if let s = NexusService(typed) { do { _ = try await s.ask("GET", "/v1/health"); said = "Connected." } catch { said = ServicePlace.say(error) } } else { said = "That is not an address that can be used." }; changed() } }.accessibilityIdentifier("service-use")
            if !said.isEmpty { Text(said).foregroundStyle(.secondary) }
        } header: { Text("Test service") } footer: { Text("Only for trying out accounts, feedback and the gallery before they open.") }
    }
}

// MARK: - Feedback

public struct FeedbackForm: View {
    @State private var note: Feedback
    @State private var facts = true
    @State private var picked: [PhotosPickerItem] = []
    @State private var problem: String?
    @State private var busy = false
    @State private var sent: [Feedback.Sent] = []
    @State private var thanks = false
    @FocusState private var writing: Bool
    private let home: URL
    public init(_ note: Feedback, home: URL) { _note = State(initialValue: note); self.home = home }
    public var body: some View {
        Form {
            ServiceNotices(product: note.product)
            Section {
                Picker("About", selection: $note.kind) { ForEach(Feedback.Kind.allCases) { Text($0.title).tag($0) } }
                TextField("What happened, or what would you like?", text: $note.text, axis: .vertical).lineLimit(4...12).focused($writing).accessibilityIdentifier("feedback-text")
                TextField("How to reach you (optional)", text: $note.contact).focused($writing).accessibilityIdentifier("feedback-contact")
            }
            Section {
                if !note.pictures.isEmpty { ScrollView(.horizontal) { HStack { ForEach(note.pictures.indices, id: \.self) { i in if let c = Self.image(note.pictures[i]) { Image(decorative: c, scale: 1).resizable().scaledToFit().frame(height: 120).clipShape(RoundedRectangle(cornerRadius: 8)).overlay(alignment: .topTrailing) { Button { note.pictures.remove(at: i) } label: { Image(systemName: "xmark.circle.fill").imageScale(.large).symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.6)) }.buttonStyle(.plain).frame(minWidth: 44, minHeight: 44, alignment: .topTrailing).accessibilityLabel("Remove picture \(i + 1)") } } } } } }
                if note.pictures.count < 3 { PhotosPicker("Add a picture", selection: $picked, maxSelectionCount: 3 - note.pictures.count, matching: .images).accessibilityIdentifier("feedback-picture") }
            } footer: { if !note.pictures.isEmpty { Text(Feedback.warning) } }
            Section {
                DisclosureGroup("Sent with it") { ForEach(["Nexus \(note.version)"] + note.facts, id: \.self) { Text($0).font(.footnote).foregroundStyle(.secondary) }; Toggle("Send these too", isOn: $facts) }
            } footer: { Text(Feedback.promise) }
            Section {
                Button { send() } label: { if busy { ProgressView() } else { Text("Send") } }.disabled(busy || note.text.trimmingCharacters(in: .whitespacesAndNewlines).count < 5).accessibilityIdentifier("feedback-send")
                if thanks { Text("Sent. Thank you.").accessibilityIdentifier("feedback-thanks") }
                if let problem { Text(problem).foregroundStyle(.red) }
            }
            if !sent.isEmpty { Section("What you sent") { ForEach(sent) { x in VStack(alignment: .leading, spacing: 4) { HStack(alignment: .firstTextBaseline) { Text(x.text).lineLimit(2); Spacer(); Text(x.state).font(.footnote).foregroundStyle(.secondary) }; if !x.reply.isEmpty { Text(x.reply).font(.callout) }; if x.status != "gone" { Button("Take back") { takeBack(x) }.font(.footnote).buttonStyle(.borderless) } } } } }
        }
        .onChange(of: picked) { _, l in guard !l.isEmpty else { return }; picked = []; Task { for p in l { if let d = try? await p.loadTransferable(type: Data.self), let j = Self.smaller(d) { note.pictures.append(j) } else { problem = "That picture could not be opened." } } } }
        .task { sent = Feedback.sent(home); if !sent.isEmpty, let s = ServicePlace.service, let l = try? await Feedback.check(at: s, home: home) { sent = l } }
    }
    private func send() {
        guard let s = ServicePlace.service else { problem = "Feedback cannot be sent from here yet."; return }; writing = false; busy = true; problem = nil; thanks = false; let n = note
        Task { do { try await n.send(to: s, facts: facts, home: home); var f = Feedback(product: n.product, version: n.version); f.platform = n.platform; f.about = n.about; note = f; thanks = true; sent = Feedback.sent(home) } catch { problem = ServicePlace.say(error) }; busy = false }
    }
    private func takeBack(_ x: Feedback.Sent) { guard let s = ServicePlace.service else { return }; Task { do { try await Feedback.takeBack(x, at: s, home: home); sent = Feedback.sent(home) } catch { problem = ServicePlace.say(error) } } }
    static func image(_ d: Data) -> CGImage? { CGImageSourceCreateWithData(d as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) } }
    /// Made smaller and drawn anew: a photo's place, time and camera stay behind.
    static func smaller(_ d: Data) -> Data? {
        guard d.count < 40_000_000, let s = CGImageSourceCreateWithData(d as CFData, nil), let i = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1800] as CFDictionary) else { return nil }
        for q in [0.82, 0.6, 0.4] { let o = NSMutableData(); guard let t = CGImageDestinationCreateWithData(o, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }; CGImageDestinationAddImage(t, i, [kCGImageDestinationLossyCompressionQuality: q] as CFDictionary); if CGImageDestinationFinalize(t), o.length < 1_400_000 { return o as Data } }; return nil
    }
}

// MARK: - From others

/// Themes that others published. One is seen large before it is taken; then it is one of the student's own.
public struct CommunityThemes<Picture: View>: View {
    var picture: (ThemeSpec) -> Picture, use: (Community.Theme) -> Void
    @State private var query = ""
    @State private var items: [Community.Theme] = []
    @State private var next: String?
    @State private var said: String? = "Looking…"
    @State private var seen: Community.Theme?
    public init(@ViewBuilder picture: @escaping (ThemeSpec) -> Picture, use: @escaping (Community.Theme) -> Void) { self.picture = picture; self.use = use }
    public var body: some View {
        ScrollView {
            TextField("Search", text: $query).textFieldStyle(.roundedBorder).autocorrectionDisabled().accessibilityIdentifier("community-search").padding(.bottom, 12)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 14, alignment: .top)], spacing: 16) {
                ForEach(items) { t in
                    Button { seen = t } label: { VStack(alignment: .leading, spacing: 6) { small(t.spec, 10); Text(t.name).font(.callout.weight(.medium)).lineLimit(1); if !t.by.isEmpty { Text("By \(t.by)").font(.footnote).foregroundStyle(.secondary).lineLimit(1) } } }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
                        .onAppear { if t.id == items.last?.id, next != nil { Task { await load(more: true) } } }
                }
            }
            if let said { Text(said).foregroundStyle(.secondary).padding(.vertical, 30) }
        }
        .contentMargins(16, for: .scrollContent)
        .task(id: query) { if !query.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }; if !Task.isCancelled { await load(more: false) } }
        .sheet(item: $seen) { t in
            VStack(alignment: .leading, spacing: 14) {
                Text(t.name).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader); small(t.spec, 12)
                Text([t.by.isEmpty ? nil : "By \(t.by)", t.license.isEmpty || t.license == "All rights reserved" ? nil : t.license].compactMap { $0 }.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                MainButton("Use this theme") { use(t); seen = nil }.keyboardShortcut(.defaultAction).accessibilityIdentifier("community-use"); HStack { ReportButton(id: t.id, rev: t.rev); Spacer(); Button("Close") { seen = nil } }
            }.padding(24).presentationDetents([.medium, .large])
            #if os(macOS)
            .frame(width: 460)
            #endif
        }
    }
    /// Every one the same shape, whatever the app draws in it.
    private func small(_ t: ThemeSpec, _ corner: CGFloat) -> some View { Color.clear.aspectRatio(16 / 10, contentMode: .fit).overlay { picture(t) }.clipShape(RoundedRectangle(cornerRadius: corner)).accessibilityHidden(true) }
    private func load(more: Bool) async {
        guard let s = ServicePlace.service else { said = "The gallery is not open yet."; return }; if !more { said = items.isEmpty ? "Looking…" : nil }
        do { let r = try await Community.themes(at: s, query, after: more ? next ?? "" : ""); if Task.isCancelled { return }; items = more ? items + r.items.filter { n in !items.contains { $0.id == n.id } } : r.items; next = r.next; said = items.isEmpty ? (query.isEmpty ? "No themes here yet." : "Nothing by that name.") : nil } catch { if !Task.isCancelled { said = ServicePlace.say(error) } }
    }
}
struct ReportButton: View {
    var id: String, rev: Int
    @State private var asking = false
    @State private var said: String?
    var body: some View {
        if let said { Text(said).font(.footnote).foregroundStyle(.secondary) } else {
            Button("Report") { asking = true }.buttonStyle(.borderless).confirmationDialog("What is wrong with it?", isPresented: $asking, titleVisibility: .visible) { ForEach(Community.reasons, id: \.id) { r in Button(r.text) { guard let s = ServicePlace.service else { return }; Task { do { try await Community.report(id, rev: rev, reason: r.id, text: "", at: s); said = "Thank you. It will be looked at." } catch { said = ServicePlace.say(error) } } } } }
        }
    }
}
/// A school others have set up: its days, bells and dates.
public struct SchoolFinder: View {
    var use: (SchoolPlan) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var found: [Community.School] = []
    @State private var said: String?
    public init(use: @escaping (SchoolPlan) -> Void) { self.use = use }
    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text("Find your school").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader); Spacer(); Button("Close") { dismiss() } }
            TextField("School or city", text: $query).textFieldStyle(.roundedBorder).autocorrectionDisabled().accessibilityIdentifier("school-search")
            List(found) { s in HStack { VStack(alignment: .leading, spacing: 2) { Text(s.plan.title); Text("\(s.plan.school.city), \(s.plan.school.region) · \(s.plan.year) · \(s.plan.days.count == 1 ? "same every day" : "\(s.plan.days.count) day types")").font(.footnote).foregroundStyle(.secondary); ReportButton(id: s.id, rev: s.rev).font(.footnote) }; Spacer(); MainButton("Use") { dismiss(); use(s.plan) }.fixedSize() } }.listStyle(.plain)
                .overlay { if let said { Text(said).foregroundStyle(.secondary).multilineTextAlignment(.center).padding() } }
        }
        .padding(20)
        .task(id: query) {
            let q = query.trimmingCharacters(in: .whitespaces); guard q.count > 1 else { found = []; said = nil; return }; try? await Task.sleep(for: .milliseconds(300)); guard !Task.isCancelled, let s = ServicePlace.service else { return }
            do { let r = try await Community.schools(at: s, q); if !Task.isCancelled { found = r; said = r.isEmpty ? "No school by that name yet. Set yours up, then share it for others." : nil } } catch { if !Task.isCancelled { said = ServicePlace.say(error) } }
        }
        #if os(macOS)
        .frame(width: 480, height: 420)
        #endif
    }
}
/// Passing on one's school's days: what goes, ticked by the student, and nothing of their own.
public struct ShareSchoolForm: View {
    var timetable: Timetable, account: NexusAccount?
    @Environment(\.dismiss) private var dismiss
    @State private var school = SchoolPlan.School()
    @State private var closed: Set<UUID>
    @State private var said: String?
    @State private var busy = false
    public init(_ t: Timetable, account: NexusAccount?) { timetable = t; self.account = account; _closed = State(initialValue: Set(t.exceptions.filter(SchoolPlan.looksShared).map(\.id))) }
    public var body: some View {
        Form {
            Section { TextField("School", text: $school.name); TextField("City", text: $school.city); TextField("State", text: $school.region); TextField("Part of the school (optional)", text: $school.part); TextField("Page where the school shows its bells (optional)", text: $school.source).autocorrectionDisabled() } header: { Text("Share your school’s schedule") } footer: { Text("Day types, bell times and the first and last day are shared. Your classes, rooms and teachers are left out.") }
            let off = timetable.exceptions.filter { $0.kind == .closed }
            if !off.isEmpty { Section("Days the whole school is off") { ForEach(off) { e in Toggle(isOn: Binding { closed.contains(e.id) } set: { if $0 { closed.insert(e.id) } else { closed.remove(e.id) } }) { Text(e.name.isEmpty ? "No school" : e.name); Text(e.start == e.end ? e.start.description : e.start.description + " – " + e.end.description).font(.footnote).foregroundStyle(.secondary) } } } }
            if let p = SchoolPlan(timetable, school: school, closed: closed) { Section { DisclosureGroup("Days and times that are sent") { ForEach(p.days, id: \.name) { d in VStack(alignment: .leading) { Text(d.name).font(.callout); Text(d.blocks.map(\.label).joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary) } } } } }
            Section { Button("Send for review") { send() }.disabled(busy || account == nil).accessibilityIdentifier("school-send"); Button("Cancel") { dismiss() }; if let said { Text(said) } } footer: { Text(account == nil ? "Publishing needs a Nexus account, so that you can change or withdraw it later." : "It is looked at before anyone else sees it. You can withdraw it at any time.") }
        }.formStyle(.grouped)
        #if os(macOS)
        .frame(width: 460, height: 560)
        #endif
    }
    private func send() {
        guard let account else { return }; busy = true
        Task { do { guard let p = SchoolPlan(timetable, school: school, closed: closed) else { throw StoreError("A schedule of two different weeks cannot be shared yet.") }; try await Community.publish(p.checked(), as: account); said = "Sent. It appears once it has been looked at." } catch { said = ServicePlace.say(error) }; busy = false }
    }
}
public struct ShareThemeForm: View {
    var preset: ThemePreset, account: NexusAccount?
    @Environment(\.dismiss) private var dismiss
    @State private var by = ""
    @State private var tags = ""
    @State private var license = "CC0"
    @State private var own = false
    @State private var said: String?
    @State private var busy = false
    public init(_ p: ThemePreset, account: NexusAccount?) { preset = p; self.account = account }
    public var body: some View {
        Form {
            Section("Publish “\(preset.name)”") { TextField("Made by (optional)", text: $by); TextField("Words to find it by", text: $tags); Picker("Others may", selection: $license) { ForEach(Community.licenses, id: \.id) { Text($0.text).tag($0.id) } }; Toggle("I made this, and what it shows is mine or free to use", isOn: $own) }
            Section { Button("Send for review") { guard let account else { return }; busy = true; Task { do { try await Community.publish(preset, by: by, tags: tags, license: license, as: account); said = "Sent. It appears once it has been looked at." } catch { said = ServicePlace.say(error) }; busy = false } }.disabled(busy || !own || account == nil); Button("Cancel") { dismiss() }; if let said { Text(said) } } footer: { Text(account == nil ? "Publishing needs a Nexus account, so that you can change or withdraw it later." : "It is looked at before anyone else sees it. You can withdraw it at any time.") }
        }.formStyle(.grouped)
        #if os(macOS)
        .frame(width: 460, height: 400)
        #endif
    }
}
public struct PublishedSection: View {
    var account: NexusAccount
    @State private var items: [Community.Mine] = []
    @State private var going: Community.Mine?
    public init(_ a: NexusAccount) { account = a }
    public var body: some View {
        Section(items.isEmpty ? "" : "What you published") { ForEach(items) { m in HStack { VStack(alignment: .leading, spacing: 2) { Text(m.title); Text([m.state, m.reason].filter { !$0.isEmpty }.joined(separator: ". ")).font(.footnote).foregroundStyle(.secondary) }; Spacer(); if m.state != "Taken down" { Button("Withdraw") { going = m }.buttonStyle(.borderless) } } } }
            .confirmationDialog("Withdraw “\(going?.title ?? "")”?", isPresented: Binding { going != nil } set: { if !$0 { going = nil } }, titleVisibility: .visible, presenting: going) { m in Button("Withdraw", role: .destructive) { Task { try? await Community.withdraw(m, as: account); await load() } } } message: { _ in Text("Nobody finds it any more. Those who have it keep it.") }
            .task(id: account.id) { await load() }
    }
    private func load() async { items = (try? await Community.mine(account)) ?? items }
}
