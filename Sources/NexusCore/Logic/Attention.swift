import Foundation

/// Problems that could make you miss something, shown on the dashboard.
public enum Attention {
    public struct Warnings: Equatable {
        /// Set when the connected feed is failing or hasn't updated for a day.
        public var feed: String?
        public var needsReview = 0
        /// Deadlines whose time of day is waiting for the school's time zone to be set.
        public var needsTimeZone = 0
    }

    public static func warnings(_ data: AppData, feedConnected: Bool, now: Date = Date()) -> Warnings {
        var result = Warnings()
        result.needsReview = data.assignments.filter { $0.deletedAt == nil && !$0.isCompleted && !$0.conflicts.isEmpty }.count
        if SchoolTime.zone(data.preferences) == nil {
            result.needsTimeZone = data.assignments.filter {
                $0.deletedAt == nil && $0.isOpen && $0.sources.values.contains(where: SchoolTime.isAwaitingZone)
            }.count
        }
        guard feedConnected, let latest = data.syncRuns.last(where: { $0.source == .ical }) else { return result }
        let success = SyncHistory.lastSuccess(.ical, in: data)
        let interval = Double(data.preferences.icalRefreshMinutes * 60)
        // Daily refreshing needs more slack than a day before it counts as stale.
        let stale = success.map { now.timeIntervalSince($0) > max(86400, interval * 2) } ?? true
        if latest.status == .failed {
            result.feed = latest.message.isEmpty ? "The Schoology feed could not be refreshed." : latest.message
        } else if latest.status == .partial {
            result.feed = "The last Schoology sync was incomplete. \(latest.message)"
        } else if stale {
            result.feed = "The Schoology feed hasn't updated in over a day."
        }
        return result
    }
}
