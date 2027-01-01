import SwiftUI
import NexusCore

// The sidebar: where you are, and your courses in their own colours. Custom rows so the selection can follow the theme;
// a compact mode keeps only the symbols.

/// The numbers shown in more than one place, counted once.
struct WorkCounts: Equatable {
    var overdue = 0
    var dueToday = 0
}

extension AppModel {
    /// Open assignments and tasks that are late, and those due today that are not yet late.
    var workCounts: WorkCounts {
        let cal = schoolCalendar
        var c = WorkCounts()
        for a in data.assignments where a.deletedAt == nil && a.isOpen {
            if a.isOverdue(now: now, calendar: cal) { c.overdue += 1 } else if let d = a.dueDate, Format.dueDate(d, hasTime: a.hasTime) == schoolToday { c.dueToday += 1 }
        }
        for t in data.tasks where t.deletedAt == nil && !t.isCompleted {
            if t.isOverdue(now: now, calendar: cal) { c.overdue += 1 } else if let d = t.dueDate, Format.dueDate(d, hasTime: t.hasTime) == schoolToday { c.dueToday += 1 }
        }
        return c
    }

    /// Courses as the sidebar lists them: pinned first, then your order, then by name. Hidden and archived ones are left out.
    var sidebarCourses: [Course] {
        data.courses.filter { !$0.archived && $0.hidden != true }.sorted {
            if ($0.pinned == true) != ($1.pinned == true) { return $0.pinned == true }
            let (a, b) = ($0.order ?? Int.max, $1.order ?? Int.max)
            if a != b { return a < b }
            return courseLabel($0).localizedStandardCompare(courseLabel($1)) == .orderedAscending
        }
    }
}

