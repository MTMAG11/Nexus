import SwiftUI
import NexusCore
import NexusArt

/// Sharing with the student's other devices (Nexus Mobile, another Mac) through a folder they choose. The rules are NexusCore's `DeviceExchange`;
/// this keeps the folder and the code, and says when. The extension is not part of it: it keeps talking to Desk, and Desk passes on what it said.
@MainActor @Observable final class DeviceSync {
    private(set) var folderName: String?
    private(set) var isRunning = false
    private(set) var last = UserDefaults.standard.object(forKey: "devicesLast") as? Date
    private(set) var report: DeviceExchange.Report?
    private(set) var problem: String?
    let introductions = Introductions()
    /// The optional Nexus account. It stands in the folder's place: its server and key are kept as if they were the student's own.
    private(set) var account: NexusAccount?
    @ObservationIgnored private let runner = ExchangeRunner()
    @ObservationIgnored private let watch = ExchangeWatch()
    @ObservationIgnored private var lastTry = Date.distantPast
    var isOn: Bool { folderName != nil }
    /// A device is being added.
    var isExpecting: Bool { isOn && introductions.isExpecting() }
    private static var every: Double { testHome != nil && ProcessInfo.processInfo.environment["NEXUSDESK_SYNC"] != nil ? 10 : 120 }

