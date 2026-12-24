import Foundation

/// Starting with nothing erases everything, so only a copy made for tests may: any simulator, or on a phone the separate "Nexus Test" pair, never
/// the one somebody uses, whatever a script passes to it.
enum TestCopy {
    static var mayErase: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return isOne(Bundle.main.bundleIdentifier)
        #endif
    }
    static func isOne(_ id: String?) -> Bool { id?.hasSuffix(".test.mobile") == true || id?.hasSuffix(".test.schoology") == true }
}
