import Foundation

/// What `inet_aton` reads as an IPv4 address, for Windows, which has no such call: one to four numbers, decimal, octal (0…) or hexadecimal (0x…), the last filling what is left.
/// Tested everywhere, against the system's own where there is one.
enum OldAddress {
    static func bytes(_ t: String) -> [UInt8]? {
        let parts = t.split(separator: ".", omittingEmptySubsequences: false); guard (1...4).contains(parts.count) else { return nil }
        var n: [UInt64] = []
        for p in parts {
            let l = p.lowercased(), hex = l.hasPrefix("0x"), octal = !hex && l.count > 1 && l.hasPrefix("0"), digits = hex ? String(l.dropFirst(2)) : l
            guard !digits.isEmpty, digits.utf8.allSatisfy({ (48...57).contains($0) || hex && (97...102).contains($0) }), let v = UInt64(digits, radix: hex ? 16 : octal ? 8 : 10) else { return nil }
            n.append(v)
        }
        let last = n.removeLast(), room = 4 - n.count
        guard n.allSatisfy({ $0 < 256 }), last < UInt64(1) << (8 * UInt64(room)) else { return nil }
        return n.map(UInt8.init) + (0..<room).map { UInt8(truncatingIfNeeded: last >> (8 * UInt64(room - 1 - $0))) }
    }
}
