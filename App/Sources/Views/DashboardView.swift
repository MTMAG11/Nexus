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
        let handedIn = work.filter(\.awaitingYourTick)
        let assessments = work.filter { a in
            a.isAssessment && a.school?.submission?.handedIn != true
                && a.dueDate.map { $0 >= today && $0 < cal.date(byAdding: .day, value: 22, to: today)! } == true
        }.sorted { $0.dueDate! < $1.dueDate! }

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(greeting(now)).font(.system(size: 30, weight: .bold, design: .rounded))
                    Text(now.formatted(.dateTime.weekday(.wide).month(.wide).day()) + " · " + summary(overdueTasks.count + overdueWork.count, dueToday.count, schedule.count))
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Image(systemName: "plus.circle.fill").foregroundStyle(Theme.accent)
                    TextField("Quick add…  “Review rocket sensor logs tomorrow”", text: $capture)
                        .textFieldStyle(.plain)
                        .onSubmit { model.capture(capture); capture = "" }
                    CapturePreview(text: capture)
                }
                .padding(12)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.accent.opacity(0.3)))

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
                if !handedIn.isEmpty {
                    notice("Schoology shows \(handedIn.count) assignment\(handedIn.count == 1 ? "" : "s") as handed in that you haven’t marked done.",
                           "tray.and.arrow.up.fill", "Mark Done") { model.bulk(.complete, Set(handedIn.map(\.id))) }
                }
                if warnings.needsReview > 0 {
                    notice("\(warnings.needsReview) assignment\(warnings.needsReview == 1 ? " has" : "s have") conflicting information.",
                           "exclamationmark.triangle.fill", "Review") { model.selectedCourseID = nil; model.section = .school }
                }

                if !overdueTasks.isEmpty || !overdueWork.isEmpty {
                    Card(title: "Overdue", icon: "exclamationmark.circle.fill", count: overdueTasks.count + overdueWork.count, tint: .red) {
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

                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) {
                        Card(title: "Today's priorities", icon: "star.fill", tint: Theme.warm) {
                            if priorityTasks.isEmpty && priorityWork.isEmpty {
                                Hint("Right-click a task or assignment to make it a priority for today.")
                            }
                            ForEach(priorityWork) { AssignmentRow(assignment: $0) }
                            ForEach(priorityTasks) { TaskRow(task: $0) }
                        }
                        Card(title: "Due today", icon: "checklist", count: dueTodayRest.count) {
                            if dueTodayRest.isEmpty { Hint(dueToday.isEmpty ? "No tasks due today." : "Everything due today is in your priorities.") }
                            ForEach(dueTodayRest) { TaskRow(task: $0) }
                        }
                        Card(title: "Assignments this week", icon: "book.closed.fill", count: upcomingWork.count) {
                            if upcomingWork.isEmpty { Hint("Nothing due in the next seven days.") }
                            ForEach(upcomingWork.prefix(7)) { AssignmentRow(assignment: $0) }
                            if upcomingWork.count > 7 { Button("Show all") { model.assignmentFilter = .open; model.selectedCourseID = nil; model.section = .school }.buttonStyle(.link) }
                        }
                    }
                    VStack(spacing: 16) {
                        Card(title: "Today's schedule", icon: "clock.fill", count: schedule.count) {
                            if schedule.isEmpty { Hint("No events today.") }
                            ForEach(schedule) { AgendaRow(item: $0) }
                        }
                        Card(title: "Coming up", icon: "calendar", count: upcomingEvents.count) {
                            if upcomingEvents.isEmpty { Hint("No events in the next week.") }
                            ForEach(upcomingEvents.prefix(5)) { AgendaRow(item: $0, showDay: true) }
                        }
                        if !assessments.isEmpty {
                            Card(title: "Assessments coming up", icon: "star.square.fill", count: assessments.count, tint: Theme.warm) {
                                ForEach(assessments.prefix(5)) { AssignmentRow(assignment: $0) }
                            }
                        }
                        if !deadlines.isEmpty {
                            Card(title: "Important deadlines", icon: "flag.checkered", tint: Theme.warm) {
                                ForEach(deadlines.prefix(5)) { AgendaRow(item: $0, showDay: true) }
                            }
                        }
                        if !projects.isEmpty {
                            Card(title: "Projects", icon: "square.stack.3d.up.fill") {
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
        .background(Theme.warm.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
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
