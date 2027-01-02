import SwiftUI
import AuthenticationServices
import NexusCore

// Syncing through the student's own Google Drive, and the choice between the ways to sync, on the iPhone, the iPad and the Mac. Parts of a form, as in ServiceViews.swift.
// None of it appears before there is a Google Cloud project (`GoogleApp.here`).

/// The ways to sync. Each is as good as the others: what differs is where the sealed copy is.
public enum SyncWay: String, CaseIterable, Identifiable, Sendable {
    case here, drive, cloud, other
    public var id: String { rawValue }
    public var title: String { switch self { case .here: "Only this device"; case .drive: "Google Drive"; case .cloud: "Nexus Cloud"; case .other: "My own folder or server" } }
    var words: String { switch self {
        case .here: "Nothing is sent anywhere. Everything works the same."
        case .drive: "Your devices sync through a hidden folder in your own Google Drive."
        case .cloud: "Your devices sync through our server. You don’t need an email or a password."
        case .other: "iCloud Drive, a shared folder or a server you run." } }
    var symbol: String { switch self { case .here: "internaldrive"; case .drive: "externaldrive.badge.person.crop"; case .cloud: "cloud"; case .other: "folder" } }
    /// Those that can be used now.
    @MainActor public static var offered: [SyncWay] { allCases.filter { $0 == .drive ? GoogleApp.here != nil : $0 == .cloud ? ServicePlace.service != nil : true } }
    /// Until there is more than a folder to choose from, nothing is asked and the folder's settings are simply there.
    @MainActor public static var hasChoice: Bool { offered.count > 2 }
    @MainActor public static var first: SyncWay { hasChoice ? .here : .other }
}
public struct SyncWays: View {
    @Binding var way: SyncWay
    public init(_ way: Binding<SyncWay>) { _way = way }
    public var body: some View {
        Section {
            ForEach(SyncWay.offered) { w in
                Button { way = w } label: {
                    HStack(spacing: 12) {
                        Image(systemName: w.symbol).frame(width: 26).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) { Text(w.title).foregroundStyle(.primary); Text(w.words).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                        Spacer(minLength: 8); Image(systemName: way == w ? "checkmark.circle.fill" : "circle").foregroundStyle(way == w ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)).accessibilityHidden(true)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(way == w ? .isSelected : []).accessibilityIdentifier("way-" + w.rawValue)
            }
        } header: { Text("How do you want to sync?") } footer: { Text("Whichever you pick, only your devices can read it, and you can change it later without losing anything.") }
    }
}

/// Google's own page, in the system's own sign-in window. Nexus never sees what is typed there.
@MainActor final class GooglePage: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?
    func presentationAnchor(for s: ASWebAuthenticationSession) -> ASPresentationAnchor {
        #if canImport(UIKit)
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }; return scene?.keyWindow ?? ASPresentationAnchor()
        #else
        return NSApp.keyWindow ?? ASPresentationAnchor()
        #endif
    }
    /// `clean`: in a window that knows nothing of the accounts already signed in here. Google's own pages can get stuck on going from one account to another.
    func signIn(hint: String?, clean: Bool = false, for use: GoogleApp.Use = .drive) async throws -> GoogleLogin {
        guard let app = GoogleApp.here else { throw StoreError("Google Drive isn’t offered yet.") }; let g = GoogleSignIn(app, hint: hint, for: use)
        let back: URL = try await withCheckedThrowingContinuation { done in
            let s = ASWebAuthenticationSession(url: g.page, callbackURLScheme: app.scheme) { u, _ in if let u { done.resume(returning: u) } else { done.resume(throwing: StoreError(GoogleSignIn.closedText)) } }
            s.presentationContextProvider = self; s.prefersEphemeralWebBrowserSession = clean; session = s; if !s.start() { done.resume(throwing: StoreError("The sign-in window could not be opened.")) }
        }
        session = nil; return try await g.finish(back)
    }
}

