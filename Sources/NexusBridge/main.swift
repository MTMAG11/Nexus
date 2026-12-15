import Foundation
import NexusCore

// Chrome Native Messaging host. Chrome starts it for one request from the Nexus Desk extension.
// It never writes the database: approved imports are queued as files for the app to apply.
BridgeHost.run()
