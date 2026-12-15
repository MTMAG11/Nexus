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
            Text(rows.isEmpty ? "No other days change." : "Days that change").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(rows.prefix(8), id: \.date) { r in
                HStack {
                    Text(model.date(r.date).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).frame(width: 100, alignment: .leading)
                    Text(r.before).foregroundStyle(.secondary)
                    Image(systemName: "arrow.right").font(.caption)
                    Text(r.after)
                }.font(.callout)
            }
            if rows.count > 8 { Text("and \(rows.count - 8) more in the next four weeks").font(.caption).foregroundStyle(.secondary) }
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
            Text("Remove \(model.date(day).formatted(.dateTime.weekday(.wide).month().day()))").font(.headline)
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
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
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
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var day: LocalDate
    @State private var name = "Special schedule"
    @State private var templateID: UUID?
    @State private var effect = RotationEffect.keep

    var body: some View {
        let t = model.timetable(on: day)
        let id = templateID ?? t?.templates.first?.id
        VStack(alignment: .leading, spacing: 12) {
            Text("Special schedule for \(model.date(day).formatted(.dateTime.weekday(.wide).month().day()))").font(.headline)
            if let t {
                TextField("Name (for example Early dismissal)", text: $name)
                Picker("Use this day's schedule", selection: Binding(get: { id }, set: { templateID = $0 })) {
                    ForEach(t.templates) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                if t.pattern == .rotation {
                    Picker("In the rotation", selection: $effect) {
                        Text("It counts as a rotation day").tag(RotationEffect.keep)
                        Text("It does not count").tag(RotationEffect.pause)
                    }.pickerStyle(.radioGroup)
                    Text("Counting means the next school day moves on to the following rotation day.").font(.callout).foregroundStyle(.secondary)
                }
                if let id {
                    ChangePreview(timetable: t, from: day) { $0 = $0.special(from: day, name: name, templateID: id, rotation: effect) }
                    HStack {
                        Spacer()
                        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                        Button("Apply") {
                            model.changeTimetable(on: day, "Special Schedule", announce: "Applied \(name). Undo with ⌘Z.") { $0.special(from: day, name: name.isEmpty ? "Special schedule" : name, templateID: id, rotation: effect) }
                            dismiss()
                        }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20).frame(width: 520, height: 440)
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
            Text("Correct the rotation day").font(.headline)
            if let t {
                Picker("\(model.date(day).formatted(.dateTime.weekday(.wide).month().day())) is", selection: $position) {
                    ForEach(Array(t.rotationDays.enumerated()), id: \.offset) { Text($1.label).tag($0) }
                }
                Picker("Apply to", selection: $future) {
                    Text("This day and every school day after it").tag(true)
                    Text("Only this day").tag(false)
                }.pickerStyle(.radioGroup)
                Text(future ? "Earlier days keep what they had. Use this when the school's rotation moved." : "The days after it stay as they were. Use this for a one-off swap.")
                    .font(.callout).foregroundStyle(.secondary)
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
            HStack { Circle().fill(Color(hex: block.colorHex)).frame(width: 12, height: 12); Text(block.title).font(.headline) }
            Text("\(Format.day(block.start)), \(model.schoolTime(block.start))–\(model.schoolTime(block.end))").foregroundStyle(.secondary)
            if !block.block.label.isEmpty { LabeledContent("Period", value: block.block.label) }
            if !block.room.isEmpty { LabeledContent("Room", value: block.room) }
            if let t, let cls, !cls.teacher.isEmpty { LabeledContent("Teacher", value: cls.teacher) }
            Divider()
            Text("Classes come from your timetable, so changing one here would change them all. Choose what to change:").font(.callout).foregroundStyle(.secondary)
            if let t {
                let day = model.localDate(block.start)
                HStack {
                    Button("No School This Day…") { dismiss(); model.timetableSheet = .removeDay(day) }
                    Button("Special Schedule…") { dismiss(); model.timetableSheet = .special(day) }
                    Button("Edit Timetable…") { dismiss(); model.timetableSheet = .edit(t.id) }
                }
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
                Text("Planning").font(.headline)
                Text("Optional. Nothing here changes a deadline or schedules anything without you.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }.padding(12)
            Divider()
            PlanView()
        }
        .frame(width: 980, height: 720)
    }
}