/// What an app tells this part of its settings, and does for it.
@MainActor public struct DriveDoor {
    public var drive: DriveDevices, name: String, kind: String, status: String, isTrouble: Bool
    /// What the devices share through now, when it is something else.
    public var other: String?
    /// The Schoology account that is open here, if there is one.
    public var school: SyncAccount?
    /// Nothing is here yet, so that what the devices share can simply be opened when there is one Schoology account.
    public var isEmpty = false
    /// Tells the student something wherever they are in the app.
    public var said: (String) -> Void = { _ in }
    /// The Google account whose calendars are shown here, when there is one. It has nothing to do with the one the devices sync through.
    public var calendar: String?
    /// Shares through the Drive from now on; leaves it; exchanges now; opens the work of a Schoology account that is kept there.
    public var enter: () async throws -> Void, leave: (_ all: Bool) async throws -> Void, now: () async -> Void, open: (DeviceRing.Kept) async throws -> Void
    public init(drive: DriveDevices, name: String, kind: String, status: String, isTrouble: Bool, other: String?, school: SyncAccount?, enter: @escaping () async throws -> Void, leave: @escaping (Bool) async throws -> Void, now: @escaping () async -> Void, open: @escaping (DeviceRing.Kept) async throws -> Void) {
        self.drive = drive; self.name = name; self.kind = kind; self.status = status; self.isTrouble = isTrouble; self.other = other; self.school = school; self.enter = enter; self.leave = leave; self.now = now; self.open = open
    }
}

private struct BigNumber: View {
    var digits: String
    var body: some View { Text(digits).font(.system(size: 40, weight: .semibold, design: .rounded)).monospacedDigit().frame(maxWidth: .infinity).accessibilityLabel(digits.map(String.init).joined(separator: " ")).accessibilityIdentifier("drive-digits") }
}

/// The question itself.
struct AskCard: View {
    var name: String, digits: String, busy: Bool, yes: () -> Void, no: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Is this you?").font(.headline)
            Text("\(name) wants to sync with your devices. It has to show this number:").fixedSize(horizontal: false, vertical: true)
            BigNumber(digits: digits)
            if busy { HStack(spacing: 10) { ProgressView().controlSize(.small); Text("Letting it in…") } }
            else { HStack { SmallMainButton("Yes, let it in") { yes() }.accessibilityIdentifier("drive-yes"); Spacer(); Button("No", role: .destructive) { no() }.accessibilityIdentifier("drive-no") } }
        }.padding(18).frame(maxWidth: 420).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.primary.opacity(0.1))).shadow(color: .black.opacity(0.25), radius: 24, y: 8).accessibilityElement(children: .contain)
    }
}

/// A new device wants in: asked wherever the student is in the app, on whichever device they have in front of them. One press, and nothing is given before it.
public struct DriveAsks: ViewModifier {
    var drive: () -> DriveDevices?, isActive: Bool, now: () async -> Void, said: (String) -> Void
    @State private var prompt: DriveDevices.Prompt?
    @State private var busy = false
    public func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) { if let p = prompt { AskCard(name: p.name, digits: p.digits, busy: busy, yes: { yes(p) }, no: no).padding(16).transition(.move(edge: .bottom).combined(with: .opacity)) } }.animation(.easeOut(duration: 0.25), value: prompt)
            .task(id: isActive) {
                while isActive, !Task.isCancelled {
                    guard let d = drive(), d.isIn else { prompt = nil; try? await Task.sleep(for: .seconds(10)); continue }
                    if await d.tend(), !busy { await now() }; if !busy { prompt = d.prompt }; try? await Task.sleep(for: .seconds(d.wait))
                }
            }
    }
    private func yes(_ p: DriveDevices.Prompt) { guard let d = drive() else { return }; busy = true; Task { let ok = await d.letIn(); prompt = nil; busy = false; said(ok ? "\(p.name) can now sync with your devices." : "That didn’t work. Press Try again on the other device."); if ok { await now() } } }
    private func no() { guard let d = drive() else { return }; prompt = nil; said("Nothing was shared. If that wasn’t you, somebody might be in your Google account, so check it."); Task { await d.keepOut() } }
}
extension View {
    /// `now` exchanges, which a device that was just let in is waiting for.
    public func driveAsks(_ drive: @escaping () -> DriveDevices?, isActive: Bool, now: @escaping () async -> Void, said: @escaping (String) -> Void) -> some View { modifier(DriveAsks(drive: drive, isActive: isActive, now: now, said: said)) }
}

