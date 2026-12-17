import Foundation

/// Ein geplanter Auftrag, der abgebrochen werden kann.
@MainActor
public protocol GuideTimer: AnyObject {
    func cancel()
}

/// Uhr der Führung. Austauschbar, damit Fristen ohne Kamerabilder und ohne Warten testbar sind.
@MainActor
public protocol GuideClock: AnyObject {
    /// Sekunden auf einer monotonen Uhr.
    var now: TimeInterval { get }
    func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void)
        -> GuideTimer
}

/// Echte Uhr für die App.
@MainActor
public final class SystemGuideClock: GuideClock {
    private let start = ContinuousClock.now

    public init() {}

    public var now: TimeInterval {
        let elapsed = ContinuousClock.now - start
        return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
    }

    public func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void)
        -> GuideTimer
    {
        let task = Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            action()
        }
        return TaskTimer(task: task)
    }

    private final class TaskTimer: GuideTimer {
        let task: Task<Void, Never>
        init(task: Task<Void, Never>) { self.task = task }
        func cancel() { task.cancel() }
    }
}

/// Testuhr: Zeit läuft nur mit `advance(by:)` / `advance(to:)`. Fällige Aufträge laufen
/// sofort und in zeitlicher Reihenfolge.
@MainActor
public final class ManualGuideClock: GuideClock {
    public private(set) var now: TimeInterval

    private var pending: [ScheduledAction] = []
    private var nextID = 0

    public init(now: TimeInterval = 0) {
        self.now = now
    }

    public var pendingCount: Int { pending.count }

    public func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void)
        -> GuideTimer
    {
        nextID += 1
        let scheduled = ScheduledAction(
            id: nextID, dueTime: now + delay, action: action, clock: self)
        pending.append(scheduled)
        return scheduled
    }

    public func advance(by seconds: TimeInterval) {
        advance(to: now + seconds)
    }

    public func advance(to time: TimeInterval) {
        while let next = pending.filter({ $0.dueTime <= time + 1e-9 }).min(by: {
            ($0.dueTime, $0.id) < ($1.dueTime, $1.id)
        }) {
            pending.removeAll { $0 === next }
            now = max(now, next.dueTime)
            next.action()
        }
        now = max(now, time)
    }

    fileprivate func remove(_ action: ScheduledAction) {
        pending.removeAll { $0 === action }
    }

    fileprivate final class ScheduledAction: GuideTimer {
        let id: Int
        let dueTime: TimeInterval
        let action: @MainActor () -> Void
        weak var clock: ManualGuideClock?

        init(
            id: Int, dueTime: TimeInterval, action: @escaping @MainActor () -> Void,
            clock: ManualGuideClock
        ) {
            self.id = id
            self.dueTime = dueTime
            self.action = action
            self.clock = clock
        }

        func cancel() { clock?.remove(self) }
    }
}
