import SwiftUI
import UniformTypeIdentifiers
import NexusCore
import NexusArt

struct SettingsScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var signingIn = false
    @State private var removing = false
    @State private var leaving = false
    @State private var stoppingGrades = false
    /// Signed in once, and the school has ended it: reading would only fail again.
    private func isOut(_ a: PhoneAccount) -> Bool { a.webSession != nil && model.school.problem == .signedOut }
    var body: some View {
        NavigationStack {
            Form {
                if let a = model.book.current {
                    Section("Account") {
                        HStack { VStack(alignment: .leading, spacing: 2) { Text(a.name).font(.headline); Text(status(a)).font(.footnote).foregroundStyle(look.quiet) }; Spacer(); if model.school.isReading { ProgressView() } }.accessibilityElement(children: .combine).accessibilityIdentifier("account")
                        if isOut(a) { Button("Sign in again") { signingIn = true }.accessibilityIdentifier("sign-in-again") } else if model.isConnected { Button("Read Schoology now") { Task { await model.readSchoology() } }.disabled(model.school.isReading) }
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
                    NavigationLink("Breaks and days off") { SchoolDaysScreen() }.accessibilityIdentifier("breaks")
                    NavigationLink { AppleCalendarScreen() } label: { LabeledContent(GoogleApp.calendar == nil ? "Apple Calendar" : "Other calendars", value: model.apple.isAllowed && !model.apple.chosen.isEmpty || model.google.isOn ? "On" : "Off") }.accessibilityIdentifier("apple-calendar")
                    NavigationLink { SyncScreen() } label: { LabeledContent("Other devices", value: model.sync.isOn ? "On" : "Off") }.accessibilityIdentifier("devices")
                    NavigationLink { ZoneScreen() } label: { LabeledContent("School time zone", value: ZoneBook.find(model.schoolZone.identifier)?.short(model.now) ?? model.schoolZone.identifier) }
                }
                Section("Privacy and data") {
                    NavigationLink("Backups") { BackupScreen() }.accessibilityIdentifier("backups")
                    Button("Remove this account from the phone", role: .destructive) { removing = true }.accessibilityIdentifier("remove-account")
                }
                Section { if ServicePlace.service != nil { NavigationLink("Send feedback") { feedback }.accessibilityIdentifier("feedback") } else { NavigationLink("Report a problem") { ReportScreen() }.accessibilityIdentifier("report") }; NavigationLink("Test service") { Form { ServiceAddressSection() }.formScreen(look).navigationTitle("Test service") }.accessibilityIdentifier("test-service") }
                Section {} footer: { Text("Nexus \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "")), in development.\(ServicePlace.service == nil ? " Nothing is sent to a Nexus server; there is none." : "")\n\nReads calendars with [ical.js](https://github.com/kewisch/ical.js), Mozilla Public License 2.0.") }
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
    @ViewBuilder private var feedback: some View {
        if let home = model.home {
            let f = { var f = Feedback(product: "mobile", version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""); f.platform = "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion), \(UIDevice.current.model)"; f.about = ["theme": look.name, "language": Locale.current.identifier(.bcp47)]; return f }()
            FeedbackForm(f, home: home).formScreen(look).navigationTitle("Send feedback").navigationBarTitleDisplayMode(.inline)
        }
    }
    private func status(_ a: PhoneAccount) -> String {
        if let p = model.school.problem { return p.title }
        guard model.isConnected else { return "Not connected to Schoology" }
        if model.school.gradesFailed { return "Read, but the grades did not answer" }
        if model.school.isUnfinished { return "Partly read. It goes on when you come back" }
        return model.school.lastRead.map { "Read " + $0.formatted(.relative(presentation: .named)) } ?? "Not read yet"
    }
}
private func zoneName(_ z: TimeZone) -> String { ZoneBook.find(z.identifier)?.city ?? z.identifier }

private struct AccountsScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var signingIn = false
    var body: some View {
        Form {
            Section { ForEach(model.book.accounts) { a in Button { model.use(a.id) } label: { HStack { Text(a.name).foregroundStyle(look.ink); Spacer(); if a.id == model.book.currentID { Image(systemName: "checkmark").accessibilityLabel("In use") } }.contentShape(Rectangle()) }.accessibilityIdentifier("account-\(a.name)") } }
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
            } footer: { Text("In Schoology on a computer: Calendar, then the export icon. It gives titles and due dates only.") }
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
/// The clock the school runs on. A short list first; the rest is found by typing.
struct ZoneScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var query = ""
    var body: some View {
        let chosen = model.data.preferences.schoolTimeZone, empty = query.trimmingCharacters(in: .whitespaces).isEmpty
        let found = empty ? ZoneBook.suggested([chosen] + SchoolTime.suggestedZones(for: model.data).prefix(1).map { $0 } + [TimeZone.current.identifier]) : ZoneBook.search(query, now: model.now)
        List(found) { p in
            let mine = p.id == ZoneBook.find(chosen)?.id
            Button { model.change("School time: \(p.short(model.now))") { SchoolTime.setZone(p.id, in: &$0) }; dismiss() } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) { Text(p.city).foregroundStyle(look.ink); Text(p.detail(model.now)).font(.footnote).foregroundStyle(look.quiet).lineLimit(1).minimumScaleFactor(0.85) }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 2) { Text(CalendarClock(zone: p.zone, now: model.now).time(model.now)).foregroundStyle(look.ink); Text(p.offsetText(model.now)).font(.footnote).foregroundStyle(look.quiet) }.monospacedDigit().lineLimit(1).fixedSize()
                    if mine { Image(systemName: "checkmark").foregroundStyle(look.accent).fontWeight(.semibold).accessibilityHidden(true) }
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).listRowBackground(look.panel).accessibilityElement(children: .combine).accessibilityAddTraits(mine ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("zone-\(p.id)")
        }
        .overlay { if found.isEmpty { EmptyNote(symbol: "globe", title: "Nothing found", text: "Try a city, a state or GMT+5:30.") } }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "City, state, PST or GMT+5:30").autocorrectionDisabled().textInputAutocapitalization(.never)
        .screen(look).navigationTitle("School time zone").navigationBarTitleDisplayMode(.inline)
    }
}