public struct DriveSections: View {
    var door: DriveDoor, cards: AccountCards
    private enum Stage { case out, asking, members }
    private enum Ask: Identifiable { case remove(DeviceRing.Member), leave, erase, over, code, move(String); var id: String { switch self { case .remove(let m): m.id; case .leave: "leave"; case .erase: "erase"; case .over: "over"; case .code: "code"; case .move: "move" } } }
    @State private var stage: Stage?
    @State private var step = RingMeeting.Step.waiting
    @State private var numbers: [DriveDevices.Number] = []
    /// The number the student said is the same.
    @State private var agreed = ""
    @State private var members: [DeviceRing.Member] = []
    @State private var schools: [DeviceRing.Kept] = []
    @State private var joined: [DeviceRing.Peer] = []
    @State private var problem: String?
    @State private var busy = false
    /// What is being done, when it takes longer than a moment.
    @State private var doing: String?
    @State private var typing = false
    @State private var code = ""
    @State private var naming = false
    /// The one that was let in writes its name a moment later: looked for a few more times.
    @State private var looks = 0
    /// The other devices the list was last made for. An exchange may have met a new one.
    @State private var known: Set<String> = []
    @State private var named = ""
    @State private var asks: Ask?
    @State private var page = GooglePage()
    /// Google's page was left without an answer: a clean window is offered too.
    @State private var stuck = false
    private var drive: DriveDevices { door.drive }
    private var now: Stage { stage ?? (drive.isIn ? .members : drive.isSignedIn ? .asking : .out) }
    public init(_ door: DriveDoor, cards: AccountCards) { self.door = door; self.cards = cards }
    private func run(_ work: @escaping () async throws -> Void) { problem = nil; busy = true; Task { do { try await work() } catch { problem = ServicePlace.say(error) }; busy = false; doing = nil } }

    public var body: some View {
        Group { switch now { case .out: outside; case .asking: joining; case .members: inside } }
            .confirmationDialog(question, isPresented: Binding { asks != nil } set: { if !$0 { asks = nil } }, titleVisibility: .visible, presenting: asks) { a in
                switch a {
                case .remove(let m): Button("Remove \(m.name)", role: .destructive) { run { doing = "Removing \(m.name)… This can take half a minute."; try await drive.remove(m.id); showCode(); await door.now(); try await look() } }
                case .leave: Button("Stop on this device", role: .destructive) { run { try await door.leave(false); stage = .out } }
                case .erase: Button("Delete it everywhere", role: .destructive) { run { try await door.leave(true); stage = .out } }
                case .over: Button("Delete it and start over", role: .destructive) { run { let c = try await drive.startOver(name: door.name, kind: door.kind); try await began(c) } }
                case .code: Button("Make a new code") { run { _ = try await drive.newCode(); showCode() } }
                case .move(let to): Button("Move to \(to)") { run { doing = "Moving everything… Keep Nexus open."; let all = try await drive.move(); await door.now(); try await look(); door.said(all ? "Your devices sync through \(to) now. Sign in to it on the others too." : "This device syncs through \(to) now. Sign in to it on your others, and they bring what they have.") } }
                }
            } message: { a in Text(words(a)) }
    }
    private var question: String { switch asks { case .remove(let m): "Remove \(m.name)?"; case .leave: "Stop syncing on this device?"; case .erase: "Delete syncing for all your devices?"; case .over: "Start over?"; case .code: "Make a new recovery code?"; case .move: "Move your devices to this account?"; case nil: "" } }
    private func words(_ a: Ask) -> String {
        switch a {
        case .remove: "It gets nothing new from then on, and your other devices keep working. What it already has stays on it. You get a new recovery code, because it might know the old one. If you lost it, also sign it out of your Google account."
        case .leave: "Everything here stays, and your other devices keep syncing."
        case .erase: "This deletes the copy in your Google Drive. Everything already on your devices stays there."
        case .over: "This deletes what’s in your Google Drive and starts with this device. Do this only if you don’t have your other devices or the code any more."
        case .code: "The one you have now stops working."
        case .move(let to): "Everything your devices keep goes to \(to), and the copy in \(drive.email ?? "the old account") is deleted. Your other devices ask you to sign in to it once. Your recovery code stays the same."
        }
    }
    @ViewBuilder private var trouble: some View { if let problem { Text(problem).foregroundStyle(.red).accessibilityIdentifier("drive-problem") } }
    /// Shown until the student has said that they kept it. Taking a device off makes a new one too.
    private func showCode() { if cards.recovery == nil, let c = drive.unseenCode { cards.seen = { drive.codeSeen() }; cards.recovery = .init(code: c, isNew: false) } }
    private func google(clean: Bool = false, other: Bool = false) async throws { if !drive.isIn { stage = .out }; stuck = true; let there = try await drive.signedIn(page.signIn(hint: other ? nil : drive.hint, clean: clean || other)); stuck = false; if let to = drive.canMoveTo { asks = .move(to); return }; if drive.isIn { await door.now(); try await look(); return }
        if there { typing = false; stage = .asking; step = .waiting; try await ask() } else { try await began(drive.make(name: door.name, kind: door.kind)) } }
    private func began(_ c: String?) async throws { if let c { cards.seen = { drive.codeSeen() }; cards.recovery = .init(code: c, isNew: true) }; stage = .members; if door.school != nil { try await door.enter() }; try await look() }
    /// On a device that has nothing yet there is only one thing to do with the one account that is kept.
    private func openOnly() async { guard door.isEmpty, door.school == nil, schools.count == 1, !busy else { return }; run { try await door.open(schools[0]); try await look() } }

