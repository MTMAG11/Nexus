import Foundation

/// Runs one exchange at a time for a product, so that stopping, switching accounts and editing during one are all safe. An exchange is over only
/// when it has really ended: `isBusy` stays true until then, also after it was told to stop.
@CoreActor public final class ExchangeRunner {
    public typealias Job = @CoreActor () async throws -> DeviceExchange.Report
    public private(set) var isBusy = false
    private var task: Task<Void, Never>?
    private var again = false
    private var pending: Task<Void, Never>?
    public init() {}
    /// Whether something is running or about to.
    public var isDue: Bool { task != nil || pending != nil }

    /// Does `job`, and once more if it was asked for again meanwhile, since that may be about something the first one had already passed.
    /// `done` hears how each ended, except one that was stopped.
    public func run(_ job: @escaping Job, done: @escaping @CoreActor (Result<DeviceExchange.Report, Error>) -> Void) async {
        pending?.cancel(); pending = nil           // this one says what that one would have said
        if let task { if !task.isCancelled { again = true }; return await task.value }
        isBusy = true
        let t = Task { @CoreActor in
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
    public func soon(_ seconds: Double = 3, _ start: @escaping @CoreActor () async -> Void) {
        if task != nil { again = true; return }
        guard pending == nil else { return }
        pending = Task { @CoreActor in try? await Task.sleep(for: .seconds(seconds)); guard !Task.isCancelled else { return }; pending = nil; await start() }
    }
    /// Ends whatever is running or about to, and returns when it has ended.
    public func stop() async {
        pending?.cancel(); pending = nil
        while let task { task.cancel(); await task.value }
    }
}

/// Notices, while an app is open, that another device has left something. A look at names and times is cheap, so it is done often; an exchange follows
/// only when something is different, or after a while anyway, since a place may not tell.
@CoreActor public final class ExchangeWatch {
    private var seen: String?, tried = Date.distantPast, looked = Date.distantPast, isLooking = false, quiet = 0
    public init() {}
    /// The place itself said that something moved: the next look need not wait its turn.
    public func stirred() { looked = .distantPast; quiet = 0 }
    /// Before an exchange begins, not after it: what arrives while it runs is then still news.
    public func begins(_ place: SyncTransport, mine: String) async { tried = Date(); quiet = 0; seen = await place.glance(except: mine) }
    public func hasNews(_ place: SyncTransport, mine: String, anywayAfter wait: Double, now: Date = Date(), between: Double = 10) async -> Bool {
        // A window left open all day asks a shared place less and less, down to a fifth, until something moves again.
        let wait = max(wait, place.pace * 15 * Double(quiet >= 10 ? 4 : 1)), between = max(between, place.pace * Double(min(5, 1 + quiet / 5)))
        if now.timeIntervalSince(tried) >= wait { return true }
        guard !isLooking, now.timeIntervalSince(looked) >= between else { return false }
        isLooking = true; defer { isLooking = false }; looked = now
        guard let g = await place.glance(except: mine) else { return false }
        if g == seen { quiet += 1 }; return g != seen
    }
}
