import SwiftUI
import UniformTypeIdentifiers
import NexusCore

struct SettingsView: View {
    enum Tab: String, CaseIterable { case general = "General", schoology = "Schoology", apple = "Calendar & Reminders", notifications = "Notifications", data = "Data" }
    @Environment(AppModel.self) private var model
    @State private var tab = Tab.schoology
    @State private var feedText = ""
    @State private var restoreURL: URL?
    @State private var restorePassword = ""
    @State private var encryptBackup = false
    @State private var password = ""
    @State private var passwordAgain = ""
    @State private var protecting = false
    @State private var protectPassword = ""
    @State private var protectAgain = ""

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Settings") {
                Picker("Section", selection: $tab) { ForEach(Tab.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            Form {
                switch tab {
                case .general: general
                case .schoology: schoology
                case .apple: apple
                case .notifications: notifications
                case .data: data
                }
            }
            .formStyle(.grouped)
        }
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

    @ViewBuilder private var general: some View {
        SwiftUI.Section("Quick capture") {
            Toggle("Global shortcut ⌃⌥Space", isOn: Binding(get: { model.data.preferences.quickCaptureEnabled }, set: { on in
                model.edit { $0.preferences.quickCaptureEnabled = on }
                model.applyHotKeySetting()
            }))
            if model.hotKeyUnavailable { Label("Another app is already using ⌃⌥Space.", systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            Toggle("Open Nexus Desk at login", isOn: Binding(get: { model.launchAtLogin }, set: { model.launchAtLogin = $0 }))
            Hint("The shortcut works while Nexus Desk is running, even with its window closed.")
        }
        SwiftUI.Section("Keyboard") {
            ForEach([("Search", "⌘K"), ("New task", "⌘N"), ("New event", "⇧⌘N"), ("New assignment", "⇧⌘A"), ("Quick capture", "⇧⌘K"),
                     ("Switch section", "⌘1 – ⌘7"), ("Calendar back / today / forward", "⌘[  ⌘T  ⌘]"), ("Sync Schoology", "⌘R")], id: \.0) {
                LabeledContent($0.0, value: $0.1)
            }
        }
    }

    @ViewBuilder private var schoology: some View {
        SwiftUI.Section("School time zone") {
            Picker("Deadlines are written in", selection: Binding(get: { model.data.preferences.schoolTimeZone ?? "" },
                                                                 set: { model.setSchoolTimeZone($0.isEmpty ? nil : $0) })) {
                Text("Not set").tag("")
                ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text($0.replacingOccurrences(of: "_", with: " ")).tag($0) }
            }
            Hint("The time zone your school’s Schoology shows, not where you are. Until it is set, deadlines the extension reads as text keep only their day.")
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
            Hint("Load the “extension” folder of the project in chrome://extensions with Developer mode on, then press Sync All Courses in its popup. “Import File…” reads an export from the extension if the direct connection isn't available.")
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
                        if course.scanComplete == false { Text("The last sync of this course was incomplete.").font(.caption).foregroundStyle(Theme.warm) }
                        ForEach(course.scanWarnings ?? [], id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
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
                        .font(.caption).foregroundStyle(.secondary)
                    if run.status != .failed && !run.message.isEmpty { Text(run.message).font(.caption).foregroundStyle(.secondary) }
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
        SwiftUI.Section("Apple Reminders") {
            if service.reminderAccess {
                let lists = service.reminderLists()
                Hint("Reminders from switched-on lists appear as tasks and stay in step both ways.")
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
            Toggle("Project milestones and deadlines", isOn: pref(\.notifyMilestones))
        }
        .disabled(!model.data.preferences.notificationsEnabled)
        SwiftUI.Section("Timing") {
            Picker("Deadline warning", selection: pref(\.leadHours)) {
                Text("3 hours before").tag(3); Text("1 day before").tag(24); Text("2 days before").tag(48); Text("3 days before").tag(72)
            }
            Picker("Event reminder", selection: pref(\.eventLeadMinutes)) {
                Text("At start").tag(0); Text("5 minutes before").tag(5); Text("15 minutes before").tag(15); Text("1 hour before").tag(60)
            }
            Picker("Morning summary time", selection: pref(\.morningHour)) {
                ForEach(5..<12, id: \.self) { Text("\($0):00").tag($0) }
            }
            Hint("Apple Calendar events and linked reminders use their own alerts, so you aren't told twice.")
        }
        .disabled(!model.data.preferences.notificationsEnabled)
    }

    @ViewBuilder private var data: some View {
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
            Hint("A backup is made each day and before a restore; the last 14 daily ones are kept. You are only asked for the password when restoring. The database itself is not encrypted by Nexus Desk; FileVault protects it.")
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
