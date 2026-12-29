import SwiftUI
import NexusCore

// What people wrote: Schoology's notifications and messages, everybody's updates, and discussions. Reading happens here. Writing happens on the school's own page.

/// A discussion of a course.
struct DiscussionPlace: Hashable { var url: String, title: String }

extension MobileModel {
    /// The page of the school's that Nexus has a screen of its own for.
    enum Native { case work(UUID), discussion(DiscussionPlace), course(UUID), grades(UUID) }
    func native(_ address: String, title: String) -> Native? {
        guard let u = URL(string: address), opensHere(u), let host = data.syncLink?.account.host, u.host == host || SchoolSession.isSchool(u) else { return nil }
        let p = u.path.split(separator: "/").map(String.init)
        if let a = work(at: u) { return .work(a.id) }
        if p.contains("discussion"), p.contains("view") { return .discussion(DiscussionPlace(url: address, title: title)) }
        if p.count == 2 || p.count == 3 && p[2] == "student_grades", p[0] == "course", let c = data.courses.first(where: { $0.sections.contains(p[1]) && !$0.archived }) { return p.count == 2 ? .course(c.id) : .grades(c.id) }
        return nil
    }
    /// Schoology writes of a class under more than one number, one for each semester: when the number says nothing, its name does, if only one course has it.
    func course(numbered n: String, called name: String) -> Course? {
        if let c = data.courses.first(where: { $0.sections.contains(n) }) { return c }
        let short = ClassName.short(name), same = data.courses.filter { !$0.archived && (ClassName.short($0.name) == short || $0.name == short) }; return !short.isEmpty && same.count == 1 ? same[0] : nil
    }
    /// The schoolwork a page belongs to, if Nexus knows it. A discussion's number and an assignment's are different numbers.
    func work(at u: URL) -> Assignment? {
        let p = u.path.split(separator: "/").map(String.init); guard let i = p.firstIndex(where: { ["assignment", "assignments", "assessment", "assessments"].contains($0) }) ?? p.firstIndex(of: "view"), i + 1 < p.count else { return nil }
        let talk = p.contains("discussion"); guard talk || p[i] != "view" else { return nil }
        return data.assignments.first { $0.schoologyID == p[i + 1] && $0.deletedAt == nil && ($0.url ?? "").contains("/discussion/") == talk }
    }
}

