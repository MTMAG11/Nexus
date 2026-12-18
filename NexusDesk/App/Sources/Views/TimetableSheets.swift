import SwiftUI
import NexusCore

/// Shows what a change would do to the coming days before it is made.
private struct ChangePreview: View {
    @Environment(AppModel.self) private var model
    var timetable: Timetable
    var from: LocalDate
    var change: (inout Timetable) -> Void
    var body: some View {
        let rows = TimetableEngine.preview(of: change, on: timetable, from: from, days: 28, zone: model.schoolZone)
        VStack(alignment: .leading, spacing: 4) {
            Text(rows.isEmpty ? "No other days change." : "Days that change").deskFont(.caption, weight: .semibold).foregroundStyle(.secondary)
            ForEach(rows.prefix(8), id: \.date) { r in
                HStack {
                    Text(model.date(r.date).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).frame(width: 100, alignment: .leading)
                    Text(r.before).foregroundStyle(.secondary)
                    Image(systemName: "arrow.right").deskFont(.caption)
                    Text(r.after)
                }.deskFont(.callout)
            }
            if rows.count > 8 { Text("and \(rows.count - 8) more in the next four weeks").deskFont(.caption).foregroundStyle(.secondary) }
        }
    }
}

struct RemoveDaySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var day: LocalDate
    @State private var name = "No school"
    @State private var multi = false
    @State private var lastDay = Date()
    @State private var effect: RotationEffect?
    @State private var remember = false

    var body: some View {
        let t = model.timetable(on: day)
        let chosen = effect ?? t?.defaultClosure ?? .pause
        let end = multi ? max(model.localDate(lastDay), day) : nil
        VStack(alignment: .leading, spacing: 12) {
            Text("Remove \(model.date(day).formatted(.dateTime.weekday(.wide).month().day()))").deskFont(.headline)
            TextField("Reason", text: $name)
            Toggle("Remove a range of days", isOn: $multi)
            if multi { DatePicker("Through", selection: $lastDay, in: model.date(day)..., displayedComponents: .date) }
            if t?.pattern == .rotation {
                Picker("The rotation", selection: Binding(get: { chosen }, set: { effect = $0 })) {
                    Text("Pause").tag(RotationEffect.pause)
                    Text("Keep going").tag(RotationEffect.keep)
                }.pickerStyle(.radioGroup)
                Text(chosen == .pause
                     ? "Pause: the removed days do not use up a rotation day, so the next school day gets the day that was missed."
                     : "Keep going: the rotation counts the removed days as if school had been held, so later days keep their usual rotation day.")
                    .deskFont(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Toggle("Use this as my usual choice", isOn: $remember)
            }
            if let t { ChangePreview(timetable: t, from: day) { $0 = $0.closing(from: day, to: end, name: name.isEmpty ? "No school" : name, rotation: chosen) } }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Remove") {
                    model.changeTimetable(on: day, "Remove School Day", announce: "Removed the school day. Undo with ⌘Z.") {
                        $0.closing(from: day, to: end, name: name.isEmpty ? "No school" : name, rotation: chosen)
                    }
                    if remember { model.setDefaultClosure(chosen) }
                    dismiss()
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20).frame(width: 520, height: 460)
    }
}

struct SpecialScheduleSheet: View {
    enum Source: String, CaseIterable { case saved = "A saved special schedule", copy = "A copy of a day", blank = "Start from nothing" }
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var day: LocalDate
    @State private var name = ""
    @State private var source = Source.copy
    @State private var chosen: UUID?
    @State private var multi = false
    @State private var lastDay = Date()
    @State private var effect = RotationEffect.keep

