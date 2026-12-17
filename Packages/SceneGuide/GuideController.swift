import CameraKit
import Foundation
import Observation

/// Verbindet den Zustandsautomaten mit Uhr und Umgebung.
///
/// - Fristen (`scheduleLossTimeout`) plant der Controller selbst über die `GuideClock`
///   und schickt `lossTimeoutElapsed` zurück, auch wenn keine Kamerabilder mehr kommen.
/// - Alle anderen Aufträge gehen an `onEffect` (Analyse starten, Tracking, Haptik, Auslösen).
/// - Die Kameraansicht beobachtet `viewState`.
@MainActor
@Observable
public final class GuideController {
    public private(set) var machine: GuideStateMachine

    @ObservationIgnored public var onEffect: ((GuideEffect) -> Void)?
    @ObservationIgnored private let clock: GuideClock
    @ObservationIgnored private var lossTimer: GuideTimer?

    public init(
        clock: GuideClock, configuration: GuideConfiguration = GuideConfiguration(),
        zoom: Double = 1
    ) {
        self.clock = clock
        self.machine = GuideStateMachine(configuration: configuration, zoom: zoom)
    }

    public var phase: GuidePhase { machine.phase }
    public var viewState: GuideViewState { machine.viewState }

    public func send(_ event: GuideEvent) {
        let effects = machine.send(event)
        for effect in effects {
            switch effect {
            case .scheduleLossTimeout(let token, let delay):
                lossTimer?.cancel()
                lossTimer = clock.schedule(after: delay) { [weak self] in
                    self?.send(.lossTimeoutElapsed(token: token))
                }
            default:
                onEffect?(effect)
            }
        }
    }
}
