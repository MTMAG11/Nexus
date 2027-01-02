import SwiftUI
import UniformTypeIdentifiers
import NexusCore
import NexusArt

struct SettingsView: View {
    @AppStorage(AppDelegate.quietKey) private var quietLogin = true
    enum Tab: String, CaseIterable { case general = "General", appearance = "Appearance", browser = "Browser & Links", planning = "Planning", schoology = "Schoology", devices = "Other Devices", apple = "Calendar & Reminders", notifications = "Notifications", data = "Data"
        var icon: String { switch self { case .general: return "gearshape"; case .appearance: return "paintpalette"; case .browser: return "link"; case .planning: return "calendar.badge.clock"; case .schoology: return "graduationcap"; case .devices: return "iphone"; case .apple: return "calendar"; case .notifications: return "bell"; case .data: return "externaldrive" } }
    }
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @AppStorage("settingsTab") private var tab = Tab.general
    @State private var feedText = ""
    @State private var confirmUnlink = false
    @State private var restoreURL: URL?
    @State private var restorePassword = ""
    @State private var encryptBackup = false
    @State private var password = ""
    @State private var passwordAgain = ""
    @State private var protecting = false
    @State private var protectPassword = ""
    @State private var protectAgain = ""
    @State private var checkPassword = ""
    @State private var checked: [URL: Recovery.BackupInfo] = [:]
    @AppStorage("menuBarEnabled") private var menuBarEnabled = false

