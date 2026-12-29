import Foundation

/// Choices given when the app is started by a test or a script. Debug builds only; a release build ignores every one of them.
///   -reset            begin with nothing: only in a simulator or in the separate test copy
///   -sample <day>     invented data: busy, weekend, holiday, empty
///   -now <ISO time>   what "now" is        -zone <id>   the phone's time zone
///   -school <answer>  how the invented Schoology answers: ok, offline, expired, slow
///   -restore <path>   a backup that needs no picking
///   -folder <path>    a sync folder that needs no picking        -theme <id>
///   -show appearance  that screen alone, for pictures and measurements
///   -liveclass <minutes>  an invented class on the Lock Screen with so long to go
///   -appleevent <title>  invented events in the simulator's own calendar, once access is given
///   -schoolsearch <URL>    where the school search asks               -signin-report   see SignInReport
enum Launch {
    static func value(_ name: String) -> String? {
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        return a.firstIndex(of: "-" + name).flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil }
        #else
        return nil
        #endif
    }
    static func has(_ name: String) -> Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-" + name)
        #else
        return false
        #endif
    }
    static var mayErase: Bool { TestCopy.mayErase }
    static let now = value("now").flatMap { ISO8601DateFormatter().date(from: $0) }
}