struct SyncScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var picking = false
    @State private var asking = false
    @State private var removing = false
    @State private var sharesGrades = false
    @State private var takesGrades = true
    @State private var cards = AccountCards()
    @State private var way: SyncWay
    init(way: SyncWay? = nil) { _way = State(initialValue: way ?? .first) }
    var body: some View {
        Form {
            if SyncWay.hasChoice, !model.sync.isOn, !model.isJoining, model.folderToChoose == nil { SyncWays($way) }
            if model.usesDrive || !model.sync.isOn && way == .drive { if let d = drive { DriveSections(d, cards: cards) }; if model.usesDrive { grades } }
            else if model.data.syncLink == nil {
                if way != .here { Section { Text("Connect a Schoology account first. Devices recognise each other by it.") } }
            } else if !model.sync.isOn, way == .here, !model.isJoining, model.folderToChoose == nil {
                if let p = model.sync.problem { Section { Text(p).foregroundStyle(look.warning) } }
            } else if !model.sync.isOn, way == .cloud, ServicePlace.service != nil { AccountSections(door, cards: cards)
            } else if model.nexusAccount != nil { AccountSections(door, cards: cards); grades
            } else if model.sync.isOn {
                Section {
                    LabeledContent(model.sync.usesServer ? "Server" : "Folder", value: model.sync.folderName ?? "")
                    if let at = model.sync.last { LabeledContent("Last exchange", value: at.formatted(.relative(presentation: .named))) }
                    if model.isJoining { HStack { ProgressView(); Text("Waiting for the other device…") }.accessibilityElement(children: .combine) }
                    ForEach(model.sync.report?.seen ?? [], id: \.replica) { d in Label(d.name.isEmpty ? "Another device" : d.name, systemImage: d.replica.hasPrefix("desk") ? "macbook" : "iphone") }
                    if let r = model.sync.report { Text(r.text).font(.footnote).foregroundStyle(look.quiet).accessibilityIdentifier("sync-report") }
                    if let p = model.sync.problem { Text(p).font(.footnote).foregroundStyle(look.warning) }
                    Button(model.sync.isRunning ? "Exchanging…" : "Exchange now") { Task { await model.syncDevices() } }.disabled(model.sync.isRunning).accessibilityIdentifier("exchange")
                }
                grades
                if model.pairingKey != nil { Section { NavigationLink("Add a device") { AddDeviceScreen() }.accessibilityIdentifier("add-device") } }
                Section {
                    Button("Remove other devices", role: .destructive) { removing = true }.accessibilityIdentifier("remove-devices")
                        .confirmationDialog("Remove every other device?", isPresented: $removing, titleVisibility: .visible) { Button("Remove", role: .destructive) { Task { await model.removeOtherDevices() } } } message: { Text("They stop getting changes until you set them up again with a new code. What they already have stays on them.") }
                    Button("Stop on this phone", role: .destructive) { Task { await model.stopSync() } }.accessibilityIdentifier("stop-sync")
                }
            } else if let folder = model.folderToChoose {
                Section {
                    Text(folder.isEmpty ? "Choose the folder your Mac uses." : "Choose the folder “\(folder)”, the one your Mac uses.")
                    Button("Choose the folder") { choose() }.accessibilityIdentifier("choose-folder")
                    Button("Use my server") { asking = true }.accessibilityIdentifier("use-server")
                    Button("Cancel setting up", role: .destructive) { Task { await model.stopSync() } }
                }
                if let p = model.sync.problem { Section { Text(p).foregroundStyle(look.warning) } }
            } else {
                Section { Button("Set up from your Mac") { model.wantsSetup = true }.accessibilityIdentifier("from-mac") } footer: { Text("On the Mac: Settings, Other Devices, Set Up an iPhone. A code from another phone works here too.") }
                Section { Button("Start with this phone") { choose() }.accessibilityIdentifier("choose-folder"); Button("Use my server") { asking = true }.accessibilityIdentifier("use-server") } footer: { Text("Pick a folder your devices can all see, such as one in iCloud Drive. Only they can read what is in it.") }
                if let p = model.sync.problem { Section { Text(p).foregroundStyle(look.warning) } }
            }
            DeletedSection(model.data) { id in model.change("Put back") { Deleted.restore(id, in: &$0) } }
        }
        .formScreen(look).navigationTitle("Other devices").accountCards(cards).onAppear { if SyncWay.hasChoice, model.drive?.isSignedIn == true { way = .drive } }
        .sheet(isPresented: $asking) { ServerSheet { Task { await model.syncDevices() } } }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { if case .success(let u) = $0 { let ok = u.startAccessingSecurityScopedResource(); start(u); if ok { u.stopAccessingSecurityScopedResource() } } }
        .onAppear { sharesGrades = model.home.map { DeviceExchange.sharesGrades(home: $0) } ?? false; takesGrades = model.home.map { DeviceExchange.takesGrades(home: $0) } ?? true }
        .onChange(of: sharesGrades) { _, on in if let h = model.home, DeviceExchange.sharesGrades(home: h) != on { model.shareGrades(on) } }
        .onChange(of: takesGrades) { _, on in if let h = model.home, DeviceExchange.takesGrades(home: h) != on { model.acceptGrades(on) } }
    }
    @ViewBuilder private var grades: some View { Section { Toggle("Share grades with my devices", isOn: $sharesGrades).accessibilityIdentifier("share-grades"); Toggle("Show grades from my devices", isOn: $takesGrades).accessibilityIdentifier("take-grades") } footer: { Text("Turning sharing off erases them from your other devices.") } }
    private var drive: DriveDoor? {
        guard let d = model.drive else { return nil }
        var door = DriveDoor(drive: d, name: UIDevice.current.model, kind: UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone", status: model.sync.problem ?? (model.sync.isRunning ? "Syncing…" : model.sync.last.map { "Up to date, \($0.formatted(.relative(presentation: .named)))." } ?? "Getting ready…"), isTrouble: model.sync.problem != nil, other: model.sync.isOn && !model.usesDrive ? model.sync.folderName : nil, school: model.data.syncLink?.account,
                         enter: { try await model.enterDrive() }, leave: { all in if all, model.usesDrive { try await model.eraseDrive() } else if all { try await d.erase() } else if model.usesDrive { await model.stopSync() } else { await d.leave() } }, now: { if model.usesDrive { await model.syncDevices() } else if d.isIn, model.data.syncLink != nil { try? await model.enterDrive() } }, open: { try await model.openKept($0) })
        door.said = { model.notice = .init(text: $0) }; door.calendar = model.google.isOn ? model.google.all.email ?? "On" : nil
        door.isEmpty = model.data.syncLink == nil && model.data.tasks.isEmpty && model.data.courses.isEmpty; return door
    }
    private var door: AccountDoor {
        var d = AccountDoor(account: model.nexusAccount, name: UIDevice.current.model, kind: UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone", status: model.sync.problem ?? (model.sync.isRunning ? "Syncing…" : model.sync.last.map { "Up to date, \($0.formatted(.relative(presentation: .named)))." } ?? "Getting ready…"), isTrouble: model.sync.problem != nil, other: model.sync.isOn ? model.sync.folderName : nil, first: nil,
                            enter: { try await model.enter($0) }, leave: { await model.stopSync() }, now: { await model.syncDevices() }, newKeys: { try await model.newKeys($0) })
        if Scanner.isThere { d.scanner = { found in AnyView(Scanner(found: found)) } }; return d
    }
    private func choose() { if let u = Launch.value("folder") { start(URL(fileURLWithPath: u, isDirectory: true)) } else { picking = true } }
    private func start(_ u: URL) { if model.startSync(folder: u) { Task { await model.syncDevices() } } }
}

