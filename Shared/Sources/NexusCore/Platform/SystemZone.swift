import Foundation
#if os(Windows)
import WinSDK
#endif

/// The time zone this program lives in. On Windows a `DateFormatter` without a zone keeps the first one for good, so every formatter in the core names its zone.
public enum SystemZone {
    public static var current: TimeZone {
        get { NSTimeZone.default }
        set {
            #if os(Windows)
            // Setting `NSTimeZone.default` ends the program there (Swift 6.4.3: its older half cannot take the zone over). The zone of the process is asked first when the system's is read
            // again, and only this process sees it.
            _ = "TZ".withCString(encodedAs: UTF16.self) { k in newValue.identifier.withCString(encodedAs: UTF16.self) { SetEnvironmentVariableW(k, $0) } }
            NSTimeZone.resetSystemTimeZone()
            #else
            NSTimeZone.default = newValue
            #endif
        }
    }
}
