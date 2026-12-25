import Foundation

/// Tells iOS that the shared folder is being watched while the app is open. Without that iCloud Drive leaves what another device wrote where it is
/// for minutes, however often names and times are looked at. It ends when the app goes to the background, as iOS asks of anyone who watches a file.
final class FolderWatch: NSObject, NSFilePresenter, @unchecked Sendable {
    let folder: URL
    let presentedItemOperationQueue = OperationQueue()
    private let stirred: @Sendable () -> Void
    private let isOpen: Bool
    var presentedItemURL: URL? { folder }

    init(_ folder: URL, stirred: @escaping @Sendable () -> Void) {
        self.folder = folder; self.stirred = stirred; isOpen = folder.startAccessingSecurityScopedResource()
        presentedItemOperationQueue.maxConcurrentOperationCount = 1
        super.init(); NSFileCoordinator.addFilePresenter(self)
    }
    func end() { NSFileCoordinator.removeFilePresenter(self); if isOpen { folder.stopAccessingSecurityScopedResource() } }

    func presentedItemDidChange() { stirred() }
    func presentedSubitemDidAppear(at url: URL) { ask(url) }
    func presentedSubitemDidChange(at url: URL) { ask(url) }
    private func ask(_ url: URL) { try? FileManager.default.startDownloadingUbiquitousItem(at: url); stirred() }
}
