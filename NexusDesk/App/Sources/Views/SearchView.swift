import SwiftUI
import NexusCore

struct SearchView: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selection = 0
    @FocusState private var focused: Bool

    private var results: [SearchResult] {
        // A stable range, so typing reuses the cached calendar read.
        let now = Calendar.current.startOfDay(for: model.now)
        let external = model.externalEvents(from: now.addingTimeInterval(-180 * 86400), to: now.addingTimeInterval(365 * 86400))
        let found = Search.run(query, in: model.data, external: external)
        // Grouped by kind, in the order the groups are shown.
        return SearchResult.Kind.allCases.flatMap { kind in found.filter { $0.kind == kind } }
    }

    var body: some View {
        let results = results, lessons = Array(model.school.pages.find(query).prefix(40)), posts = Array(model.school.pages.findPosts(query).prefix(20))
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search your work, courses, events and notes", text: $query)
                    .textFieldStyle(.plain).deskFont(.title3).focused($focused)
                    .onSubmit { open(results) }
                    .onKeyPress(.downArrow) { selection = min(selection + 1, max(0, results.count - 1)); return .handled }
                    .onKeyPress(.upArrow) { selection = max(selection - 1, 0); return .handled }
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(14)
            Divider()
            if results.isEmpty, lessons.isEmpty, posts.isEmpty {
                ContentUnavailableView(query.isEmpty ? "Type to search" : "No results", systemImage: "magnifyingglass")
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, result in
                                if index == 0 || results[index - 1].kind != result.kind {
                                    Text(result.kind.rawValue).deskFont(.caption, weight: .semibold).foregroundStyle(.secondary).padding(.top, 8)
                                }
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(result.title).lineLimit(1)
                                        if !result.snippet.isEmpty { Text(result.snippet).deskFont(.caption).foregroundStyle(.secondary).lineLimit(1) }
                                    }
                                    Spacer()
                                    if let d = result.date { Text(Format.day(d)).deskFont(.caption).foregroundStyle(.secondary) }
                                }
                                .padding(8)
                                .background(desk.accent.opacity(index == selection ? 0.18 : 0), in: RoundedRectangle(cornerRadius: 8))
                                .contentShape(Rectangle())
                                .onTapGesture { model.open(result) }
                                .id(index)
                            }
                            if !lessons.isEmpty {
                                Text("Course materials").deskFont(.caption, weight: .semibold).foregroundStyle(.secondary).padding(.top, 8)
                                ForEach(lessons) { f in
                                    line(f.item.title, ([model.courseLabel(f.course)] + f.place.path).joined(separator: " › "), MaterialsPane.symbol(f.item.kind)) {
                                        model.school.go(f.course.id, "materials")
                                        if f.place.folder != nil { model.school.path = [.folder(f.place)] }
                                        if f.item.kind == "folder" { model.school.path.append(.folder(FolderPlace(course: f.course.id, school: f.place.school, folder: f.item.folder, path: f.place.path + [f.item.title], color: f.item.color))) }
                                        else { Task { if let u = await model.school.pages.address(of: f.item) { model.school.open(u.absoluteString, f.item.title) } } }
                                        dismiss()
                                    }
                                }
                            }
                            if !posts.isEmpty {
                                Text("Updates").deskFont(.caption, weight: .semibold).foregroundStyle(.secondary).padding(.top, 8)
                                ForEach(posts) { p in line(p.post.text, model.courseLabel(p.course) + " · " + p.post.who, "megaphone") { model.school.go(p.course.id, "updates"); dismiss() } }
                            }
                        }
                        .padding(10)
                    }
                    .onChange(of: selection) { proxy.scrollTo(selection) }
                }
            }
        }
        .frame(width: 620, height: 440)
        .onAppear { focused = true; query = model.searchFor; model.searchFor = "" }
        .onChange(of: query) { selection = 0 }
    }

    private func line(_ title: String, _ under: String, _ symbol: String, _ go: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 18)
            VStack(alignment: .leading) { Text(title).lineLimit(1); Text(under).deskFont(.caption).foregroundStyle(.secondary).lineLimit(1) }
            Spacer()
        }
        .padding(8).contentShape(Rectangle()).rowAction { go() }
    }

    private func open(_ results: [SearchResult]) {
        if results.indices.contains(selection) { model.open(results[selection]) }
    }
}
