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
        let schedule = model.agenda(from: today, to: tomorrow).filter { !$0.isDeadline }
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
                    Text(now.formatted(.dateTime.weekday(.wide).month(.wide).day()) + " · " + summary(overdueTasks.count + overdueWork.count, dueToday.count, schedule.count))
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

                let ranked = Prioritizer.rank(model.data, now: now, calendar: cal)
                let events = model.planningEvents(days: 8)
                let load = Workload.days(model.data, external: events, from: now, count: 7, now: now, calendar: cal)
                let loadWarnings = Workload.warnings(model.data, external: events, now: now, calendar: cal).filter { $0.kind != .unknownEffort }
                if let next = ranked.first {
                    Card(title: "What to do next", tint: Theme.accent) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(next.item.title).font(.title3.weight(.semibold)).lineLimit(2)
                                Text("Because it's " + next.reasons.prefix(3).joined(separator: ", ") + (next.item.hasEstimate ? "" : ". No estimate yet.")).font(.callout).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Open") { open(next.item) }
                            Button("Schedule Time") { model.newSession(for: next.item.id, kind: next.item.kind) }
                        }
                        if ranked.count > 1 {
                            Text("Then: " + ranked.dropFirst().prefix(3).map(\.item.title).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
                Card(title: "Workload", tint: loadWarnings.isEmpty ? Theme.sky : .red) {
                    WorkloadBars(days: load)
                    if loadWarnings.isEmpty { Hint("This week fits the time you have.") } else { WarningsList(warnings: Array(loadWarnings.prefix(3))) }
                    Button("Open Plan") { model.section = .plan }.buttonStyle(.link)
                }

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

                let doneToday = model.data.assignments.filter { $0.deletedAt == nil && $0.completedAt.map { cal.isDateInToday($0) } == true }.count
                    + model.data.tasks.filter { $0.deletedAt == nil && $0.completedAt.map { cal.isDateInToday($0) } == true }.count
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
                        Card(title: "Today's schedule", count: schedule.count, tint: Theme.violet) {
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

    private func open(_ item: WorkItem) {
        switch item.kind {
        case .assignment: if let a = model.data.assignments.first(where: { $0.id == item.id }) { model.editor = .assignment(a, isNew: false) }
        case .task: if let t = model.data.tasks.first(where: { $0.id == item.id }) { model.editor = .task(t, isNew: false) }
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

    private func summary(_ overdue: Int, _ today: Int, _ events: Int) -> String {
        var parts: [String] = []
        if overdue > 0 { parts.append("\(overdue) overdue") }
        if today > 0 { parts.append("\(today) due today") }
        if events > 0 { parts.append("\(events) event\(events == 1 ? "" : "s")") }
        return parts.isEmpty ? "A clear day" : parts.joined(separator: ", ")
    }
}