    // Test data keeps its own things beside itself, away from the real ones and from the keychain.
    private static var testHome: URL? { ProcessInfo.processInfo.environment["NEXUSDESK_HOME"] == nil ? nil : AppPaths.root }
    private enum Name: String { case key = "device-pairing", join = "device-join", server = "device-server", account = "nexus-account", ring = "nexus-drive", days = "nexus-google-calendar", export = "nexus-google-export", creator = "nexus-creator" }
    private static let secrets: [Name: CachedSecret] = [.creator: CachedSecret(SecretStore(service: "com.nexusdesk.app", account: Name.creator.rawValue, label: "Nexus creator code")), .key: CachedSecret(SecretStore(service: "com.nexusdesk.app", account: Name.key.rawValue, label: "Nexus Desk pairing code")), .join: CachedSecret(SecretStore(service: "com.nexusdesk.app", account: Name.join.rawValue, label: "Nexus Desk joining")), .server: CachedSecret(SecretStore(service: "com.nexusdesk.app", account: Name.server.rawValue, label: "Nexus Desk server")), .account: CachedSecret(SecretStore(service: "com.nexusdesk.app", account: Name.account.rawValue, label: "Nexus account on this Mac")), .ring: CachedSecret(SecretStore(service: "com.nexusdesk.app", account: Name.ring.rawValue, label: "Nexus devices in Google Drive")), .days: CachedSecret(SecretStore(service: "com.nexusdesk.app", account: Name.days.rawValue, label: "Google Calendar in Nexus")), .export: CachedSecret(SecretStore(service: "com.nexusdesk.app", account: Name.export.rawValue, label: "Nexus in Google Calendar"))]
    private static func file(_ n: Name, _ h: URL) -> URL { h.appendingPathComponent(n == .key ? "test-pairing" : n == .join ? "test-join" : n == .server ? "test-server" : n == .ring ? "test-drive" : n == .days ? "test-google-calendar" : n == .export ? "test-google-export" : n == .creator ? "test-creator" : "test-account") }
    private static func read(_ n: Name) throws -> String? { if let h = testHome { return try? String(contentsOf: file(n, h), encoding: .utf8) }; return try secrets[n]!.read() }
    /// The sign-in for Google Calendar, which has nothing to do with sharing and is only kept in the same place.
    static func googleDays() -> GoogleDays { GoogleDays((try? read(.days)) ?? nil, file: AppPaths.root.appendingPathComponent("google-calendar.json")) { try write($0, .days) } }
    static func wire(_ e: CalendarExports, _ m: AppModel) { e.use(folder: AppPaths.root, google: (try? read(.export)) ?? nil, here: { [weak m] in var c = Calendar.current; if let m { c.timeZone = m.schoolZone }; return (m?.data ?? AppData(), Date(), c) }) { try write($0, .export) } }
    /// What changes the themes and schedules published from this Mac.
    static let creator = CreatorKeep { ((try? read(.creator)) ?? nil).flatMap(CreatorPass.init(code:)) } write: { try write($0?.code, .creator) }
    private static func write(_ v: String?, _ n: Name) throws {
        guard let h = testHome else { return try secrets[n]!.write(v) }
        let f = file(n, h); if let v { try Data(v.utf8).write(to: f, options: .atomic); FilePermissions.restrict(f) } else if FileManager.default.fileExists(atPath: f.path) { try FileManager.default.removeItem(at: f) }
    }
    /// Which folder, and for which account: another person's account never inherits them.
    private struct Place: Codable { var bookmark: Data; var account: String; var server: String?; var drive: Bool? }
    private static var placeFile: URL { AppPaths.root.appendingPathComponent("devices.json") }
    private static func place() -> Place? { (try? Data(contentsOf: placeFile)).flatMap { try? JSONDecoder().decode(Place.self, from: $0) } }
    private func folder() -> URL? {
        guard let p = Self.place() else { return nil }
        var stale = false
        guard let u = try? URL(resolvingBookmarkData: p.bookmark, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? u.bookmarkData() { try? Self.keep(Place(bookmark: fresh, account: p.account)) }
        return u
    }
    /// Where the devices meet: the folder, or a server of the student's own. Throws in words when it cannot be reached at all.
    private func meeting() throws -> SyncTransport {
        if usesDrive { guard let a = school, let p = drive.place(for: a) else { throw StoreError(DriveTrouble.away.message) }; return p }
        if Self.place()?.server != nil { guard let s = try Self.read(.server).flatMap(SyncServer.init(kept:)) else { throw StoreError("The server’s password is no longer in the keychain. Stop here, then set it up again.") }; return try s.transport() }
        guard let f = folder() else { throw StoreError("The folder was not found. Is iCloud Drive on? Changes are kept here and sent when it is back.") }; return FolderTransport(folder: f)
    }
    var usesServer: Bool { Self.place()?.server != nil }
    /// The student's devices through their own Google Drive (NexusCore `DriveDevices`).
    private(set) var usesDrive = place()?.drive == true
    @ObservationIgnored let drive = DriveDevices((try? read(.ring)) ?? nil) { try write($0, .ring) }
    @ObservationIgnored private var school: SyncAccount?
    /// Shares through the Drive from now on. What was used before is left; nothing here is lost.
    func enterDrive(_ model: AppModel) async throws {
        guard drive.isIn else { return }; guard let a = model.data.syncLink?.account else { throw StoreError("Connect Nexus Extension first, or open one of your Schoology accounts here.") }; if usesDrive { return await exchange(model) }
        if isOn { try await stop() }; try begin(SyncWay.drive.title, nil, model) { Place(bookmark: Data(), account: $0, drive: true) }; try? Self.write(nil, .server); usesDrive = true; school = a; await exchange(model)
    }
    /// The work of a Schoology account that is kept with the student's devices. On a Mac there is one at a time.
    func openKept(_ k: DeviceRing.Kept, model: AppModel) async throws {
        if model.data.syncLink == nil { try Backup.safetyCopy(model.store, directory: AppPaths.backups, label: "before-devices") }
        try model.store.mutate { try SharedSync.adopt(k.account, in: &$0, replica: model.store.replica, now: Date()) }; model.adopted(); try await enterDrive(model)
    }
    func eraseDrive() async throws { await runner.stop(); try await drive.erase(); try await stop() }
    private static func keep(_ p: Place) throws { try JSONEncoder().encode(p).write(to: placeFile, options: .atomic); FilePermissions.restrict(placeFile) }

    /// What the shared folder is called. The development installation has one of its own, so it never meets the released app's.
    static var cloudFolder: String { isInstalledDev ? "Nexus Dev" : "Nexus" }
    /// Set by scripts/install-dev.sh: separate data, but the real iCloud Drive, so that it can be tried with a real phone.
    private static var isInstalledDev: Bool { testHome != nil && ProcessInfo.processInfo.environment["NEXUSDESK_ICLOUD"] == "1" }
    /// iCloud Drive, when it is on. Test data has a folder of its own in its place.
    static var cloud: URL? {
        if let h = testHome, !isInstalledDev { return h.appendingPathComponent("Cloud", isDirectory: true) }
        let u = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true); return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    init() {
        guard Self.place() != nil else { return }
        folderName = Self.place()?.server ?? folder()?.lastPathComponent ?? "Folder not found"
        account = (try? Self.read(.account)).flatMap { $0 }.flatMap(NexusAccount.init(kept:))
        introductions.ask((try? Self.read(.join)).flatMap { $0 }.flatMap(JoinRequest.init(text:)))
    }

    private var isChanging = false
    private static func key() throws -> PairingKey? { try read(.key).flatMap(PairingKey.init(text:)) }
    private static let name = Host.current().localizedName ?? "Mac"
    private func me(_ model: AppModel) -> Device { Device(replica: model.store.replica, name: Self.name) }

    /// The first device makes the key. With a code from a device that shares already, the key comes from that one, and until then nothing is shared.
    func start(_ url: URL, code: SetupCode? = nil, model: AppModel) throws { try begin(url.lastPathComponent, code, model) { Place(bookmark: try url.bookmarkData(), account: $0) }; try? Self.write(nil, .server) }
    /// The same through a server of the student's own. It is asked first, so a wrong password is not kept.
    func start(_ s: SyncServer, code: SetupCode? = nil, model: AppModel) async throws { try await s.check(); let was = try Self.read(.server); try Self.write(s.kept, .server); do { try begin(s.name, code, model) { Place(bookmark: Data(), account: $0, server: s.name) } } catch { try? Self.write(was, .server); throw error } }
    /// Shares through the account from now on. What the devices used before is left; nothing here is lost.
    func enter(_ a: NexusAccount, model: AppModel) async throws {
        guard let school = model.data.syncLink?.account else { throw StoreError("Connect Nexus Extension first, under Schoology, so Nexus knows whose work this is.") }
        let place = try a.place(for: school); try await a.schools(adding: school); try await place.server.check(); if isOn { try await stop() }
        try Self.write(a.kept, .account); try Self.write(place.server.kept, .server)
        do { try begin(place.server.name, nil, model) { Place(bookmark: Data(), account: $0, server: place.server.name) }; try Self.write(place.key.text, .key); account = a } catch { try? await stop(); throw error }
    }
    /// The account as it is from now on, with everything that follows from its key.
    private func keep(_ a: NexusAccount, _ school: SyncAccount) throws { let p = try a.place(for: school); try Self.write(a.kept, .account); try Self.write(p.key.text, .key); try Self.write(p.server.kept, .server); account = a }
    /// This Mac's own key changes once a week, and one that was on its way when something broke off is settled.
    private func tend(_ school: SyncAccount) async throws {
        guard let a = account, a.isDue() else { return }; guard !isChanging else { throw CancellationError() }
        let t = try await a.tended(); guard account == a, isOn, !isChanging else { throw CancellationError() }; try keep(t, school)
    }
    func newKeys(_ code: String, model: AppModel) async throws {
        guard let a = account, let school = model.data.syncLink?.account else { return }; isChanging = true; defer { isChanging = false }; await runner.stop()
        let t = try await a.newKeys(code) { try keep($0, school) }; try keep(t, school); try await t.schools(adding: school); isChanging = false; await exchange(model)
    }
    private func begin(_ name: String, _ code: SetupCode?, _ model: AppModel, _ made: (String) throws -> Place) throws {
        guard let account = code?.account ?? model.data.syncLink?.account else { throw StoreError("Connect Nexus Extension first, or use a code from your iPhone. Devices recognise each other by the Schoology account.") }
        let place = try made(account.scope)
        try Backup.safetyCopy(model.store, directory: AppPaths.backups, label: "before-devices")
        if code != nil { try model.store.mutate { try SharedSync.adopt(account, in: &$0, replica: model.store.replica, now: Date()) }; model.adopted() }
        if let code { let r = JoinRequest(code, me: me(model)); try Self.write(r.text, .join); introductions.ask(r) } else { try Self.write(PairingKey().text, .key) }
        do { try Self.keep(place) } catch { try? Self.write(nil, code == nil ? .key : .join); introductions.clear(); throw error }
        folderName = name; problem = nil; report = nil; watch(model)
    }
    /// Stops on this Mac only, and returns when an exchange that was running has really ended.
    func stop() async throws {
        folderName = nil; introductions.clear(); let drove = usesDrive; usesDrive = false
        if FileManager.default.fileExists(atPath: Self.placeFile.path) { try FileManager.default.removeItem(at: Self.placeFile) }
        await runner.stop(); if drove { if drive.trouble?.isOver == true { drive.over() } else if drive.isIn { await drive.leave() } }
        try Self.write(nil, .key); try Self.write(nil, .join); try Self.write(nil, .server); try Self.write(nil, .account); account = nil
        report = nil; problem = nil; last = nil; UserDefaults.standard.removeObject(forKey: "devicesLast")
    }

    // MARK: Devices that join, and leave

    /// A code for one more device. This Mac answers for half an hour, as long as Nexus Desk stays open, whether or not the code is still on the screen.
    func newCode(_ model: AppModel) throws -> SetupCode {
        guard let a = model.data.syncLink?.account, try Self.key() != nil else { throw StoreError("The key your devices share is no longer in the keychain. Stop sharing on this Mac, then start again.") }
        let c = SetupCode(account: a, school: a.host.replacingOccurrences(of: ".schoology.com", with: ""), folder: folderName)
        introductions.show(c); watch(model); return c
    }
    /// The device that used this code: it has the key, and what it wrote has been read.
    func arrived(_ c: SetupCode) -> Device? { introductions.joined(c).flatMap { d in report?.seen.first { $0.replica == d.replica } } }
    /// Looks every few seconds while a device is being added.
    private func watch(_ model: AppModel) { introductions.watch { [weak self, weak model] in guard let self, let model else { return false }; return await self.look(model) } }
    private func look(_ model: AppModel) async -> Bool {
        guard isOn, let place = Self.place(), let account = model.data.syncLink?.account, place.account == account.scope else { return false }
        guard introductions.isExpecting() else { if introductions.unseen(report?.seen ?? []) { await exchange(model); return true }; return false }
        do {
            let place = try meeting()
            switch try await introductions.round(with: Self.key(), as: me(model), via: place) {
            case .nothing: break
            case .gave: await exchange(model)
            case .key(let k, _): try Self.write(k.text, .key); try Self.write(nil, .join); report = nil; problem = nil; await exchange(model)
            case .taken: try leftOut(Introductions.takenText)
            case .over: try leftOut(Introductions.overText)
            }
        } catch { problem = (error as? StoreError)?.localizedDescription ?? "The folder could not be reached. It is tried again." }
        return isOn && (introductions.isExpecting() || introductions.unseen(report?.seen ?? []))
    }
    /// The code led nowhere. A Mac that shared before goes on as it was; a new one is back at the start.
    private func leftOut(_ why: String) throws {
        try Self.write(nil, .join)
        if try Self.key() == nil { try? FileManager.default.removeItem(at: Self.placeFile); folderName = nil }
        problem = why
    }
    /// Shuts every other device out: this Mac takes a new key, and each device that is still wanted gets it with a new code.
    func removeOthers(_ model: AppModel) async throws {
        let place = try meeting()
        introductions.clear(); await runner.stop()
        do { try await DeviceExchange.shutOut(from: model.store, via: place, home: AppPaths.root) } catch { throw StoreError("The folder could not be cleared, so the other devices still share. Try again. \(error.localizedDescription)") }
        try Self.write(PairingKey().text, .key); report = nil; problem = nil; model.refreshGrades()
        await exchange(model)
    }

    /// Soon after a change, as soon as another device's file is seen to differ, and every two minutes in any case.
    func soon(_ model: AppModel) { if isOn { runner.soon { await self.exchange(model) } } }
    /// Somebody came back to the window: look now.
    func returned(_ model: AppModel) { watch.stirred(); tick(model) }
    func tick(_ model: AppModel) { if isOn, introductions.isExpecting() { watch(model) }; if isOn, !runner.isDue { look(model) } }
    private func look(_ model: AppModel) {
        guard let place = try? meeting() else { if Date().timeIntervalSince(lastTry) >= Self.every { Task { await exchange(model) } }; return }
        Task { if await watch.hasNews(place, mine: DeviceExchange.name(model.store.replica), anywayAfter: Self.every), !runner.isDue { await exchange(model) } }
    }

    func exchange(_ model: AppModel) async {
        guard let place = Self.place() else { return }
        guard let account = model.data.syncLink?.account else { problem = "Waiting for Nexus Extension to be connected again."; return }
        guard place.account == account.scope else {                 // Desk was linked to someone else since
            do { try await stop(); try DeviceExchange.forget(home: AppPaths.root); model.refreshGrades() } catch { problem = error.localizedDescription }
            return
        }
        if introductions.request != nil, (try? Self.key()) == nil { return }          // not one of them yet
        lastTry = Date(); isRunning = true; school = account
        let home = AppPaths.root, store = model.store
        await runner.run({
            if self.usesDrive {
                let p = try await self.drive.ready(for: account, name: account.host.replacingOccurrences(of: ".schoology.com", with: "")); await self.watch.begins(p.place, mine: DeviceExchange.name(store.replica))
                return try await DeviceExchange(account: account, key: p.key, name: self.me(model).name).run(store, via: p.place, home: home)
            }
            try await self.tend(account); guard let key = try Self.key() else { throw StoreError("The key your devices share is no longer in the keychain. Stop here, then set this Mac up again.") }
            let place = try self.meeting()
            await self.watch.begins(place, mine: DeviceExchange.name(store.replica))
            return try await DeviceExchange(account: account, key: key, name: self.me(model).name).run(store, via: place, home: home)
        }, done: { result in
            switch result {
            case .success(let r):
                self.report = r; self.problem = nil; self.last = Date(); UserDefaults.standard.set(Date(), forKey: "devicesLast")
                model.deviceNews(r)
                if self.usesDrive, let news = self.drive.news() { model.statusMessage = news }
            case .failure(let e):
                if let t = e as? DriveDevices.Trouble, t.isOver { Task { try? await self.stop(); self.problem = t.localizedDescription; model.statusMessage = t.news }; return }
                self.problem = (e as? StoreError)?.localizedDescription ?? (e as? DriveDevices.Trouble)?.localizedDescription ?? (e as? DriveTrouble)?.message ?? "The folder could not be reached. Changes are kept here and sent next time."
            }
        })
        if !runner.isBusy { isRunning = false }
    }
}

extension SettingsView {
    struct Devices: View {
        @Environment(AppModel.self) private var model
        @State private var typed = ""
        @State private var asking = false
        @State private var problem: String?
        @State private var removing = false
        @State private var stopping = false
        @State private var way = SyncWay.first
        @State private var shares = DeviceExchange.sharesGrades(home: AppPaths.root)
        @State private var takes = DeviceExchange.takesGrades(home: AppPaths.root)
        var cards: AccountCards
        private var sync: DeviceSync { model.devices }

