import SwiftUI
import NexusCore

/// Seven days of work against the time you have, with the reason whenever the two don't fit.
struct WorkloadBars: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var days: [Workload.Day]

    var body: some View {
        let scale = max(60, days.map { max($0.dueMinutes, $0.capacityMinutes, $0.plannedMinutes) }.max() ?? 60)
        HStack(alignment: .bottom, spacing: 10) {
            ForEach(days) { day in
                let over = day.isOverloaded
                VStack(spacing: 4) {
                    Text(day.dueMinutes > 0 ? Workload.hours(day.dueMinutes) : (day.unknownCount > 0 ? "?" : ""))
                        .deskFont(.caption2).monospacedDigit().foregroundStyle(over ? desk.danger : .secondary).frame(height: 12)
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.07)).frame(height: 84)
                        // Time you have, behind; work due, in front.
                        RoundedRectangle(cornerRadius: 4).fill(Theme.sky.opacity(0.28))
                            .frame(height: 84 * CGFloat(day.capacityMinutes) / CGFloat(scale))
                        RoundedRectangle(cornerRadius: 4).fill(over ? desk.danger : desk.accent)
                            .frame(height: 84 * CGFloat(min(day.dueMinutes, scale)) / CGFloat(scale))
                        if day.plannedMinutes > 0 {
                            Rectangle().fill(Theme.violet).frame(height: 2)
                                .offset(y: -84 * CGFloat(min(day.plannedMinutes, scale)) / CGFloat(scale) + 2)
                        }
                    }
                    .frame(height: 84)
                    Text(day.day.formatted(.dateTime.weekday(.abbreviated))).deskFont(.caption)
                        .foregroundStyle(Calendar.current.isDateInToday(day.day) ? desk.accent : .secondary)
                }
                .frame(maxWidth: .infinity)
                .help(tooltip(day))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tooltip(day))
            }
        }
    }

    private func tooltip(_ d: Workload.Day) -> String {
        var parts = ["\(d.day.formatted(.dateTime.weekday(.wide).month().day())): \(Workload.hours(d.dueMinutes)) of estimated work due",
                     "\(Workload.hours(d.capacityMinutes)) available"]
        if d.unknownCount > 0 { parts.append("\(d.unknownCount) without an estimate") }
        if d.plannedMinutes > 0 { parts.append("\(Workload.hours(d.plannedMinutes)) scheduled") }
        if d.isOverloaded { parts.append("more than fits") }
        return parts.joined(separator: ", ")
    }
}

struct WarningsList: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var warnings: [Workload.Warning]
    var body: some View {
        ForEach(warnings) { w in
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: w.kind == .unknownEffort ? "questionmark.circle" : "exclamationmark.triangle.fill")
                    .foregroundStyle(w.kind == .unknownEffort ? Color.secondary : (w.kind == .notEnoughTime ? desk.danger : Theme.warm))
                Text(w.message).deskFont(.callout).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
    }
}

