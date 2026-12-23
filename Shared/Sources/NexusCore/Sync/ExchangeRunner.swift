import Foundation

/// Runs one exchange at a time for a product, so that stopping, switching accounts and editing during one are all safe. An exchange is over only
/// when it has really ended: `isBusy` stays true until then, also after it was told to stop.
@MainActor public final class ExchangeRunner {
    public typealias Job = @MainActor () async throws -> DeviceExchange.Report
    public private(set) var isBusy = false
    private var task: Task<Void, Never>?
    private var again = false
    private var pending: Task<Void, Never>?
    public init() {}

    /// Does `job`, and once more if it was asked for again meanwhile, since that may be about something the first one had already passed.
    /// `done` hears how each ended, except one that was stopped.
    public func run(_ job: @escaping Job, done: @escaping @MainActor (Result<DeviceExchange.Report, Error>) -> Void) async {
        if let task { if !task.isCancelled { again = true }; return await task.value }
        isBusy = true
        let t = Task { @MainActor in
            repeat {
                again = false
                do { let r = try await job(); if Task.isCancelled { break }; done(.success(r)) }
                catch { if Task.isCancelled || error is CancellationError { break }; done(.failure(error)); break }
            } while again && !Task.isCancelled
            again = false; task = nil; isBusy = false
        }
        task = t
        await t.value
    }
    /// A moment from now, once, however many times it is asked for.
    public func soon(_ seconds: Double = 3, _ start: @escaping @MainActor () async -> Void) {
        if task != nil { again = true; return }
        guard pending == nil else { return }
        pending = Task { @MainActor in try? await Task.sleep(for: .seconds(seconds)); guard !Task.isCancelled else { return }; pending = nil; await start() }
    }
    /// Ends whatever is running or about to, and returns when it has ended.
    public func stop() async {
        pending?.cancel(); pending = nil
        while let task { task.cancel(); await task.value }
    }
}
