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

    /// Takes the snapshot into `data` and the folders given. Courses, work, schedule, looks and done marks go through the same
    /// checks as the live link; pictures and grades are validated again here.
    @discardableResult
    public static func apply(_ s: DeskSnapshot, to data: inout AppData, replica: String = "snapshot", now: Date = Date(),
                             assets: URL = AssetStore.assetsFolder, grades: URL = GradeShare.folder) throws -> SnapshotReport {
        var report = SnapshotReport()
        for w in s.works {
            let bytes = try JSONEncoder().encode(w)
            let run = ExtensionImport.apply(try ExtensionImport.decode(bytes), to: &data, now: now)
            report.assignments += run.added + run.updated
        }
        if data.syncLink == nil || data.syncLink?.account == s.account {
            let batch = SyncBatch(account: s.account, replica: replica, link: true, values: s.values)
            guard SharedSync.receive(batch, in: &data, replica: replica, now: now) else { throw StoreError("The snapshot could not be applied.") }
        }
        for (id, url) in s.assets {
            guard AssetStore.isID(id), AssetStore.id(of: url) == id else { report.picturesRefused += 1; continue }
            switch AssetStore.store(url, in: assets) {
            case .stored, .already: report.pictures += 1
            case .refused, .full: report.picturesRefused += 1
            }
        }
        if let g = s.grades, let bytes = try? JSONEncoder().encode(g), let snap = GradeShare.validate(bytes), let out = try? JSONEncoder().encode(snap) {
            try? FileManager.default.createDirectory(at: grades, withIntermediateDirectories: true)
            let file = grades.appendingPathComponent("grades.json")
            if (try? out.write(to: file, options: .atomic)) != nil { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path); report.grades = snap.courses.count }
        }
        if let zone = s.schoolTimeZone, TimeZone(identifier: zone) != nil { data.preferences.schoolTimeZone = zone }
        report.courses = data.courses.count
        return report
    }
}
