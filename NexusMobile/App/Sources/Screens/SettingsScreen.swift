import SwiftUI
import UniformTypeIdentifiers
import NexusCore

struct SettingsScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var signingIn = false
    @State private var removing = false
    @State private var leaving = false
    @State private var stoppingGrades = false
    var body: some View {
        NavigationStack {
            Form {
                if let a = model.book.current {
                    Section("Account") {
                        HStack { VStack(alignment: .leading, spacing: 2) { Text(a.name).font(.headline); Text(status(a)).font(.footnote).foregroundStyle(look.quiet) }; Spacer(); if model.school.isReading { ProgressView() } }.accessibilityElement(children: .combine).accessibilityIdentifier("account")
                        if model.isConnected { Button("Read Schoology now") { Task { await model.readSchoology() } }.disabled(model.school.isReading) }
                        if a.kind != .sample {
                            if a.webSession == nil { Button(a.school == nil ? "Connect Schoology" : "Sign in again") { signingIn = true }.accessibilityIdentifier("connect"); if a.school == nil { Button("Set up from your Mac") { model.wantsSetup = true } } }
                            else { Toggle("Read my grades", isOn: Binding { a.readsGrades } set: { if $0 { model.setGrades(true) } else { stoppingGrades = true } }).accessibilityIdentifier("read-grades"); Button("Sign out of Schoology") { leaving = true } }
                            NavigationLink("Calendar link") { FeedScreen() }
                        }
                        NavigationLink("Accounts on this phone") { AccountsScreen() }
                    }
                }
                Section {
                    NavigationLink { AppearanceScreen() } label: { LabeledContent("Appearance", value: (model.data.preferences.look?.theme ?? "system") == "system" ? "Automatic" : look.name) }.accessibilityIdentifier("appearance")
                    NavigationLink { RemindersScreen() } label: { LabeledContent("Reminders", value: model.data.preferences.notificationsEnabled ? "On" : "Off") }.accessibilityIdentifier("reminders")
                    NavigationLink("Class times") { ClassTimesScreen() }.accessibilityIdentifier("class-times")
                    NavigationLink { SyncScreen() } label: { LabeledContent("Other devices", value: model.sync.isOn ? "On" : "Off") }.accessibilityIdentifier("devices")
                    NavigationLink { ZoneScreen() } label: { LabeledContent("School time zone", value: zoneName(model.schoolZone)) }
                }
                Section("Privacy and data") {
                    NavigationLink("Backups") { BackupScreen() }.accessibilityIdentifier("backups")
                    Button("Remove this account from the phone", role: .destructive) { removing = true }.accessibilityIdentifier("remove-account")
                }
                Section {} footer: { Text("Nexus \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") alpha. Nothing is sent to a Nexus server; there is none.") }
            }
            .formScreen(look).navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Stop reading grades?", isPresented: $stoppingGrades, titleVisibility: .visible) {
                Button("Stop, and keep what was recorded") { model.setGrades(false) }
                Button("Stop, and erase recorded grades", role: .destructive) { model.setGrades(false, erase: true) }
            } message: { Text("Erasing cannot be undone, and asks your other devices to erase what this phone gave them.") }
            .confirmationDialog("Sign out of Schoology?", isPresented: $leaving, titleVisibility: .visible) { Button("Sign out") { Task { await model.signOut() } } } message: { Text("What has been read stays on this phone.") }
            .confirmationDialog("Remove “\(model.book.current?.name ?? "")”?", isPresented: $removing, titleVisibility: .visible) {
                Button("Remove everything", role: .destructive) { if let id = model.book.currentID { dismiss(); Task { await model.remove(id) } } }
            } message: { Text("Its tasks, events, marks, recorded grades and sign-in are deleted from this phone. Export them first if you want to keep them. This cannot be undone.") }
        }
        .sheet(isPresented: $signingIn) { SignInScreen(again: model.book.current?.school) }.onChange(of: model.wantsSetup) { _, w in if w { dismiss() } }
    }
    private func status(_ a: PhoneAccount) -> String {
        if let p = model.school.problem { return p.title }
        if model.school.gradesFailed { return "Read, but the grades did not answer" }
        if model.school.isUnfinished { return "Partly read. It goes on when you come back" }
        guard model.isConnected else { return "Not connected to Schoology" }
        return model.school.lastRead.map { "Read " + $0.formatted(.relative(presentation: .named)) } ?? "Not read yet"
    }
}
private func zoneName(_ z: TimeZone) -> String { z.identifier.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? z.identifier }

