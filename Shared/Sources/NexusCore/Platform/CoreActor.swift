import Foundation
import Dispatch

#if canImport(Darwin)
/// Where an account's store is used and exchanged: on Apple's systems the main actor, as it always was.
public typealias CoreActor = MainActor
#else
/// The same on Windows, Android and Linux. There the core lives in a library inside somebody else's program, whose main thread never runs Swift's main queue:
/// anything waiting for the main actor would wait for ever. So the core brings a queue of its own.
@globalActor public actor CoreActor {
    public static let shared = CoreActor()
    private final class Line: SerialExecutor, @unchecked Sendable {
        let queue = DispatchQueue(label: "nexus.core", qos: .userInitiated), key = DispatchSpecificKey<Bool>()
        init() { queue.setSpecific(key: key, value: true) }
        func enqueue(_ job: consuming ExecutorJob) { let j = UnownedJob(job); queue.async { j.runSynchronously(on: self.asUnownedSerialExecutor()) } }
        func asUnownedSerialExecutor() -> UnownedSerialExecutor { UnownedSerialExecutor(ordinary: self) }
        func checkIsolated() { precondition(DispatchQueue.getSpecific(key: key) == true, "Not on the core's queue.") }
    }
    private let line = Line()
    public nonisolated var unownedExecutor: UnownedSerialExecutor { line.asUnownedSerialExecutor() }
}
#endif
