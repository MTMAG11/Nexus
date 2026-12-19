import Foundation

/// A one-time, read-only copy of what the extension would send over the link, saved by the extension as a file so a Desk build
/// that keeps its own test data can be tried on real school data. Nothing flows back, nothing is linked to the extension, and
/// the app only takes it while it is using its own test data folder (never a person's real one).
public struct DeskSnapshot: Codable {
    public var format: String
    public var v: Int
    public var at: Double
    public var account: SyncAccount
    public var works: [JSONValue]
    public var values: [WireValue]
    public var assets: [String: String]
    public var grades: JSONValue?
    /// The school's time zone as the extension works it out (a name such as America/Chicago), or empty when unknown.
    public var schoolTimeZone: String?
}

public struct SnapshotReport: Equatable {
    public var courses = 0, assignments = 0, pictures = 0, picturesRefused = 0, grades = 0
    public init() {}
}

public enum SnapshotImport {
    public static let maxBytes = 40_000_000
    static let maxWorks = 40, maxAssets = 200

    public static func decode(_ data: Data) throws -> DeskSnapshot {
        guard data.count <= maxBytes else { throw StoreError("That snapshot file is too large.") }
        guard (try? JSONGuard.checkDepth(data, limit: 24)) != nil, let s = try? JSONDecoder().decode(DeskSnapshot.self, from: data),
              s.format == "nexus-desk-snapshot", s.v == 1, s.account.isValid, s.works.count <= maxWorks, s.assets.count <= maxAssets,
              s.values.count <= SharedSync.maxValues else { throw StoreError("That is not a Nexus Desk snapshot file.") }
        return s
    }

    /// Takes the snapshot into `data` and the folders given, all or nothing. Everything is checked first, on a copy: the account must
    /// be the one Desk is linked to (or Desk is unlinked), and every part must decode. Only when all of that holds is `data`
    /// replaced and the pictures and grades filed, so a refused or broken snapshot changes nothing. Courses, work, schedule, looks and
    /// done marks go through the same checks as the live link; pictures and grades are validated again here.
    /// What `prepare` decided to write outside the database: pictures, grades, and whether another account's grades must go.
    public struct Plan {
        var pictures: [(String, String)] = []
        var grades: GradeSnapshot?
        var account: SyncAccount
        public var report = SnapshotReport()
    }

    /// Takes the snapshot into `data` and the folders, all or nothing: `prepare`, then `commit`. A caller that saves the database
    /// itself should call `prepare` inside the change and `commit` only after the save succeeded (see `Plan`).
    @discardableResult
    public static func apply(_ s: DeskSnapshot, to data: inout AppData, replica: String = "snapshot", now: Date = Date(),
                             assets: URL = AssetStore.assetsFolder, grades: URL = GradeShare.folder) throws -> SnapshotReport {
        let plan = try prepare(s, to: &data, replica: replica, now: now, grades: grades)
        return commit(plan, assets: assets, grades: grades)
    }

    /// Checks everything and changes only `data` (a working copy replaces it at the end). Nothing outside the database is touched.
    public static func prepare(_ s: DeskSnapshot, to data: inout AppData, replica: String = "snapshot", now: Date = Date(),
                               grades: URL = GradeShare.folder) throws -> Plan {
        if let linked = data.syncLink?.account, linked != s.account { throw StoreError(ExtensionImport.accountRefusal) }
        var work = data, report = SnapshotReport(), plan = Plan(account: s.account)
        for w in s.works {
            let run = ExtensionImport.apply(try ExtensionImport.decode(try JSONEncoder().encode(w)), to: &work, now: now)
            if run.status == .failed { throw StoreError(run.message ?? "The snapshot could not be applied.") }
            report.assignments += run.added + run.updated
        }
        guard SharedSync.receive(SyncBatch(account: s.account, replica: replica, link: true, values: s.values), in: &work, replica: replica, now: now) else {
            throw StoreError("The snapshot could not be applied.")
        }
        if work.preferences.schoolTimeZone == nil, let zone = s.schoolTimeZone, TimeZone(identifier: zone) != nil { work.preferences.schoolTimeZone = zone }
        for (id, url) in s.assets {
            guard AssetStore.isID(id), AssetStore.id(of: url) == id, AssetStore.isPicture(url) else { report.picturesRefused += 1; continue }
            plan.pictures.append((id, url))
        }
        var snap: GradeSnapshot?
        if let g = s.grades, let bytes = try? JSONEncoder().encode(g), var checked = GradeShare.validate(bytes) {
            checked.account = s.account
            let held = GradeShare.read(in: grades)
            // grades already held for this account that are newer are kept; another account's are replaced (the link is new here)
            if held == nil || held?.account != s.account || (held?.at ?? 0) <= checked.at { snap = checked }
        }
        data = work
        plan.grades = snap
        report.courses = data.courses.count
        plan.report = report
        return plan
    }

    /// Files the pictures (marked as this account's) and the grades, after the database change was saved. Grades of another account
    /// that are still held are erased, whether or not this snapshot has grades of its own.
    @discardableResult
    public static func commit(_ plan: Plan, assets: URL = AssetStore.assetsFolder, grades: URL = GradeShare.folder) -> SnapshotReport {
        var report = plan.report
        for (_, url) in plan.pictures {
            switch AssetStore.store(url, in: assets, owner: plan.account.scope) {
            case .stored, .already: report.pictures += 1
            case .refused, .full: report.picturesRefused += 1
            }
        }
        if let held = GradeShare.read(in: grades), held.account != plan.account { GradeShare.erase(in: grades) }
        if let snap = plan.grades, GradeShare.write(snap, to: grades) { report.grades = snap.courses.count }
        return report
    }
}