        var body: some View {
            if !sync.isOn, SyncWay.hasChoice { SyncWays($way) }
            if sync.usesDrive || !sync.isOn && way == .drive { DriveSections(driveDoor, cards: cards); if sync.usesDrive { grades } }
            else if !sync.isOn, way == .here { if let p = sync.problem { SwiftUI.Section { Label(p, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.warm) } } }
            else if model.data.syncLink == nil {
                SwiftUI.Section("Other devices") { Hint("To set up an iPhone from this Mac, connect Nexus Extension first, under Schoology. If Nexus on your iPhone is signed in already, join it here instead.") }
                setup
            } else {
                if sync.account != nil || way == .cloud && ServicePlace.service != nil { AccountSections(door, cards: cards) }
                if sync.account == nil, sync.isOn || way == .other { SwiftUI.Section("iPhone") {
                    LabeledContent("Nexus on your iPhone") { Button("Set Up an iPhone…") { settingUp = true } }
                    if !sync.isOn { Hint("Schoolwork, done marks, tasks, events, how your courses look and themes are shared. Grades only if you say so.") }
                }
                .sheet(isPresented: $settingUp) { IPhoneSetup() } }
                if sync.account != nil { grades } else if sync.isOn { running } else if way == .other { setup }
            }
            DeletedSection(model.data) { id in try? model.store.mutate { Deleted.restore(id, in: &$0) }; model.adopted(); sync.soon(model) }.onAppear { if SyncWay.hasChoice, sync.drive.isSignedIn { way = .drive } }
        }
        #if DEBUG
        @State private var settingUp = ProcessInfo.processInfo.environment["NEXUSDESK_SETUPSHEET"] == "1"
        #else
        @State private var settingUp = false
        #endif
        @ViewBuilder private var setup: some View {
            SwiftUI.Section("Join devices that share already") {
                LabeledContent("Setup code") { TextField("Setup code", text: $typed, prompt: Text("Paste it from the other device")).labelsHidden().multilineTextAlignment(.trailing).font(.system(.body, design: .monospaced)) }
                LabeledContent("The folder they use") { HStack { Button("Use My Server…") { asking = true }; Button("Choose the Same Folder…") { join() } }.disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty) }
                    .sheet(isPresented: $asking) { ServerCard { s in try await sync.start(s, code: SetupCode(text: typed), model: model); typed = "" } }
                Hint("On an iPhone: Settings, Other devices, Add a device. On a Mac: Settings, Other Devices, Set Up an iPhone.")
                if let p = problem ?? sync.problem { Label(p, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            }
        }
        @ViewBuilder private var running: some View {
            SwiftUI.Section("Other devices") {
                LabeledContent(sync.usesServer ? "Server" : "Folder", value: sync.folderName ?? "")
                if sync.introductions.request != nil { LabeledContent("Joining") { HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Waiting for the other device…") } }; Hint("Keep Nexus open there. iCloud can take a few minutes.") }
                ForEach(sync.report?.seen ?? [], id: \.replica) { d in LabeledContent(d.name.isEmpty ? "Another device" : d.name) { Text("Shares with this Mac") } }
                if sync.last != nil { LabeledContent("Last exchange", value: Format.stamp(sync.last)) }
                if let r = sync.report, r.devices == 0 || r.foreign + r.damaged + r.newer > 0 { Text(r.text).foregroundStyle(.secondary) }
                if let p = problem ?? sync.problem { Label(p, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.warm) }
                Button(sync.isRunning ? "Exchanging…" : "Exchange Now") { Task { await sync.exchange(model) } }.disabled(sync.isRunning)
                Button("Remove Other Devices…", role: .destructive) { removing = true }
                    .confirmationDialog("Remove every other device?", isPresented: $removing) {
                        Button("Remove", role: .destructive) { Task { do { try await sync.removeOthers(model); problem = nil } catch { problem = error.localizedDescription } } }
                    } message: { Text("For a lost device, or a code someone else saw. The others stop getting changes until you set them up again with a new code. What they already have stays on them.") }
            }
            grades
            SwiftUI.Section {
                Button("Stop on This Mac…", role: .destructive) { stopping = true }
                    .confirmationDialog("Stop sharing with your other devices?", isPresented: $stopping) {
                        Button("Stop", role: .destructive) { Task { do { try await sync.stop(); problem = nil } catch { problem = error.localizedDescription } } }
                    } message: { Text("Everything here stays. What this Mac put in the folder stays there, sealed, until you delete it.") }
            }
        }
        @ViewBuilder private var grades: some View {
            SwiftUI.Section("Grades") {
                Toggle("Share this Mac’s grades with my devices", isOn: $shares)
                    .onChange(of: shares) { _, on in answer { if DeviceExchange.sharesGrades(home: AppPaths.root) != on { try DeviceExchange.shareGrades(on, home: AppPaths.root) } } }
                Toggle("Show grades from my devices", isOn: $takes)
                    .onChange(of: takes) { _, on in answer { if DeviceExchange.takesGrades(home: AppPaths.root) != on { try DeviceExchange.acceptGrades(on, home: AppPaths.root) } } }
                Hint("Turning sharing off asks your other devices to erase the grades this Mac gave them.")
            }
        }
        private var driveDoor: DriveDoor {
            var d = DriveDoor(drive: sync.drive, name: Host.current().localizedName ?? "Mac", kind: "mac", status: sync.problem ?? (sync.isRunning ? "Syncing…" : sync.last.map { "Up to date, \(Format.stamp($0))." } ?? "Getting ready…"), isTrouble: sync.problem != nil, other: sync.isOn && !sync.usesDrive ? sync.folderName : nil, school: model.data.syncLink?.account,
                      enter: { try await sync.enterDrive(model) }, leave: { all in if all { try await sync.eraseDrive() } else if sync.usesDrive { try await sync.stop() } else { await sync.drive.leave() } }, now: { if sync.usesDrive { await sync.exchange(model) } else if model.data.syncLink != nil { try? await sync.enterDrive(model) } }, open: { try await sync.openKept($0, model: model) })
            d.said = { model.statusMessage = $0 }; d.calendar = model.google.isOn ? model.google.all.email ?? "On" : nil; d.isEmpty = model.data.syncLink == nil && model.data.tasks.isEmpty && model.data.courses.isEmpty; return d
        }
        private var door: AccountDoor {
            AccountDoor(account: sync.account, name: "Mac", kind: "mac", status: sync.problem ?? (sync.isRunning ? "Syncing…" : sync.last.map { "Up to date, \(Format.stamp($0))." } ?? "Getting ready…"), isTrouble: sync.problem != nil, other: sync.isOn ? sync.folderName : nil, first: nil,
                        enter: { try await sync.enter($0, model: model) }, leave: { try await sync.stop() }, now: { await sync.exchange(model) }, newKeys: { try await sync.newKeys($0, model: model) })
        }
        private func answer(_ change: () throws -> Void) {
            do { try change(); problem = nil } catch { problem = error.localizedDescription }
            shares = DeviceExchange.sharesGrades(home: AppPaths.root); takes = DeviceExchange.takesGrades(home: AppPaths.root)
            model.refreshGrades(); Task { await sync.exchange(model) }
        }
        private func join() {
            problem = nil
            do {
                let code = try SetupCode(text: typed)
                let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = false; panel.prompt = "Use This Folder"; panel.message = code.folder.map { "Choose the folder “\($0)”." } ?? ""
                guard panel.runModal() == .OK, let url = panel.url else { return }
                try sync.start(url, code: code, model: model); typed = ""
            } catch { problem = (error as? SetupCode.Problem)?.text ?? error.localizedDescription }
        }
    }
}

#if DEBUG
/// Test data only: `NEXUSDESK_SYNC=<folder>` shares through that folder. A setup code in the file `<folder>-join`, or the one `NEXUSDESK_JOIN` names, is used; otherwise this is the first
/// device, and a new setup code is written to `<folder>-code` at each start, and again whenever that file is taken away.
@MainActor enum DeviceSyncTest {
    static func startIfRequested(_ model: AppModel) {
        guard model.isTestData, let f = ProcessInfo.processInfo.environment["NEXUSDESK_SYNC"] else { return }
        let sync = model.devices, join = try? String(contentsOfFile: ProcessInfo.processInfo.environment["NEXUSDESK_JOIN"] ?? f + "-join", encoding: .utf8)
        do {
            if !sync.isOn { try sync.start(URL(fileURLWithPath: f, isDirectory: true), code: join.map { try SetupCode(text: $0) }, model: model) }
            if ProcessInfo.processInfo.environment["NEXUSDESK_SYNCGRADES"] == "1" { try DeviceExchange.shareGrades(true, home: AppPaths.root) }
        } catch { NSLog("device sync test: %@", "\(error)"); return }
        guard join == nil else { return }
        Task { while !Task.isCancelled { if !FileManager.default.fileExists(atPath: f + "-code") { try? sync.newCode(model).text.write(toFile: f + "-code", atomically: true, encoding: .utf8) }; try? await Task.sleep(for: .seconds(2)) } }
    }
}
#endif

extension View {
    /// A new device of the student's that wants in, asked in whichever window they have in front of them.
    func asksAboutDevices(_ model: AppModel) -> some View { driveAsks({ model.devices.drive }, isActive: true, now: { if model.devices.usesDrive { await model.devices.exchange(model) } }, said: { model.statusMessage = $0 }) }
}