    private var outside: some View {
        Section {
            Button(busy ? "Waiting for Google…" : "Sign in with Google") { run { try await google() } }.disabled(busy).accessibilityIdentifier("drive-google")
            if stuck, !busy { Button("Try a clean sign-in window") { run { try await google(clean: true) } }.accessibilityIdentifier("drive-clean"); Text("Use this if Google shows an error. You sign in again there, without the accounts this device already knows.").font(.footnote).foregroundStyle(.secondary) }
            if let t = drive.trouble, t.isOver { Text(t.localizedDescription).font(.footnote) }; trouble
        } header: { Text("Google Drive") } footer: { Text("Nexus only gets a hidden folder of its own. It can’t see your files, and Google can’t read what’s in it. Use a personal Google account you’ll keep, because schools often block this. If a parent manages your account, they might have to approve it.\(door.other.map { " This takes the place of “\($0)”. Nothing is lost." } ?? "")") }
    }

    @ViewBuilder private var joining: some View {
        Section {
            if typing {
                TextField("Recovery code", text: $code, axis: .vertical).lineLimit(1...4).font(.system(.footnote, design: .monospaced)).autocorrectionDisabled().accessibilityIdentifier("drive-code")
                Button("Use this code") { run { try await drive.recover(code, name: door.name, kind: door.kind); code = ""; try await began(nil) } }.disabled(busy || code.count < 20).accessibilityIdentifier("drive-recover")
                Button("I don’t have the code either", role: .destructive) { asks = .over }
                Button("Back") { typing = false; again() }
            } else {
                switch step {
                case .compare, .agreed:
                    Text(isAgreed ? "Now press Yes on your other device. It has to show this number." : "Press Yes here if your other device shows the same number, and then there too.")
                    ForEach(numbers) { n in
                        if numbers.count > 1 { Text(n.with).font(.footnote).foregroundStyle(.secondary) }; BigNumber(digits: n.digits)
                        if !isAgreed { HStack { SmallMainButton("Yes, it’s the same") { agreed = n.digits; drive.agreeHere(n.digits, then: after) }.accessibilityIdentifier("drive-matches"); Spacer(); Button("It’s different", role: .destructive, action: cancel).buttonStyle(.borderless).accessibilityIdentifier("drive-differs") } }
                    }
                case .waiting: HStack(spacing: 10) { ProgressView().controlSize(.small); Text("Open Nexus on a device you already use. It asks you there if this is you.") }
                case .refused, .elsewhere, .over: Text(step == .over ? "That took too long." : "This device was not let in."); Button("Try again") { again() }.accessibilityIdentifier("drive-again")
                }
                Button("I don’t have another device") { typing = true; Task { await drive.stopJoining() } }.accessibilityIdentifier("drive-nodevice")
            }
            Button("Cancel", role: .cancel) { cancel(); Task { await drive.back(); stage = .out } }; trouble
        } header: { Text("You already sync through this Google Drive") }
        .task(id: typing) { if !typing { if stage == nil { again() }; await wait() } }
    }
    private var isAgreed: Bool { if case .agreed = step { true } else { !agreed.isEmpty } }
    /// Being let in goes on to sharing, also when this screen was left meanwhile.
    private func after() async { await door.now(); if door.school != nil { door.said("This device now syncs with your others.") } }
    private func ask() async throws { agreed = ""; numbers = []; try await drive.join(name: door.name, kind: door.kind, isEmpty: door.isEmpty, then: after) }
    private func cancel() { Task { await drive.stopJoining() }; step = .refused }
    private func again() { step = .waiting; stage = .asking; run { try await ask() } }
    private func wait() async {
        while !Task.isCancelled, now == .asking {
            try? await Task.sleep(for: .seconds(2)); if step == .refused || step == .over || busy { continue }
            do { let s = try await drive.joining(); if drive.isIn { try await began(nil); return }; numbers = drive.numbers; if step != .refused { step = s } } catch { problem = ServicePlace.say(error) }
        }
    }

