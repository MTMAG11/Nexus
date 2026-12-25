import Foundation
import NexusCore

/// One Schoology account in this app. Each has its own web session and its own copy of what the extension records, so no two can mix, also when two
/// people of one school share a phone.
struct Place: Codable, Equatable, Identifiable {
    var id = UUID()
    var school: School
    /// Who signed in, once a page has said so. Nil: nobody has yet.
    var user: String?
    var name: String?
    /// The one account of the first test versions, whose session and records lie where those put them.
    var isFirst = false

    /// Tests use the invented school on this Mac, in debug builds only.
    static let labHost = "lab.schoology.com"
    static let labPort: String = { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: "-labport").flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil } ?? "8765" }()
    var isLab: Bool {
        #if DEBUG
        return school.host == Self.labHost
        #else
        return false
        #endif
    }
    var base: URL { isLab ? URL(string: "http://127.0.0.1:\(Self.labPort)")! : URL(string: "https://" + school.host)! }
    var title: String { name ?? school.name }
}

/// The accounts on this phone and the one that is open.
struct PlaceBook {
    private static let list = "places", now = "place", old = "school"
    private(set) var all: [Place] = []
    private(set) var current: UUID?
    private let d: UserDefaults?

    init(_ d: UserDefaults) {
        self.d = d
        if let data = d.data(forKey: Self.list), let a = try? JSONDecoder().decode([Place].self, from: data) { all = a }
        // Up to 2026-12-24 there was one school, kept as an address.
        else if let host = d.string(forKey: Self.old).flatMap(URL.init(string:))?.host { all = [Place(school: School(host: host == "127.0.0.1" ? Place.labHost : host), isFirst: true)]; save() }
        current = d.string(forKey: Self.now).flatMap(UUID.init(uuidString:)); if place == nil { current = all.first?.id }
    }
    /// One account that somebody else keeps the list of.
    init(only p: Place) { d = nil; all = [p]; current = p.id }
    var place: Place? { all.first { $0.id == current } }
    mutating func add(_ s: School) -> Place { let p = Place(school: s); all.append(p); current = p.id; save(); return p }
    mutating func open(_ id: UUID) { guard all.contains(where: { $0.id == id }) else { return }; current = id; save() }
    mutating func change(_ id: UUID, _ edit: (inout Place) -> Void) { guard let i = all.firstIndex(where: { $0.id == id }) else { return }; edit(&all[i]); save() }
    mutating func remove(_ id: UUID) { all.removeAll { $0.id == id }; if current == id { current = all.first?.id }; save() }
    /// Another place with the same person at the same school.
    func twin(of p: Place) -> Place? { guard let u = p.user else { return nil }; return all.first { $0.id != p.id && $0.user == u && $0.school.host == p.school.host } }
    private func save() { d?.set(try? JSONEncoder().encode(all), forKey: Self.list); d?.set(current?.uuidString, forKey: Self.now) }
}
