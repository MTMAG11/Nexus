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
    var creator: CreatorKeep, picture: (ThemeSpec) -> Picture, use: (Community.Theme) -> Void
    @State private var query = ""
    @State private var tag = ""
    @State private var order = ""
    @State private var dark: Bool?
    @State private var shelves: [Community.Shelf] = []
    @State private var next: String?
    @State private var said: String? = "Looking…"
    @State private var seen: Community.Theme?
    @State private var mine = false
    @State private var turn = 0
    public init(creator: CreatorKeep, @ViewBuilder picture: @escaping (ThemeSpec) -> Picture, use: @escaping (Community.Theme) -> Void) { self.creator = creator; self.picture = picture; self.use = use }
    private var asks: [String] { [query, tag, order, dark.map { "\($0)" } ?? "", "\(turn)"] }
    private var isPlain: Bool { query.isEmpty && tag.isEmpty && order.isEmpty && dark == nil }
    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                TextField("Search themes", text: $query).textFieldStyle(.roundedBorder).autocorrectionDisabled().accessibilityIdentifier("community-search")
                ViewThatFits(in: .horizontal) { HStack(spacing: 10) { filters; Spacer(minLength: 0); own }; VStack(alignment: .leading, spacing: 8) { HStack(spacing: 6) { filters }; own } }
            }.padding(.bottom, 14)
            ForEach(shelves) { s in
                if !s.title.isEmpty { Text(s.title).font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6).accessibilityAddTraits(.isHeader) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 14, alignment: .top)], spacing: 16) {
                    ForEach(s.items) { t in
                        Button { seen = t } label: { VStack(alignment: .leading, spacing: 6) { small(t.spec, 10); Text(t.name).font(.callout.weight(.medium)).lineLimit(1); Text(t.by.isEmpty ? "By a student" : "By \(t.by)").font(.footnote).foregroundStyle(.secondary).lineLimit(1) } }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
                            .onAppear { if t.id == shelves.last?.items.last?.id, next != nil { Task { await load(more: true) } } }
                    }
                }.padding(.bottom, 14)
            }
            if let said { VStack(spacing: 10) { Text(said).foregroundStyle(.secondary); if said != "Looking…", shelves.isEmpty, isPlain { Button("Try again") { turn += 1 } } }.padding(.vertical, 30) }
        }
        .contentMargins(16, for: .scrollContent)
        .task(id: asks) { if !query.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }; if !Task.isCancelled { await load(more: false) } }
        .sheet(isPresented: $mine) { PublishedView(creator) }
        .sheet(item: $seen) { t in
            VStack(alignment: .leading, spacing: 14) {
                Text(t.name).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader); small(t.spec, 12)
                VStack(alignment: .leading, spacing: 4) { HStack { Text(t.by.isEmpty ? "By a student" : "By \(t.by)").fontWeight(.medium); Badges(t.badges) }; ForEach([t.from, may(t.license)].filter { !$0.isEmpty }, id: \.self) { Text($0).font(.footnote).foregroundStyle(.secondary) } }
                MainButton("Use this theme") { use(t); seen = nil; if let s = ServicePlace.service { Task { await Community.used(t.id, at: s) } } }.keyboardShortcut(.defaultAction).accessibilityIdentifier("community-use"); HStack { ReportButton(id: t.id, rev: t.rev); Spacer(); Button("Close") { seen = nil } }
            }.padding(24).presentationDetents([.medium, .large])
            #if os(macOS)
            .frame(width: 460)
            #endif
        }
    }
    @ViewBuilder private var filters: some View {
        Picker("Style", selection: $tag) { Text("Any style").tag(""); ForEach(Community.tags, id: \.self) { Text($0.capitalized).tag($0) } }.accessibilityIdentifier("community-tag").labelsHidden().fixedSize()
        Picker("Light or dark", selection: $dark) { Text("All").tag(Bool?.none); Text("Light").tag(Bool?.some(false)); Text("Dark").tag(Bool?.some(true)) }.labelsHidden().fixedSize()
        Picker("Order", selection: $order) { ForEach(Community.orders, id: \.id) { Text($0.text).tag($0.id) } }.labelsHidden().fixedSize()
    }
    private var own: some View { Button("What you published") { mine = true }.buttonStyle(.borderless).accessibilityIdentifier("community-mine") }
    private func may(_ l: String) -> String { ["CC0": "You can do anything with it.", "CC BY": "You can change it and share yours, and it’ll name them.", "CC BY-SA": "You can change it and share yours on the same terms.", "CC BY-NC": "You can change it and share yours, just not for money.", "All rights reserved": "You can use it, but not publish it again."][l] ?? "" }
    /// Every one the same shape, whatever the app draws in it.
    private func small(_ t: ThemeSpec, _ corner: CGFloat) -> some View { Color.clear.aspectRatio(16 / 10, contentMode: .fit).overlay { picture(t) }.clipShape(RoundedRectangle(cornerRadius: corner)).accessibilityHidden(true) }
    private func load(more: Bool) async {
        guard let s = ServicePlace.service else { said = "The gallery is not open yet."; return }; if !more { said = shelves.isEmpty ? "Looking…" : nil }
        do {
            if isPlain { let l = try await Community.shelves(at: s); if Task.isCancelled { return }; shelves = l; next = nil }
            else { let r = try await Community.themes(at: s, query, dark: dark, tag: tag, order: order, after: more ? next ?? "" : ""); if Task.isCancelled { return }; let had = more ? shelves.first?.items ?? [] : []; let all = had + r.items.filter { n in !had.contains { $0.id == n.id } }; shelves = all.isEmpty ? [] : [.init(title: "", items: all)]; next = r.next }
            said = shelves.isEmpty ? (isPlain ? "No themes here yet." : "Nothing like that here yet.") : nil
        } catch { if !Task.isCancelled { if !more { shelves = [] }; said = ServicePlace.say(error) } }
    }
}
struct Badges: View {
    var all: [String]
    init(_ a: [String]) { all = a }
    var body: some View { ForEach(all, id: \.self) { Text($0).font(.caption.weight(.medium)).padding(.horizontal, 8).padding(.vertical, 3).background(.quaternary, in: Capsule()) } }
}
struct ReportButton: View {
    var id: String, rev: Int
    @State private var asking = false
    @State private var whose = false
    @State private var contact = ""
    @State private var said: String?
    var body: some View {
        if let said { Text(said).font(.footnote).foregroundStyle(.secondary) } else {
            Button("Report") { asking = true }.buttonStyle(.borderless).confirmationDialog("What is wrong with it?", isPresented: $asking, titleVisibility: .visible) { ForEach(Community.reasons, id: \.id) { r in Button(r.text) { if r.id == "copied" { whose = true } else { send(r.id) } } } }
                .alert("Is it your work?", isPresented: $whose) { TextField("Email (optional)", text: $contact).autocorrectionDisabled(); Button("Cancel", role: .cancel) {}; Button("Report") { send("copied") } } message: { Text("If it’s yours, leave a way to reach you. I only use it for this.") }
        }
    }
    private func send(_ why: String) { guard let s = ServicePlace.service else { return }; Task { do { try await Community.report(id, rev: rev, reason: why, contact: contact, at: s); said = "Thanks, I’ll look at it." } catch { said = ServicePlace.say(error) } } }
}
/// The days of a school, to be looked at before they are taken or sent.
struct PlanDays: View {
    var plan: SchoolPlan
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 20, alignment: .top)], alignment: .leading, spacing: 14) {
            ForEach(plan.lines(), id: \.day) { d in VStack(alignment: .leading, spacing: 3) { Text(d.day).fontWeight(.semibold); ForEach(Array(d.blocks.enumerated()), id: \.offset) { _, b in HStack { Text(b.name); Spacer(); Text(b.time).foregroundStyle(.secondary).monospacedDigit() }.font(.footnote).accessibilityElement(children: .combine) } } }
        }
    }
}
/// A school others have set up: its days, bells and dates.
public struct SchoolFinder: View {
    var timetables: [Timetable], today: LocalDate, use: (SchoolPlan, UUID?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var found: [Community.School] = []
    @State private var one: Community.School?
    @State private var said: String?
    /// `use` gets the class times that it changes, or nil when it is added beside what is there.
    public init(_ t: [Timetable] = [], today: LocalDate, use: @escaping (SchoolPlan, UUID?) -> Void) { timetables = t; self.today = today; self.use = use }
    private func take(_ s: Community.School, _ into: UUID?) { dismiss(); use(s.plan, into); if let at = ServicePlace.service { Task { await Community.used(s.id, at: at) } } }
    private func day(_ d: LocalDate) -> String { d.instant(minute: 720, in: .gmt).formatted(Date.FormatStyle(timeZone: .gmt).month(.abbreviated).day()) }
    private func place(_ p: SchoolPlan) -> String { "\(p.school.city), \(p.school.region)" }
    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text("Find your school").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader); Spacer(); Button("Close") { dismiss() } }
            if let s = one {
                ScrollView { VStack(alignment: .leading, spacing: 12) {
                    Text(s.plan.title).font(.headline); Text([place(s.plan), s.plan.year, LocalDate(s.updated).map { "last changed " + day($0) }, s.used > 0 ? "used by \(s.used) or more" : nil].compactMap { $0 }.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                    if s.isOver { Text("This is from last school year. You get the days and bell times, but check the dates.").font(.callout) }
                    PlanDays(plan: s.plan)
                    if !s.plan.closed.isEmpty { Text("Days off: " + s.plan.closed.map { "\($0.name) (\(day($0.start))\($0.end == $0.start ? "" : " – " + day($0.end)))" }.joined(separator: ", ")).font(.footnote) }
                    Text("Another student typed this in, so compare it with what your school says.").font(.footnote).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading) }
                let into = s.plan.target(in: timetables, today: today)
                if let into { Text("This replaces the days, bell times and dates in “\(into.name)”. Your classes and your own days off stay.").font(.footnote) } else if timetables.contains(where: { $0.archivedAt == nil }) { Text("It goes next to the class times you have, and nothing in those changes.").font(.footnote) }
                MainButton("Use this schedule") { take(s, into?.id) }.accessibilityIdentifier("school-use"); HStack { if into != nil { Button("Add it separately") { take(s, nil) }.buttonStyle(.borderless) }; Button("Back") { one = nil }; Spacer(); ReportButton(id: s.id, rev: s.rev) }
            } else {
                TextField("School or city", text: $query).textFieldStyle(.roundedBorder).autocorrectionDisabled().accessibilityIdentifier("school-search")
                List(found) { s in Button { one = s } label: { HStack { VStack(alignment: .leading, spacing: 2) { Text(s.plan.title); Text("\(place(s.plan)) · \(s.plan.year) · \(s.plan.days.count == 1 ? "same every day" : "\(s.plan.days.count) day types")").font(.footnote).foregroundStyle(.secondary) }; Spacer(); Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary) }.contentShape(Rectangle()) }.buttonStyle(.plain) }.listStyle(.plain)
                    .overlay { if let said { Text(said).foregroundStyle(.secondary).multilineTextAlignment(.center).padding() } }
            }
        }
        .padding(20)
        .task(id: query) {
            let q = query.trimmingCharacters(in: .whitespaces); guard q.count > 1 else { found = []; said = nil; return }; try? await Task.sleep(for: .milliseconds(300)); guard !Task.isCancelled, let s = ServicePlace.service else { return }
            do { let r = try await Community.schools(at: s, q); if !Task.isCancelled { found = r; said = r.isEmpty ? "Nobody added that school yet. Set yours up, then you can share it so others don’t have to." : nil } } catch { if !Task.isCancelled { said = ServicePlace.say(error) } }
        }
        #if os(macOS)
        .frame(width: 540, height: 520)
        #endif
    }
}
/// Whether something is sent as new, or as a newer version of one's own. Nothing to see for somebody who has published nothing like it.
private struct SendAs: View {
    var themes: Bool, creator: CreatorKeep, title: String?
    @Binding var entry: Community.Entry?
    @Binding var name: String
    var filled: (Community.Entry) -> Void
    @State private var mine: [Community.Mine] = []
    @State private var id = ""
    @State private var said: String?
    var body: some View {
        Group {
            if !mine.isEmpty { Picker("Send it as", selection: $id) { Text("Something new").tag(""); ForEach(mine) { Text("A new version of “\($0.title)”").tag($0.id) } }.accessibilityIdentifier("send-as") }
            if let said { Text(said).font(.footnote) }
        }
        .task {
            guard let s = ServicePlace.service, let p = creator.read(), let m = try? await Community.me(at: s, as: p) else { return }; if name.isEmpty { name = m.waiting.isEmpty ? m.name : m.waiting }
            mine = m.items.filter { $0.isTheme == themes && $0.canChange }; id = (title.map { t in mine.first { $0.title == t } } ?? (mine.count == 1 ? mine[0] : nil))?.id ?? ""
        }
        .task(id: id) { entry = nil; guard !id.isEmpty, let s = ServicePlace.service, let p = creator.read() else { return }; do { let e = try await Community.entry(id, at: s, as: p); if !Task.isCancelled { entry = e; said = nil; filled(e) } } catch { if !Task.isCancelled { said = ServicePlace.say(error); id = "" } } }
    }
}
private let freely = "I look at everything first. You don’t need an account, and you can take it back whenever."
/// Passing on one's school's days: what goes, ticked by the student, and nothing of their own.
public struct ShareSchoolForm: View {
    var timetable: Timetable, creator: CreatorKeep
    @Environment(\.dismiss) private var dismiss
    @State private var school = SchoolPlan.School()
    @State private var closed: Set<UUID>
    @State private var said: String?
    @State private var busy = false
    @State private var sent = false
    @State private var entry: Community.Entry?
    public init(_ t: Timetable, creator: CreatorKeep) { timetable = t; self.creator = creator; _closed = State(initialValue: Set(t.exceptions.filter(SchoolPlan.looksShared).map(\.id))) }
    public var body: some View {
        Form {
            Section { SendAs(themes: false, creator: creator, title: nil, entry: $entry, name: .constant("")) { if let x = $0.school { school = x } }; TextField("School", text: $school.name); TextField("City", text: $school.city); TextField("State", text: $school.region); TextField("Part of the school (optional)", text: $school.part); TextField("Page with your school’s bell times (optional)", text: $school.source).autocorrectionDisabled() } header: { Text("Share your school’s schedule") } footer: { Text("Only the day types, bell times and dates get shared. Your classes, rooms and teachers stay here, and nobody sees who sent it.") }
            let off = timetable.exceptions.filter { $0.kind == .closed }
            if !off.isEmpty { Section("Days the whole school is off") { ForEach(off) { e in Toggle(isOn: Binding { closed.contains(e.id) } set: { if $0 { closed.insert(e.id) } else { closed.remove(e.id) } }) { Text(e.name.isEmpty ? "No school" : e.name); Text(e.start == e.end ? e.start.description : e.start.description + " – " + e.end.description).font(.footnote).foregroundStyle(.secondary) } } } }
            if let p = SchoolPlan(timetable, school: school, closed: closed) { Section { DisclosureGroup("What gets sent") { PlanDays(plan: p) } } }
            Section { Button("Send it in") { send() }.disabled(busy || sent).accessibilityIdentifier("school-send"); Button(sent ? "Done" : "Cancel") { dismiss() }; if let said { Text(said) } } footer: { Text(freely) }
        }.formStyle(.grouped)
        #if os(macOS)
        .frame(width: 460, height: 560)
        #endif
    }
    private func send() {
        guard let s = ServicePlace.service else { return }; busy = true
        Task { do { guard let p = SchoolPlan(timetable, school: school, closed: closed) else { throw StoreError("A schedule with two different weeks can’t be shared yet.") }; let c = try p.checked(); try await Community.publish(c, again: entry, at: s, as: creator.own()); sent = true; said = "Sent! I look at it first, then it shows up for others." } catch { said = ServicePlace.say(error) }; busy = false }
    }
}
public struct ShareThemeForm: View {
    var preset: ThemePreset, creator: CreatorKeep
    @Environment(\.dismiss) private var dismiss
    @State private var by = ""
    @State private var tags: Set<String> = []
    @State private var license: String
    @State private var own = false
    @State private var said: String?
    @State private var busy = false
    @State private var sent = false
    @State private var entry: Community.Entry?
    public init(_ p: ThemePreset, creator: CreatorKeep) { preset = p; self.creator = creator; let l = Community.origin(p)?.license ?? ""; _license = State(initialValue: l.isEmpty || l == "CC0" ? "CC BY" : l) }
    public var body: some View {
        Form {
            Section("Publish “\(preset.name)”") {
                if let o = Community.origin(preset) { Text(o.words).font(.footnote) }
                SendAs(themes: true, creator: creator, title: preset.name, entry: $entry, name: $by) { tags = Set($0.tags); if !$0.license.isEmpty { license = $0.license } }
                DisclosureGroup(tags.isEmpty ? "Pick up to 4 styles that fit" : tags.sorted().map(\.capitalized).joined(separator: ", ")) { ForEach(Community.tags, id: \.self) { t in Toggle(t.capitalized, isOn: Binding { tags.contains(t) } set: { if $0 { tags.insert(t) } else { tags.remove(t) } }).disabled(tags.count >= 4 && !tags.contains(t)) } }
                TextField("Your creator name (optional)", text: $by); Text("Others see it, so make one up and don’t use your real name.").font(.footnote).foregroundStyle(.secondary)
                Picker("Others can", selection: $license) { ForEach(Community.licenses, id: \.id) { Text($0.text).tag($0.id) } }; Toggle("I made this myself, or I’m allowed to share it", isOn: $own)
            }
            Section { Button("Send it in") { send() }.disabled(busy || !own || sent).accessibilityIdentifier("theme-send"); Button(sent ? "Done" : "Cancel") { dismiss() }; if let said { Text(said) } } footer: { Text(freely) }
        }.formStyle(.grouped)
        #if os(macOS)
        .frame(width: 460, height: 480)
        #endif
    }
    private func send() {
        guard let s = ServicePlace.service else { return }; busy = true
        Task { do { try await Community.publish(preset, name: by, tags: tags.sorted(), license: license, again: entry, at: s, as: creator.own()); sent = true; said = "Sent! I look at it first, then it shows up for others." } catch { said = ServicePlace.say(error) }; busy = false }
    }
}
/// What somebody published and what became of it, the name on it, and the code that lets them back in on another device.
public struct PublishedView: View {
    var creator: CreatorKeep
    @Environment(\.dismiss) private var dismiss
    @State private var me: Community.Me?
    @State private var code = ""
    @State private var said: String? = "Looking…"
    @State private var name = ""
    @State private var other = ""
    @State private var going: Community.Mine?
    @State private var asking: Community.Mine?
    @State private var why = ""
    @State private var erasing = false
    public init(_ c: CreatorKeep) { creator = c }
    public var body: some View {
        Form {
            Section { HStack { Text("What you published").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader); Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.cancelAction) }.buttonStyle(.borderless)
                if let said { Text(said).accessibilityIdentifier("creator-said") }; if let p = me?.problem { Text(p) }
                if let me, me.items.isEmpty { Text("Nothing published at the moment.").foregroundStyle(.secondary) }
                ForEach(me?.items ?? []) { m in VStack(alignment: .leading, spacing: 4) {
                    HStack { VStack(alignment: .leading, spacing: 2) { Text(m.title); Text(m.state).font(.footnote).foregroundStyle(.secondary) }; Spacer(); if !m.isDown { Button("Take back") { going = m } } else if !m.asked { Button("That’s a mistake") { why = ""; asking = m } } }.buttonStyle(.borderless)
                    if !m.why.isEmpty { Text(m.why).font(.footnote) }; if m.asked { Text("You asked me to look again.").font(.footnote).foregroundStyle(.secondary) }
                } }
            }
            .confirmationDialog("Take “\(going?.title ?? "")” back?", isPresented: Binding { going != nil } set: { if !$0 { going = nil } }, titleVisibility: .visible, presenting: going) { m in Button("Take back", role: .destructive) { run { try await Community.withdraw(m, at: $0, as: $1); return nil } } } message: { _ in Text("Nobody can find it anymore, but people who already have it keep it.") }
            .alert("Why should it come back?", isPresented: Binding { asking != nil } set: { if !$0 { asking = nil } }, presenting: asking) { m in TextField("A few words", text: $why); Button("Cancel", role: .cancel) {}; Button("Send") { let t = why; run { try await Community.askAgain(m, t, at: $0, as: $1); return nil } } }
            if let me {
                Section { TextField("Your creator name", text: $name); Button("Save name") { let n = name; run { let m = try await Community.rename(n, at: $0, as: $1); return !n.isEmpty && !m.waiting.isEmpty ? "Saved. I look at it first, then it shows up." : "Saved." } }
                    if !me.badges.isEmpty { HStack { Badges(me.badges) }; Toggle("Show these on my themes", isOn: Binding { !me.isQuiet } set: { on in run { _ = try await Community.quiet(!on, at: $0, as: $1); return nil } }) }
                } footer: { Text(me.isDenied ? "I didn’t let that one through, so try another." : me.waiting.isEmpty ? "Empty means no name. Don’t use your real one." : "I still have to look at this one.") }
                Section { DisclosureGroup("Your creator code") { Text(code).font(.system(.footnote, design: .monospaced)).textSelection(.enabled); Button("Copy") { ServicePlace.copy(code, until: Date().addingTimeInterval(300)) } } } footer: { Text("There’s no account, so this code is the only way to change your stuff from another device. Save it somewhere and don’t show anyone.") }
            }
            Section { DisclosureGroup(me == nil ? "I published from another device" : "Use another creator code") { TextField("Creator code", text: $other, axis: .vertical).lineLimit(1...3).autocorrectionDisabled().font(.system(.footnote, design: .monospaced)); Button("Use it") { restore() }.disabled(other.isEmpty) } } footer: { if me?.items.isEmpty == false { Text("Save your own code first, or you can’t change what you published here anymore.") } }
            if me != nil { Section { Button("Delete all of it", role: .destructive) { erasing = true } }
                .confirmationDialog("Delete everything you published, and your creator name?", isPresented: $erasing, titleVisibility: .visible) { Button("Delete all of it", role: .destructive) { run { try await Community.leave(at: $0, as: $1); try creator.write(nil); return nil } } } message: { Text("This can’t be undone. People who already use a theme of yours keep it.") } }
        }.formStyle(.grouped).task { await load() }
        #if os(macOS)
        .frame(width: 500, height: 560)
        #endif
    }
    private func run(_ work: @escaping (NexusService, CreatorPass) async throws -> String?) { guard let s = ServicePlace.service, let p = creator.read() else { return }; Task { do { let t = try await work(s, p); await load(); if let t { said = t } } catch { said = ServicePlace.say(error) } } }
    private func load() async {
        guard let s = ServicePlace.service else { return }; guard let p = creator.read() else { me = nil; said = "Nothing yet. Publish one of your own themes, or your school’s schedule."; return }
        do { me = try await Community.me(at: s, as: p); code = p.code; name = me.map { $0.waiting.isEmpty ? $0.name : $0.waiting } ?? ""; said = me == nil ? "Nothing yet. Publish one of your own themes, or your school’s schedule." : nil } catch { said = ServicePlace.say(error) }
    }
    private func restore() {
        guard let s = ServicePlace.service else { return }; guard let p = CreatorPass(code: other) else { said = "That isn’t a creator code."; return }
        Task { do { guard try await Community.me(at: s, as: p) != nil else { throw StoreError("Nobody published with that code.") }; try creator.write(p); other = ""; await load() } catch { said = ServicePlace.say(error) } }
    }
}
