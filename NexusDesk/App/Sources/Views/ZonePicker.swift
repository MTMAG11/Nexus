import SwiftUI
import NexusCore

/// The clock the school runs on: what it is now, and a search for another by city, state, country, abbreviation or offset.
struct ZonePicker: View {
    @Environment(AppModel.self) private var model
    var title = "Follows"
    var chosen: String?
    var choose: (String) -> Void
    @State private var open = false
    var body: some View {
        LabeledContent(title) {
            Button { open = true } label: {
                HStack(spacing: 6) { Text(ZoneBook.find(chosen)?.short(model.now) ?? "Choose…"); Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary) }
            }
            .accessibilityLabel("School time zone, \(ZoneBook.find(chosen)?.short(model.now) ?? "not set")")
            .popover(isPresented: $open, arrowEdge: .bottom) { ZoneList(chosen: chosen) { choose($0); open = false } }
        }
    }
}
struct ZoneList: View {
    @Environment(AppModel.self) private var model
    private let chosen: String?, choose: (String) -> Void
    @State private var query: String
    @State private var at: String?
    @FocusState private var typing: Bool
    init(chosen: String?, query: String = "", choose: @escaping (String) -> Void) { self.chosen = chosen; self.choose = choose; _query = State(initialValue: query) }
    var body: some View {
        let empty = query.trimmingCharacters(in: .whitespaces).isEmpty, mine = ZoneBook.find(chosen)?.id
        let found = empty ? ZoneBook.suggested([chosen, SchoolTime.suggestedZones(for: model.data).first, TimeZone.current.identifier]) : Array(ZoneBook.search(query, now: model.now).prefix(80))
        VStack(spacing: 0) {
            TextField("City, state, PST or GMT+5:30", text: $query).textFieldStyle(.roundedBorder).focused($typing).padding(10)
                .onKeyPress(.downArrow) { move(1, found); return .handled }.onKeyPress(.upArrow) { move(-1, found); return .handled }
                .onSubmit { if let id = at ?? (empty ? nil : found.first?.id) { choose(id) } }
            Divider()
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(found) { p in
                            Button { choose(p.id) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).opacity(p.id == mine ? 1 : 0).accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 1) { Text(p.city); Text(p.detail(model.now)).font(.caption).foregroundStyle(.secondary) }.lineLimit(1)
                                    Spacer(minLength: 8)
                                    VStack(alignment: .trailing, spacing: 1) { Text(clock(p)); Text(p.offsetText(model.now)).font(.caption).foregroundStyle(.secondary) }.monospacedDigit().fixedSize()
                                }
                                .padding(.horizontal, 12).padding(.vertical, 5).background(at == p.id ? Color.accentColor.opacity(0.18) : .clear).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).id(p.id).accessibilityElement(children: .combine).accessibilityAddTraits(p.id == mine ? [.isButton, .isSelected] : .isButton)
                        }
                        if found.isEmpty { Text("Nothing found").foregroundStyle(.secondary).padding(24) }
                    }
                    .padding(.vertical, 4)
                }
                .onChange(of: at) { _, id in if let id { scroll.scrollTo(id) } }.onChange(of: query) { at = nil }
            }
        }
        .frame(width: 340, height: 380).onAppear { typing = true }
    }
    private func move(_ by: Int, _ l: [ZonePlace]) { guard !l.isEmpty else { return }; let i = l.firstIndex { $0.id == at }.map { $0 + by } ?? (by > 0 ? 0 : l.count - 1); at = l[min(max(i, 0), l.count - 1)].id }
    private func clock(_ p: ZonePlace) -> String { var s = Date.FormatStyle(date: .omitted, time: .shortened); s.timeZone = p.zone; return model.now.formatted(s) }
}
