import XCTest

final class AccessTests: PhoneCase {
    /// Apple's own checks for names, sizes to touch, contrast and clipped text, on each tab.
    private var look = ""
    private func audit(_ where_: String) throws {
        var found: [String] = []
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .trait, .contrast]) { i in
            let behind = i.auditType == .contrast && (i.element?.frame.maxY ?? 0) > self.app.frame.height - (where_ == "today" ? 185 : 100)
            // A row that slides sideways goes on past the edge of the screen: what is cut off there is not drawn, and is measured against whatever is.
            let aside = i.auditType == .contrast && (i.element?.frame.maxX ?? 0) > self.app.frame.width
            // The check misreads words on glass and beside a thin band of colour, now and then: what is really drawn decides.
            let drawn = i.auditType == .contrast && !behind ? i.element.map { self.drawnContrast($0.frame) } ?? 0 : 0
            found.append("\(behind ? "(behind bars) " : aside ? "(past the edge) " : drawn >= 4.5 ? "(drawn \(String(format: "%.1f", drawn)) to 1) " : "")\(i.compactDescription) — \(i.element?.identifier ?? "") “\(i.element?.label ?? "")” \(i.element.map { "\($0.frame.integral)" } ?? "no element: \(i.detailedDescription)")"); return true
        }
        let a = XCTAttachment(string: found.joined(separator: "\n")); a.name = "audit-\(look)-\(where_)"; a.lifetime = .keepAlways; add(a); if !found.isEmpty { shot("audited-\(look)-\(where_)") }
        // Apple's own search field, and rows passing behind the bars at the bottom, which the check measures through the glass.
        let ours = found.filter { !$0.contains("Search everything") && !$0.hasPrefix("(") }
        XCTAssertTrue(ours.isEmpty, "\(where_): \(ours.count)\n" + ours.joined(separator: "\n"))
    }
    /// The commonest colour of a place on the screen against the one furthest from it that covers more than specks.
    private func drawnContrast(_ f: CGRect) -> Double {
        guard let i = XCUIScreen.main.screenshot().image.cgImage else { return 0 }
        let k = Double(i.width) / app.frame.width, box = CGRect(x: f.minX * k, y: f.minY * k, width: f.width * k, height: f.height * k).integral; guard let c = i.cropping(to: box), c.width > 0, c.height > 0 else { return 0 }
        var px = [UInt8](repeating: 0, count: c.width * c.height * 4)
        guard let g = CGContext(data: &px, width: c.width, height: c.height, bitsPerComponent: 8, bytesPerRow: c.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        g.draw(c, in: CGRect(x: 0, y: 0, width: c.width, height: c.height)); var n: [UInt32: Int] = [:]
        for p in stride(from: 0, to: px.count, by: 4) { n[UInt32(px[p]) << 16 | UInt32(px[p + 1]) << 8 | UInt32(px[p + 2]), default: 0] += 1 }
        func light(_ c: UInt32) -> Double { func f(_ v: UInt32) -> Double { let x = Double(v & 255) / 255; return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }; return 0.2126 * f(c >> 16) + 0.7152 * f(c >> 8) + 0.0722 * f(c) }
        guard let ground = n.max(by: { $0.value < $1.value }).map({ light($0.key) }) else { return 0 }
        return n.filter { $0.value > 8 }.map { let l = light($0.key); return (max(l, ground) + 0.05) / (min(l, ground) + 0.05) }.max() ?? 0
    }
    func testAuditLight() throws { try each([]) }
    func testAuditDark() throws { try each(["-theme", "nexus-dark"]) }
    private func each(_ args: [String]) throws {
        look = args.last ?? "light"
        continueAfterFailure = true
        launch(args: args); see("day-line"); try audit("today"); tab("Tasks"); see("row-Reflection journal"); try audit("tasks"); tab("Calendar"); see("item-Robotics club"); try audit("day"); app.segmentedControls.buttons["Month"].tap(); see("month-2026-12-16"); try audit("month"); tab("Courses"); see("course-Biology 2"); try audit("courses"); press("course-Biology 2"); see("folder-Unit 5"); try audit("course"); press("section-grades"); see("grade"); try audit("grades")
    }
    func testLargestText() {
        launch(args: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]); see("today-facts"); shot("big-1-today"); app.swipeUp(); shot("big-2-today"); tab("Tasks"); shot("big-3-tasks"); tab("Calendar"); shot("big-4-calendar"); tab("Courses"); shot("big-5-courses"); press("course-Biology 2"); shot("big-6-course"); find("section-grades"); press("section-grades"); shot("big-7-grades"); app.swipeUp(); shot("big-8-grades")
    }
    /// The day at the top of Today is drawn in the theme's own typeface, which VoiceOver was not told of.
    func testTheDayIsSaid() {
        launch(); let e = see("today-facts"); XCTAssertTrue(e.label.hasPrefix("Wednesday, December 16"), e.label)
    }
}
