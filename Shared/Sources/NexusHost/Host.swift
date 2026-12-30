import Foundation
import NexusCore

/// What the program around the engine is asked for: keeping secrets, and reaching a folder only it can open (Android gives an app a folder through its own picker, not
/// a path). Everything else the engine does itself.
public struct HostCalls: Sendable {
    public enum Failure: Error { case missing, failed(String) }
    /// `op` is secret.get, secret.set, secret.drop, folder.names, folder.glance, folder.read, folder.write, folder.remove, or school.run, school.page, school.forget (Schoology.swift). Throws `missing` for what is not there.
    public var call: @Sendable (_ op: String, _ name: String, _ data: Data) throws -> Data
    public init(_ call: @escaping @Sendable (String, String, Data) throws -> Data) { self.call = call }

    var secrets: HostSecrets.Keeper {
        let call = call
        return .init(read: { n in do { return String(decoding: try call("secret.get", n, Data()), as: UTF8.self) } catch Failure.missing { return nil } catch { throw StoreError("The secure store could not be read.") } },
                     write: { n, v in do { _ = try call(v == nil ? "secret.drop" : "secret.set", n, Data((v ?? "").utf8)) } catch Failure.missing {} catch { throw StoreError("The secure store did not keep it.") } })
    }
}

/// The exchange folder, reached through the program around the engine. The files are the sealed ones of `DeviceExchange`; nothing else passes here.
struct HostTransport: SyncTransport {
    var host: HostCalls, folder: String
    private func ask(_ op: String, _ name: String, _ d: Data = Data()) async throws -> Data {
        let host = host, path = folder + "\n" + name
        try Task.checkCancellation()
        return try await withCheckedThrowingContinuation { done in
            DispatchQueue.global(qos: .utility).async {          // a cloud folder may take its time, and Swift's own threads are few
                do { done.resume(returning: try host.call(op, path, d)) } catch HostCalls.Failure.failed(let why) { done.resume(throwing: StoreError(why.isEmpty ? "The folder could not be reached." : why)) } catch { done.resume(throwing: StoreError("The file is not there.")) }
            }
        }
    }
    func names() async throws -> [String] { String(decoding: try await ask("folder.names", ""), as: UTF8.self).split(separator: "\n").map(String.init) }
    func read(_ name: String) async throws -> Data { let d = try await ask("folder.read", name); guard d.count <= DeviceExchange.maxBytes else { throw StoreError("The file is too large.") }; return d }
    func write(_ name: String, _ data: Data) async throws { _ = try await ask("folder.write", name, data) }
    func remove(_ name: String) async throws { do { _ = try await ask("folder.remove", name) } catch let e as StoreError where e.message == "The file is not there." {} }
    func glance(except mine: String) async -> String? { (try? await ask("folder.glance", mine)).map { String(decoding: $0, as: UTF8.self) } }
}

/// One person's data on this device: a folder, a database and secrets of its own, so nothing of one is reachable from another.
struct HostAccount: Codable, Equatable {
    enum Kind: String, Codable { case local, shared, sample, school }
    var id = UUID()
    var kind: Kind, name: String
    var school: SyncAccount?
    /// Where the devices of this account meet: a path, `host:<something the program knows>`, or an address of a WebDAV folder. Nil: this device shares with nobody.
    var folder: String?, folderName: String?, last: Date?
    /// Signed in on this device: the program's name for the web session, whose cookies only it keeps. And whether grades may be read, and whether there is a calendar link.
    var session: String?, readsGrades: Bool?, usesFeed: Bool?
    init(kind: Kind, name: String, school: SyncAccount? = nil) { self.kind = kind; self.name = name; self.school = school }
}
struct HostAccounts: Codable {
    var accounts: [HostAccount] = [], currentID: UUID?, usedCodes: [String] = []
    /// The schools signed in to on this device, newest first.
    var schools: [School]?
    /// A Nexus service to try, before there is a public one.
    var service: String?
    var current: HostAccount? { accounts.first { $0.id == currentID } }
}

/// What was asked, read leniently: a missing or wrong value is nil, never a crash.
struct Ask {
    var o: [String: Any]
    init(_ o: [String: Any]) { self.o = o }
    func text(_ k: String) -> String? { o[k] as? String }
    func flag(_ k: String) -> Bool? { (o[k] as? NSNumber)?.boolValue ?? o[k] as? Bool }
    func number(_ k: String) -> Double? { (o[k] as? NSNumber)?.doubleValue ?? o[k] as? Double ?? (o[k] as? Int).map(Double.init) }
    func int(_ k: String) -> Int? { number(k).flatMap { $0.isFinite && abs($0) < 1e15 ? Int($0) : nil } }
    func id(_ k: String) -> UUID? { text(k).flatMap(UUID.init(uuidString:)) }
    func day(_ k: String) -> LocalDate? { text(k).flatMap { LocalDate($0) } }
    func wall(_ k: String) -> WallTime? { text(k).flatMap { WallTime($0) } }
    func texts(_ k: String) -> [String] { o[k] as? [String] ?? [] }
    func has(_ k: String) -> Bool { o[k] != nil }
    var refs: Set<WorkEntry.Ref> { Set((texts("refs") + [text("ref")].compactMap { $0 }).compactMap(WorkEntry.Ref.init(word:))) }
}
extension WorkEntry.Ref {
    init?(word w: String) {
        guard let id = UUID(uuidString: String(w.dropFirst(2))) else { return nil }
        if w.hasPrefix("a:") { self = .assignment(id) } else if w.hasPrefix("t:") { self = .task(id) } else { return nil }
    }
    var word: String { switch self { case .assignment(let i): "a:\(i.uuidString)"; case .task(let i): "t:\(i.uuidString)" } }
}

typealias Answer = [String: Any]
/// Leaves out what is not known: a screen asks whether a thing is there, not whether it is null.
func answer(_ pairs: KeyValuePairs<String, Any?>) -> Answer { var o: Answer = [:]; for (k, v) in pairs { if let v { o[k] = v } }; return o }
