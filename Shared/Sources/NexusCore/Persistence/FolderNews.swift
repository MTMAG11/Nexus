#if canImport(Darwin)
import Foundation

/// Says that something in one of these folders changed, as soon as it does and without looking in between. It never says what: whoever hears it looks for
/// itself, and still looks now and then, since a folder on another disk may not tell. The folders are made when they are missing, and found again when
/// they are replaced.
@MainActor public final class FolderNews {
    private var sources: [URL: any DispatchSourceFileSystemObject] = [:]
    private var soon: Task<Void, Never>?
    private let heard: @MainActor () -> Void
    private let folders: [URL]
    /// Several files that arrive together are one piece of news.
    public init(_ folders: [URL], heard: @escaping @MainActor () -> Void) { self.folders = folders; self.heard = heard; folders.forEach(open) }
    deinit { for s in sources.values { s.cancel() }; soon?.cancel() }
    public var isWatchingAll: Bool { sources.count == folders.count }
    /// Watches again what could not be watched before. Cheap when nothing is missing.
    public func renew() { for f in folders where sources[f] == nil { open(f) } }

    private func open(_ folder: URL) {
        try? FilePermissions.createPrivateDirectory(folder)
        let d = Darwin.open(folder.path, O_EVTONLY)
        guard d >= 0 else { return }
        let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: d, eventMask: [.write, .delete, .rename, .revoke], queue: .main)
        s.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.stirred(folder) } }
        s.setCancelHandler { Darwin.close(d) }
        sources[folder] = s; s.resume()
    }
    private func stirred(_ folder: URL) {
        if let s = sources[folder], !s.data.isDisjoint(with: [.delete, .rename, .revoke]) { s.cancel(); sources[folder] = nil; open(folder) }
        guard soon == nil else { return }
        soon = Task { [weak self] in try? await Task.sleep(for: .milliseconds(60)); guard let self, !Task.isCancelled else { return }; self.soon = nil; self.heard() }
    }
}
#endif
