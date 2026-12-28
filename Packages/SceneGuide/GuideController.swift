import CameraKit
import Foundation
import Observation

/// Verbindet den Zustandsautomaten mit Uhr und Umgebung.
///
/// - Fristen (`scheduleLossTimeout`) plant der Controller selbst über die `GuideClock`
///   und schickt `lossTimeoutElapsed` zurück, auch wenn keine Kamerabilder mehr kommen.
/// - Beim Start einer Analyse plant er außerdem den zweiten Scan-Hinweis
///   (`scanHintElapsed` nach `scanHoldHintDelay`).
/// - Alle anderen Aufträge gehen an `onEffect` (Analyse starten, Tracking, Haptik, Auslösen).
/// - Die Kameraansicht beobachtet `viewState`.
@MainActor
@Observable
public final class GuideController {
    public private(set) var machine: GuideStateMachine

    @ObservationIgnored public var onEffect: ((GuideEffect) -> Void)?
    @ObservationIgnored private let clock: GuideClock
    @ObservationIgnored private var lossTimer: GuideTimer?
    @ObservationIgnored private var scanHintTimer: GuideTimer?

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
            case .startAnalysis(let generation):
                scanHintTimer?.cancel()
                scanHintTimer = clock.schedule(after: machine.configuration.scanHoldHintDelay) {
                    [weak self] in
                    self?.send(.scanHintElapsed(generation: generation))
                }
                onEffect?(effect)
            default:
                onEffect?(effect)
            }
        }
        let isLost = if case .lost = machine.phase { true } else { false }
        if !isLost, let timer = lossTimer {
            lossTimer = nil
            timer.cancel()
        }
        let isScanning = if case .scanning = machine.phase { true } else { false }
        if !isScanning {
            scanHintTimer?.cancel()
            scanHintTimer = nil
        }
    }
}
