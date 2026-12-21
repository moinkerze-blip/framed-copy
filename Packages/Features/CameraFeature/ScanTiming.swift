import Foundation
#if canImport(OSLog)
import OSLog
#endif

struct ScanTiming: Sendable {
    enum Stage: String, Sendable {
        case waitingForFrame, analyzing, startingTracker, delivered, failed
    }

    // Owned by the main actor for the lifetime of the app process.
    struct Sequence: Sendable {
        private var isFirst = true

        mutating func begin(at start: ContinuousClock.Instant) -> ScanTiming {
            defer { isFirst = false }
            return ScanTiming(first: isFirst, start: start)
        }
    }

    let first: Bool
    private let start: ContinuousClock.Instant
    private var previous: ContinuousClock.Instant

    init(first: Bool, start: ContinuousClock.Instant) {
        self.first = first
        self.start = start
        previous = start
    }

    // Step measures the phase that ended when we entered the named stage.
    @discardableResult
    mutating func record(_ stage: Stage, at now: ContinuousClock.Instant) -> (total: Duration, step: Duration) {
        let total = start.duration(to: now)
        let step = previous.duration(to: now)
        previous = now
        #if DEBUG && canImport(OSLog)
        let logger = Logger(subsystem: "CameraFeature", category: "VisionScan")
        let isFirst = first
        logger.debug("first=\(isFirst, privacy: .public) stage=\(stage.rawValue, privacy: .public) total=\(total.description, privacy: .public) step=\(step.description, privacy: .public)")
        #endif
        return (total, step)
    }
}
