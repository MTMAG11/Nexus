import SwiftUI
import NexusCore

struct SearchView: View {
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
        let results = results
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search tasks, assignments, projects, events and notes", text: $query)
                    .textFieldStyle(.plain).deskFont(.title3).focused($focused)
                    .onSubmit { open(results) }
                    .onKeyPress(.downArrow) { selection = min(selection + 1, max(0, results.count - 1)); return .handled }
                    .onKeyPress(.upArrow) { selection = max(selection - 1, 0); return .handled }
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(14)
            Divider()
            if results.isEmpty {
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
                                .background(Theme.accent.opacity(index == selection ? 0.18 : 0), in: RoundedRectangle(cornerRadius: 8))
                                .contentShape(Rectangle())
                                .onTapGesture { model.open(result) }
                                .id(index)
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

    private func open(_ results: [SearchResult]) {
        if results.indices.contains(selection) { model.open(results[selection]) }
    }
}
