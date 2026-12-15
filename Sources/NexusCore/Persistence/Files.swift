import Foundation

public enum FilePermissions {
    /// Owner-only: 0600 for files, 0700 for folders. Best effort; some volumes have no permissions.
    public static func restrict(_ url: URL) {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return }
        try? FileManager.default.setAttributes([.posixPermissions: isDirectory.boolValue ? 0o700 : 0o600],
                                               ofItemAtPath: url.path)
    }

    public static func createPrivateDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        restrict(url)
    }

    /// Tightens everything Nexus Desk has written, including files made by earlier builds.
    public static func restrictAll(in root: URL) {
        restrict(root)
        guard let items = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return }
        for case let item as URL in items { restrict(item) }
    }
}

/// Reads untrusted files without ever loading more than the limit.
public enum BoundedFile {
    public static func read(_ url: URL, limit: Int) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw StoreError("That is not a regular file.") }
        guard (values.fileSize ?? 0) <= limit else { throw StoreError("The file is too large.") }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = Data()
        // The size can change after the check, so the read itself is bounded too.
        while let chunk = try handle.read(upToCount: min(65536, limit + 1 - data.count)), !chunk.isEmpty {
            data.append(chunk)
            if data.count > limit { throw StoreError("The file is too large.") }
        }
        return data
    }
}

public enum JSONGuard {
    /// Rejects absurdly nested documents before they reach a decoder.
    public static func checkDepth(_ data: Data, limit: Int = 32) throws {
        var depth = 0, inString = false, escaped = false
        for byte in data {
            if inString {
                if escaped { escaped = false }
                else if byte == UInt8(ascii: "\\") { escaped = true }
                else if byte == UInt8(ascii: "\"") { inString = false }
                continue
            }
            switch byte {
            case UInt8(ascii: "\""): inString = true
            case UInt8(ascii: "{"), UInt8(ascii: "["):
                depth += 1
                if depth > limit { throw StoreError("The data is nested too deeply.") }
            case UInt8(ascii: "}"), UInt8(ascii: "]"): depth -= 1
            default: break
            }
        }
    }
}
