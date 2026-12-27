import SwiftUI
import UniformTypeIdentifiers
import NexusCore

/// Breaks, holidays, short days, exams: what lies ahead, and the quickest way to add another. The rules are NexusCore's (`SchoolDays`).
struct SchoolDaysScreen: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var draft: SchoolDayDraft?
    @State private var importing = false
    var body: some View {
        let ahead = SchoolDays.ahead(model.data, from: model.today, zone: model.schoolZone), taken = Set(ahead.map { $0.name.lowercased() })
        Form {
            Section {
                ForEach(ahead) { d in
                    HStack(spacing: 12) {
                        Image(systemName: d.kind == .closed ? "moon.zzz.fill" : "clock.fill").foregroundStyle(d.kind == .closed ? look.accent : look.quiet).frame(width: 26)
                        VStack(alignment: .leading, spacing: 2) { Text(d.name); Text(span(d)).font(.footnote).foregroundStyle(look.quiet) }
                        Spacer(); Text(count(d)).font(.footnote).monospacedDigit().foregroundStyle(look.quiet)
                    }
                    .accessibilityElement(children: .combine).accessibilityIdentifier("special-\(d.name)")
                    .swipeActions { Button("Delete", role: .destructive) { remove(d) } }.contextMenu { Button("Delete", systemImage: "trash", role: .destructive) { remove(d) } }
                }
                if ahead.isEmpty { Text("No breaks or special days ahead").foregroundStyle(look.quiet) }
            }
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(SchoolDays.usual(from: model.today).filter { !taken.contains($0.name.lowercased()) }) { u in
                            Button { draft = SchoolDayDraft(name: u.name, from: u.start, to: u.end) } label: { Text(u.name).font(.subheadline.weight(.medium)).padding(.horizontal, 14).frame(minHeight: 38).background(look.raised, in: Capsule()).foregroundStyle(look.ink) }.buttonStyle(.plain).accessibilityIdentifier("usual-\(u.name)")
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                Button("Day off", systemImage: "moon.zzz") { draft = .init(on: model.today) }.accessibilityIdentifier("add-off")
                if model.timetable != nil {
                    Button("Short day or late start", systemImage: "clock") { draft = .init(on: model.today, kind: .short) }.accessibilityIdentifier("add-short")
                    Button("Exams or another schedule", systemImage: "pencil.and.list.clipboard") { draft = .init(on: model.today, kind: .other) }.accessibilityIdentifier("add-exams")
                }
                Button("From your school’s calendar", systemImage: "calendar.badge.plus") { importing = true }.accessibilityIdentifier("import-days")
            }
        }
        .formScreen(look).navigationTitle("Days off").sheet(item: $draft) { SchoolDayEditor(draft: $0) }.sheet(isPresented: $importing) { SchoolCalendarImport() }
    }
    private func word(_ d: LocalDate) -> String { model.clock.text(d, .dateTime.weekday(.abbreviated).month(.abbreviated).day()) }
    private func span(_ d: SpecialDays) -> String { d.start == d.end ? word(d.start) : "\(word(d.start)) to \(word(d.end))" }
    private func count(_ d: SpecialDays) -> String { let n = model.today.days(until: d.start); return n <= 0 ? "Now" : n == 1 ? "Tomorrow" : "in \(n) days" }
    private func remove(_ d: SpecialDays) { model.change("Deleted: \(d.name)") { SchoolDays.remove(d.exceptions, in: &$0) } }
}

/// Asked on Today when a usual break has come and nobody has told Nexus: otherwise it goes on announcing classes.
struct BreakQuestion: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @State private var draft: SchoolDayDraft?
    var body: some View {
        if let u = SchoolDays.question(model.data, today: model.today, zone: model.schoolZone) {
            Panel {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Is school out for \(u.name.lowercased())?").font(.headline).foregroundStyle(look.ink)
                    HStack(spacing: 20) {
                        Button("Yes") { draft = SchoolDayDraft(name: u.name, from: u.start, to: u.end) }.fontWeight(.semibold).accessibilityIdentifier("break-yes")
                        Button("No") { withAnimation { _ = model.change { SchoolDays.refuse(u, in: &$0) } } }.accessibilityIdentifier("break-no")
                    }
                    .foregroundStyle(look.accent).frame(minHeight: 30)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .sheet(item: $draft) { SchoolDayEditor(draft: $0) }
        }
    }
}

