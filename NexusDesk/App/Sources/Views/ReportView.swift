import SwiftUI
import NexusCore

/// One's own words, and what Nexus can say about itself, all of it to be read before it goes anywhere. It goes where the student sends it.
struct ReportView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var said = ""
    @State private var along = true
    var body: some View {
        let facts = model.trouble, words = said.trimmingCharacters(in: .whitespacesAndNewlines), text = [words, along ? facts : ""].filter { !$0.isEmpty }.joined(separator: "\n\n")
        VStack(alignment: .leading, spacing: 14) {
            Text("Report a Problem").deskFont(.title3, weight: .semibold)
            TextField("What happened, and what did you expect?", text: $said, axis: .vertical).lineLimit(5...10).textFieldStyle(.roundedBorder)
            Toggle("Add this. Numbers and versions, no names, schoolwork or grades.", isOn: $along)
            if along { Text(facts).deskFont(.callout).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer(); Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Copy") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string); dismiss() }.disabled(text.isEmpty)
                ShareLink(item: text) { Text("Send…") }.disabled(text.isEmpty)
            }
        }
        .padding(20).frame(width: 520)
    }
}

extension AppModel {
    var trouble: String {
        let b = Bundle.main.infoDictionary, v = ProcessInfo.processInfo.operatingSystemVersion, n = Date(), t = TroubleText.self, runs = data.syncRuns, last = runs.max { $0.date < $1.date }
        return t.make(app: "for Mac \(b?["CFBundleShortVersionString"] as? String ?? "") (\(b?["CFBundleVersion"] as? String ?? ""))", system: "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)", accounts: 1, kind: data.syncLink == nil ? "not linked" : "linked", data: data, store: AppPaths.root.appendingPathComponent("nexus.sqlite"), more: [
            "Schoology: calendar link \(t.yes(hasFeedURL)), read \(t.ago(last?.date, now: n)), last reading \(last.map { $0.status.rawValue } ?? "none")",
            "Sharing: \(devices.isOn ? devices.usesServer ? "server" : "folder" : "off"), last \(t.ago(devices.last, now: n)), other devices \(devices.report?.devices ?? 0), unreadable files \((devices.report?.damaged ?? 0) + (devices.report?.foreign ?? 0)), problem \(t.yes(devices.problem != nil))",
            "Theme: \(t.theme(data.preferences.look?.theme)), time zone: \(t.word(schoolZone.identifier))"])
    }
}
