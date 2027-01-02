import SwiftUI
import NexusCore

// Where things are on Schoology and what they are called, for the screens of every Apple device.

/// A folder of a course's materials.
struct FolderPlace: Hashable { var course: UUID, school: String, folder: String?, path: [String], color: String? }

/// One section of a course: Nexus's own, or one the school has in the course's menu.
struct CourseSection: Hashable, Identifiable {
    var key: String, title: String, symbol: String, url: String?, count: Int? = nil
    var id: String { key }
    /// Shown here. The others open their own page of Schoology's inside Nexus.
    var isNative: Bool { ["materials", "grades", "work", "updates", "members"].contains(key) }
    static func symbol(_ key: String, tool: Bool) -> String {
        switch key { case "updates": "megaphone"; case "members": "person.2"; case "student_mastery": "chart.bar.doc.horizontal"; case "attendance": "checkmark.rectangle"; case "template", "profile": "info.circle"; case "calendar": "calendar"
        case "analytics": "chart.xyaxis.line"; case "conferences", "conference": "video"; default: tool ? "puzzlepiece.extension" : "doc.text" }
    }
}

/// A discussion of a course.
struct DiscussionPlace: Hashable { var url: String, title: String, course: UUID? = nil }

/// Which of the school's pages Nexus has a screen of its own for.
@MainActor enum SchoolAddress {
    enum Native { case work(UUID), discussion(DiscussionPlace), course(UUID), grades(UUID) }
    static func native(_ u: URL, title: String, in data: AppData) -> Native? {
        guard let host = data.syncLink?.account.host, u.host == host || SchoolSession.isSchool(u) else { return nil }
        let p = u.path.split(separator: "/").map(String.init)
        if let a = work(at: u, in: data) { return .work(a.id) }
        if p.contains("discussion"), p.contains("view") { return .discussion(DiscussionPlace(url: u.absoluteString, title: title)) }
        if p.count == 2 || p.count == 3 && p[2] == "student_grades", p[0] == "course", let c = data.courses.first(where: { $0.sections.contains(p[1]) && !$0.archived }) { return p.count == 2 ? .course(c.id) : .grades(c.id) }
        return nil
    }
    /// Schoology writes of a class under more than one number, one for each semester: when the number says nothing, its name does, if only one course has it.
    static func course(numbered n: String, called name: String, in data: AppData) -> Course? {
        if let c = data.courses.first(where: { $0.sections.contains(n) }) { return c }
        let short = ClassName.short(name), same = data.courses.filter { !$0.archived && (ClassName.short($0.name) == short || $0.name == short) }; return !short.isEmpty && same.count == 1 ? same[0] : nil
    }
    /// The schoolwork a page belongs to, if Nexus knows it. A discussion's number and an assignment's are different numbers.
    static func work(at u: URL, in data: AppData) -> Assignment? {
        let p = u.path.split(separator: "/").map(String.init); guard let i = p.firstIndex(where: { ["assignment", "assignments", "assessment", "assessments"].contains($0) }) ?? p.firstIndex(of: "view"), i + 1 < p.count else { return nil }
        let talk = p.contains("discussion"); guard talk || p[i] != "view" else { return nil }
        return data.assignments.first { $0.schoologyID == p[i + 1] && $0.deletedAt == nil && ($0.url ?? "").contains("/discussion/") == talk }
    }
}

extension MessagePage.Message {
    /// A message to a whole class begins with the class and its number: "[English 9: ENGL201-S1] Tomorrow".
    private var cut: (String, String)? { guard title.hasPrefix("["), let e = title.firstIndex(of: "]") else { return nil }; let rest = title[title.index(after: e)...].trimmingCharacters(in: .whitespaces); return rest.isEmpty ? nil : (String(title[title.index(after: title.startIndex)..<e]), rest) }
    var subject: String { cut?.1 ?? title }
    var place: String { cut.map { ClassName.short($0.0) } ?? "" }
}
extension NotePage.Note {
    var symbol: String { switch kind { case "grade": "chart.bar"; case "talk": "bubble.left"; case "materials": "folder"; case "handin": "tray.and.arrow.up"; case "people": "person.2"; default: "bell" } }
}

enum ClassName { /// "Subject: Course name: ABCD100-S1-XY-1" without the school's number for it, which is the last part.
    static func short(_ s: String) -> String { let p = s.components(separatedBy: ": "); return p.count > 1 && p.last!.contains(where: \.isNumber) ? p.dropLast().joined(separator: ": ") : s } }
enum LinkedText {
    static func make(_ s: String) -> AttributedString {
        var out = AttributedString(s); let d = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        for m in d?.matches(in: s, range: NSRange(s.startIndex..., in: s)) ?? [] { if let u = m.url, u.scheme == "https", let r = Range(m.range, in: s), let lo = AttributedString.Index(r.lowerBound, within: out), let hi = AttributedString.Index(r.upperBound, within: out) { out[lo..<hi].link = u } }
        return out
    }
}