    @ViewBuilder private var inside: some View {
        Section {
            Text(door.school == nil && !door.isTrouble ? (schools.isEmpty ? "Sign in to Schoology to start syncing." : "Open your Schoology account below, or sign in to Schoology.") : door.status).foregroundStyle(door.isTrouble ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)).accessibilityIdentifier("drive-status")
            if drive.trouble == .signIn || drive.trouble == .school || drive.trouble == .moved { Button("Sign in with Google") { run { try await google() } }.accessibilityIdentifier("drive-google") }
            if drive.trouble == .emptied { Button("Put it back") { run { try await drive.restore(); await door.now(); try await look() } }.accessibilityIdentifier("drive-restore") }
            if !joined.isEmpty { HStack { Text("\(Set(joined.map(\.name)).sorted().formatted()) can now sync with your devices.").font(.footnote); Spacer(); Button("OK") { drive.seen(); joined = [] }.buttonStyle(.borderless) } }
            if members.isEmpty, !door.isTrouble { Text("Looking for your devices…").font(.footnote).foregroundStyle(.secondary) }
            ForEach(members) { m in
                HStack { Image(systemName: Self.symbol(m.kind)).accessibilityHidden(true); VStack(alignment: .leading, spacing: 1) { Text(m.name.isEmpty ? "A device" : m.name); Text(m.isMe ? "This device" : m.seen.isEmpty ? "" : "Last here \(Self.day(m.seen))").font(.footnote).foregroundStyle(.secondary) }; Spacer()
                    if m.isMe { Button("Rename") { named = m.name; naming = true }.buttonStyle(.borderless).alert("Name this device", isPresented: $naming) { TextField("Name", text: $named); Button("Cancel", role: .cancel) {}; Button("Save") { let n = named.trimmingCharacters(in: .whitespaces); if !n.isEmpty { run { try await drive.rename(n); try await look() } } } } }
                    else { Button("Remove", role: .destructive) { asks = .remove(m) }.buttonStyle(.borderless).accessibilityLabel("Remove \(m.name)").disabled(busy) } }
            }
            if let doing { HStack(spacing: 10) { ProgressView().controlSize(.small); Text(doing).font(.footnote) }.accessibilityIdentifier("drive-doing") }
            Button("Sync now") { run { await door.now(); try await look() } }.disabled(busy).accessibilityIdentifier("drive-now"); trouble
        } header: { Text("Your devices") } footer: { Text("To add one, open Nexus on it, choose Google Drive and sign in to \(drive.email ?? "the same Google account"). This one asks you then if it’s you.") }
        .task { joined = drive.joined; try? await look(); await openOnly(); await door.now(); while !Task.isCancelled { try? await Task.sleep(for: .seconds(5)); await watch() } }
        Section {
            LabeledContent("This device syncs with", value: drive.email ?? "Google Drive").accessibilityIdentifier("drive-account")
            LabeledContent("Schoology", value: door.school.map { $0.host.replacingOccurrences(of: ".schoology.com", with: "") } ?? "Not connected")
            LabeledContent("Google Calendar", value: door.calendar ?? "Off")
        } header: { Text("Which account is which") } footer: { Text("Your devices all have to use the same Google account to sync. Schoology and your calendar can be different ones.") }
        #if os(macOS)
        let others = door.school == nil ? schools : []                  // a Mac has one Schoology account at a time
        #else
        let others = schools.filter { $0.account != door.school }
        #endif
        if !others.isEmpty { Section { ForEach(others, id: \.account.scope) { s in Button("Open \(s.name.isEmpty ? s.account.host : s.name)") { run { try await door.open(s) } }.accessibilityIdentifier("drive-school") } } header: { Text("Your other Schoology accounts") } footer: { Text("Your tasks, notes and grades from there are still yours, even if you left that school.") } }
        Section("Google Drive") {
            Button("Use another Google account") { run { try await google(other: true) } }.disabled(busy).accessibilityIdentifier("drive-other")
            Button("New recovery code") { asks = .code }.disabled(busy).accessibilityIdentifier("drive-newcode")
            Button("Stop on this device", role: .destructive) { asks = .leave }.accessibilityIdentifier("drive-leave")
            Button("Delete it from Google Drive", role: .destructive) { asks = .erase }.accessibilityIdentifier("drive-erase")
        }
    }
    /// The day a device was last here, in words.
    private static func day(_ s: String) -> String {
        guard let d = LocalDate(s)?.instant(minute: 12 * 60, in: Calendar.current.timeZone) else { return s }
        return Calendar.current.isDateInToday(d) ? "today" : Calendar.current.isDateInYesterday(d) ? "yesterday" : d.formatted(date: .abbreviated, time: .omitted)
    }
    private func look() async throws { guard drive.isIn else { return }; let m = try await drive.members(), s = try await drive.schools(); members = m; schools = s; joined = drive.joined; showCode() }
    private func watch() async {
        guard drive.isIn else { stage = drive.isSignedIn ? .asking : .out; return }
        if looks > 0 || drive.others != known { if drive.others != known { looks = 3 }; known = drive.others; looks = max(0, looks - 1); try? await look() }
    }
    static func symbol(_ k: String) -> String { AccountSections.symbol(k) }
}

/// What was deleted lately, here or on another device, to be taken back. Part of a form.
public struct DeletedSection: View {
    var items: [Deleted.Item], back: (String) -> Void
    @State private var all = false
    public init(_ data: AppData, back: @escaping (String) -> Void) { items = Deleted.list(data); self.back = back }
    public var body: some View {
        if !items.isEmpty {
            Section {
                ForEach(all ? items : Array(items.prefix(3))) { i in
                    HStack { VStack(alignment: .leading, spacing: 1) { Text(i.title).lineLimit(2); Text("Deleted \(i.at.formatted(.relative(presentation: .named)))").font(.footnote).foregroundStyle(.secondary) }; Spacer(minLength: 8); Button("Put back") { back(i.id) }.buttonStyle(.borderless).accessibilityLabel("Put back \(i.title)") }
                }
                if items.count > 3, !all { Button("Show all \(items.count)") { all = true } }
            } header: { Text("Recently deleted") } footer: { Text("What you delete on any of your devices can be put back for \(Int(Deleted.days)) days.") }
        }
    }
}
