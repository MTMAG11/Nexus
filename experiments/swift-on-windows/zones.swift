import Foundation
import WinSDK
// Which time zones may be handed to a DateFormatter on Windows? One case for each start of the program, since a wrong one ends it.
let t = Date(timeIntervalSince1970: 1_794_939_600), tokyo = TimeZone(identifier: "Asia/Tokyo")!
func enter(_ id: String) { _ = "TZ".withCString(encodedAs: UTF16.self) { k in id.withCString(encodedAs: UTF16.self) { SetEnvironmentVariableW(k, $0) } }; NSTimeZone.resetSystemTimeZone() }
func show(_ z: TimeZone?, locale: Bool = true) { let f = DateFormatter(); if locale { f.locale = Locale(identifier: "en_US_POSIX") }; if let z { f.timeZone = z }; f.dateFormat = "HH:mm"; print(f.string(from: t), z?.identifier ?? "none") }
let what = CommandLine.arguments[1]
switch what {
case "named": show(tokyo)
case "none": show(nil)
case "calendar-named": var c = Calendar(identifier: .gregorian); c.timeZone = tokyo; show(c.timeZone)
case "ns-default": show(NSTimeZone.default)
case "calendar-current": show(Calendar.current.timeZone)
case "time-zone-current": show(TimeZone.current)
case "autoupdating": show(TimeZone.autoupdatingCurrent)
case "current-by-name": show(TimeZone(identifier: TimeZone.current.identifier))
case "entered-named": enter("Asia/Tokyo"); show(tokyo)
case "entered-none": enter("Asia/Tokyo"); show(nil)
case "entered-ns-default": enter("Asia/Tokyo"); show(NSTimeZone.default)
case "entered-calendar-current": enter("Asia/Tokyo"); show(Calendar.current.timeZone)
case "entered-by-name": enter("Asia/Tokyo"); show(TimeZone(identifier: TimeZone.current.identifier))
case "entered-calendar-alone": enter("Asia/Tokyo"); var c = Calendar(identifier: .gregorian); c.timeZone = Calendar.current.timeZone; print(c.component(.hour, from: t), c.timeZone.identifier)
case "entered-formatter-calendar": enter("Asia/Tokyo"); let f = DateFormatter(); f.calendar = Calendar.current; f.timeZone = Calendar.current.timeZone; f.timeStyle = .short; print(f.string(from: t))
case "entered-style": enter("Asia/Tokyo"); var s = Date.FormatStyle(date: .omitted, time: .shortened); s.timeZone = Calendar.current.timeZone; print(t.formatted(s))
default: print("unknown")
}
