import Foundation

/// What the app did with one queued import. The extension asks for this before calling anything imported.
public struct ImportReceipt: Codable, Equatable, Sendable {
    public enum Status: String, Codable, Sendable { case queued, imported, failed, unknown }
    public var status: Status
    public var message: String?
    /// Ids of entries in an otherwise successful batch that could not be imported.
    public var rejected: [String]?
    public init(_ status: Status, message: String? = nil, rejected: [String]? = nil) {
        self.status = status; self.message = message; self.rejected = rejected
    }
}

/// Files queued by the bridge for the app. Applying is idempotent, so a crash mid-way is harmless.
public enum Inbox {
    static let keep = 30
    static let keepReceipts = 200

    /// Every folder the bridge leaves something in for the app.
    public static func folders(_ inbox: URL) -> [URL] { [inbox, SyncQueue.folder(inbox), AssetStore.staging(inbox), GradeShare.staging(inbox)] }

    static func receipts(_ inbox: URL) -> URL { inbox.appendingPathComponent("Receipts", isDirectory: true) }

    /// A batch name is chosen by the bridge. Anything else is refused, so it can't name other files.
    public static func isBatchName(_ name: String) -> Bool {
        name.range(of: #"^\d{1,16}-[0-9A-Fa-f-]{36}$"#, options: .regularExpression) != nil
    }

    public static func queue(_ encoded: Data, in inbox: URL, now: Date) throws -> String {
        try FilePermissions.createPrivateDirectory(inbox)
        let batch = "\(Int(now.timeIntervalSince1970 * 1000))-\(UUID().uuidString)"
        let file = inbox.appendingPathComponent("\(batch).json")
        try encoded.write(to: file, options: .atomic)
        FilePermissions.restrict(file)
        return batch
    }

    public static func receipt(for batch: String, in inbox: URL) -> ImportReceipt {
        guard isBatchName(batch) else { return ImportReceipt(.unknown) }
        if let data = try? BoundedFile.read(receipts(inbox).appendingPathComponent("\(batch).json"), limit: 1_000_000),
           let receipt = try? JSONDecoder().decode(ImportReceipt.self, from: data) {
            return receipt
        }
        let waiting = inbox.appendingPathComponent("\(batch).json")
        return ImportReceipt(FileManager.default.fileExists(atPath: waiting.path) ? .queued : .unknown)
    }

    /// Imports every waiting file. `apply` must throw unless the change was actually saved.
    /// Successful files move to Processed and failed ones to Failed, each with a receipt.
    @discardableResult
    public static func process(_ inbox: URL, apply: (ImportPayload) throws -> SyncRun) -> [ImportReceipt] {
        let manager = FileManager.default
        let files = ((try? manager.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        return files.map { file in
            var receipt: ImportReceipt
            do {
                let payload = try ExtensionImport.decode(BoundedFile.read(file, limit: ExtensionImport.maxBytes))
                let run = try apply(payload)
                let rejected = payload.assignments.filter { $0.title.nonEmpty == nil }.compactMap(\.schoologyId)
                if run.status == .failed { receipt = ImportReceipt(.failed, message: run.message) }
                else { receipt = ImportReceipt(.imported, message: run.message.nonEmpty, rejected: rejected.isEmpty ? nil : rejected) }
            } catch {
                receipt = ImportReceipt(.failed, message: error.localizedDescription)
            }
            let batch = file.deletingPathExtension().lastPathComponent
            if isBatchName(batch), (try? FilePermissions.createPrivateDirectory(receipts(inbox))) != nil {
                let target = receipts(inbox).appendingPathComponent("\(batch).json")
                try? JSONEncoder().encode(receipt).write(to: target, options: .atomic)
                FilePermissions.restrict(target)
            }
            let folder = inbox.appendingPathComponent(receipt.status == .imported ? "Processed" : "Failed")
            try? FilePermissions.createPrivateDirectory(folder)
            do { try manager.moveItem(at: file, to: folder.appendingPathComponent(file.lastPathComponent)) }
            catch { try? manager.removeItem(at: file) }
            prune(folder, keep: keep)
            prune(receipts(inbox), keep: keepReceipts)
            return receipt
        }
    }

    private static func prune(_ folder: URL, keep: Int) {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .dropFirst(keep).forEach { try? FileManager.default.removeItem(at: $0) }
    }
}