private struct AccountsScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var signingIn = false
    var body: some View {
        Form {
            Section { ForEach(model.book.accounts) { a in Button { model.use(a.id) } label: { HStack { Text(a.name).foregroundStyle(look.ink); Spacer(); if a.id == model.book.currentID { Image(systemName: "checkmark").accessibilityLabel("In use") } }.contentShape(Rectangle()) }.accessibilityIdentifier("account-\(a.name)") } } footer: { Text("Each account has its own data and sign-in. Nothing is shared between them.") }
            Section { Button("Add a Schoology account") { signingIn = true }; if !model.book.accounts.contains(where: { $0.kind == .sample }) { Button("Add the sample student") { model.startSample() } } }
        }
        .formScreen(look).navigationTitle("Accounts").sheet(isPresented: $signingIn) { SignInScreen() }
    }
}

/// Schoology's own calendar link: due dates without signing in.
private struct FeedScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var link = ""
    @State private var bad = false
    var body: some View {
        Form {
            Section {
                if model.book.current?.usesFeed == true { Text("Your calendar link is in use."); Button("Stop using it", role: .destructive) { if let id = model.book.currentID { try? Secrets.write(nil, .feed, id); model.update { $0.usesFeed = false } } } }
                else {
                    SecureField("Paste the link", text: $link).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("feed-link")
                    if bad { Text("That is not a calendar link. It starts with webcal or https.").font(.footnote).foregroundStyle(look.danger) }
                    Button("Use this link") {
                        guard let id = model.book.currentID, FeedFetcher.normalize(link) != nil else { bad = true; return }
                        do { try Secrets.write(link.trimmingCharacters(in: .whitespacesAndNewlines), .feed, id); model.update { $0.usesFeed = true }; link = ""; Task { await model.readSchoology() } } catch { bad = true }
                    }.disabled(link.isEmpty)
                }
            } footer: { Text("In Schoology on a computer: Calendar, then the export icon. The link gives titles and due dates, not grades or files. Anyone who has it can see your calendar, so it is kept in this phone’s keychain.") }
        }
        .formScreen(look).navigationTitle("Calendar link")
    }
}
/// Schoology writes "11:59 PM" without saying where. A phone that nobody told takes the place it is in, and asks once: abroad, that is wrong.
struct ZoneQuestion: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var body: some View {
        if model.asksForZone {
            Panel {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Is your school on \(zoneName(model.schoolZone)) time?").font(.headline).foregroundStyle(look.ink)
                    HStack(spacing: 20) {
                        Button("Yes") { model.change { SchoolTime.setZone(model.schoolZone.identifier, in: &$0) } }.fontWeight(.semibold).accessibilityIdentifier("zone-yes")
                        NavigationLink("Choose another") { ZoneScreen() }.accessibilityIdentifier("zone-other")
                    }
                    .foregroundStyle(look.accent).frame(minHeight: 30)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
private struct ZoneScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var query = ""
    var body: some View {
        let all = TimeZone.knownTimeZoneIdentifiers.filter { query.isEmpty || $0.replacingOccurrences(of: "_", with: " ").localizedCaseInsensitiveContains(query) }
        List(all, id: \.self) { z in
            Button { model.change("School time: \(zoneName(TimeZone(identifier: z)!))") { SchoolTime.setZone(z, in: &$0) }; dismiss() } label: { HStack { Text(z.replacingOccurrences(of: "_", with: " ")).foregroundStyle(look.ink); Spacer(); if z == model.data.preferences.schoolTimeZone { Image(systemName: "checkmark") } }.contentShape(Rectangle()) }.listRowBackground(look.panel)
        }
        .searchable(text: $query, prompt: "City").screen(look).navigationTitle("School time zone")
    }
}

struct SyncScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var picking = false
    @State private var removing = false
    @State private var sharesGrades = false
    @State private var takesGrades = true
    var body: some View {
        Form {
            if model.data.syncLink == nil {
                Section { Text("Connect a Schoology account first. Devices recognise each other by it.") }
            } else if model.sync.isOn {
                Section {
                    LabeledContent("Folder", value: model.sync.folderName ?? "")
                    if let at = model.sync.last { LabeledContent("Last exchange", value: at.formatted(.relative(presentation: .named))) }
                    if model.isJoining { HStack { ProgressView(); Text("Waiting for the other device…") }.accessibilityElement(children: .combine) }
                    ForEach(model.sync.report?.seen ?? [], id: \.replica) { d in Label(d.name.isEmpty ? "Another device" : d.name, systemImage: d.replica.hasPrefix("desk") ? "macbook" : "iphone") }
                    if let r = model.sync.report { Text(r.text).font(.footnote).foregroundStyle(look.quiet).accessibilityIdentifier("sync-report") }
                    if let p = model.sync.problem { Text(p).font(.footnote).foregroundStyle(look.warning) }
                    Button(model.sync.isRunning ? "Exchanging…" : "Exchange now") { Task { await model.syncDevices() } }.disabled(model.sync.isRunning).accessibilityIdentifier("exchange")
                }
                Section { Toggle("Share grades with my devices", isOn: $sharesGrades).accessibilityIdentifier("share-grades"); Toggle("Show grades from my devices", isOn: $takesGrades).accessibilityIdentifier("take-grades") } footer: { Text("Turning sharing off asks other devices to erase the grades this phone gave them. What this phone recorded itself always stays.") }
                if model.pairingKey != nil { Section { NavigationLink("Add a device") { AddDeviceScreen() }.accessibilityIdentifier("add-device") } }
                Section {
                    Button("Remove other devices", role: .destructive) { removing = true }.accessibilityIdentifier("remove-devices")
                        .confirmationDialog("Remove every other device?", isPresented: $removing, titleVisibility: .visible) { Button("Remove", role: .destructive) { Task { await model.removeOtherDevices() } } } message: { Text("They stop getting changes until you set them up again with a new code. What they already have stays on them.") }
                    Button("Stop on this phone", role: .destructive) { Task { await model.stopSync() } }.accessibilityIdentifier("stop-sync")
                } footer: { Text("Remove the others when a device is lost, or when someone else saw a code.") }
            } else if let folder = model.folderToChoose {
                Section {
                    Text(folder.isEmpty ? "Choose the folder your Mac uses." : "Choose the folder “\(folder)”, the one your Mac uses.")
                    Button("Choose the folder") { choose() }.accessibilityIdentifier("choose-folder")
                    Button("Cancel setting up", role: .destructive) { Task { await model.stopSync() } }
                }
                if let p = model.sync.problem { Section { Text(p).foregroundStyle(look.warning) } }
            } else {
                Section { Button("Set up from your Mac") { model.wantsSetup = true }.accessibilityIdentifier("from-mac") } footer: { Text("On the Mac: Settings, Other Devices, Set Up an iPhone. A code from another phone works here too.") }
                Section { Button("Start with this phone") { choose() }.accessibilityIdentifier("choose-folder") } footer: { Text("Pick a folder your devices can all see, such as one in iCloud Drive. Marks, tasks, events, courses’ looks and themes are shared, sealed with a key only your devices have.") }
                if let p = model.sync.problem { Section { Text(p).foregroundStyle(look.warning) } }
            }
        }
        .formScreen(look).navigationTitle("Other devices")
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { if case .success(let u) = $0 { let ok = u.startAccessingSecurityScopedResource(); start(u); if ok { u.stopAccessingSecurityScopedResource() } } }
        .onAppear { sharesGrades = model.home.map { DeviceExchange.sharesGrades(home: $0) } ?? false; takesGrades = model.home.map { DeviceExchange.takesGrades(home: $0) } ?? true }
        .onChange(of: sharesGrades) { _, on in if let h = model.home, DeviceExchange.sharesGrades(home: h) != on { model.shareGrades(on) } }
        .onChange(of: takesGrades) { _, on in if let h = model.home, DeviceExchange.takesGrades(home: h) != on { model.acceptGrades(on) } }
    }
    private func choose() { if let u = Launch.value("folder") { start(URL(fileURLWithPath: u, isDirectory: true)) } else { picking = true } }
    private func start(_ u: URL) { if model.startSync(folder: u) { Task { await model.syncDevices() } } }
}

/// A code for one more device, shown for ten minutes. The key is not in it: this phone hands it to the first device that uses the code.
struct AddDeviceScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var code: SetupCode?
    @State private var problem: String?
    @State private var copied = false
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let c = code, let d = model.arrived(c) {
                    Image(systemName: "checkmark.circle").font(.system(size: 44)).foregroundStyle(look.positive).accessibilityHidden(true)
                    Text("\(d.name.isEmpty ? "The device" : d.name) is connected").font(.title3.weight(.semibold)).accessibilityIdentifier("device-arrived")
                } else if let c = code, model.introductions.joined(c) != nil { ProgressView().controlSize(.large); Text("The code was used. Waiting for what it sends…").foregroundStyle(look.quiet) }
                else if let c = code {
                    TimelineView(.periodic(from: .now, by: 1)) { t in
                        let left = Int(max(0, c.until.timeIntervalSince(t.date)))
                        VStack(spacing: 14) {
                            if left > 0, let i = c.square {
                                Image(decorative: i, scale: 1).interpolation(.none).resizable().scaledToFit().frame(maxWidth: 260).padding(12).background(.white, in: RoundedRectangle(cornerRadius: 12)).accessibilityElement().accessibilityLabel("Setup code. Copy the code gives it as text.")
                                Text("Good for \(left / 60):\(String(format: "%02d", left % 60)). Don’t share it.").font(.callout).monospacedDigit().foregroundStyle(look.quiet)
                                Button(copied ? "Copied" : "Copy the code") { UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: c.text]], options: [.expirationDate: c.until]); copied = true }.frame(minHeight: 44).accessibilityIdentifier("copy-code")
                            } else { Text("This code has expired."); Button("Show a new one") { renew() }.frame(minHeight: 44) }
                        }
                    }
                    Text("On the other device, open Nexus and choose “Set up from your Mac”. On a Mac: Settings, Other Devices. Keep Nexus open here.").font(.footnote).foregroundStyle(look.quiet)
                }
                if let p = problem ?? model.sync.problem { Text(p).foregroundStyle(look.warning) }
            }.frame(maxWidth: .infinity).padding(24)
        }
        .screen(look).navigationTitle("Add a device").navigationBarTitleDisplayMode(.inline).onAppear { if code == nil { renew() } }.privacySensitive()
        .onChange(of: code) { _, c in if let c, let f = Launch.value("code-file") { try? c.text.write(toFile: f.hasPrefix("/") ? f : NSTemporaryDirectory() + f, atomically: true, encoding: .utf8) } }      // tests only
    }
    private func renew() { copied = false; do { code = try model.newCode(); problem = nil } catch { code = nil; problem = error.localizedDescription } }
}