struct InboxScreen: View {
    enum Part: String, CaseIterable { case notifications = "Notifications", messages = "Messages", updates = "Updates" }
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @SceneStorage("inbox.part") private var part = Part.notifications
    @State private var notes = PageOnScreen<NotePage>()
    @State private var feed = PageOnScreen<FeedPage>()
    @State private var page: SchoolLink?
    @State private var work: WorkEntry.Ref?
    @State private var talk: DiscussionPlace?
    @State private var adding = false
    private var host: String { model.data.syncLink?.account.host ?? "" }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                Picker("Show", selection: $part) { ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).accessibilityIdentifier("inbox-part")
                switch part { case .notifications: notifications; case .messages: messages; case .updates: updates }
            }
            .padding(16)
        }
        .screen(look).navigationTitle("Inbox").navigationBarTitleDisplayMode(.inline)
        .toolbar { if part == .messages { ToolbarItem(placement: .topBarTrailing) { Button { visit("/messages/new", "New message") } label: { Image(systemName: "square.and.pencil") }.accessibilityLabel("New message").accessibilityIdentifier("compose") } } }
        .refreshable { await load(true) }.task(id: part) { await load(false) }
        .navigationDestination(item: $work) { if case .assignment(let id) = $0 { AssignmentScreen(id: id).id(id) } }
        .navigationDestination(item: $talk) { DiscussionScreen(place: $0).id($0) }
        .sheet(item: $page) { SchoolPage(link: $0) }
    }
    private func load(_ force: Bool) async {
        guard !host.isEmpty else { return }
        switch part {
        case .notifications: await notes.show("notifications", "notifications", "https://\(host)/home/notifications", model.pages, force: force) { $0.found }
        case .messages: await model.messages.show("messages", "messages", "https://\(host)/messages", model.pages, force: true) { $0.found }       // what was read a moment ago on the school's page is not new any more
        case .updates: await feed.show("updates-home", "feed", "https://\(host)/home/feed?page=0", model.pages, force: force) { $0.found || $0.unread == 0 }
        }
    }
    private func visit(_ path: String, _ title: String) { if let u = URL(string: path.hasPrefix("/") ? "https://\(host)\(path)" : path) { open(u, title) } }
    private func open(_ u: URL, _ title: String) {
        switch model.native(u.absoluteString, title: title) {
        case .work(let id): work = .assignment(id)
        case .discussion(let d): talk = d
        case .course(let id): model.tab = .courses; model.courseToOpen = id
        case .grades(let id): model.openGrades(id)
        case nil: if model.opensHere(u) { page = model.schoolLink(u, title: title) } else { UIApplication.shared.open(u) }
        }
    }
    @ViewBuilder private func ends<T>(_ live: PageOnScreen<T>, unread: Int, more: String?, isEmpty: Bool, none: String, all: String, older: @escaping (String) async -> Void) -> some View {
        if let more, !more.isEmpty, !isEmpty { Button { Task { adding = true; await older(more); adding = false } } label: { if adding { ProgressView() } else { Text("Earlier") } }.font(.subheadline).tint(look.accent).frame(maxWidth: .infinity, minHeight: 44).disabled(adding) }
        if live.page != nil, isEmpty, unread == 0, !live.isLoading { Text(none).foregroundStyle(look.quiet).frame(maxWidth: .infinity).padding(.vertical, 28) }
        if unread > 0 { Button("\(unread) more on Schoology") { visit(all, part.rawValue) }.font(.subheadline).tint(look.accent).frame(minHeight: 44) }
    }

    // MARK: Notifications
    @ViewBuilder private var notifications: some View {
        let items = (notes.page?.items ?? []).filter { !$0.isGrade || model.pages.mayReadGrades }, days = items.reduce(into: [String]()) { if $0.last != $1.day { $0.append($1.day) } }
        PageState(problem: notes.problem, at: notes.at, isLoading: notes.isLoading, isEmpty: items.isEmpty)
        ForEach(days, id: \.self) { d in
            VStack(alignment: .leading, spacing: 6) {
                if !d.isEmpty { SectionTitle(text: ShortDate.of(d, model)).padding(.horizontal, 4) }
                let of = items.filter { $0.day == d }
                Panel(padding: 0) { VStack(spacing: 0) { ForEach(of) { n in
                    Button { visit(n.url, n.text) } label: {
                        let c = model.course(numbered: n.course ?? "", called: n.place ?? ""), title = n.title ?? "", plain = title.isEmpty || c == nil && (n.place ?? "").isEmpty
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Image(systemName: n.symbol).foregroundStyle(look.quiet).frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(!plain ? title : n.isGrade && model.gradesHidden ? "A grade was posted" : n.text).multilineTextAlignment(.leading)
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    if !plain { if let c { Circle().fill(look.course(c.colorHex)).frame(width: 8, height: 8) }; Text(c.map { $0.nickname ?? $0.name } ?? ClassName.short(n.place ?? "")).lineLimit(1) }
                                    let rest = [plain || n.verb == "posted" ? "" : n.verb ?? "", ShortDate.time(n.when)].filter { !$0.isEmpty }.joined(separator: " · "); if !rest.isEmpty { Text((plain ? "" : "· ") + rest).layoutPriority(1) }
                                }.font(.footnote).foregroundStyle(look.quiet)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(n.url.isEmpty).accessibilityElement(children: .combine).accessibilityIdentifier("note")
                    if n.id != of.last?.id { Rectangle().fill(look.line).frame(height: 0.5).padding(.leading, 50) }
                } } }
            }
        }
        ends(notes, unread: notes.page?.unread ?? 0, more: notes.page?.more, isEmpty: items.isEmpty, none: "No notifications.", all: "/home/notifications") { u in
            if let more = try? await model.pages.ask("notifications", u, NotePage.self) { notes.add { p in let had = Set(p.items.map(\.id)); let new = more.items.filter { !had.contains($0.id) }; p.items += new; p.more = new.isEmpty ? nil : more.more; p.unread += more.unread } }
        }
    }

    // MARK: Messages
    @ViewBuilder private var messages: some View {
        let live = model.messages, items = live.page?.items ?? []
        PageState(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: items.isEmpty)
        if !items.isEmpty { Panel(padding: 0) { VStack(spacing: 0) { ForEach(items) { m in
            Button { visit(m.url, m.title) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Circle().fill(m.isNew == true ? look.accent : .clear).frame(width: 8, height: 8).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline) { Text(m.who.isEmpty ? m.subject : m.who).font(.subheadline.weight(m.isNew == true ? .semibold : .regular)).lineLimit(1); Spacer(minLength: 6); Text(ShortDate.of(m.when, model)).font(.footnote).foregroundStyle(look.quiet).lineLimit(1).layoutPriority(1) }
                        if !m.who.isEmpty { Text(m.subject).font(.body.weight(m.isNew == true ? .semibold : .regular)).lineLimit(2).multilineTextAlignment(.leading) }
                        if !m.text.isEmpty { Text([m.place, m.text].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(look.quiet).lineLimit(2).multilineTextAlignment(.leading) }
                    }
                }
                .padding(.leading, 10).padding(.trailing, 14).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityValue(m.isNew == true ? "Unread" : "").accessibilityIdentifier("message")
            if m.id != items.last?.id { Rectangle().fill(look.line).frame(height: 0.5).padding(.leading, 28) }
        } } } }
        ends(live, unread: live.page?.unread ?? 0, more: live.page?.more, isEmpty: items.isEmpty, none: "No messages.", all: "/messages") { u in
            if let more = try? await model.pages.ask("messages", u, MessagePage.self) { live.add { p in let had = Set(p.items.map(\.id)); let new = more.items.filter { !had.contains($0.id) }; p.items += new; p.more = new.isEmpty ? nil : more.more; p.unread += more.unread } }
        }
        if live.page != nil { Button("Sent") { visit("/messages/sent", "Sent") }.font(.subheadline).tint(look.accent).frame(maxWidth: .infinity, minHeight: 44) }
    }

    // MARK: Updates
    @ViewBuilder private var updates: some View {
        let items = feed.page?.items ?? []
        PageState(problem: feed.problem, at: feed.at, isLoading: feed.isLoading, isEmpty: items.isEmpty)
        ForEach(items) { PostCard(post: $0, page: URL(string: "https://\(host)/home/recent-activity"), saysPlace: true, open: open) }
        ends(feed, unread: feed.page?.unread ?? 0, more: feed.page?.more, isEmpty: items.isEmpty, none: "No updates.", all: "/home/recent-activity") { u in
            if let more = try? await model.pages.ask("feed", u, FeedPage.self) { feed.add { p in let had = Set(p.items.map(\.id)); let new = more.items.filter { !had.contains($0.id) }; p.items += new; p.more = new.isEmpty ? nil : more.more; p.unread += more.unread } }
        }
    }
}
private extension MessagePage.Message {
    /// A message to a whole class begins with the class and its number: "[English 9: ENGL201-S1] Tomorrow".
    private var cut: (String, String)? { guard title.hasPrefix("["), let e = title.firstIndex(of: "]") else { return nil }; let rest = title[title.index(after: e)...].trimmingCharacters(in: .whitespaces); return rest.isEmpty ? nil : (String(title[title.index(after: title.startIndex)..<e]), rest) }
    var subject: String { cut?.1 ?? title }
    var place: String { cut.map { ClassName.short($0.0) } ?? "" }
}
private extension NotePage.Note {
    var symbol: String { switch kind { case "grade": "chart.bar"; case "talk": "bubble.left"; case "materials": "folder"; case "handin": "tray.and.arrow.up"; case "people": "person.2"; default: "bell" } }
}

