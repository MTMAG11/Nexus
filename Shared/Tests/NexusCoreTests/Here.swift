import Foundation

/// Where this file is while the tests run. Tests built on one machine and run on another (Android) find the repository's files in the folder that NEXUS_REPO names.
func here(_ file: String) -> String {
    guard let repo = ProcessInfo.processInfo.environment["NEXUS_REPO"], let r = file.range(of: "/Shared/Tests/") else { return file }
    return repo + file[r.lowerBound...]
}
