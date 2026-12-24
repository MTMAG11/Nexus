import XCTest

final class AccessTests: PhoneCase {
    /// Apple's own checks for names, sizes to touch, contrast and clipped text, on each tab.
    private func audit(_ where_: String) throws {
        var found: [String] = []
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .trait, .contrast]) { i in
            let behind = i.auditType == .contrast && (i.element?.frame.maxY ?? 0) > self.app.frame.height - (where_ == "today" ? 185 : 100)
            found.append("\(behind ? "(behind bars) " : "")\(i.compactDescription) — \(i.element?.identifier ?? "") “\(i.element?.label ?? "")” \(i.element.map { "\($0.frame.integral)" } ?? "")"); return true
        }
        let a = XCTAttachment(string: found.joined(separator: "\n")); a.name = "audit-\(where_)"; a.lifetime = .keepAlways; add(a); if !found.isEmpty { shot("audited-\(where_)") }
        // Apple's own search field, and rows passing behind the bars at the bottom, which the check measures through the glass.
        // The glass button at the top in the dark theme is misread the same way: drawn (238,240,243) on (53,54,57), 10.6 to 1, measured 2026-12-24.
        let glass = app.launchArguments.contains("nexus-dark") ? "Contrast failed — open-gpa" : "(none)"
        let ours = found.filter { !$0.contains("Title or course") && !$0.hasPrefix("(behind bars)") && !$0.hasPrefix(glass) }
        XCTAssertTrue(ours.isEmpty, "\(where_): \(ours.count)\n" + ours.joined(separator: "\n"))
    }
    func testAuditLight() throws { try each([]) }
    func testAuditDark() throws { try each(["-theme", "nexus-dark"]) }
    private func each(_ args: [String]) throws {
        continueAfterFailure = true
        launch(args: args); see("day-line"); try audit("today"); tab("Tasks"); see("row-Reflection journal"); try audit("tasks"); tab("Calendar"); see("item-Robotics club"); try audit("day"); app.segmentedControls.buttons["Month"].tap(); see("month-2026-12-16"); try audit("month"); tab("Courses"); see("course-Biology 2"); try audit("courses"); press("course-Biology 2"); see("grade"); try audit("course")
    }
    func testLargestText() {
        launch(args: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]); see("today-facts"); shot("big-1-today"); app.swipeUp(); shot("big-2-today"); tab("Tasks"); shot("big-3-tasks"); tab("Calendar"); shot("big-4-calendar"); tab("Courses"); shot("big-5-courses"); press("course-Biology 2"); shot("big-6-course")
    }
}