/// The Nexus mark (the extension's icon, drawn natively so it follows nothing but the brand): an indigo tile, a white N, an amber dot.
struct NexusMark: View {
    var size: CGFloat = 22
    var body: some View {
        Canvas { ctx, sz in
            // The same numbers as Artwork/shapes.py, a little larger in its square.
            let k = sz.width / 1024 * 1.2, o = sz.width / 2 - 512 * k
            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x * k + o, y: y * k + o, width: w * k, height: h * k) }
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: sz), cornerRadius: sz.width * 0.225, style: .continuous), with: .linearGradient(Gradient(colors: [Color(hex: "#6a5cf0"), Color(hex: "#3f31bd")]), startPoint: .zero, endPoint: CGPoint(x: 0, y: sz.height)))
            var slant = Path(); for (i, p) in [(296.0, 286.0), (402, 286), (728, 738), (622, 738)].enumerated() { let q = CGPoint(x: p.0 * k + o, y: p.1 * k + o); if i == 0 { slant.move(to: q) } else { slant.addLine(to: q) } }
            slant.closeSubpath(); ctx.fill(slant, with: .color(Color(hex: "#cfc8ff")))
            for r in [box(270, 286, 132, 452), box(622, 468, 132, 270)] { ctx.fill(Path(roundedRect: r, cornerRadius: 34 * k), with: .color(.white)) }
            ctx.fill(Path(ellipseIn: box(606, 262, 164, 164)), with: .color(Color(hex: "#ffb02e")))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    @Environment(\.openSettings) private var openSettings
    @Binding var compact: Bool
    @AppStorage("sidebarCoursesOpen") private var coursesOpen = true

    private func go(_ s: Section) { model.selectedCourseID = nil; model.section = s }
    private func isOn(_ s: Section) -> Bool { model.section == s && (s != .school || model.selectedCourseID == nil) }

    var body: some View {
        let counts = model.workCounts
        let attention = InboxView.count(model.data, now: model.now, calendar: model.schoolCalendar)
        ScrollView {
            VStack(alignment: .leading, spacing: 1) {
                brand.padding(.bottom, 10)
                row(.dashboard); row(.schedule); row(.calendar)
                header("Work")
                row(.tasks, count: counts.dueToday)
                row(.grades)
                row(.projects)
                row(.inbox, count: attention, alert: counts.overdue > 0)
                if model.school.hasPages { row(.letters, count: model.school.messages.page?.items.filter { $0.isNew == true }.count ?? 0) }
                coursesHeader
                if coursesOpen || compact {
                    ForEach(model.sidebarCourses) { c in courseRow(c) }
                }
            }
            .padding(.horizontal, compact ? 8 : 10).padding(.top, 8).padding(.bottom, 10)
        }
        .scrollIndicators(.never)
        .modifier(SidebarGround())
        // At the bottom, so that it comes and goes without moving anything one is about to press.
        .safeAreaInset(edge: .bottom, spacing: 0) { VStack(spacing: 0) { SidebarNow(compact: compact).padding(.horizontal, compact ? 8 : 10).padding(.vertical, 8); footer } }
    }

    /// The brand, small: the mark and the name, nothing else.
    private var brand: some View {
        HStack(spacing: 8) {
            NexusMark(size: compact ? 28 : 26)
            if !compact { Text("Nexus").font(desk.nav(16, .bold)).tracking(0.3).foregroundStyle(desk.native ? Color.primary : desk.sidebarText) }
            if !compact { Spacer(minLength: 0) }
        }
        .padding(.horizontal, compact ? 0 : 8).frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
        .accessibilityElement(children: .combine).accessibilityLabel("Nexus")
    }

    @ViewBuilder private func header(_ title: String) -> some View {
        if compact {
            Rectangle().fill(desk.sidebarQuiet.opacity(0.35)).frame(height: 1).padding(.horizontal, 12).padding(.vertical, 8)
        } else {
            Text(title).font(desk.nav(11, .bold))
                .foregroundStyle(desk.sidebarQuiet).padding(.horizontal, 8).padding(.top, 14).padding(.bottom, 3)
        }
    }

    private func row(_ s: Section, count: Int = 0, alert: Bool = false) -> some View {
        NavRow(icon: s.icon, title: s.rawValue, count: count, alert: alert, selected: isOn(s), compact: compact) { go(s) }
    }

    /// One heading for the whole group: it folds the list, and "All" opens the overview.
    @ViewBuilder private var coursesHeader: some View {
        if compact { header("Courses") } else {
            HStack(spacing: 4) {
                Button { withAnimation(.snappy(duration: 0.2)) { coursesOpen.toggle() } } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.right").font(desk.nav(8, .bold)).rotationEffect(.degrees(coursesOpen ? 90 : 0)).frame(width: 10)
                        Text("Courses").font(desk.nav(11, .bold))
                    }
                    .foregroundStyle(desk.sidebarQuiet).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(coursesOpen ? "Hide courses" : "Show courses")
                .accessibilityLabel(coursesOpen ? "Hide courses" : "Show courses")
                Spacer(minLength: 0)
                Button { go(.school) } label: {
                    Text("All").font(desk.nav(10.5, .semibold)).foregroundStyle(isOn(.school) ? desk.accent : desk.sidebarQuiet)
                        .padding(.horizontal, 6).padding(.vertical, 2).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("All courses").accessibilityLabel("All courses")
            }
            .padding(.horizontal, 8).padding(.top, 14).padding(.bottom, 3)
        }
    }

    private func courseRow(_ c: Course) -> some View {
        let open = model.data.assignments.filter { $0.deletedAt == nil && $0.isOpen && $0.courseID == c.id }.count
        let color = Color(hex: c.colorHex)
        return NavRow(course: c, title: model.courseLabel(c), count: open, selected: model.section == .school && model.selectedCourseID == c.id,
                      compact: compact, tint: color, helpFull: true) {
            model.selectedCourseID = c.id; model.section = .school
        }
        .contextMenu {
            Button("Edit Course…") { model.selectedCourseID = c.id; model.section = .school }
        }
    }

    /// Connection, Settings and collapse as one utility bar. The dot carries the state; the words are short and the detail is a tooltip.
    private var footer: some View {
        let layout = compact ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 2))
        let quiet = desk.sidebarQuiet
        return VStack(alignment: compact ? .center : .leading, spacing: 6) {
            if model.focus != nil { FocusLine(compact: compact).padding(.horizontal, compact ? 0 : 6).frame(height: 26) }
            if model.isTestData { Chip(compact ? "Test" : "Test data", color: Theme.warm) }
            layout {
                Button { openSettings() } label: {
                    HStack(spacing: 6) {
                        Circle().fill(model.connection.dot).frame(width: 7, height: 7)
                        if !compact { Text(model.connectionShort).font(desk.nav(11.5, .medium)).foregroundStyle(quiet).lineLimit(1) }
                    }
                    .padding(.horizontal, compact ? 0 : 8).frame(width: compact ? 28 : nil, height: 26).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(model.connectionDetail).accessibilityLabel("Connection: \(model.connectionLabel)")
                if !compact { Spacer(minLength: 0) }
                Button { openSettings() } label: {
                    Image(systemName: "gearshape").font(desk.nav(13, .medium)).foregroundStyle(quiet).frame(width: 28, height: 26).contentShape(Rectangle())
                }.buttonStyle(.plain).help("Settings  ⌘,").accessibilityLabel("Settings")
                Button { withAnimation(.snappy(duration: 0.25)) { compact.toggle() } } label: {
                    Image(systemName: compact ? "sidebar.right" : "sidebar.left").font(desk.nav(13, .medium)).foregroundStyle(quiet).frame(width: 28, height: 26).contentShape(Rectangle())
                }.buttonStyle(.plain).help(compact ? "Expand the sidebar" : "Collapse to symbols").accessibilityLabel(compact ? "Expand the sidebar" : "Collapse the sidebar")
            }
        }
        .padding(.horizontal, compact ? 8 : 10).padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
        .overlay(alignment: .top) { Rectangle().fill(desk.sidebarQuiet.opacity(0.18)).frame(height: 1) }
    }
}

/// One line of the sidebar.
private struct NavRow: View {
    @Environment(\.desk) private var desk
    var icon: String?
    var course: Course?
    var title: String
    var count = 0
    var alert = false
    var selected: Bool
    var compact: Bool
    var tint: Color?
    var helpFull = false
    var trailing: AnyView?
    var action: () -> Void
    @State private var hover = false