/// The way to it, with a mark while a message has not been read.
struct InboxButton: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var body: some View {
        let new = model.messages.page?.items.filter { $0.isNew == true }.count ?? 0
        if model.data.syncLink != nil {
            NavigationLink { InboxScreen() } label: { Image(systemName: "bell").overlay(alignment: .topTrailing) { if new > 0 { Circle().fill(look.accent).frame(width: 9, height: 9).overlay { Circle().strokeBorder(look.ground, lineWidth: 1.5) }.offset(x: 2, y: -1) } } }
                .accessibilityLabel("Inbox").accessibilityValue(new > 0 ? "\(new) unread" : "").accessibilityIdentifier("inbox")
                .task(id: "\(model.pagesVersion) \(model.book.currentID?.uuidString ?? "")") { if let host = model.data.syncLink?.account.host { await model.messages.show("messages", "messages", "https://\(host)/messages", model.pages) { $0.found } } }
        }
    }
}

// MARK: Discussions and comments

struct DiscussionScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var live = PageOnScreen<DiscussionPage>()
    @State private var page: SchoolLink?
    var place: DiscussionPlace
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 16) {
            Text(live.page.flatMap { $0.title.isEmpty ? nil : $0.title } ?? place.title).font(.title2.weight(look.heading)).padding(.horizontal, 4).accessibilityAddTraits(.isHeader)
            DiscussionBody(url: place.url, live: live, open: open)
        }.padding(16) }
        .screen(look).navigationTitle("").navigationBarTitleDisplayMode(.inline).refreshable { await DiscussionBody.load(live, place.url, model, true) }
        .sheet(item: $page) { SchoolPage(link: $0) }
    }
    private func open(_ u: URL, _ title: String) { if model.opensHere(u) { page = model.schoolLink(u, title: title) } else { UIApplication.shared.open(u) } }
}
/// What was asked and what everybody wrote, on its own screen or inside the assignment it is.
struct DiscussionBody: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    var url: String, live: PageOnScreen<DiscussionPage>, open: (URL, String) -> Void
    static func load(_ live: PageOnScreen<DiscussionPage>, _ url: String, _ m: MobileModel, _ force: Bool) async {
        await live.show("talk-" + (URL(string: url)?.path.split(separator: "/").last.map(String.init) ?? ""), "discussion", url, m.pages, force: force) { $0.found }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageState(problem: live.problem, at: live.at, isLoading: live.isLoading, isEmpty: live.page == nil)
            if let p = live.page {
                if !p.text.isEmpty { Panel { VStack(alignment: .leading, spacing: 8) { Text(LinkedText.make(p.text)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading); if !p.who.isEmpty { Text(ShortDate.of(p.who.replacingOccurrences(of: "^Posted (Mon|Tue|Wed|Thu|Fri|Sat|Sun) ", with: "Posted ", options: .regularExpression), model)).font(.footnote).foregroundStyle(look.quiet) } } } }
                FileList(files: p.links + p.files, pictures: p.pictures) { u, t in open(u, t) } page: { reply() }
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: "Posts", count: p.posts.isEmpty ? nil : p.posts.count).padding(.horizontal, 4)
                    if p.posts.isEmpty { Text(p.hidden ? "Posts appear once you have posted yours." : "Nobody has posted yet.").foregroundStyle(look.quiet).padding(.horizontal, 4).padding(.vertical, 8) }
                    TalkList(items: p.posts, open: open, page: reply)
                }
                Button { reply() } label: { Label(p.canPost ? "Post or reply" : "Open on Schoology", systemImage: p.canPost ? "arrowshape.turn.up.left" : "arrow.up.right").frame(maxWidth: .infinity, minHeight: 34) }.buttonStyle(.bordered).tint(look.accent).accessibilityIdentifier("reply")
            } else if live.problem != nil { Button("Open on Schoology") { reply() }.buttonStyle(.bordered).tint(look.accent) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).task(id: url) { await Self.load(live, url, model, false) }
    }
    private func reply() { if let u = URL(string: url) { open(u, "Discussion") } }
}

