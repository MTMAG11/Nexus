import Foundation
import NexusCore

/// Changes to school timetables. Each one is a single edit to a timetable's configuration, however many
/// days it affects, so undo puts back exactly what was there.
@MainActor
extension AppModel {
    var timetables: [Timetable] { data.timetables.filter { $0.archivedAt == nil } }
    var hasTimetable: Bool { !timetables.isEmpty }

    /// A calendar date in the Mac's calendar and the same numbers as a school day.
    func localDate(_ date: Date) -> LocalDate {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return LocalDate(year: c.year!, month: c.month!, day: c.day!)
    }

    /// Noon on a school day in the Mac's calendar, for pickers and navigation.
    func date(_ day: LocalDate) -> Date {
        Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)) ?? Date()
    }

    func timetable(on day: LocalDate) -> Timetable? { TimetableEngine.active(on: day, in: data.timetables) }
    func resolved(_ day: LocalDate) -> ResolvedDay { TimetableEngine.day(day, in: data.timetables, zone: schoolZone) }
    var schoolToday: LocalDate { LocalDate(now, zone: schoolZone) }

    /// A time of day on the school's clock, which is what its bells follow.
    func schoolTime(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = schoolZone
        return date.formatted(style)
    }

    /// Starts a special schedule for one date from a copy of what it shows now, then opens it to edit.
    func customizeDay(_ day: LocalDate) {
        guard let current = timetable(on: day) else { return }
        let (updated, id) = current.customizing(day, name: "Custom schedule", zone: schoolZone)
        saveTimetable(updated, name: "Custom Schedule", announce: "Made a schedule for just this date")
        timetableSheet = .editDay(current.id, id, day)
    }

    func editDay(_ day: LocalDate, recurring: Bool) {
        guard let t = timetable(on: day) else { return }
        let id = recurring ? t.recurringTemplateID(on: day) : resolved(day).templateID
        if let id { timetableSheet = .editDay(t.id, id, recurring ? nil : day) }
    }

    func goToSchoolToday() { scheduleDate = date(schoolToday) }

    func addTimetable(_ t: Timetable) {
        perform("Add Timetable", announce: "Timetable added") { $0.timetables.append(t) }
    }

    func saveTimetable(_ t: Timetable, name: String = "Edit Timetable", announce: String? = nil) {
        perform(name, announce: announce) { d in
            if let i = d.timetables.firstIndex(where: { $0.id == t.id }) { d.timetables[i] = t } else { d.timetables.append(t) }
        }
    }

    /// Applies a change to the timetable that covers `day`.
    func changeTimetable(on day: LocalDate, _ name: String, announce: String? = nil, _ change: (Timetable) -> Timetable) {
        guard let current = timetable(on: day) else { return }
        perform(name, announce: announce) { d in
            if let i = d.timetables.firstIndex(where: { $0.id == current.id }) { d.timetables[i] = change(d.timetables[i]) }
        }
    }

    func archiveTimetable(_ id: UUID, _ archived: Bool) {
        perform(archived ? "Archive Timetable" : "Restore Timetable") { d in
            if let i = d.timetables.firstIndex(where: { $0.id == id }) { d.timetables[i].archivedAt = archived ? Date() : nil }
        }
    }

    func deleteTimetable(_ id: UUID) {
        perform("Delete Timetable", announce: "Deleted the timetable") { $0.timetables.removeAll { $0.id == id } }
    }

    func setDefaultClosure(_ effect: RotationEffect) {
        perform("Change Default") { d in for i in d.timetables.indices { d.timetables[i].defaultClosure = effect } }
    }

    func setHidden(_ category: CalendarCategory, _ hidden: Bool) {
        edit { d in
            var set = Set(d.preferences.hiddenCalendarCategories ?? [])
            if hidden { set.insert(category.rawValue) } else { set.remove(category.rawValue) }
            d.preferences.hiddenCalendarCategories = set.isEmpty ? nil : set.sorted()
        }
    }

    func isHidden(_ category: CalendarCategory) -> Bool { data.preferences.hiddenCalendarCategories?.contains(category.rawValue) == true }
}