struct PlanView: View {
    @Environment(\.desk) private var desk
    enum Tab: String, CaseIterable { case week = "Plan", review = "Weekly Review" }
    @Environment(AppModel.self) private var model
    @State private var tab = Tab.week
    @State private var weekOffset = 0

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Workload and sessions") {
                DeskTabs($tab, Tab.allCases.map { ($0, $0.rawValue) })
                Button { model.newSession() } label: { Label("Add Session", systemImage: "plus") }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch tab {
                    case .week: week
                    case .review: review
                    }
                }
                .padding(24)
                .frame(maxWidth: 1100, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var cal: Calendar { Calendar.current }

    @ViewBuilder private var week: some View {
        let now = model.now
        let events = model.planningEvents()
        let days = Workload.days(model.data, external: events, from: now, count: 7, now: now, calendar: cal)
        let warnings = Workload.warnings(model.data, external: events, now: now, calendar: cal)
        let issues = SessionConflicts.find(model.data, external: events, now: now, calendar: cal)

        Card(title: "Next 7 days", tint: Theme.sky) {
            WorkloadBars(days: days)
            HStack(spacing: 14) {
                legend(desk.accent, "Work due"); legend(Theme.sky.opacity(0.5), "Time you have"); legend(Theme.violet, "Scheduled")
                Spacer()
                if model.availability.isDefault { Button("Set your working hours") { model.section = .settings }.buttonStyle(.link).deskFont(.caption) }
            }
            .deskFont(.caption).foregroundStyle(.secondary)
            if warnings.isEmpty { Hint("Nothing here looks too much for the time you have.") } else { WarningsList(warnings: warnings) }
        }

        let unestimated = Workload.items(model.data, now: now, calendar: cal).filter { !$0.hasEstimate && $0.due != nil }
        if !unestimated.isEmpty {
            Card(title: "Needs an estimate", count: unestimated.count, tint: Theme.warm) {
                Hint("Planning counts only work with an estimate. Unestimated work is not treated as zero.")
                ForEach(unestimated.prefix(6)) { item in
                    HStack {
                        Text(item.title).lineLimit(1)
                        Spacer()
                        Menu("Estimate") {
                            ForEach(EffortEstimator.presets, id: \.self) { m in
                                Button(Workload.hours(m)) { model.setEstimate(item, m) }
                            }
                        }.fixedSize()
                    }.hoverRow()
                }
            }
        }

        Card(title: "Suggested time", count: model.plan?.suggestions.count, tint: Theme.violet) {
            if let plan = model.plan, !plan.suggestions.isEmpty {
                ForEach(plan.suggestions) { s in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.title).lineLimit(1)
                            Text("\(Format.day(s.start)), \(Format.time(s.start))–\(Format.time(s.end)) · \(s.reason)").deskFont(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Add") { model.accept([s]) }
                        Button { model.dismiss(s) } label: { Image(systemName: "xmark") }.buttonStyle(.borderless).help("Not this one").accessibilityLabel("Dismiss suggestion")
                    }.hoverRow()
                }
                HStack {
                    Button("Add All") { model.accept(plan.suggestions) }.buttonStyle(.borderedProminent)
                    Button("Dismiss All") { model.plan = nil }
                }
                ForEach(plan.unplaced.sorted { $0.value > $1.value }, id: \.key) { id, minutes in
                    if let item = Workload.items(model.data, now: now, calendar: cal).first(where: { $0.id == id }) {
                        Label("\(Workload.hours(minutes)) of “\(item.title)” doesn’t fit before it’s due.", systemImage: "exclamationmark.triangle").deskFont(.callout).foregroundStyle(Theme.warm)
                    }
                }
            } else {
                Hint("Suggestions fill your free working time before each deadline. Nothing is added until you say so, and your calendar events are never overlapped.")
                Button("Suggest Time") { model.suggestPlan() }
            }
            ForEach(model.plan?.notes ?? [], id: \.self) { Hint($0) }
        }

        if !issues.isEmpty {
            Card(title: "Conflicts", count: issues.count, tint: .red) {
                ForEach(issues.prefix(8)) { issue in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warm)
                        Text(issue.message).deskFont(.callout)
                        Spacer()
                        if let id = issue.sessionID, let s = model.data.workSessions.first(where: { $0.id == id }) {
                            Button("Edit") { model.editor = .session(s, isNew: false) }.buttonStyle(.link)
                        }
                    }
                }
            }
        }

        let upcoming = model.data.workSessions.filter { $0.deletedAt == nil && $0.end > now.addingTimeInterval(-86400) }.sorted { $0.start < $1.start }
        Card(title: "Work sessions", count: upcoming.filter { !$0.isCompleted }.count, tint: desk.accent) {
            if upcoming.isEmpty { Hint("No sessions yet. Add one, or use Suggest Time.") }
            ForEach(upcoming) { SessionRow(session: $0) }
        }
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) { RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10); Text(text) }
    }

    @ViewBuilder private var review: some View {
        let now = model.now
        let anchor = cal.date(byAdding: .weekOfYear, value: weekOffset - 1, to: now) ?? now
        let nextWeek = cal.date(byAdding: .weekOfYear, value: 1, to: now) ?? now
        let last = WeeklyReview.review(model.data, weekOf: anchor, now: now, calendar: cal)
        let up = WeeklyReview.upcoming(model.data, external: model.planningEvents(days: 21), weekOf: nextWeek, now: now, calendar: cal)

        Card(title: "Week of \(last.start.formatted(.dateTime.month(.abbreviated).day()))", tint: Theme.moss) {
            HStack {
                Button { weekOffset -= 1 } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Earlier week")
                Button("Last week") { weekOffset = 0 }
                Button { weekOffset = min(0, weekOffset + 1) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Later week").disabled(weekOffset >= 0)
            }.buttonStyle(.borderless)
            stat("Assignments finished", "\(last.completedAssignments)")
            stat("Tasks finished", "\(last.completedTasks)")
            stat("Work sessions done", "\(last.sessionsCompleted)" + (last.missedSessions > 0 ? " · \(last.missedSessions) not done" : ""))
            stat("Time planned / worked", "\(Workload.hours(last.plannedMinutes)) / \(Workload.hours(last.workedMinutes))")
            if last.carriedOver.isEmpty { Hint("Nothing was left past its deadline.") } else {
                Text("Still open from that week").deskFont(.subheadline, weight: .semibold).padding(.top, 4)
                ForEach(last.carriedOver.prefix(8), id: \.self) { Text("• \($0)").deskFont(.callout) }
            }
        }
        Card(title: "Next week", tint: Theme.sky) {
            stat("Deadlines", "\(up.dueCount)" + (up.assessments > 0 ? " · \(up.assessments) assessment\(up.assessments == 1 ? "" : "s")" : ""))
            stat("Estimated work", Workload.hours(up.estimatedMinutes) + (up.unestimated > 0 ? " + \(up.unestimated) without an estimate" : ""))
            stat("Working time you have", Workload.hours(up.capacityMinutes))
            if up.overloadedDays.isEmpty { Hint("No single day is over what you can fit.") } else {
                Label("Over capacity on " + up.overloadedDays.map { $0.formatted(.dateTime.weekday(.wide)) }.joined(separator: ", ") + ".", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(desk.danger).deskFont(.callout)
            }
            Button("Plan Next Week") { tab = .week; model.suggestPlan() }
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        HStack { Text(label).foregroundStyle(.secondary); Spacer(); Text(value).monospacedDigit() }.deskFont(.callout)
    }
}

struct SessionRow: View {
    @Environment(\.desk) private var desk
    @Environment(AppModel.self) private var model
    var session: WorkSession

    var body: some View {
        let a = model.data.assignments.first { $0.id == session.assignmentID }
        let t = model.data.tasks.first { $0.id == session.taskID }
        let name = session.title.isEmpty ? (a?.title ?? t?.title ?? "Work session") : session.title
        HStack(spacing: 10) {
            CheckButton(done: session.isCompleted, color: desk.accent, label: name) { model.toggleSession(session.id) }
            VStack(alignment: .leading, spacing: 2) {
                Text(name).strikethrough(session.isCompleted).foregroundStyle(session.isCompleted ? .secondary : .primary).lineLimit(1)
                Text("\(Format.day(session.start)), \(Format.time(session.start))–\(Format.time(session.end)) · \(Workload.hours(session.plannedMinutes))"
                     + (session.isCompleted && session.actualMinutes != nil ? " · worked \(Workload.hours(session.actualMinutes ?? 0))" : ""))
                    .deskFont(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .hoverRow()
        .rowAction(name) { model.editor = .session(session, isNew: false) }
        .contextMenu {
            Button("Edit…") { model.editor = .session(session, isNew: false) }
            Menu("Move to") {
                ForEach([("Later today", 0), ("Tomorrow, same time", 1), ("In 2 days", 2), ("Next week", 7)], id: \.0) { name, days in
                    Button(name) {
                        let start = days == 0 ? max(session.start.addingTimeInterval(3600), model.now) : (Calendar.current.date(byAdding: .day, value: days, to: session.start) ?? session.start)
                        model.moveSession(session.id, to: start)
                    }
                }
            }
            Button("Delete", role: .destructive) { model.deleteSession(session.id) }
        }
    }
}
