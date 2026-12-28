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
case "read-entered-ns-default": let w = NSTimeZone.default; enter("Asia/Tokyo"); show(NSTimeZone.default); _ = w
case "read-entered-none": let w = NSTimeZone.default; enter("Asia/Tokyo"); show(nil); _ = w
case "read-entered-named": let w = NSTimeZone.default; enter("Asia/Tokyo"); show(tokyo); _ = w
case "read-entered-calendar-current": let w = NSTimeZone.default; enter("Asia/Tokyo"); show(Calendar.current.timeZone); _ = w
case "read-entered-by-name": let w = NSTimeZone.default; enter("Asia/Tokyo"); show(TimeZone(identifier: NSTimeZone.default.identifier)); _ = w
case "formatted-entered-ns-default": show(nil); enter("Asia/Tokyo"); show(NSTimeZone.default)
case "formatted-entered-named": show(nil); enter("Asia/Tokyo"); show(tokyo)
case "formatted-entered-by-name": show(nil); enter("Asia/Tokyo"); show(TimeZone(identifier: NSTimeZone.default.identifier))
case "twice-ns-default": for _ in 0..<3 { enter("Asia/Tokyo"); show(NSTimeZone.default); enter("Europe/London"); show(NSTimeZone.default) }
case "twice-by-name": for _ in 0..<3 { enter("Asia/Tokyo"); show(TimeZone(identifier: NSTimeZone.default.identifier)); enter("Europe/London"); show(TimeZone(identifier: NSTimeZone.default.identifier)) }
case "london-ns-default": enter("Europe/London"); show(NSTimeZone.default)
case "london-named": show(TimeZone(identifier: "Europe/London"))
case "angeles-ns-default": enter("America/Los_Angeles"); show(NSTimeZone.default)
case "angeles-named": show(TimeZone(identifier: "America/Los_Angeles"))
case "angeles-calendar-digits": enter("America/Los_Angeles"); print(Calendar.current.component(.hour, from: t), Calendar(identifier: .gregorian).component(.hour, from: t))
case "calendar-used-ns-default": enter("Asia/Tokyo"); print(Calendar.current.component(.hour, from: t)); show(NSTimeZone.default)
case "calendar-used-current": enter("Asia/Tokyo"); print(Calendar.current.component(.hour, from: t)); show(Calendar.current.timeZone)
case "calendar-used-by-name": enter("Asia/Tokyo"); print(Calendar.current.component(.hour, from: t)); show(TimeZone(identifier: NSTimeZone.default.identifier))
case "calendar-used-named": enter("Asia/Tokyo"); print(Calendar.current.component(.hour, from: t)); show(tokyo)
case "calendar-used-no-entry": print(Calendar.current.component(.hour, from: t)); show(NSTimeZone.default)
case "thread-ns-default": enter("Asia/Tokyo"); let d = DispatchSemaphore(value: 0); Thread.detachNewThread { show(NSTimeZone.default); d.signal() }; d.wait()
case "small-stack-ns-default": enter("Asia/Tokyo"); let d = DispatchSemaphore(value: 0); let th = Thread { show(NSTimeZone.default); d.signal() }; th.stackSize = 1 << 19; th.start(); d.wait()
case "long-pattern": enter("Asia/Tokyo"); let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = NSTimeZone.default; f.dateFormat = "yyyy-MM-dd-HHmmss"; print(f.string(from: t))
case "never-kept": enter("Asia/Tokyo"); for _ in 0..<50 { let f = DateFormatter(); f.timeZone = NSTimeZone.default; f.dateFormat = "HH"; _ = f.string(from: t) }; print("fifty")
case "every": print(TimeZone.knownTimeZoneIdentifiers.joined(separator: " "))
case "by-name": show(TimeZone(identifier: CommandLine.arguments[2]))
case "by-offset": let z = TimeZone(identifier: CommandLine.arguments[2])!; show(TimeZone(secondsFromGMT: z.secondsFromGMT(for: t)))
case "by-style": let z = TimeZone(identifier: CommandLine.arguments[2])!; var s = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: "en_GB")); s.timeZone = z; print(t.formatted(s), z.identifier)
default: print("unknown")
}
