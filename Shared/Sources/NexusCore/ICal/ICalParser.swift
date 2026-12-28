import Foundation
#if canImport(JavaScriptCore)
import JavaScriptCore
#endif

public struct FeedItem: Equatable, Sendable {
    public var uid: String
    /// Distinguishes instances of a recurring event.
    public var instance: String?
    public var title: String
    public var details: String
    public var location: String
    public var url: String?
    public var start: Date
    public var end: Date
    public var allDay: Bool
    public var cancelled: Bool
    /// Set for a timed entry with no time zone of its own: "yyyy-MM-ddTHH:mm" as written.
    public var wall: String? = nil
    public var key: String { instance.map { "\(uid)#\($0)" } ?? uid }
}

public struct ParsedFeed {
    public var items: [FeedItem]
    /// Entries that could not be read.
    public var skipped: Int
}

/// iCalendar parsing and recurrence expansion by Mozilla's ical.js, run in JavaScriptCore.
public enum ICalParser {
    private struct RawTime: Decodable {
        var y, mo, d, h, mi, s: Int
        var date: Bool
        var tzid: String?
        var utc: Bool
        var unix: Double
    }
    private struct RawItem: Decodable {
        var uid: String, instance: String?, title: String, details: String, location: String
        var url: String?, start: RawTime, end: RawTime, cancelled: Bool
    }
    private struct RawFeed: Decodable { var items: [RawItem]; var skipped: Int }

