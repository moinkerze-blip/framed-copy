import Foundation

/// Registration is synchronous: the first frame cannot race subscriber setup.
/// The lock protects only the subscriber list; buffers remain immutable after publication.
final class FrameBroadcast: @unchecked Sendable {
    private let lock = NSLock()
    private var subscribers: [UUID: AsyncStream<CameraFrame>.Continuation] = [:]

    func stream() -> AsyncStream<CameraFrame> {
        let pair = AsyncStream.makeStream(of: CameraFrame.self, bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        lock.withLock { subscribers[id] = pair.continuation }
        pair.continuation.onTermination = { [weak self] _ in
            guard let self else { return }
            self.lock.withLock { self.subscribers[id] = nil }
        }
        return pair.stream
    }

    func yield(_ frame: CameraFrame) {
        let current = lock.withLock { Array(subscribers.values) }
        for subscriber in current { subscriber.yield(frame) }
    }

    func finish() {
        let current = lock.withLock {
            let current = Array(subscribers.values)
            subscribers.removeAll()
            return current
        }
        for subscriber in current { subscriber.finish() }
    }
}
