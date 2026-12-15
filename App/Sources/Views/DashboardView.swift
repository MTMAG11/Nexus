import SwiftUI
import NexusCore

struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @State private var capture = ""

    var body: some View {
        let cal = Calendar.current
        let now = model.now
        let today = cal.startOfDay(for: now)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today)!
        let weekEnd = cal.date(byAdding: .day, value: 8, to: today)!
        let tasks = model.data.tasks.filter { $0.deletedAt == nil && !$0.isCompleted }
        let work = model.data.assignments.filter { $0.deletedAt == nil && $0.isOpen }
        let overdueTasks = tasks.filter { $0.isOverdue(now: now) }.sorted { $0.dueDate! < $1.dueDate! }
        let overdueWork = work.filter { $0.isOverdue(now: now) }.sorted { $0.dueDate! < $1.dueDate! }
        let dueToday = tasks.filter { t in t.dueDate.map { cal.isDateInToday($0) } == true && !t.isOverdue(now: now) }
        let priorityTasks = model.data.tasks.filter { t in t.deletedAt == nil && t.priorityDay.map { cal.isDate($0, inSameDayAs: today) } == true }
        let priorityWork = model.data.assignments.filter { a in a.deletedAt == nil && a.priorityDay.map { cal.isDate($0, inSameDayAs: today) } == true }
        // Items already listed under priorities aren't repeated.
        let dueTodayRest = dueToday.filter { t in !priorityTasks.contains { $0.id == t.id } }
        let upcomingWork = work.filter { a in a.dueDate.map { $0 >= today && $0 < weekEnd } == true && !a.isOverdue(now: now) }
            .sorted { $0.dueDate! < $1.dueDate! }
        let schedule = model.visibleAgenda(from: today, to: tomorrow).filter { !$0.isDeadline && $0.category != .school && $0.category != .workSessions }
        let classesToday = model.visibleAgenda(from: today, to: tomorrow).filter { $0.category == .school }.count
        let upcomingEvents = model.agenda(from: tomorrow, to: weekEnd).filter { !$0.isDeadline }
        let deadlines = model.agenda(from: today, to: cal.date(byAdding: .day, value: 30, to: today)!).filter {
            switch $0.kind {
            case .projectDeadline, .milestone: return !$0.completed
            default: return false
            }
        }
        let projects = model.data.projects.filter { !$0.archived }
        let assessments = work.filter { a in
            a.isAssessment
                && a.dueDate.map { $0 >= today && $0 < cal.date(byAdding: .day, value: 22, to: today)! } == true
        }.sorted { $0.dueDate! < $1.dueDate! }

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(greeting(now)).font(.system(size: 28, weight: .semibold))
                    Text(now.formatted(.dateTime.weekday(.wide).month(.wide).day()) + " · " + summary(overdueTasks.count + overdueWork.count, dueToday.count + upcomingWork.filter { cal.isDateInToday($0.dueDate!) }.count, schedule.count, classesToday))
                        .foregroundStyle(Theme.accent)
                }
                HStack {
                    Image(systemName: "plus").foregroundStyle(Theme.accent)
                    TextField("Quick add…  “Review rocket sensor logs tomorrow”", text: $capture)
                        .textFieldStyle(.plain)
                        .onSubmit { model.capture(capture); capture = "" }
                    CapturePreview(text: capture)
                }
                .padding(12)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.07)))

                let warnings = Attention.warnings(model.data, feedConnected: model.hasFeedURL, now: now)
                if let problem = warnings.feed {
                    notice(problem + " New or changed assignments may be missing.", "wifi.exclamationmark", "Check Settings") { model.section = .settings }
                }
                if let zone = model.suggestedTimeZone {
                    notice("Schoology’s times match \(TimeZone(identifier: zone)?.localizedName(for: .generic, locale: .current) ?? zone). Use that as your school’s time zone?",
                           "globe", "Use \(zone.replacingOccurrences(of: "_", with: " "))") { model.setSchoolTimeZone(zone) }
                } else if warnings.needsTimeZone > 0 {
                    notice("Set your school’s time zone to get the time of \(warnings.needsTimeZone) deadline\(warnings.needsTimeZone == 1 ? "" : "s").",
                           "globe", "Set Time Zone") { model.section = .settings }
                }
                if warnings.needsReview > 0 {
                    notice("\(warnings.needsReview) assignment\(warnings.needsReview == 1 ? " has" : "s have") conflicting information.",
                           "exclamationmark.triangle.fill", "Review") { model.selectedCourseID = nil; model.section = .school }
                }

                TodayTimetable()

                if !overdueTasks.isEmpty || !overdueWork.isEmpty {
                    Card(title: "Overdue", count: overdueTasks.count + overdueWork.count, tint: .red) {
                        ForEach(overdueWork.prefix(5)) { AssignmentRow(assignment: $0) }
                        ForEach(overdueTasks.prefix(5)) { TaskRow(task: $0) }
                        HStack(spacing: 16) {
                            if !overdueWork.isEmpty {
                                Button("Review all \(overdueWork.count) overdue assignments") {
                                    model.selectedCourseID = nil
                                    model.assignmentFilter = .overdue
                                    model.section = .school
                                }
                            }
                            if overdueTasks.count > 5 { Button("Show all tasks") { model.section = .tasks } }
                        }
                        .buttonStyle(.link)
                    }
                }

                // Only work you ticked off yourself today: imports and bulk clean-ups are not something you did today.
                let doneToday = Activity.finishedToday(model.data, now: now, calendar: cal)
                let workedToday = model.data.workSessions.filter { $0.deletedAt == nil && $0.completedAt.map { cal.isDateInToday($0) } == true }.map(\.workedMinutes).reduce(0, +)
                let lastRun = model.data.syncRuns.last { $0.status != .failed && ($0.added + $0.updated) > 0 }
                if doneToday > 0 || workedToday > 0 || lastRun != nil {
                    HStack(spacing: 18) {
                        if doneToday > 0 || workedToday > 0 {
                            Label("Today: \(doneToday) finished" + (workedToday > 0 ? ", \(Workload.hours(workedToday)) worked" : ""), systemImage: "checkmark.circle").foregroundStyle(Theme.accent)
                        }
                        if let run = lastRun {
                            Label("Last import \(run.date.formatted(.relative(presentation: .named))): \(run.added) new, \(run.updated) changed", systemImage: "arrow.triangle.2.circlepath").foregroundStyle(.secondary)
                        }
                        Spacer()
                    }.font(.callout)
                }

                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) {
                        Card(title: "Today's priorities", tint: Theme.warm) {
                            if priorityTasks.isEmpty && priorityWork.isEmpty {
                                Hint("Right-click a task or assignment to make it a priority for today.")
                            }
                            ForEach(priorityWork) { AssignmentRow(assignment: $0) }
                            ForEach(priorityTasks) { TaskRow(task: $0) }
                        }
                        Card(title: "Due today", count: dueTodayRest.count, tint: Theme.sky) {
                            if dueTodayRest.isEmpty { Hint(dueToday.isEmpty ? "No tasks due today." : "Everything due today is in your priorities.") }
                            ForEach(dueTodayRest) { TaskRow(task: $0) }
                        }
                        Card(title: "Assignments this week", count: upcomingWork.count, tint: Theme.accent) {
                            if upcomingWork.isEmpty { Hint("Nothing due in the next seven days.") }
                            ForEach(upcomingWork.prefix(7)) { AssignmentRow(assignment: $0) }
                            if upcomingWork.count > 7 { Button("Show all") { model.assignmentFilter = .open; model.selectedCourseID = nil; model.section = .school }.buttonStyle(.link) }
                        }
                    }
                    VStack(spacing: 16) {
                        Card(title: "Today's events", count: schedule.count, tint: Theme.violet) {
                            if schedule.isEmpty { Hint("No events today.") }
                            ForEach(schedule) { AgendaRow(item: $0) }
                        }
                        Card(title: "Coming up", count: upcomingEvents.count, tint: Theme.sky) {
                            if upcomingEvents.isEmpty { Hint("No events in the next week.") }
                            ForEach(upcomingEvents.prefix(5)) { AgendaRow(item: $0, showDay: true) }
                        }
                        if !assessments.isEmpty {
                            Card(title: "Assessments coming up", count: assessments.count, tint: Theme.warm) {
                                ForEach(assessments.prefix(5)) { AssignmentRow(assignment: $0) }
                            }
                        }
                        if !deadlines.isEmpty {
                            Card(title: "Important deadlines", tint: Theme.rose) {
                                ForEach(deadlines.prefix(5)) { AgendaRow(item: $0, showDay: true) }
                            }
                        }
                        if !projects.isEmpty {
                            Card(title: "Projects", tint: Theme.violet) {
                                ForEach(projects.prefix(5)) { p in
                                    let fraction = ProjectProgress.fraction(of: p, tasks: model.data.tasks)
                                    HStack {
                                        Image(systemName: p.icon).foregroundStyle(Color(hex: p.colorHex)).frame(width: 20)
                                        Text(p.name).lineLimit(1)
                                        Spacer()
                                        ProgressView(value: fraction ?? 0).tint(Color(hex: p.colorHex)).frame(width: 110)
                                        Text(fraction.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—")
                                            .font(.caption).monospacedDigit().foregroundStyle(.secondary).frame(width: 36, alignment: .trailing)
                                    }
                                    .hoverRow()
                                    .onTapGesture { model.selectedProjectID = p.id; model.section = .projects }
                                }
                            }
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
    }

    private func notice(_ text: String, _ icon: String, _ button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(Theme.warm)
            Text(text)
            Spacer()
            Button(button, action: action)
        }
        .padding(12)
        .background(Theme.warm.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
    }

    private func greeting(_ now: Date) -> String {
        switch Calendar.current.component(.hour, from: now) {
        case 5..<12: return "Good morning"
        case 12..<18: return "Good afternoon"
        default: return "Good evening"
        }
    }

    private func summary(_ overdue: Int, _ today: Int, _ events: Int, _ classes: Int) -> String {
        var parts: [String] = []
        if classes > 0 { parts.append("\(classes) class\(classes == 1 ? "" : "es")") }
        if overdue > 0 { parts.append("\(overdue) overdue") }
        if today > 0 { parts.append("\(today) due today") }
        if events > 0 { parts.append("\(events) event\(events == 1 ? "" : "s")") }
        return parts.isEmpty ? "A clear day" : parts.joined(separator: ", ")
    }
}


/// Today's classes as they stand: what is on now, what is next, and the rest of the day.
private struct TodayTimetable: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if model.hasTimetable {
            let today = model.resolved(model.schoolToday)
            Card(title: "Today's classes", tint: Theme.moss) {
                HStack {
                    if let label = today.label { Text(label).font(.callout.weight(.semibold)) }
                    if let name = today.exceptionName, today.state != .school { Text(name).foregroundStyle(.secondary) }
                    Spacer()
                    Button("Open Schedule") { model.goToSchoolToday(); model.section = .schedule }.buttonStyle(.link)
                }
                if today.state == .school { NowAndNext(); ScheduleDay(day: model.schoolToday, compact: true) }
                else { Hint(today.state == .closed ? "No school today." : "No classes today.") }
            }
        }
    }
}