    private static let shim = #"""
    function nexusParse(text, fromUnix, toUnix) {
      var root = new ICAL.Component(ICAL.parse(text));
      if (root.name !== 'vcalendar') throw new Error('Not an iCalendar feed');
      root.getAllSubcomponents('vtimezone').forEach(function (z) { ICAL.TimezoneService.register(z); });
      var masters = {}, order = [], exceptions = [], items = [], skipped = 0;
      // A repeated identical entry loses nothing; two different ones under one id might.
      function same(a, b) {
        return ['summary', 'dtstart', 'dtend', 'description', 'rrule'].every(function (name) {
          return String(a.getFirstPropertyValue(name)) === String(b.getFirstPropertyValue(name));
        });
      }
      root.getAllSubcomponents('vevent').forEach(function (c) {
        try {
          var uid = c.getFirstPropertyValue('uid');
          if (!uid || !c.getFirstPropertyValue('dtstart')) { skipped++; return; }
          if (c.getFirstProperty('recurrence-id')) exceptions.push(c);
          else if (!masters[uid]) { masters[uid] = c; order.push(uid); }
          else if (same(masters[uid], c) === false) skipped++;
        } catch (e) { skipped++; }
      });
      function time(t, prop) {
        return { y: t.year, mo: t.month, d: t.day, h: t.hour, mi: t.minute, s: t.second, date: !!t.isDate,
          tzid: (prop && prop.getParameter('tzid')) || null,
          utc: !!(t.zone && t.zone.tzid === 'UTC'), unix: t.toUnixTime() };
      }
      function emit(ev, instance, start, end) {
        // A date that can't be read, or a runaway series, makes the feed incomplete.
        if (items.length >= 20000 || !isFinite(start.toUnixTime()) || !start.year || !start.month || !start.day) { skipped++; return; }
        if (end && !isFinite(end.toUnixTime())) end = null;
        var c = ev.component, p = c.getFirstProperty('dtstart'), url = c.getFirstPropertyValue('url');
        items.push({ uid: String(c.getFirstPropertyValue('uid')), instance: instance,
          title: ev.summary || '', details: ev.description || '', location: ev.location || '',
          url: url ? String(url) : null, start: time(start, p), end: time(end || start, p),
          cancelled: String(c.getFirstPropertyValue('status') || '').toUpperCase() === 'CANCELLED' });
      }
      order.forEach(function (uid) {
        try {
          var own = exceptions.filter(function (x) { return x.getFirstPropertyValue('uid') === uid; });
          var ev = new ICAL.Event(masters[uid], { exceptions: own, strictExceptions: true });
          if (!ev.isRecurring()) { emit(ev, null, ev.startDate, ev.endDate); return; }
          var it = ev.iterator(), next, n = 0;
          while ((next = it.next())) {
            if (next.toUnixTime() > toUnix) break;
            if (++n > 5000) { skipped++; break; }
            var o = ev.getOccurrenceDetails(next);
            if (o.endDate.toUnixTime() < fromUnix) continue;
            emit(o.item, o.recurrenceId.toString(), o.startDate, o.endDate);
          }
        } catch (e) { skipped++; }
      });
      exceptions.forEach(function (c) {
        var uid = c.getFirstPropertyValue('uid');
        if (masters[uid]) return;
        try {
          var ev = new ICAL.Event(c);
          emit(ev, String(c.getFirstPropertyValue('recurrence-id')), ev.startDate, ev.endDate);
        } catch (e) { skipped++; }
      });
      return JSON.stringify({ items: items, skipped: skipped });
    }
    """#

    private static var library: String? {
        #if canImport(Darwin)
        Bundle.module.url(forResource: "ical.min", withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        #else
        String(decoding: PackageResources.ical_min_js, as: UTF8.self)       // inside the program: there is no bundle to look in
        #endif
    }

    public static func parse(_ text: String, now: Date = Date(), localZone: TimeZone = .current) throws -> ParsedFeed {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.uppercased().hasPrefix("BEGIN:VCALENDAR") else {
            throw StoreError("The address did not return a calendar feed. Check that you copied the iCal link.")
        }
        guard trimmed.uppercased().hasSuffix("END:VCALENDAR") else {
            throw StoreError("The calendar feed was cut off before the end. Nothing was changed.")
        }
        guard let context = JSContext(), let library else {
            throw StoreError("The calendar parser could not be loaded.")
        }
        context.evaluateScript(library)
        context.evaluateScript(shim)
        let year: TimeInterval = 366 * 86400
        let result = context.objectForKeyedSubscript("nexusParse")?
            .call(withArguments: [trimmed, now.timeIntervalSince1970 - year, now.timeIntervalSince1970 + year])
        if context.exception != nil || result?.isString != true {
            // The exception text can echo feed contents, so it is not surfaced or logged.
            throw StoreError("The calendar feed could not be parsed. Nothing was changed.")
        }
        let raw = try JSONDecoder().decode(RawFeed.self, from: Data(result!.toString().utf8))

        func date(_ t: RawTime) -> Date {
            if t.utc { return Date(timeIntervalSince1970: t.unix) }
            let zone: TimeZone
            if t.date { zone = localZone }
            else if let id = t.tzid {
                if let named = TimeZone(identifier: id) { zone = named }
                else { return Date(timeIntervalSince1970: t.unix) }   // custom VTIMEZONE handled by ical.js
            } else { zone = localZone }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            return calendar.date(from: DateComponents(year: t.y, month: t.mo, day: t.d, hour: t.h, minute: t.mi, second: t.s))
                ?? Date(timeIntervalSince1970: t.unix)
        }

        let items = raw.items.map { r in
            let start = date(r.start)
            return FeedItem(uid: r.uid, instance: r.instance, title: r.title.nonEmpty ?? "Untitled", details: r.details,
                            location: r.location, url: TextNormalize.webURL(r.url), start: start,
                            end: max(date(r.end), start), allDay: r.start.date, cancelled: r.cancelled,
                            wall: r.start.date || r.start.utc || r.start.tzid != nil ? nil
                                : String(format: "%04d-%02d-%02dT%02d:%02d", r.start.y, r.start.mo, r.start.d, r.start.h, r.start.mi))
        }
        return ParsedFeed(items: items, skipped: raw.skipped)
    }
}
