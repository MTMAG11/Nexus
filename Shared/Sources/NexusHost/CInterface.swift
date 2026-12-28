import Foundation
import NexusCore

// The plain C interface (Sources/CNexusJNI/include/nexus.h). A program loads the library, starts the engine once and asks it from any thread that may wait.

/// Asks the program: returns 0, and has given its answer with `nexus_give`; 1 when it is not there; anything else is a failure, with words given the same way.
public typealias NexusAsked = @convention(c) (_ context: UnsafeMutableRawPointer?, _ op: UnsafePointer<CChar>?, _ name: UnsafePointer<CChar>?, _ data: UnsafePointer<UInt8>?, _ count: Int32, _ sink: UnsafeMutableRawPointer?) -> Int32

private final class Sink { var data = Data() }
private struct Context: @unchecked Sendable { let p: UnsafeMutableRawPointer? }
private final class Held: @unchecked Sendable { var data = Data(); let done = DispatchSemaphore(value: 0) }
nonisolated(unsafe) private var running: Engine?
nonisolated(unsafe) private var calls: HostCalls?

@_cdecl("nexus_give") public func nexusGive(_ sink: UnsafeMutableRawPointer?, _ data: UnsafePointer<UInt8>?, _ count: Int32) {
    guard let sink, let data, count > 0 else { return }
    Unmanaged<Sink>.fromOpaque(sink).takeUnretainedValue().data = Data(bytes: data, count: Int(count))
}
@_cdecl("nexus_begin") public func nexusBegin(_ asked: @escaping NexusAsked, _ context: UnsafeMutableRawPointer?) {
    let c = Context(p: context)
    calls = HostCalls { op, name, data in
        let sink = Sink(), p = Unmanaged.passUnretained(sink).toOpaque()
        let r = withExtendedLifetime(sink) { data.withUnsafeBytes { asked(c.p, op, name, $0.bindMemory(to: UInt8.self).baseAddress, Int32(data.count), p) } }
        if r == 0 { return sink.data }
        if r == 1 { throw HostCalls.Failure.missing }
        throw HostCalls.Failure.failed(String(decoding: sink.data, as: UTF8.self))
    }
}
private func give(_ d: Data, _ count: UnsafeMutablePointer<Int32>?) -> UnsafeMutablePointer<UInt8>? {
    let p = UnsafeMutablePointer<UInt8>.allocate(capacity: max(1, d.count)); d.copyBytes(to: p, count: d.count); count?.pointee = Int32(d.count); return p
}
/// One question, one answer, both JSON in UTF-8. The answer is given back with `nexus_free`. The first question is `start`.
@_cdecl("nexus_call") public func nexusCall(_ message: UnsafePointer<UInt8>?, _ length: Int32, _ count: UnsafeMutablePointer<Int32>?) -> UnsafeMutablePointer<UInt8>? {
    guard let message, length > 0 else { return give(Data(#"{"ok":false,"error":"Nothing was asked."}"#.utf8), count) }
    let m = Data(bytes: message, count: Int(length)), held = Held()
    Task { @CoreActor in held.data = await dispatch(m); held.done.signal() }
    held.done.wait(); return give(held.data, count)
}
@_cdecl("nexus_free") public func nexusFree(_ p: UnsafeMutablePointer<UInt8>?) { p?.deallocate() }

@CoreActor private func dispatch(_ m: Data) async -> Data {
    guard let o = (try? JSONSerialization.jsonObject(with: m)) as? [String: Any] else { return Data(#"{"ok":false,"error":"That could not be read."}"#.utf8) }
    let q = Ask(o)
    if q.text("do") == "start" {
        do {
            guard let calls, let root = q.text("root") else { throw StoreError("The engine has nowhere to keep things.") }
            running = nil; running = try Engine(root: URL(fileURLWithPath: root, isDirectory: true), device: q.text("device") ?? "Computer", host: calls, prefix: q.text("prefix") ?? "win", zone: q.text("zone"), locale: q.text("locale"), now: q.number("now").map { Date(timeIntervalSince1970: $0) })
        } catch { return (try? JSONSerialization.data(withJSONObject: ["ok": false, "error": (error as? StoreError)?.message ?? "\(error)"])) ?? Data() }
        return await running!.handle(Data(#"{"do":"state"}"#.utf8))
    }
    guard let running else { return Data(#"{"ok":false,"error":"The engine has not been started."}"#.utf8) }
    return await running.handle(m)
}

/// One request of the browser extension, answered from a copy of what is kept, as `nexus-bridge` does on a Mac. `home` is the folder of the account it is for. It changes no database: what
/// the extension says waits in the inbox until the program takes it in.
@_cdecl("nexus_bridge") public func nexusBridge(_ home: UnsafePointer<CChar>?, _ message: UnsafePointer<UInt8>?, _ length: Int32, _ count: UnsafeMutablePointer<Int32>?) -> UnsafeMutablePointer<UInt8>? {
    guard let home, let message, length > 0 else { return nil }
    AppPaths.productName = "Nexus"; AppPaths.replicaPrefix = "win"; let h = URL(fileURLWithPath: String(cString: home), isDirectory: true); AppPaths.home = h
    let r = BridgeHost.handle(Data(bytes: message, count: Int(length)), database: h.appendingPathComponent("nexus.sqlite"), inbox: h.appendingPathComponent("Inbox"))
    return give((try? JSONEncoder().encode(r)) ?? Data(#"{"ok":false}"#.utf8), count)
}