/// What people wrote, each under what it answers.
struct TalkList: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    /// `fold`: how many to show at first where the list is not the point of the screen.
    var items: [Talk], fold = Int.max, open: (URL, String) -> Void, page: () -> Void
    @State private var all = false
    private var isFolded: Bool { !all && items.count - 2 > fold }
    var body: some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            ForEach(isFolded ? Array(items.prefix(fold)) : items) { t in
                let deep = CGFloat(min(4, t.depth ?? 0))
                Panel(padding: 0) { VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(t.who).font(.subheadline.weight(.semibold)); if t.admin == true { Text("Teacher").font(.caption).foregroundStyle(look.accent) }
                            Spacer(minLength: 6); Text(ShortDate.of(t.when ?? "", model)).font(.footnote).foregroundStyle(look.quiet).multilineTextAlignment(.trailing)
                        }
                        if !t.text.isEmpty { Text(LinkedText.make(t.text)).textSelection(.enabled) }
                    }
                    .padding(14)
                    ForEach(t.files ?? [], id: \.self) { f in ResourceRow(link: ResourceLink(title: f.title, url: f.url)) { if let u = URL(string: f.url) { open(u, f.title) } } }
                    if let n = t.pictures, n > 0 { Button(n == 1 ? "1 picture on Schoology" : "\(n) pictures on Schoology", action: page).font(.subheadline).foregroundStyle(look.accent).buttonStyle(.plain).padding(.horizontal, 14).frame(minHeight: 40) }
                } }
                .padding(.leading, deep * 16).overlay(alignment: .leading) { if deep > 0 { Rectangle().fill(look.line).frame(width: 2).padding(.leading, deep * 16 - 9) } }
                .accessibilityElement(children: .contain).accessibilityIdentifier("post")
            }
            if isFolded { Button("Show all \(items.count)") { withAnimation(.snappy) { all = true } }.buttonStyle(.bordered).frame(maxWidth: .infinity).accessibilityIdentifier("all-posts") }
        }
    }
}
/// Files and links of a page, and the pictures only the page itself shows.
struct FileList: View {
    @Environment(\.look) private var look
    var files: [MaterialItem.PageFile], pictures: Int, open: (URL, String) -> Void, page: () -> Void
    var body: some View {
        if !files.isEmpty || pictures > 0 { Panel(padding: 0) { VStack(alignment: .leading, spacing: 0) {
            ForEach(files, id: \.self) { f in ResourceRow(link: ResourceLink(title: f.title, url: f.url)) { if let u = URL(string: f.url) { open(u, f.title) } } }
            if pictures > 0 { Button(pictures == 1 ? "1 picture on Schoology" : "\(pictures) pictures on Schoology", action: page).font(.subheadline).foregroundStyle(look.accent).buttonStyle(.plain).padding(.horizontal, 14).frame(minHeight: 44) }
        } } }
    }
}
/// The levels a rubric has. The page does not say which one was given, so neither does this.
struct RubricPanel: View {
    @Environment(\.look) private var look
    @State private var open: Set<Int> = []
    var rows: [WorkPage.Criterion], page: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Rubric").padding(.horizontal, 4)
            Panel(padding: 0) { VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                    Button { withAnimation(.snappy(duration: 0.2)) { if !open.insert(i).inserted { open.remove(i) } } } label: {
                        HStack(spacing: 8) { Text(r.title).multilineTextAlignment(.leading); Spacer(minLength: 4); Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(look.quiet).rotationEffect(.degrees(open.contains(i) ? 180 : 0)) }
                            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 48).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityValue(open.contains(i) ? "Open" : "Closed").accessibilityIdentifier("rubric-\(i)")
                    if open.contains(i) { VStack(alignment: .leading, spacing: 10) {
                        if !r.about.isEmpty { Text(r.about).font(.subheadline).foregroundStyle(look.quiet) }
                        ForEach(Array(r.levels.enumerated()), id: \.offset) { _, l in HStack(alignment: .firstTextBaseline, spacing: 12) { Text(l.title).font(.subheadline.weight(.semibold)).monospacedDigit().frame(minWidth: 44, alignment: .leading); Text(l.about).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading) }.accessibilityElement(children: .combine) }
                    }.padding(.horizontal, 14).padding(.bottom, 12) }
                    Rectangle().fill(look.line).frame(height: 0.5).padding(.leading, 14)
                }
                Button("See your marks on Schoology", action: page).font(.subheadline).foregroundStyle(look.accent).buttonStyle(.plain).padding(.horizontal, 14).frame(minHeight: 44)
            } }
        }
    }
}
/// Schoology's dates without what goes without saying: this year, and a weekday beside a date.
enum ShortDate {
    @MainActor static func of(_ s: String, _ m: MobileModel) -> String {
        var t = s.replacingOccurrences(of: ", \(m.today.year)", with: "")
        if t.contains(" at ") { t = t.replacingOccurrences(of: "^(Mon|Tue|Wed|Thu|Fri|Sat|Sun)[a-z]*,? ", with: "", options: .regularExpression).replacingOccurrences(of: " at ", with: ", ") }
        return t
    }
    static func time(_ s: String) -> String { s.components(separatedBy: " at ").last ?? s }
}
enum ClassName { /// "Subject: Course name: ABCD100-S1-XY-1" without the school's number for it, which is the last part.
    static func short(_ s: String) -> String { let p = s.components(separatedBy: ": "); return p.count > 1 && p.last!.contains(where: \.isNumber) ? p.dropLast().joined(separator: ": ") : s } }
enum LinkedText {
    static func make(_ s: String) -> AttributedString {
        var out = AttributedString(s); let d = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        for m in d?.matches(in: s, range: NSRange(s.startIndex..., in: s)) ?? [] { if let u = m.url, u.scheme == "https", let r = Range(m.range, in: s), let lo = AttributedString.Index(r.lowerBound, within: out), let hi = AttributedString.Index(r.upperBound, within: out) { out[lo..<hi].link = u } }
        return out
    }
}