    @State private var cards = AccountCards()
    private struct Cards: ViewModifier { var cards: AccountCards?; func body(content: Content) -> some View { if let cards { content.accountCards(cards) } else { content } } }
    var body: some View {
        HStack(spacing: 0) {
            // The same side bar as the main window's, so Settings is another page of Nexus and not another program.
            VStack(alignment: .leading, spacing: 2) { ForEach(Tab.allCases, id: \.self) { t in NavRow(icon: t.icon, title: t.rawValue, selected: tab == t, compact: false) { tab = t } }; Spacer(minLength: 0) }
                .padding(10).padding(.top, 4).frame(width: 236).background(desk.sidebar)
            Rectangle().fill(desk.border).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                if tab == .appearance { LibraryView() } else {
                    Text(tab.rawValue).font(desk.font(22, heading: true)).accessibilityAddTraits(.isHeader).padding(.horizontal, 26).padding(.top, 20)
                    Form {
                        Group {
                            switch tab {
                            case .general: general
                            case .appearance: EmptyView()
                            case .browser: BrowserSettings()
                            case .planning: planning
                            case .schoology: schoology
                            case .devices: Devices(cards: cards)
                            case .apple: apple
                            case .notifications: notifications
                            case .data: data
                            }
                        }.listRowBackground(desk.surface)
                    }
                    .formStyle(.grouped).scrollContentBackground(.hidden).buttonStyle(QuietPill()).modifier(Cards(cards: tab == .devices ? cards : nil)).id(tab)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(desk.bg)
        }
        .foregroundStyle(desk.text).frame(width: 1000, height: 680)
        .onDisappear { model.tryingTheme = nil }
        .alert("Restore this backup?", isPresented: Binding(get: { restoreURL != nil }, set: { if !$0 { restoreURL = nil } })) {
            if let url = restoreURL, Backup.isEncrypted(url) { SecureField("Backup password", text: $restorePassword) }
            Button("Replace Current Data", role: .destructive) {
                if let url = restoreURL { model.restore(url, password: restorePassword.isEmpty ? nil : restorePassword) }
                restorePassword = ""
            }
            Button("Cancel", role: .cancel) { restorePassword = "" }
        } message: {
            Text("Everything in Nexus Desk is replaced with the backup. A copy of your current data is saved first in the data folder, \(model.data.preferences.backupProtection == nil ? "without encryption" : "encrypted like your automatic backups").")
        }
    }

    private func pref<V>(_ path: WritableKeyPath<Preferences, V>) -> Binding<V> {
        Binding(get: { model.data.preferences[keyPath: path] }, set: { value in model.edit { $0.preferences[keyPath: path] = value } })
    }

    @ViewBuilder private var planning: some View {
        SwiftUI.Section("When you can work") {
            let availability = model.availability
            if availability.isDefault { Hint("A starting point. Change it to match your week.") }
            ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { weekday in
                let window = availability.days[weekday]?.first
                HStack {
                    Text(Calendar.current.weekdaySymbols[weekday - 1]).frame(width: 100, alignment: .leading)
                    Toggle("Available", isOn: Binding(get: { window != nil }, set: { on in
                        var next = availability
                        next.days[weekday] = on ? [.init(startMinute: 16 * 60, endMinute: 20 * 60)] : []
                        model.setAvailability(next)
                    })).labelsHidden()
                    if let window {
                        Picker("From", selection: Binding(get: { window.startMinute }, set: { setWindow(weekday, start: $0, end: max($0 + 30, window.endMinute)) })) {
                            ForEach(Array(stride(from: 0, to: 24 * 60, by: 30)), id: \.self) { Text(clock($0)).tag($0) }
                        }.labelsHidden().fixedSize()
                        Text("to")
                        Picker("To", selection: Binding(get: { window.endMinute }, set: { setWindow(weekday, start: min(window.startMinute, $0 - 30), end: $0) })) {
                            ForEach(Array(stride(from: 30, through: 24 * 60, by: 30)), id: \.self) { Text(clock($0)).tag($0) }
                        }.labelsHidden().fixedSize()
                    } else { Text("Not working").foregroundStyle(.secondary) }
                    Spacer()
                }
            }
        }
        SwiftUI.Section("Estimates") {
            Toggle("Show estimates in lists", isOn: Binding(get: { model.data.preferences.showEstimates == true }, set: { on in model.edit { $0.preferences.showEstimates = on ? true : nil } }))
        }
        SwiftUI.Section("Menu bar") {
            Toggle("Show Nexus Desk in the menu bar", isOn: $menuBarEnabled)
            Picker("Text beside the icon", selection: Binding(get: { model.data.preferences.menuBarTitle ?? "none" }, set: { v in model.edit { $0.preferences.menuBarTitle = v == "none" ? nil : v } })) {
                Text("Nothing").tag("none"); Text("Current or next class").tag("class"); Text("Next deadline").tag("deadline"); Text("Rotation day").tag("rotation")
            }
        }
        SwiftUI.Section("Classes") {
            Toggle("Notify before a class starts", isOn: Binding(get: { model.data.preferences.notifyClasses == true }, set: { on in model.edit { $0.preferences.notifyClasses = on ? true : nil }; model.refreshNotifications() }))
            if model.data.preferences.notifyClasses == true {
                Picker("Minutes before", selection: Binding(get: { model.data.preferences.classLeadMinutes ?? 5 }, set: { v in model.edit { $0.preferences.classLeadMinutes = v }; model.refreshNotifications() })) {
                    ForEach([0, 2, 5, 10, 15], id: \.self) { Text("\($0)").tag($0) }
                }
            }
        }
    }

    private func setWindow(_ weekday: Int, start: Int, end: Int) {
        var next = model.availability
        next.days[weekday] = [.init(startMinute: max(0, start), endMinute: min(24 * 60, end))]
        model.setAvailability(next)
    }

    private func clock(_ minute: Int) -> String {
        let d = Calendar.current.date(bySettingHour: minute / 60 % 24, minute: minute % 60, second: 0, of: Date()) ?? Date()
        return minute >= 24 * 60 ? "Midnight" : d.formatted(date: .omitted, time: .shortened)
    }

    @ViewBuilder private var general: some View {
        UpdateSection()
        SwiftUI.Section("Quick capture") {
            Toggle("Global shortcut ⌃⌥Space", isOn: Binding(get: { model.data.preferences.quickCaptureEnabled }, set: { on in
                model.edit { $0.preferences.quickCaptureEnabled = on }
                model.applyHotKeySetting()
            }))
            if model.hotKeyUnavailable { Label("Another app is already using ⌃⌥Space.", systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            Toggle("Open Nexus Desk at login", isOn: Binding(get: { model.launchAtLogin }, set: { model.launchAtLogin = $0 }))
            if model.launchAtLogin { Toggle("Stay in the background then", isOn: $quietLogin) }
        }
        SwiftUI.Section("Keyboard") {
            ForEach([("Search", "⌘K"), ("New task", "⌘N"), ("New event", "⇧⌘N"), ("New assignment", "⇧⌘A"), ("Quick capture", "⇧⌘K"),
                     ("Switch section", "⌘1 – ⌘7"), ("Calendar back / today / forward", "⌘[  ⌘T  ⌘]"), ("Sync Schoology", "⌘R")], id: \.0) {
                LabeledContent($0.0, value: $0.1)
            }
        }
    }

    @ViewBuilder private var schoology: some View {
        if model.hasTimetable {
            SwiftUI.Section("Timetable") {
                Button("Academic Periods…") { model.timetableSheet = .academic }
            }
        }
        SwiftUI.Section("School time zone") {
            ZonePicker(title: "Class times and deadlines follow", chosen: model.data.preferences.schoolTimeZone) { model.setSchoolTimeZone($0) }
            if model.data.preferences.schoolTimeZone == nil { Hint("Until it is set, some deadlines keep only their day.") }
        }
        SwiftUI.Section("Calendar feed (iCal)") {
            if model.hasFeedURL {
                LabeledContent("Feed address", value: "Saved in your keychain")
                LabeledContent("Last successful sync", value: Format.stamp(SyncHistory.lastSuccess(.ical, in: model.data)))
                Picker("Refresh every", selection: pref(\.icalRefreshMinutes)) {
                    Text("15 minutes").tag(15); Text("30 minutes").tag(30); Text("1 hour").tag(60); Text("4 hours").tag(240); Text("Daily").tag(1440)
                }
                HStack {
                    Button(model.syncingFeed ? "Syncing…" : "Sync Now") { Task { await model.syncFeed() } }.disabled(model.syncingFeed)
                    Spacer()
                    Button("Remove Feed", role: .destructive) { model.removeFeedURL() }
                }
            } else {
                SecureField("Paste your Schoology iCal link", text: $feedText)
                Button("Connect") { model.setFeedURL(feedText); if model.hasFeedURL { feedText = "" } }.disabled(feedText.isEmpty)
                Hint("In Schoology, open Calendar and look for the export or iCal link. Treat it like a password.")
            }
            if let error = model.feedError { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
        }
        SwiftUI.Section("Browser extension") {
            HStack(alignment: .top, spacing: 8) {
                Circle().fill(model.connection.dot).frame(width: 8, height: 8).padding(.top, 5)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.connectionLabel).fontWeight(.medium)
                    Text(model.connectionDetail).deskFont(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Check Now") { model.checkNow() }
            }
            LabeledContent("Direct connection to Chrome", value: model.bridgeInstalled ? "Installed" : "Not installed")
            HStack {
                Button(model.bridgeInstalled ? "Reinstall" : "Install Connection") { model.installBridge() }
                if model.bridgeInstalled { Button("Remove") { model.removeBridge() } }
                Spacer()
                Button("Import File…") { model.chooseImportFile() }
            }
            LabeledContent("Last import", value: Format.stamp(SyncHistory.lastSuccess(.browserExtension, in: model.data)))
            Toggle("Mark work done when Schoology first shows it as handed in", isOn: Binding(
                get: { model.data.preferences.completeWhenSubmitted == true },
                set: { on in model.edit { $0.preferences.completeWhenSubmitted = on } }))
        }
        SwiftUI.Section("Schoology on this Mac") { SchoolAccountRows() }
        SwiftUI.Section("Done marks sync") {
            if let link = model.data.syncLink {
                LabeledContent("Linked to", value: "\(link.account.host), account \(link.account.userId)")
                LabeledContent("Last change received", value: Format.stamp(link.lastExchange))
                Button("Unlink…") { confirmUnlink = true }
                    .confirmationDialog("Stop syncing done marks?", isPresented: $confirmUnlink) {
                        Button("Unlink", role: .destructive) { model.unlinkSync() }
                    } message: {
                        Text("Your assignments and marks stay here. To sync again, set it up from the extension. This copy of Nexus Desk is meant for one Schoology account.")
                    }
            } else {
                Hint("Off. In Nexus Extension, open Settings › Nexus Desk and press Connect.")
            }
        }
        let scanned = model.data.courses.filter { $0.lastScannedAt != nil && !$0.archived }.sorted { $0.name < $1.name }
        if !scanned.isEmpty {
            SwiftUI.Section("Course coverage") {
                ForEach(scanned) { course in
                    let count = model.data.assignments.filter { $0.courseID == course.id && $0.deletedAt == nil }.count
                    VStack(alignment: .leading, spacing: 2) {
                        LabeledContent(course.name) {
                            Text("\(count) assignment\(count == 1 ? "" : "s") · \(Format.stamp(course.lastScannedAt))")
                        }
                        if course.scanComplete == false { Text("The last sync of this course was incomplete.").deskFont(.caption).foregroundStyle(Theme.warm) }
                        ForEach(course.scanWarnings ?? [], id: \.self) { Text($0).deskFont(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
        }
        SwiftUI.Section("History") {
            if model.data.syncRuns.isEmpty { Hint("No imports yet.") }
            ForEach(model.data.syncRuns.reversed().prefix(20)) { run in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Image(systemName: run.status == .success ? "checkmark.circle.fill" : run.status == .partial ? "exclamationmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(run.status == .success ? .green : run.status == .partial ? Theme.warm : .red)
                        Text(run.source.label)
                        Spacer()
                        Text(Format.stamp(run.date)).foregroundStyle(.secondary)
                    }
                    Text(run.status == .failed ? run.message
                         : "\(run.added) new · \(run.updated) updated · \(run.unchanged) unchanged · \(run.removed) removed · \(run.conflicts) to review")
                        .deskFont(.caption).foregroundStyle(.secondary)
                    if run.status != .failed && !run.message.isEmpty { Text(run.message).deskFont(.caption).foregroundStyle(.secondary) }
                }
            }
        }
    }

    @ViewBuilder private var apple: some View {
        let service = model.calendar
        SwiftUI.Section("Apple Calendar") {
            if service.calendarAccess {
                Hint("Only the calendars you switch on are shown.")
                ForEach(service.calendars()) { c in
                    Toggle(isOn: Binding(get: { model.data.preferences.selectedCalendarIDs.contains(c.id) }, set: { on in
                        model.edit { d in
                            d.preferences.selectedCalendarIDs.removeAll { $0 == c.id }
                            if on { d.preferences.selectedCalendarIDs.append(c.id) }
                        }
                    })) {
                        HStack { Circle().fill(Color(hex: c.colorHex)).frame(width: 9, height: 9); Text(c.title); Text(c.account).foregroundStyle(.secondary) }
                    }
                }
            } else if service.calendarDenied {
                Hint("Access was declined. Allow Nexus Desk under System Settings › Privacy & Security › Calendars.")
            } else {
                Button("Allow Calendar Access…") { Task { await model.enableCalendars() } }
            }
        }
        GoogleCalendarParts(model.google)
        CalendarExportParts(model.exports, ask: { try? await model.calendar.requestCalendarAccess() }, settings: { if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") { NSWorkspace.shared.open(u) } })
        SwiftUI.Section("Apple Reminders") {
            if service.reminderAccess {
                let lists = service.reminderLists()
                ForEach(lists) { list in
                    Toggle(list.title, isOn: Binding(get: { model.data.preferences.remindersListIDs.contains(list.id) }, set: { on in
                        model.edit { d in
                            d.preferences.remindersListIDs.removeAll { $0 == list.id }
                            if on { d.preferences.remindersListIDs.append(list.id) }
                        }
                        Task { await model.syncReminders() }
                    }))
                }
                Picker("Send new Nexus Desk tasks to", selection: Binding(get: { model.data.preferences.remindersExportListID }, set: { id in
                    model.edit { $0.preferences.remindersExportListID = id }
                    Task { await model.syncReminders() }
                })) {
                    Text("Don't send").tag(String?.none)
                    ForEach(lists.filter(\.writable)) { Text($0.title).tag(String?.some($0.id)) }
                }
                Hint("Choosing a list copies your open tasks into it.")
            } else if service.reminderDenied {
                Hint("Access was declined. Allow Nexus Desk under System Settings › Privacy & Security › Reminders.")
            } else {
                Button("Allow Reminders Access…") { Task { await model.enableReminders() } }
            }
        }
    }

    private func minute(_ p: WritableKeyPath<Preferences, Int?>) -> Binding<Date> {
        Binding { Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double(model.data.preferences[keyPath: p] ?? 0) * 60) } set: { d in let c = Calendar.current.dateComponents([.hour, .minute], from: d); model.edit { $0.preferences[keyPath: p] = c.hour! * 60 + c.minute! } }
    }
    @ViewBuilder private var notifications: some View {
        SwiftUI.Section {
            Toggle("Notifications", isOn: Binding(get: { model.data.preferences.notificationsEnabled }, set: { on in
                Task { await model.setNotifications(on) }
            }))
        }
        SwiftUI.Section("Notify me about") {
            Toggle("Assignment deadlines", isOn: pref(\.notifyAssignments))
            Toggle("Tasks", isOn: pref(\.notifyTasks))
            Toggle("Events", isOn: pref(\.notifyEvents))
            Toggle("Classes about to start", isOn: Binding { model.data.preferences.notifyClasses == true } set: { v in model.edit { $0.preferences.notifyClasses = v } })
            Toggle("Project milestones and deadlines", isOn: pref(\.notifyMilestones))
        }
        .disabled(!model.data.preferences.notificationsEnabled)
        SwiftUI.Section("Timing") {
            Picker("Deadline warning", selection: pref(\.leadHours)) {
                Text("3 hours before").tag(3); Text("1 day before").tag(24); Text("2 days before").tag(48); Text("3 days before").tag(72)
            }
            Picker("And again", selection: pref(\.secondLeadHours)) { Text("No").tag(Int?.none); Text("1 hour before").tag(Int?.some(1)); Text("3 hours before").tag(Int?.some(3)); Text("1 day before").tag(Int?.some(24)); Text("3 days before").tag(Int?.some(72)) }
            Picker("Event reminder", selection: pref(\.eventLeadMinutes)) {
                Text("At start").tag(0); Text("5 minutes before").tag(5); Text("15 minutes before").tag(15); Text("1 hour before").tag(60)
            }
            Picker("Morning summary time", selection: pref(\.morningHour)) {
                ForEach(5..<12, id: \.self) { Text("\($0):00").tag($0) }
            }
            Toggle("Quiet hours", isOn: Binding { model.data.preferences.quietFrom != nil } set: { v in model.edit { $0.preferences.quietFrom = v ? 22 * 60 : nil; $0.preferences.quietUntil = v ? 7 * 60 : nil } })
            if model.data.preferences.quietFrom != nil {
                DatePicker("From", selection: minute(\.quietFrom), displayedComponents: .hourAndMinute); DatePicker("Until", selection: minute(\.quietUntil), displayedComponents: .hourAndMinute)
                Hint("Deadline reminders wait. Classes, events and timed tasks come without a sound.")
            }
            if !model.remindedByPhone.isEmpty {
                Toggle("Also remind me here of what my iPhone does", isOn: Binding { model.data.preferences.remindsBesidePhone == true } set: { v in model.edit { $0.preferences.remindsBesidePhone = v } })
            }
        }
        .disabled(!model.data.preferences.notificationsEnabled)
    }

    @ViewBuilder private var data: some View {
        // The one place that says how data is handled; the rest of Desk stays quiet about it.
        SwiftUI.Section("Your data and privacy") {
            Hint("Everything is stored on this Mac, in Desk's own data folder. FileVault protects it; Desk does not encrypt the database itself.")
            Hint("It leaves this Mac only when you set up another device, locked with your setup code. The extension talks to Desk alone.")
            Hint("Grades arrive only if you turn sharing on in the extension. They are read only here, kept out of backups, and erased when sharing is turned off.")
            Hint("A backup is made each day and before a restore. Restoring saves a copy of your current data first and replaces it only once the backup has been read in full.")
        }
        ServiceAddressSection()
        SwiftUI.Section("Made with") {
            Link("ical.js, Mozilla Public License 2.0", destination: URL(string: "https://github.com/kewisch/ical.js")!)
        }
        if model.isTestData {
            SwiftUI.Section("Try with your real school data") {
                Button("Import Snapshot…") { model.chooseSnapshot() }
                Hint("In the extension: Settings › Nexus Desk › More › Save snapshot file.")
            }
        }
        if let g = model.grades {
            SwiftUI.Section("Grades") {
                LabeledContent("Shown here", value: "\(g.courses.count) course\(g.courses.count == 1 ? "" : "s")")
                LabeledContent("Last received", value: Date(timeIntervalSince1970: g.at / 1000).formatted(.relative(presentation: .named)))
                Button("Erase Grades from Nexus Desk", role: .destructive) { model.eraseGrades() }
            }
        }
        SwiftUI.Section("Backup") {
            Toggle("Encrypt exported backup with a password", isOn: $encryptBackup)
            if encryptBackup {
                SecureField("Password (at least \(Backup.minimumPasswordLength) characters)", text: $password)
                SecureField("Repeat password", text: $passwordAgain)
                Hint("There is no way to recover a forgotten password.")
            } else {
                Label("An unencrypted backup can be read by anyone who has the file.", systemImage: "lock.open")
                    .foregroundStyle(Theme.warm)
            }
            HStack {
                Button("Export Backup…") {
                    model.exportBackup(password: encryptBackup ? password : nil)
                    password = ""; passwordAgain = ""
                }
                .disabled(encryptBackup && (password.count < Backup.minimumPasswordLength || password != passwordAgain))
                Button("Restore…") {
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [UTType(filenameExtension: "nexusbackup") ?? .data]
                    panel.directoryURL = AppPaths.backups
                    if panel.runModal() == .OK { restoreURL = panel.url }
                }
                Spacer()
                Button("Show Data Folder") { NSWorkspace.shared.open(AppPaths.root) }
            }
            Hint("Backups never include the feed address.")
        }
        SwiftUI.Section("Automatic backups") {
            let on = model.data.preferences.backupProtection != nil
            LabeledContent("Protection", value: on ? "Encrypted with your password" : "Not encrypted")
            if on {
                Button("Stop Encrypting New Backups") { model.stopProtectingBackups() }
            } else if protecting {
                SecureField("Password (at least \(Backup.minimumPasswordLength) characters)", text: $protectPassword)
                SecureField("Repeat password", text: $protectAgain)
                Label("If you forget this password, these backups cannot be opened by anyone.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.warm)
                HStack {
                    Button("Encrypt Backups") {
                        model.protectBackups(password: protectPassword)
                        protecting = false; protectPassword = ""; protectAgain = ""
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(protectPassword.count < Backup.minimumPasswordLength || protectPassword != protectAgain)
                    Button("Cancel") { protecting = false; protectPassword = ""; protectAgain = "" }
                }
            } else {
                Button("Protect with a Password…") { protecting = true }
            }
        }
        SwiftUI.Section("Restore from a backup") {
            let backups = Recovery.backups(in: AppPaths.backups)
            if backups.isEmpty { Hint("No backups yet.") }
            if backups.contains(where: Backup.isEncrypted) {
                SecureField("Password, to check encrypted backups", text: $checkPassword).textFieldStyle(.roundedBorder)
            }
            ForEach(backups.prefix(20), id: \.self) { url in
                let info = checked[url] ?? Recovery.BackupInfo(url: url, date: (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast,
                                                              encrypted: Backup.isEncrypted(url), valid: nil, summary: "Not checked yet.")
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(Format.stamp(info.date))
                            if info.encrypted { Chip("Encrypted", color: Theme.violet) }
                            if info.valid == true { Chip("Checked", color: Theme.accent) }
                            if info.valid == false { Chip("Unreadable", color: .red) }
                        }
                        Text(info.summary).deskFont(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Check") { checked[url] = Recovery.inspect(url, password: checkPassword.isEmpty ? nil : checkPassword) }
                    Button("Restore…") { restoreURL = url }.disabled(info.valid == false)
                }
            }
        }
        SwiftUI.Section("Recently deleted") {
            let tasks = model.data.tasks.filter { $0.deletedAt != nil }
            let assignments = model.data.assignments.filter { $0.deletedAt != nil }
            let events = model.data.events.filter { $0.deletedAt != nil }
            if tasks.isEmpty && assignments.isEmpty && events.isEmpty { Hint("Nothing here.") }
            ForEach(tasks) { t in deleted("Task", t.title) { d in if let i = d.tasks.firstIndex(where: { $0.id == t.id }) { d.tasks[i].deletedAt = nil } } }
            ForEach(assignments) { a in deleted("Assignment", a.title) { d in if let i = d.assignments.firstIndex(where: { $0.id == a.id }) { d.assignments[i].deletedAt = nil } } }
            ForEach(events) { e in deleted("Event", e.title) { d in if let i = d.events.firstIndex(where: { $0.id == e.id }) { d.events[i].deletedAt = nil } } }
        }
    }

    private func deleted(_ kind: String, _ title: String, restore: @escaping (inout AppData) -> Void) -> some View {
        LabeledContent {
            Button("Restore") { model.perform("Restore", restore) }
        } label: {
            Text(title)
            Text(kind)
        }
    }
}
