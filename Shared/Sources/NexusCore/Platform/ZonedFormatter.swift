import Foundation

/// Dates in words on the clock of some zone. The core makes every `DateFormatter` here: on Windows one that is given Kolkata, Melbourne, Detroit or any of 115 zones ends the program
/// (Swift 6.4.3, `experiments/swift-on-windows`), while a plain distance from GMT always works. So there each date is written with the distance its zone has at that moment.
extension DateFormatter {
    static func on(_ calendar: Calendar) -> DateFormatter {
        let f = DateFormatter(); var c = calendar
        #if os(Windows)
        c.timeZone = .gmt
        #endif
        f.calendar = c; f.timeZone = c.timeZone; return f
    }
    func text(_ date: Date, in zone: TimeZone) -> String {
        #if os(Windows)
        timeZone = TimeZone(secondsFromGMT: zone.secondsFromGMT(for: date)) ?? .gmt
        #else
        if timeZone != zone { timeZone = zone }
        #endif
        return string(from: date)
    }
}
