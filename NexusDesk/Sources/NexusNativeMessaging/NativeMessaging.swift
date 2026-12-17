import Foundation
import NexusCore

/// Chrome's Native Messaging framing: a 4-byte native-endian length, then that many bytes of JSON.
public enum NativeMessaging {
    /// Chrome refuses anything larger from a host.
    public static var maxReplyBytes: Int { BridgeHost.maxReplyBytes }

    public enum FramingError: Error, Equatable {
        case truncatedHeader, truncatedBody, tooLarge(Int)
    }

    /// Returns up to `count` bytes; empty means end of input.
    public typealias Source = (_ count: Int) throws -> Data

    /// Pipes may deliver less than asked for, so keep reading. Short only at end of input.
    static func readExactly(_ count: Int, from source: Source) throws -> Data {
        var data = Data()
        while data.count < count {
            let chunk = try source(min(count - data.count, 65536))
            if chunk.isEmpty { break }
            data.append(chunk)
        }
        return data
    }

    /// The next message, or nil when the input ended cleanly between messages.
    public static func read(from source: Source, limit: Int) throws -> Data? {
        let header = try readExactly(4, from: source)
        if header.isEmpty { return nil }
        guard header.count == 4 else { throw FramingError.truncatedHeader }
        let length = Int(header.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
        // Checked before anything is allocated for the body.
        guard length <= limit else { throw FramingError.tooLarge(length) }
        let body = try readExactly(length, from: source)
        guard body.count == length else { throw FramingError.truncatedBody }
        return body
    }

    public static func frame(_ body: Data) -> Data {
        var size = UInt32(body.count)
        return Data(bytes: &size, count: 4) + body
    }
}