    var body: some View {
        let t = model.timetable(on: day)
        VStack(alignment: .leading, spacing: 12) {
            Text("Special schedule for \(model.date(day).formatted(.dateTime.weekday(.wide).month().day()))").deskFont(.title3, weight: .semibold)
            if let t {
                let saved = t.specialTemplates
                let copyable = t.templates.filter { tpl in !saved.contains { $0.id == tpl.id } }
                let tid = chosenID(t, saved: saved, copyable: copyable)
                Picker("Start from", selection: $source) { ForEach(Source.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden()
                switch source {
                case .saved:
                    if saved.isEmpty { Text("No saved special schedules yet. Make one by copying a day or starting from nothing; it is saved for next time.").foregroundStyle(.secondary) }
                    else { Picker("Schedule", selection: Binding(get: { tid }, set: { chosen = $0 })) { ForEach(saved) { Text($0.name).tag(UUID?.some($0.id)) } } }
                case .copy:
                    Picker("Copy of", selection: Binding(get: { tid }, set: { chosen = $0 })) { ForEach(copyable) { Text(label(t, $0)).tag(UUID?.some($0.id)) } }
                    Text("You get your own copy to change. The day it came from is not touched.").deskFont(.callout).foregroundStyle(.secondary)
                case .blank:
                    Text("An empty day. Add class slots, Lunch and anything else, then set the times.").deskFont(.callout).foregroundStyle(.secondary)
                }
                if source != .saved { TextField("Name, for example Early dismissal", text: $name).scheduleField() }
                Toggle("A range of days", isOn: $multi)
                if multi { DatePicker("Through", selection: $lastDay, in: model.date(day)..., displayedComponents: .date) }
                if t.pattern == .rotation {
                    Picker("In the rotation", selection: $effect) {
                        Text("It counts as a rotation day: the next school day moves on").tag(RotationEffect.keep)
                        Text("It does not count: the next school day gets the day this one would have had").tag(RotationEffect.pause)
                    }.pickerStyle(.radioGroup)
                }
                if let id = tid ?? (source == .blank ? UUID() : nil) {
                    ChangePreview(timetable: t, from: day) { $0 = $0.special(from: day, to: end, name: finalName(t, id), templateID: id, rotation: effect) }
                }
                Spacer(minLength: 0)
                HStack {
                    Spacer()
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button(source == .saved ? "Apply" : "Apply Unchanged") { apply(t, tid, edit: false) }.disabled(source == .blank || tid == nil)
                    Button(source == .blank ? "Create and Edit…" : "Apply and Edit…") { apply(t, tid, edit: true) }
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(source != .blank && tid == nil)
                }
            }
        }
        .padding(20).frame(width: 600, height: 560)
    }

    private var end: LocalDate? { multi ? max(model.localDate(lastDay), day) : nil }

    private func chosenID(_ t: Timetable, saved: [DayTemplate], copyable: [DayTemplate]) -> UUID? {
        let list = source == .saved ? saved : copyable
        if source == .blank { return nil }
        if let chosen, list.contains(where: { $0.id == chosen }) { return chosen }
        return list.first?.id
    }

    private func label(_ t: Timetable, _ tpl: DayTemplate) -> String {
        if case .rotationDay(let d)? = t.usages(of: tpl.id).first { return "\(d) · \(tpl.name)" }
        return tpl.name
    }

    private func finalName(_ t: Timetable, _ id: UUID) -> String {
        if source == .saved { return t.template(id)?.name ?? "Special schedule" }
        return name.trimmingCharacters(in: .whitespaces).isEmpty ? "Special schedule" : name
    }

    private func apply(_ t: Timetable, _ id: UUID?, edit: Bool) {
        var updated = t
        var target = id
        if source != .saved {
            let title = finalName(t, id ?? UUID())
            var clone = (id.flatMap { t.template($0) } ?? DayTemplate(name: title)).copy(named: title)
            clone.special = true
            updated = updated.addingTemplate(clone)
            target = clone.id
        }
        guard let target else { return }
        updated = updated.special(from: day, to: end, name: finalName(updated, target), templateID: target, rotation: effect)
        model.saveTimetable(updated, name: "Special Schedule", announce: "Applied \(finalName(updated, target)). Undo with ⌘Z.")
        dismiss()
        if edit { DispatchQueue.main.async { model.timetableSheet = .editDay(t.id, target, day) } }
    }
}

struct CorrectRotationSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var day: LocalDate
    @State private var position = 0
    @State private var future = true

    var body: some View {
        let t = model.timetable(on: day)
        VStack(alignment: .leading, spacing: 12) {
            Text("Correct the rotation day").deskFont(.headline)
            if let t {
                Picker("\(model.date(day).formatted(.dateTime.weekday(.wide).month().day())) is", selection: $position) {
                    ForEach(Array(t.rotationDays.enumerated()), id: \.offset) { Text($1.label).tag($0) }
                }
                Picker("Apply to", selection: $future) {
                    Text("This day and every school day after it").tag(true)
                    Text("Only this day").tag(false)
                }.pickerStyle(.radioGroup)
                Text(future ? "Earlier days keep what they had. Use this when the school's rotation moved." : "The days after it stay as they were. Use this for a one-off swap.")
                    .deskFont(.callout).foregroundStyle(.secondary)
                ChangePreview(timetable: t, from: day) { $0 = future ? $0.reanchoring(day, position: position) : $0.overriding(day, position: position) }
                Spacer(minLength: 0)
                HStack {
                    Spacer()
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Apply") {
                        model.changeTimetable(on: day, "Correct Rotation", announce: "Corrected the rotation. Undo with ⌘Z.") { future ? $0.reanchoring(day, position: position) : $0.overriding(day, position: position) }
                        dismiss()
                    }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20).frame(width: 520, height: 440)
        .onAppear { position = max(0, model.timetable(on: day)?.rotationPosition(on: day) ?? 0) }
    }
}

/// Edits to one class entry, saying what each kind of change affects.
struct ClassBlockSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var block: ResolvedBlock
    @State private var linked = false

    var body: some View {
        let t = model.data.timetables.first { block.id.hasPrefix($0.id.uuidString) }
        let cls = t?.classes.first { $0.name == block.title && $0.colorHex == block.colorHex }
        VStack(alignment: .leading, spacing: 10) {
            HStack { Circle().fill(Color(hex: block.colorHex)).frame(width: 12, height: 12); Text(block.title).deskFont(.headline) }
            Text("\(Format.day(block.start)), \(model.schoolTime(block.start))–\(model.schoolTime(block.end))").foregroundStyle(.secondary)
            if !block.block.label.isEmpty { LabeledContent("Period", value: block.block.label) }
            if !block.room.isEmpty { LabeledContent("Room", value: block.room) }
            if t != nil, let cls, !cls.teacher.isEmpty { LabeledContent("Teacher", value: cls.teacher) }
            Divider()
            Text("Classes come from your timetable, so changing one here would change them all. Choose what to change:").deskFont(.callout).foregroundStyle(.secondary)
            if t != nil {
                let day = model.localDate(block.start)
                Menu("Edit This Day…") { DayActions(day: day, dismissFirst: { dismiss() }) }.fixedSize()
            }
            if let courseID = cls?.courseID, let course = model.data.courses.first(where: { $0.id == courseID }) {
                Button("Open \(course.name) in School") { dismiss(); model.selectedCourseID = course.id; model.section = .school }
            }
            Spacer(minLength: 0)
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(20).frame(width: 520, height: 360)
    }
}

/// The planning tools, kept out of the way: Calendar opens them on request.
struct PlanningSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Planning").deskFont(.headline)
                Text("Optional. Nothing here changes a deadline or schedules anything without you.").deskFont(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }.padding(12)
            Divider()
            PlanView()
        }
        .frame(width: 980, height: 720)
    }
}
