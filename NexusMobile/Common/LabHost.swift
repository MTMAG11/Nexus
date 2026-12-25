import Foundation

/// The invented school answers at an address on this Mac (127.0.0.1 and a port) and is called lab.schoology.com everywhere else. What passes between the
/// extension and Nexus is told the one in place of the other. Only in debug builds; real messages pass through as they are.
struct LabHost {
    static let name = "lab.schoology.com"
    private var address: String?
    private static func swap(_ d: Data, _ a: String, _ b: String) -> Data { Data(String(decoding: d, as: UTF8.self).replacingOccurrences(of: a, with: b).utf8) }
    mutating func seen(_ d: Data) -> Data {
        #if DEBUG
        let t = String(decoding: d, as: UTF8.self); guard let r = t.range(of: #"127\.0\.0\.1:\d+"#, options: .regularExpression) else { return d }
        address = String(t[r]); return Self.swap(d, address!, Self.name)
        #else
        return d
        #endif
    }
    func said(_ d: Data) -> Data { address.map { Self.swap(Self.swap(d, "https:\\/\\/" + Self.name, "http:\\/\\/" + $0), Self.name, $0) } ?? d }
}