struct SchoolDayEditor: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State var draft: SchoolDayDraft
    var body: some View {
        let t = model.timetable
        NavigationStack {
            Form {
                if t != nil { Picker("Kind", selection: $draft.kind) { ForEach(SchoolDayDraft.Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).listRowBackground(Color.clear).listRowInsets(.init()) }
                Section {
                    TextField(draft.kind == .off ? "Name, such as Winter break" : draft.usualName, text: $draft.name).submitLabel(.done).accessibilityIdentifier("closed-name")
                    DatePicker("First day", selection: day($draft.from), displayedComponents: .date)
                    DatePicker("Last day", selection: day($draft.to), in: date(draft.from)..., displayedComponents: .date)
                }
                if draft.kind == .short {
                    Section {
                        Picker("School", selection: $draft.late) { Text("Ends early").tag(false); Text("Starts late").tag(true) }.pickerStyle(.segmented)
                        DatePicker(draft.late ? "Starts at" : "Ends at", selection: clock($draft.minute), displayedComponents: .hourAndMinute).accessibilityIdentifier("short-time")
                        Toggle("Every class, but shorter", isOn: $draft.squeezed)
                    }
                }
                if draft.kind == .other, let t { Section { Picker("Schedule", selection: $draft.shape) { Text("As usual").tag(UUID?.none); ForEach(t.templates) { Text($0.name).tag(UUID?.some($0.id)) } } } }
                if draft.kind == .off, let t, t.pattern == .rotation, t.rotationLength > 1 {
                    Section { Toggle("The rotation waits", isOn: Binding { draft.waits ?? (t.defaultClosure == .pause) } set: { draft.waits = $0 }) } footer: { if let (d, name) = draft.back(in: model.data, zone: model.schoolZone) { Text("\(model.clock.text(d, .dateTime.weekday(.wide).month(.abbreviated).day())) is \(name).") } }
                }
            }
            .environment(\.timeZone, .gmt).formScreen(look).navigationTitle(draft.kind == .off ? "Day off" : draft.kind == .short ? "Short day" : "Special schedule").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Add") { add(); dismiss() }.accessibilityIdentifier("add-days") } }
            .onChange(of: draft.from) { was, now in if draft.to < now { draft.to = now } }
        }
    }
    private func add() {
        let before = model.data.timetables, events = model.data.events
        model.change("Added") { draft.apply(to: &$0, zone: model.schoolZone) }
        if model.data.timetables == before, model.data.events == events { model.notice = .init(text: "There is no school on those days already.") }
    }
    // The pickers work on plain dates and times, whatever zone the phone is in.
    private func date(_ d: LocalDate) -> Date { d.instant(minute: 720, in: .gmt) }
    private func day(_ b: Binding<LocalDate>) -> Binding<Date> { Binding { date(b.wrappedValue) } set: { b.wrappedValue = LocalDate($0, zone: .gmt) } }
    private func clock(_ m: Binding<Int>) -> Binding<Date> { let d = LocalDate(year: 2026, month: 1, day: 5); return Binding { d.instant(minute: m.wrappedValue, in: .gmt) } set: { m.wrappedValue = Int($0.timeIntervalSince(d.instant(minute: 0, in: .gmt)) / 60) } }
}