    init(icon: String? = nil, course: Course? = nil, title: String, count: Int = 0, alert: Bool = false, selected: Bool, compact: Bool,
         tint: Color? = nil, helpFull: Bool = false, trailing: AnyView? = nil, action: @escaping () -> Void) {
        self.icon = icon; self.course = course; self.title = title; self.count = count; self.alert = alert; self.selected = selected
        self.compact = compact; self.tint = tint; self.helpFull = helpFull; self.trailing = trailing; self.action = action
    }

    /// The selected row: a tinted pill, a bar on the leading edge, or inverse video, by skin.
    @ViewBuilder private func rowBackground(shape: RoundedRectangle, accent: Color, sel: ThemeStyle.Selection) -> some View {
        switch sel {
        case .pill: shape.fill(accent.opacity(selected ? 0.16 : hover ? 0.08 : 0))
        case .bar:
            ZStack(alignment: .leading) {
                Rectangle().fill(accent.opacity(selected ? 0.07 : hover ? 0.05 : 0))
                if selected { Rectangle().fill(accent).frame(width: 2) }
            }
        case .inverse: Rectangle().fill(selected ? desk.sidebarText : accent.opacity(hover ? 0.18 : 0))
        }
    }

    var body: some View {
        let accent = tint ?? desk.accent
        let sel = desk.style.selection
        let corner = desk.style.controlCorner == 0 ? 0 : min(9, desk.radius + 4)
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        let inverse = selected && sel == .inverse
        HStack(spacing: 4) {
            Button(action: action) {
                HStack(spacing: 8) {
                    Group {
                        // Where you are is a filled tile in the accent; a course is its own picture, edged in its colour.
                        if let icon {
                            let filled = selected && sel == .pill
                            Image(systemName: icon).font(desk.nav(12, .semibold)).symbolRenderingMode(.monochrome)
                                .foregroundStyle(inverse ? desk.sidebar : filled ? (Color.isLight(hex: desk.spec.color("accent")) ? .black : .white)
                                                 : selected ? accent : (hover ? accent : desk.native ? Color.primary.opacity(0.7) : desk.sidebarText.opacity(0.78)))
                                .frame(width: 22, height: 22)
                                .background(filled ? accent : (inverse ? .clear : accent.opacity(desk.isDark ? 0.2 : 0.13)),
                                            in: RoundedRectangle(cornerRadius: desk.style.controlCorner == 0 ? 0 : 6, style: .continuous))
                        } else if let course {
                            let edge = RoundedRectangle(cornerRadius: desk.style.controlCorner == 0 ? 0 : 5, style: .continuous)
                            CoverView(course: course, still: true).frame(width: compact ? 32 : 28, height: compact ? 24 : 20)
                                .overlay(alignment: .leading) { Rectangle().fill(Color(hex: course.colorHex)).frame(width: 4) }
                                .clipShape(edge).overlay { edge.strokeBorder(Color(hex: course.colorHex).opacity(selected ? 1 : 0.55), lineWidth: selected ? 1.5 : 1) }
                        }
                    }
                    .frame(width: course == nil ? 22 : 28)
                    if !compact {
                        Text(title).font(desk.nav(12.5, selected ? .semibold : .medium)).lineLimit(1)
                            .foregroundStyle(inverse ? desk.sidebar : (desk.native ? Color.primary.opacity(selected ? 1 : 0.86) : desk.sidebarText.opacity(selected ? 1 : 0.86)))
                        Spacer(minLength: 4)
                        if count > 0 {
                            Text("\(count)").font(desk.nav(10.5, .medium)).monospacedDigit()
                                .foregroundStyle(alert ? Color.white : desk.sidebarQuiet)
                                .padding(.horizontal, alert ? 6 : 0).padding(.vertical, alert ? 1.5 : 0)
                                .background(alert ? desk.danger.opacity(0.9) : .clear, in: Capsule())
                                .fixedSize()
                        }
                    }
                }
                .padding(.leading, compact ? 0 : 8).padding(.trailing, compact ? 0 : 8)
                .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
                .frame(height: 29)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let trailing { trailing }
        }
        .background { rowBackground(shape: shape, accent: accent, sel: sel) }
        .overlay(alignment: .topTrailing) {
            if compact && alert && count > 0 { Circle().fill(desk.danger).frame(width: 7, height: 7).offset(x: -4, y: 4) }
        }
        .onHover { hover = $0 }
        .help(compact || helpFull ? title : "")
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title + (count > 0 ? ", \(count)" : ""))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// On a Mac the sidebar is the system's material for Nexus Light and Dark; other themes colour it themselves.
struct SidebarGround: ViewModifier {
    @Environment(\.desk) private var desk
    func body(content: Content) -> some View {
        if desk.native { content } else {
            content.background(desk.sidebar).environment(\.colorScheme, desk.isDark ? .dark : .light)
        }
    }
}
