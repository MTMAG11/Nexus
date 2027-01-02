import SwiftUI
import NexusArt
import NexusCore

/// The side of an iPad: the same places in the same order as on the Mac and on Windows, in the theme's own colours for it. Whole, or only its symbols.
struct SideBar: View {
    @Environment(MobileModel.self) private var model
    @Environment(\.look) private var look
    @AppStorage("sideCourses") private var showsCourses = true
    var whole: Bool, fold: () -> Void
    private var corner: CGFloat { look.corner == 0 ? 0 : 11 }

    var body: some View {
        let groups = WorkList.groups(model.work, now: model.now, calendar: model.calendar), due = groups.filter { [.overdue, .today].contains($0.kind) }.reduce(0) { $0 + $1.items.count }
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                NexusMark(size: 28)
                if whole { Text("Nexus").font(TypeFaces.font("display", size: 19, weight: 700) ?? .title3.bold()).fontDesign(nil).foregroundStyle(look.sideInk); Spacer(minLength: 0) }
                if whole { foldButton }
            }.padding(.leading, whole ? 10 : 0).frame(height: 48).accessibilityElement(children: .contain)
            if !whole, model.studio == nil { foldButton }
            Button { model.open(.add(nil)) } label: {
                HStack(spacing: 10) { Image(systemName: "plus").font(.body.weight(.semibold)).frame(width: 24); if whole { Text("New task").font(.body.weight(.semibold)); Spacer(minLength: 0) } }
                    .foregroundStyle(look.onAccent).padding(.horizontal, whole ? 11 : 0).frame(maxWidth: .infinity, minHeight: 44).background(look.accent, in: RoundedRectangle(cornerRadius: look.corner == 0 ? 0 : 22, style: .continuous)).contentShape(Rectangle())
            }.buttonStyle(Press()).accessibilityLabel("Add a task").accessibilityIdentifier("add-task").padding(.vertical, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    place("Today", "sun.max", .today); place("Calendar", "calendar", .calendar)
                    head("To do")
                    place("Tasks", "checklist", .tasks, count: due); place("Projects", "folder", .projects)
                    row("Focus", "timer", on: false) { model.focusOn(nil) }
                    head("School")
                    if model.data.syncLink != nil { place("Inbox", "bell", .inbox, count: model.messages.page?.items.filter { $0.isNew == true }.count ?? 0) }
                    place("Grades", "chart.bar", .grades)
                    #if NEXUS_ONE
                    place("Schoology", "graduationcap", .school)
                    #endif
                    HStack(spacing: 0) {
                        row("Courses", "books.vertical", on: model.tab == .courses && model.openCourse == nil) { model.openCourse = nil; model.closesCourse += 1; model.tab = .courses }
                        if whole { Button { withAnimation(.snappy(duration: 0.2)) { showsCourses.toggle() } } label: { Image(systemName: "chevron.right").font(.caption.weight(.bold)).rotationEffect(.degrees(showsCourses ? 90 : 0)).foregroundStyle(look.sideQuiet).frame(width: 40, height: 42).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(showsCourses ? "Hide courses" : "Show courses") }
                    }
                    if showsCourses || !whole { ForEach(model.courses) { course($0) } }
                }
            }.scrollIndicators(.hidden)
            VStack(spacing: 2) {
                row("Customize", "paintbrush.pointed", on: model.studio != nil) { if model.studio == nil { model.openStudio() } }.accessibilityIdentifier("customize")
                row("Settings", "gearshape", on: false) { model.tab = .today; model.openSettings() }.accessibilityIdentifier("settings")
            }.padding(.vertical, 8)
        }
        .padding(.horizontal, 10).frame(width: whole ? 244 : 68).background(look.side.ignoresSafeArea()).overlay(alignment: .trailing) { Rectangle().fill(look.line).frame(width: 0.5).ignoresSafeArea() }
        .foregroundStyle(look.sideInk).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
    private var foldButton: some View { Button(action: fold) { Image(systemName: "sidebar.left").foregroundStyle(look.sideQuiet).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(whole ? "Only the symbols" : "The whole side bar").accessibilityIdentifier("side-fold") }
    @ViewBuilder private func head(_ t: String) -> some View {
        if whole { Text(t).font(.footnote.weight(.semibold)).foregroundStyle(look.sideQuiet).padding(.leading, 11).padding(.top, 16).padding(.bottom, 4).accessibilityAddTraits(.isHeader) }
        else { Rectangle().fill(look.sideQuiet.opacity(0.3)).frame(height: 1).padding(.horizontal, 12).padding(.vertical, 8) }
    }
    private func place(_ name: String, _ icon: String, _ t: AppTab, count: Int = 0) -> some View { row(name, icon, count: count, on: model.tab == t) { model.tab = t } }
    private func row(_ name: String, _ icon: String, count: Int = 0, on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack(spacing: 11) {
                Image(systemName: icon).font(.body.weight(.medium)).foregroundStyle(on ? look.sideAccent : look.sideQuiet).frame(width: 26).overlay(alignment: .topTrailing) { if !whole, count > 0 { Circle().fill(look.sideAccent).frame(width: 8, height: 8).offset(x: 3, y: -2) } }
                if whole { Text(name).font(.body.weight(on ? .semibold : .regular)).lineLimit(1); Spacer(minLength: 0); if count > 0 { Text("\(count)").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(look.sideQuiet) } }
            }.padding(.horizontal, whole ? 11 : 0).frame(maxWidth: .infinity, minHeight: 42, alignment: whole ? .leading : .center).background(on ? look.sideOn : .clear, in: RoundedRectangle(cornerRadius: corner, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain).hoverEffect(.highlight).accessibilityLabel(name).accessibilityValue(count > 0 ? "\(count)" : "").accessibilityAddTraits(on ? .isSelected : [])
    }
    private func course(_ c: Course) -> some View {
        let on = model.tab == .courses && model.openCourse == c.id
        return Button { model.tab = .courses; model.courseToOpen = c.id } label: {
            HStack(spacing: 11) {
                CourseArt(course: c).frame(width: 30, height: 24).clipShape(RoundedRectangle(cornerRadius: look.corner == 0 ? 0 : 6, style: .continuous))
                if whole { Text(c.nickname ?? c.name).font(.subheadline.weight(on ? .semibold : .regular)).lineLimit(1); Spacer(minLength: 0) }
            }.padding(.horizontal, whole ? 9 : 0).frame(maxWidth: .infinity, minHeight: 38, alignment: whole ? .leading : .center).background(on ? look.sideOn : .clear, in: RoundedRectangle(cornerRadius: corner, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain).hoverEffect(.highlight).accessibilityLabel(c.nickname ?? c.name).accessibilityIdentifier("side-\(c.name)").accessibilityAddTraits(on ? .isSelected : [])
    }
}
