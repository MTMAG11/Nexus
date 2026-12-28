import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The same sealed files in a folder that a server gives over WebDAV: Nextcloud, a NAS, a machine at home. It needs no cloud account and no Apple hardware. The server only ever
/// sees sealed files. An address without https is allowed only on this machine and in a home network, since the password would travel readable.
public struct WebDAVTransport: SyncTransport {
    let folder: URL, login: String
    public init(folder: String, user: String, password: String) throws {
        guard let u = URL(string: folder.hasSuffix("/") ? folder : folder + "/"), let h = u.host?.lowercased(), u.user == nil, u.query == nil else { throw StoreError("That is not the address of a folder.") }
        guard u.scheme == "https" || u.scheme == "http" && Self.isNear(h) else { throw StoreError("This address must begin with https://.") }
        self.folder = u; login = user.isEmpty ? "" : "Basic " + Data("\(user):\(password)".utf8).base64EncodedString()
    }
    static func isNear(_ h: String) -> Bool {
        let n = h.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        if n.count == 4, !n.contains(nil) { return n[0] == 127 || n[0] == 10 || n[0] == 192 && n[1] == 168 || n[0] == 172 && (16...31).contains(n[1]!) }
        return h == "localhost" || h.hasSuffix(".local")
    }
    private final class Stay: NSObject, URLSessionTaskDelegate, @unchecked Sendable {      // a password is not carried to another place
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }
    private func ask(_ method: String, _ url: URL, _ headers: [String: String] = [:], _ body: Data? = nil, limit: Int = DeviceExchange.maxBytes) async throws -> (Int, Data) {
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60); r.httpMethod = method; r.httpBody = body
        if !login.isEmpty { r.setValue(login, forHTTPHeaderField: "Authorization") }; for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
        let s = URLSession(configuration: .ephemeral, delegate: Stay(), delegateQueue: nil); defer { s.finishTasksAndInvalidate() }
        let (d, a): (Data, URLResponse) = try await withCheckedThrowingContinuation { done in
            s.dataTask(with: r) { d, a, e in if let d, let a { done.resume(returning: (d, a)) } else { done.resume(throwing: e == nil ? StoreError("The server did not answer.") : StoreError("The server could not be reached. Changes are kept here and sent next time.")) } }.resume()
        }
        let code = (a as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw StoreError("The server did not accept the name or password.") }
        guard d.count <= limit else { throw StoreError("The file is too large.") }
        return (code, d)
    }
    private func file(_ name: String) throws -> URL {
        guard !name.isEmpty, !name.contains("/"), !name.contains("\\"), name != ".." else { throw StoreError("That is not the name of a file.") }
        return folder.appendingPathComponent(name)
    }
    private func fail(_ code: Int) -> StoreError { StoreError(code == 507 ? "The server is full." : "The server refused (\(code)).") }

    private func list() async throws -> String {
        let ask = Data(#"<?xml version="1.0"?><propfind xmlns="DAV:"><prop><getetag/><getcontentlength/><getlastmodified/></prop></propfind>"#.utf8), h = ["Depth": "1", "Content-Type": "application/xml"]
        var (code, d) = try await self.ask("PROPFIND", folder, h, ask, limit: 4_000_000)
        if code == 404 { let (made, _) = try await self.ask("MKCOL", folder); guard made == 201 || made == 405 else { throw StoreError("The folder is not there.") }; (code, d) = try await self.ask("PROPFIND", folder, h, ask, limit: 4_000_000) }
        guard code == 207 else { throw fail(code) }
        return String(decoding: d, as: UTF8.self)
    }
    /// The text of every element of this name, whatever short name the server gave the namespace.
    static func elements(_ name: String, in xml: String) -> [String] {
        guard let r = try? NSRegularExpression(pattern: "<(?:[A-Za-z0-9_-]+:)?\(name)(?:\\s[^>]*)?>([\\s\\S]*?)</(?:[A-Za-z0-9_-]+:)?\(name)>") else { return [] }
        return r.matches(in: xml, range: NSRange(xml.startIndex..., in: xml)).compactMap { Range($0.range(at: 1), in: xml).map { String(xml[$0]) } }
    }
    static func name(_ href: String) -> String? { let t = href.trimmingCharacters(in: .whitespacesAndNewlines); return t.hasSuffix("/") ? nil : t.split(separator: "/").last.flatMap { String($0).removingPercentEncoding } }
    public func names() async throws -> [String] { Self.elements("href", in: try await list()).compactMap(Self.name) }
    public func glance(except mine: String) async -> String? {
        guard let x = try? await list() else { return nil }
        return Self.elements("response", in: x).filter { Self.elements("href", in: $0).first.flatMap(Self.name).map { $0 != mine } ?? false }.map { r in ["href", "getetag", "getcontentlength", "getlastmodified"].flatMap { Self.elements($0, in: r) }.joined(separator: " ") }.sorted().joined(separator: "\n")
    }
    public func read(_ name: String) async throws -> Data { let (c, d) = try await ask("GET", file(name)); guard c == 200 else { throw c == 404 ? StoreError("The file is not there.") : fail(c) }; return d }
    /// Under another name first, then put in place in one step, so nobody reads half a file. A server that cannot move takes it whole.
    public func write(_ name: String, _ data: Data) async throws {
        let to = try file(name), part = try file(".\(name).part"), type = ["Content-Type": "application/octet-stream"]
        let (put, _) = try await ask("PUT", part, type, data)
        if (200..<300).contains(put) {
            let (moved, _) = try await ask("MOVE", part, ["Destination": to.absoluteString, "Overwrite": "T"]); if (200..<300).contains(moved) { return }
            _ = try? await ask("DELETE", part)
        }
        let (c, _) = try await ask("PUT", to, type, data); guard (200..<300).contains(c) else { throw fail(c) }
    }
    public func remove(_ name: String) async throws { let (c, _) = try await ask("DELETE", file(name)); guard (200..<300).contains(c) || c == 404 else { throw fail(c) } }
}