/// A folder on a server of the student's own (WebDAV: Nextcloud, a NAS, a computer at home). Nothing but sealed files goes there.
struct ServerSheet: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    var done: () -> Void
    @State private var address = "https://"
    @State private var user = ""
    @State private var password = ""
    @State private var problem: String?
    @State private var busy = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Address of the folder", text: $address).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("server-address")
                    TextField("Name", text: $user).textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("server-user")
                    SecureField("Password", text: $password).textContentType(.password).accessibilityIdentifier("server-password")
                } footer: { Text(address.lowercased().hasPrefix("http://") ? "Over http:// anyone on the same Wi-Fi could see this password. Use one made only for this, or https://." : "WebDAV: Nextcloud, a NAS or a computer at home. It only ever holds sealed files.") }
                if let problem { Section { Text(problem).foregroundStyle(look.danger).accessibilityIdentifier("server-problem") } }
            }
            .formScreen(look).navigationTitle("My server").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { if busy { ProgressView() } else { Button("Use") { use() }.disabled(address.count < 10).accessibilityIdentifier("server-use") } }
            }
        }
    }
    private func use() {
        busy = true; problem = nil
        Task { do { try await model.startSync(server: SyncServer(address: address, user: user, password: password)); dismiss(); done() } catch { problem = (error as? StoreError)?.message ?? error.localizedDescription }; busy = false }
    }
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

extension View {
    /// A new device of the student's that wants in, asked on whatever screen they are.
    func asksAboutDevices(_ model: MobileModel, isActive: Bool) -> some View { driveAsks({ model.drive }, isActive: isActive, now: { if model.usesDrive { await model.syncDevices() } }, said: { model.notice = .init(text: $0) }) }
}
