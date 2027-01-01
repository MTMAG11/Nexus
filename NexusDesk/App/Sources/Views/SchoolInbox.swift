import SwiftUI
import NexusCore

/// What Schoology has to say: its notifications and messages, and everybody's updates. Reading happens here, writing on the school's own page.
struct SchoolInboxView: View {
    private enum Part: String, CaseIterable { case notifications = "Notifications", messages = "Messages", updates = "Updates" }
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @State private var part = Part.notifications
    @State private var notes = PageOnScreen<NotePage>()
    @State private var adding = false
    var body: some View {
        let s = model.school
        VStack(spacing: 0) {
            PageHeader(title: "Inbox") {
                if s.isIn { Button { s.open("https://\(s.host)/messages/new", "New message", itself: true) } label: { Label("New Message", systemImage: "square.and.pencil") }.help("Opens Schoology's own page") }
            }
            if !s.hasPages {
                DeskEmpty(icon: "bell", title: "Not signed in to Schoology", detail: "Sign in on this Mac to see your notifications, messages and updates.", action: "Sign In…") { s.isSigningIn = true }
            } else {
                Picker("Show", selection: $part) { ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden().fixedSize().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 28).padding(.bottom, 10)
                ScrollView { VStack(alignment: .leading, spacing: 14) {
                    switch part {
                    case .notifications: notifications
                    case .messages: messages
                    case .updates: UpdatesPane(name: "updates-home", url: "https://\(s.host)/home/feed?page=0", page: "https://\(s.host)/home/recent-activity", saysPlace: true)
                    }
                }.padding(.horizontal, 28).padding(.bottom, 32).frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
        .task(id: "\(part) \(s.isIn) \(s.readsGrades)") {
            guard s.hasPages else { return }
            switch part {
            case .notifications: await notes.show("notifications", "notifications", "https://\(s.host)/home/notifications", s.pages) { $0.found }
            case .messages: await s.messages.show("messages", "messages", "https://\(s.host)/messages", s.pages, force: true) { $0.found }
            case .updates: break
            }
        }
    }
    @ViewBuilder private var notifications: some View {
        let items = (notes.page?.items ?? []).filter { !$0.isGrade || model.school.readsGrades }, days = items.reduce(into: [String]()) { if $0.last != $1.day { $0.append($1.day) } }
        PageLine(problem: notes.problem, at: notes.at, isLoading: notes.isLoading, isEmpty: items.isEmpty)
        ForEach(days, id: \.self) { d in
            if !d.isEmpty { SectionTitle(d) }
            Rows { ForEach(items.filter { $0.day == d }) { n in
                let c = SchoolAddress.course(numbered: n.course ?? "", called: n.place ?? "", in: model.data), t = n.title ?? ""
                HStack(spacing: 10) {
                    Image(systemName: symbol(n.kind)).foregroundStyle(desk.muted).frame(width: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(!t.isEmpty ? t : n.isGrade && model.gradesHidden ? "A grade was posted" : n.text).lineLimit(2)
                        if let c { CourseTag(name: model.courseLabel(c), colorHex: c.colorHex) } else if let p = n.place, !p.isEmpty { Text(ClassName.short(p)).font(desk.font(12)).foregroundStyle(desk.muted) }
                    }
                    Spacer(minLength: 8); Text(n.when.components(separatedBy: " at ").last ?? n.when).font(desk.font(12)).foregroundStyle(desk.muted)
                }
                .hoverRow().rowAction { if !n.url.isEmpty { go(n.url, n.text, c) } }
            } }
        }
        if let more = notes.page?.more, !more.isEmpty, !items.isEmpty { Button("Earlier") { Task { await older("notifications", more) { (m: NotePage) in notes.add { p in let had = Set(p.items.map(\.id)), new = m.items.filter { !had.contains($0.id) }; p.items += new; p.more = new.isEmpty ? nil : m.more } } } }.disabled(adding).frame(maxWidth: .infinity) }
        if notes.page != nil, items.isEmpty, !notes.isLoading { Text("No notifications.").foregroundStyle(desk.muted).frame(maxWidth: .infinity).padding(.vertical, 20) }
    }
    @ViewBuilder private var messages: some View {
        let live = model.school.messages, items = live.page?.items ?? []
        PageLine(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: items.isEmpty)
        if !items.isEmpty { Rows { ForEach(items) { m in
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Circle().fill(m.isNew == true ? desk.accent : .clear).frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 2) { Text(m.who.isEmpty ? m.subject : m.who).fontWeight(m.isNew == true ? .semibold : .regular).lineLimit(1); if !m.who.isEmpty { Text(m.subject).lineLimit(1) }; if !m.text.isEmpty { Text([m.place, m.text].filter { !$0.isEmpty }.joined(separator: " · ")).font(desk.font(12)).foregroundStyle(desk.muted).lineLimit(1) } }
                Spacer(minLength: 8); Text(m.when).font(desk.font(12)).foregroundStyle(desk.muted)
            }
            .hoverRow().rowAction { model.school.open(m.url, m.title, itself: true) }.accessibilityValue(m.isNew == true ? "Unread" : "")
        } } }
        if let more = live.page?.more, !more.isEmpty, !items.isEmpty { Button("Earlier") { Task { await older("messages", more) { (m: MessagePage) in live.add { p in let had = Set(p.items.map(\.id)), new = m.items.filter { !had.contains($0.id) }; p.items += new; p.more = new.isEmpty ? nil : m.more } } } }.disabled(adding).frame(maxWidth: .infinity) }
        if live.page != nil, items.isEmpty, !live.isLoading { Text("No messages.").foregroundStyle(desk.muted).frame(maxWidth: .infinity).padding(.vertical, 20) }
    }
    private func older<T: Codable>(_ kind: String, _ url: String, _ add: (T) -> Void) async { adding = true; defer { adding = false }; if let m = try? await model.school.pages.ask(kind, url, T.self) { add(m) } }
    private func go(_ url: String, _ title: String, _ c: Course?) {
        // A discussion needs a course to stand in.
        if let u = URL(string: url), case .discussion = SchoolAddress.native(u, title: title, in: model.data) { if let c { model.school.go(c.id, "materials"); model.school.open(url, title) } else { model.school.open(url, title, itself: true) }; return }
        model.school.open(url, title)
    }
    private func symbol(_ k: String) -> String { switch k { case "grade": "chart.bar"; case "talk": "bubble.left"; case "materials": "folder"; case "handin": "tray.and.arrow.up"; case "people": "person.2"; default: "bell" } }
}