/// The same themes as Nexus Extension and Nexus Desk, applied when touched, with the way back beside them.
struct AppearanceScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.colorScheme) private var scheme
    @AppStorage("movingCovers") private var moving = true
    @AppStorage("coverStyle") private var coverStyle = "scenes"
    private static let featured = ["system", "nexus-light", "nexus-dark", "lights-out", "paper", "terminal", "retro"]
    private var chosen: String { model.data.preferences.look?.theme ?? "system" }

    var body: some View {
        let own = model.data.presets.filter { $0.deletedAt == nil }, rest = Themes.builtin.filter { !Self.featured.contains($0.id) }
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                group("Themes", Self.featured.map { id in (id, id == "system" ? "Automatic" : Themes.builtin.first { $0.id == id }?.name ?? id) })
                if !own.isEmpty { group("Yours", own.map { ($0.presetID, $0.name) }) }
                group("More themes", rest.map { ($0.id, $0.name) })
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: "Accent").padding(.horizontal, 4)
                    Panel {
                        ColorPicker("Color", selection: Binding { look.accent } set: { v in set { $0.accent = UIColor(v).hex } }, supportsOpacity: false)
                        if model.data.preferences.look?.accent != nil { Button("Use the theme’s own") { set { $0.accent = nil } }.frame(minHeight: 44) }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: "Course pictures").padding(.horizontal, 4)
                    Panel { VStack(spacing: 10) { Toggle("Move while you look at one course", isOn: $moving); Picker("Without a picture of your own", selection: $coverStyle) { Text("Pixel scenes").tag("scenes"); Text("Color lines").tag("lines") } } }
                    Text("Text size follows iPhone Settings. Pictures stay still with Reduce Motion or Low Power Mode.").font(.footnote).foregroundStyle(look.quiet).padding(.horizontal, 4)
                }
            }
            .padding(16)
        }
        .screen(look).navigationTitle("Appearance").navigationBarTitleDisplayMode(.inline)
    }
    private func set(_ body: (inout LookState) -> Void) { var l = model.data.preferences.look ?? LookState(); body(&l); withAnimation(.easeInOut(duration: 0.24)) { _ = model.change { $0.preferences.look = l } } }
    private func group(_ title: String, _ themes: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: title).padding(.horizontal, 4)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12)], spacing: 12) {
                ForEach(themes, id: \.0) { id, name in
                    let t = Look({ var l = LookState(); l.theme = id; return Themes.resolve(look: l, presets: model.data.presets, systemIsDark: scheme == .dark) }())
                    Button { set { $0.theme = id == "system" ? nil : id } } label: { VStack(spacing: 6) { Preview(t: t, chosen: chosen == id); Text(name).font(.footnote).lineLimit(1).foregroundStyle(look.ink) } }
                        .buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(chosen == id ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("theme-\(id)")
                }
            }
        }
    }
    /// A small Today, drawn with the theme.
    private struct Preview: View {
        @Environment(\.look) private var look
        var t: Look, chosen: Bool
        var body: some View {
            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 2).fill(t.ink).frame(width: 34, height: 5)
                VStack(alignment: .leading, spacing: 5) { ForEach(["#3E8EDE", "#D9547A", "#5FA05A"], id: \.self) { c in HStack(spacing: 5) { Circle().strokeBorder(Color(hex: c), lineWidth: 1.5).frame(width: 7, height: 7); RoundedRectangle(cornerRadius: 1.5).fill(t.quiet).frame(height: 3) } } }
                    .padding(7).background(t.panel, in: RoundedRectangle(cornerRadius: t.corner / 3)).overlay { RoundedRectangle(cornerRadius: t.corner / 3).strokeBorder(t.line, lineWidth: min(1.5, t.border)) }
                Capsule().fill(t.accent).frame(width: 26, height: 7)
            }
            .padding(9).background(t.ground, in: RoundedRectangle(cornerRadius: 12)).overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(chosen ? look.accent : look.line, lineWidth: chosen ? 3 : 1) }
        }
    }
}