/// A calendar the school publishes, read once and looked through: only what changes the school day is offered, and only what is ticked goes in.
struct SchoolCalendarImport: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var found: [SchoolCalendarDay]?
    @State private var chosen = Set<UUID>()
    @State private var problem: String?
    @State private var reading = false
    @State private var picking = false
    var body: some View {
        NavigationStack {
            Form {
                if let found {
                    if found.isEmpty { EmptyNote(symbol: "calendar", title: "No days off in it", text: "That calendar has nothing ahead that changes a school day.") }
                    Section {
                        ForEach(found) { d in
                            Button { if chosen.remove(d.id) == nil { chosen.insert(d.id) } } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: chosen.contains(d.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(chosen.contains(d.id) ? look.accent : look.quiet).font(.title3)
                                    VStack(alignment: .leading, spacing: 2) { Text(d.name).foregroundStyle(look.ink); Text(detail(d)).font(.footnote).foregroundStyle(look.quiet) }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(chosen.contains(d.id) ? .isSelected : []).accessibilityIdentifier("found-\(d.name)")
                        }
                    }
                } else {
                    Section {
                        TextField("Link to the calendar", text: $address).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.go).onSubmit { read() }.accessibilityIdentifier("calendar-address")
                        Button("Open a calendar file") { picking = true }
                    } footer: { Text("Look for “Subscribe” or “iCal” on your school’s website.") }
                    if let problem { Text(problem).foregroundStyle(look.warning) }
                }
            }
            .overlay { if reading { ProgressView() } }
            .formScreen(look).navigationTitle("School calendar").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { if found == nil { Button("Find") { read() }.disabled(address.isEmpty || reading).accessibilityIdentifier("read-calendar") } else { Button("Add \(chosen.count)") { add() }.disabled(chosen.isEmpty).accessibilityIdentifier("add-found") } }
            }
            .onAppear { address = Launch.value("schoolcalendar") ?? model.data.preferences.schoolCalendar?.url ?? "" }
            .fileImporter(isPresented: $picking, allowedContentTypes: [UTType(filenameExtension: "ics") ?? .calendarEvent, .calendarEvent]) { r in
                guard case .success(let u) = r else { return }
                let open = u.startAccessingSecurityScopedResource(); defer { if open { u.stopAccessingSecurityScopedResource() } }
                do { address = ""; try show(String(decoding: BoundedFile.read(u, limit: 5_000_000), as: UTF8.self)) } catch { problem = "That file could not be read." }
            }
        }
    }
    private func detail(_ d: SchoolCalendarDay) -> String {
        func w(_ x: LocalDate) -> String { model.clock.text(x, .dateTime.weekday(.abbreviated).month(.abbreviated).day()) }
        func at(_ m: Int?) -> String { m.map { " at " + model.clock.time(d.start.instant(minute: $0, in: model.schoolZone)) } ?? "" }
        let what = switch d.kind { case .closed: "No school"; case .leavesEarly(let m): "Ends early" + at(m); case .startsLate(let m): "Starts late" + at(m); case .exams: "Exams" }
        return (d.start == d.end ? w(d.start) : "\(w(d.start)) to \(w(d.end))") + " · " + what
    }
    private func read() {
        #if DEBUG
        if address.hasPrefix("http://127.0.0.1:"), let u = URL(string: address) { Task { do { try show(String(decoding: try await URLSession.shared.data(from: u).0, as: UTF8.self)) } catch { problem = "\(error)" } }; return }      // the invented school
        #endif
        guard !reading, let url = FeedFetcher.normalize(address) else { problem = "That is not a calendar link."; return }
        reading = true; problem = nil
        Task { defer { reading = false }; do { try show(try await FeedFetcher.fetch(url)) } catch { problem = (error as? StoreError)?.localizedDescription ?? "The calendar did not answer." } }
    }
    private func show(_ text: String) throws {
        let days = SchoolCalendar.days(try ICalParser.parse(text, now: model.now, localZone: model.schoolZone), zone: model.schoolZone, from: model.today)
        withAnimation { found = days }; chosen = Set(days.filter(\.isSure).map(\.id))
    }
    private func add() {
        let days = (found ?? []).filter { chosen.contains($0.id) }, z = model.schoolZone, link = address.isEmpty ? nil : address, at = model.now
        model.change(days.count == 1 ? "Added 1 day" : "Added \(days.count) from your school") { d in
            let made = SchoolCalendar.apply(days, replacing: d.preferences.schoolCalendar?.made ?? [], in: &d, zone: z); d.preferences.schoolCalendar = SchoolCalendarLink(url: link, made: made, at: at)
        }
        dismiss()
    }
}
