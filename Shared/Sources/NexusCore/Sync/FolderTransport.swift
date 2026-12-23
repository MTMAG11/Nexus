import Foundation

/// Sealed files in a folder the student picked: iCloud Drive, a USB drive, any shared folder. Files that are still arriving are asked for and read
/// another time.
public struct FolderTransport: SyncTransport {
    public var folder: URL
    public init(folder: URL) { self.folder = folder }

    public func names() async throws -> [String] {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try FileManager.default.contentsOfDirectory(atPath: folder.path).map { name in
            // iCloud Drive's placeholder for a file that is not here yet: ".name.icloud"
            guard name.hasPrefix("."), name.hasSuffix(".icloud") else { return name }
            let real = String(name.dropFirst().dropLast(7))
            try? FileManager.default.startDownloadingUbiquitousItem(at: folder.appendingPathComponent(real))
            return real
        }
    }
    public func read(_ name: String) async throws -> Data {
        let url = folder.appendingPathComponent(name)
        return try await Task.detached {
            var problem: NSError?, result: Result<Data, Error> = .failure(StoreError("The file could not be read."))
            NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &problem) { u in result = Result { try BoundedFile.read(u, limit: DeviceExchange.maxBytes) } }
            if let problem { throw problem }
            return try result.get()
        }.value
    }
    public func write(_ name: String, _ data: Data) async throws {
        let url = folder.appendingPathComponent(name)
        try await Task.detached {
            var problem: NSError?, failure: Error?
            NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &problem) { u in do { try data.write(to: u, options: .atomic) } catch { failure = error } }
            if let e = problem ?? failure { throw e }
        }.value
    }
}
