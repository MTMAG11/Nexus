import SwiftUI
import NexusCore

/// How Nexus Desk and the extension are getting on, in one quiet line. Desk is useful on its own with Chrome closed: what it
/// last received stays here, and the line says plainly when that was and what happens next.
enum ConnectionState: Equatable {
    case none                  // nothing connected: Desk works from its own data and the calendar feed
    case needsLink             // the Chrome connection is installed but the extension has not set up sync
    case live(Date)            // heard from the extension just now
    case resting(Date)         // linked; Chrome is closed or the extension is idle
    case snapshot(Date)        // a read-only test copy, not a link

    var dot: Color {
        switch self {
        case .live: return Color(hex: "#3FB27F")
        case .resting: return Color(hex: "#C9A227")
        case .snapshot: return Color(hex: "#6C8EE8")
        default: return Color.secondary.opacity(0.5)
        }
    }
}

extension AppModel {
    static var snapshotMarker: URL { AppPaths.root.appendingPathComponent("snapshot-at.txt") }

    func noteSnapshot() { try? String(Date().timeIntervalSince1970).write(to: AppModel.snapshotMarker, atomically: true, encoding: .utf8) }

    var snapshotDate: Date? {
        guard isTestData, let s = try? String(contentsOf: AppModel.snapshotMarker, encoding: .utf8), let t = Double(s) else { return nil }
        return Date(timeIntervalSince1970: t)
    }

    var connection: ConnectionState {
        if let snap = snapshotDate { return .snapshot(snap) }
        if let link = data.syncLink {
            let last = link.lastExchange ?? link.linkedAt
            return now.timeIntervalSince(last) < 300 ? .live(last) : .resting(last)
        }
        return bridgeInstalled ? .needsLink : .none
    }

    /// The words under the status: what this means, and what happens next.
    var connectionDetail: String {
        switch connection {
        case .none: return "Not connected to Nexus Extension. Nexus Desk works from its own data and your calendar feed. Settings › Schoology sets up the connection."
        case .needsLink: return "The Chrome connection is installed. In the extension, open Settings › Nexus Desk and choose Set up sync."
        case .live(let d): return "Connected. Last heard from Nexus Extension \(d.formatted(.relative(presentation: .named)))."
        case .resting(let d): return "Last synced \(d.formatted(.relative(presentation: .named))). Everything shown is what Desk last received; it syncs again the next time Chrome is open with the extension."
        case .snapshot(let d): return "A read-only snapshot imported \(d.formatted(.relative(presentation: .named))). Nothing here is linked to your Chrome or extension."
        }
    }

    /// The footer's words: short, with the detail (and any timestamp) in the tooltip.
    var connectionShort: String {
        switch connection {
        case .none: return "Not connected"
        case .needsLink: return "Set up sync"
        case .live: return "Synced"
        case .resting: return "Idle"
        case .snapshot: return "Snapshot"
        }
    }

    var connectionLabel: String {
        switch connection {
        case .none: return "Not connected"
        case .needsLink: return "Set up sync"
        case .live: return "Synced"
        case .resting(let d): return "Synced \(d.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated)))"
        case .snapshot: return "Snapshot"
        }
    }
}

struct ConnectionRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.desk) private var desk
    var compact: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Circle().fill(model.connection.dot).frame(width: 7, height: 7)
                if !compact { Text(model.connectionLabel).font(desk.font(11.5)).foregroundStyle(desk.sidebarQuiet).lineLimit(1) }
            }
            .padding(.horizontal, 8).frame(height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(model.connectionDetail)
        .accessibilityLabel("Connection: \(model.connectionLabel)")
    }
}
