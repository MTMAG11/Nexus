import Foundation
import Observation
#if canImport(CoreImage)
import CoreImage.CIFilterBuiltins
#endif

/// What an app keeps while a new device joins: the codes it has shown (in memory only, so closing the app ends them) and the question it is waiting to
/// have answered. Both products use this one; `Joining` has the rules.
@CoreActor @Observable public final class Introductions {
    public private(set) var offers: [JoinOffer] = []
    public private(set) var request: JoinRequest?
    @ObservationIgnored private var task: Task<Void, Never>?
    public init() {}

    public enum News: Equatable, Sendable {
        case nothing
        /// These devices were given the key just now.
        case gave([Device])
        /// The key, and who it came from.
        case key(PairingKey, from: Device)
        /// Another device used the code first.
        case taken
        /// Nobody answered in time.
        case over
    }
    public static let takenText = "Another device used that code first. If that wasn’t yours, choose Remove Other Devices where the code was shown. Then use a new code."
    public static let overText = "The other device did not answer. Open Nexus there, show a new code and try again."

    public func show(_ c: SetupCode, now: Date = Date()) { offers.append(JoinOffer(c, now: now)) }
    public func ask(_ r: JoinRequest?) { request = r }
    /// The device that came with this code, once it has the key.
    public func joined(_ c: SetupCode) -> Device? { offers.first { $0.code.id == c.id }?.joined }
    /// There is somebody to answer or to hear from.
    public func isExpecting(_ now: Date = Date()) -> Bool { request != nil || offers.contains { $0.joined == nil && $0.isOpen(now) } }
    /// Devices that have the key and whose own file has not been read yet.
    public func unseen(_ seen: [Device], now: Date = Date()) -> Bool { offers.contains { o in o.isOpen(now) && o.joined.map { j in !seen.contains { $0.replica == j.replica } } == true } }
    /// Forgets every code and every question.
    public func clear() { task?.cancel(); task = nil; offers = []; request = nil }

    /// One look at the folder.
    public func round(with key: PairingKey?, as me: Device, via t: SyncTransport, now: Date = Date()) async throws -> News {
        if let r = request {
            if r.isOver(now) { request = nil; return .over }
            let reply = try await Joining.look(r, via: t)
            guard request == r else { if case .key(let k, let d) = reply { return .key(k, from: d) }; return .nothing }
            switch reply {
            case .key(let k, let d): request = nil; return .key(k, from: d)
            case .taken: request = nil; return .taken
            case .waiting: break
            }
        }
        guard let key, offers.contains(where: { $0.joined == nil }) else { return .nothing }
        // Worked on beside the list, which may get another code meanwhile, and written back also when the folder fails halfway: who asked first is not forgotten.
        var mine = offers
        defer { offers = offers.compactMap { o in mine.first { $0.code.id == o.code.id } ?? (o.isOpen(now) ? o : nil) } }
        let new = try await Joining.answer(&mine, with: key, as: me, via: t, now: now)
        return new.isEmpty ? .nothing : .gave(new)
    }
    /// Does `round` every few seconds until it answers false. Asking twice does not make two.
    public func watch(every seconds: Double = 3, _ round: @escaping @CoreActor () async -> Bool) {
        guard task == nil else { return }
        task = Task { @CoreActor [weak self] in
            while !Task.isCancelled, await round() { try? await Task.sleep(for: .seconds(seconds)) }
            if !Task.isCancelled { self?.task = nil }
        }
    }
}

#if canImport(CoreImage)
public extension SetupCode {
    /// The square to scan.
    var square: CGImage? { Self.square(text) }
    static func square(_ text: String) -> CGImage? {
        let f = CIFilter.qrCodeGenerator(); f.message = Data(text.utf8); f.correctionLevel = "M"
        return f.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
    }
}
#endif
