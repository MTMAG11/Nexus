import Foundation
import NexusCore

/// Chrome's native messaging transport for the bridge: framing on standard input and output, the check of who started
/// the program, and the manifest that lets Chrome start it. The requests themselves are answered by `BridgeHost.handle`.
extension BridgeHost {
    /// Serves messages until the input ends. A broken frame ends the session with an explanation.
    public static func serve(source: NativeMessaging.Source, write: (Data) throws -> Void,
                             handler: (Data) -> Response = { handle($0) }) {
        func send(_ response: Response) throws {
            var reply = try JSONEncoder().encode(response)
            if reply.count > NativeMessaging.maxReplyBytes {
                reply = try JSONEncoder().encode(Response(ok: false, error: "The reply was too large. Send fewer assignments."))
            }
            try write(NativeMessaging.frame(reply))
        }
        do {
            while let message = try NativeMessaging.read(from: source, limit: ExtensionImport.maxBytes) {
                try send(handler(message))
            }
        } catch NativeMessaging.FramingError.tooLarge {
            // The rest of the stream can't be trusted after refusing a body.
            try? send(Response(ok: false, error: "The message was too large."))
        } catch is NativeMessaging.FramingError {
            try? send(Response(ok: false, error: "The message was cut off."))
        } catch {
            // Reading or writing failed, so there is nobody left to tell.
        }
    }

    public static func run(input: FileHandle = .standardInput, output: FileHandle = .standardOutput) {
        signal(SIGPIPE, SIG_IGN)
        serve(source: { try input.read(upToCount: $0) ?? Data() }, write: { try output.write(contentsOf: $0) })
    }

    /// Chrome passes the calling extension's origin as the first argument.
    public static func isAllowedCaller(_ arguments: [String]) -> Bool {
        guard let origin = arguments.dropFirst().first(where: { $0.hasPrefix("chrome-extension://") }) else {
            return false          // Chrome always names the caller; a start without one is refused
        }
        return callers.contains { origin == "chrome-extension://\($0)/" }
    }

    /// Writes the manifest that lets Chrome launch the bridge for our extension only, by exact id.
    public static func install(executable: URL, directory: URL) throws -> URL {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw StoreError("The bridge program is missing from the app bundle.")
        }
        let manifest: [String: Any] = [
            "name": hostName,
            "description": "Nexus Desk import bridge",
            "path": executable.path,
            "type": "stdio",
            "allowed_origins": callers.map { "chrome-extension://\($0)/" },
        ]
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("\(hostName).json")
        try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys]).write(to: url, options: .atomic)
        return url
    }
}
