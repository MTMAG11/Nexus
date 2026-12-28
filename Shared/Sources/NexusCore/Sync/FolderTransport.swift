import Foundation

/// Sealed files in a folder the student picked: iCloud Drive, a USB drive, any shared folder. Files that are still arriving are asked for and read
/// another time.
public struct FolderTransport: SyncTransport {
    public var folder: URL
    public init(folder: URL) { self.folder = folder }

    public func names() async throws -> [String] {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Asked for through a coordinator, so that iCloud Drive looks at the folder itself and not only at what is here of it.
        let folder = folder
        let all = try await coordinated { c in
            var problem: NSError?, result: Result<[String], Error> = .failure(StoreError("The folder could not be read."))
            c.coordinate(readingItemAt: folder, options: .withoutChanges, error: &problem) { u in result = Result { try FileManager.default.contentsOfDirectory(atPath: u.path) } }
            if let problem { throw problem }
            return try result.get()
        }
        return all.map { name in
            // Here, but another device has written it again since.
            #if canImport(Darwin)
            if name.hasSuffix(DeviceExchange.suffix), let s = try? folder.appendingPathComponent(name).resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]).ubiquitousItemDownloadingStatus, s != .current { try? FileManager.default.startDownloadingUbiquitousItem(at: folder.appendingPathComponent(name)) }
            #endif
            // iCloud Drive's placeholder for a file that is not here yet: ".name.icloud"
            guard name.hasPrefix("."), name.hasSuffix(".icloud") else { return name }
            let real = String(name.dropFirst().dropLast(7))
            #if canImport(Darwin)
            try? FileManager.default.startDownloadingUbiquitousItem(at: folder.appendingPathComponent(real))
            #endif
            return real
        }
    }
    /// Names, sizes and times only.
    public func glance(except mine: String) async -> String? {
        let folder = folder
        return await Task.detached {
            guard let all = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return nil }
            return all.filter { $0 != mine }.sorted().map { n in
                let a = try? FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent(n).path)
                return "\(n) \((a?[.size] as? NSNumber)?.int64Value ?? -1) \((a?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)"
            }.joined(separator: "\n")
        }.value
    }
    public func read(_ name: String) async throws -> Data {
        let url = folder.appendingPathComponent(name)
        return try await coordinated { c in
            var problem: NSError?, result: Result<Data, Error> = .failure(StoreError("The file could not be read."))
            c.coordinate(readingItemAt: url, options: .withoutChanges, error: &problem) { u in result = Result { try BoundedFile.read(u, limit: DeviceExchange.maxBytes) } }
            if let problem { throw problem }
            return try result.get()
        }
    }
    /// Off the main thread, and given up at once when the exchange is stopped: a file still in iCloud can take as long as it likes.
    private func coordinated<T: Sendable>(_ work: @escaping @Sendable (NSFileCoordinator) throws -> T) async throws -> T {
        let held = Held()
        try Task.checkCancellation()
        return try await withTaskCancellationHandler { try await Task.detached { try work(held.c) }.value } onCancel: { held.c.cancel() }
    }
    public func write(_ name: String, _ data: Data) async throws {
        let url = folder.appendingPathComponent(name)
        try await coordinated { c in
            var problem: NSError?, failure: Error?
            c.coordinate(writingItemAt: url, options: .forReplacing, error: &problem) { u in do { try data.write(to: u, options: .atomic) } catch { failure = error } }
            if let e = problem ?? failure { throw e }
        }
    }
    public func remove(_ name: String) async throws {
        let url = folder.appendingPathComponent(name)
        try await coordinated { c in
            var problem: NSError?, failure: Error?
            c.coordinate(writingItemAt: url, options: .forDeleting, error: &problem) { u in do { try FileManager.default.removeItem(at: u) } catch CocoaError.fileNoSuchFile {} catch { failure = error } }
            if let e = problem ?? failure { throw e }
        }
    }
}
/// A coordinator may be told to give up from any thread.
private struct Held: @unchecked Sendable { let c = NSFileCoordinator() }
