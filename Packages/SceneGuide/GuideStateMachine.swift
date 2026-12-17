import CameraKit
import Foundation

/// Zustände der Bildführung (SCREENS.md S1).
public enum GuidePhase: Sendable, Equatable {
    case idle
    case scanning(generation: Int)
    case guiding(SceneTarget)
    case ready(SceneTarget)
    /// Motiv verloren. `timeoutToken` gehört zur laufenden Frist; ältere Fristen bleiben wirkungslos.
    case lost(SceneTarget, timeoutToken: Int)
    case failed(generation: Int, reason: GuideFailureReason)
    case capturing

    /// Generation des Scans, zu dem der Zustand gehört.
    public var generation: Int? {
        switch self {
        case .scanning(let generation), .failed(let generation, _): generation
        case .guiding(let target), .ready(let target), .lost(let target, _): target.generation
        case .idle, .capturing: nil
        }
    }
}

public enum GuideEvent: Sendable, Equatable {
    case scanTapped
    case cancelTapped
    case analysisFinished(generation: Int, SceneSuggestion)
    case analysisFailed(generation: Int)
    case tracking(TrackingSample)
    case motion(rollDegrees: Double)
    case zoomChanged(Double)
    case lossTimeoutElapsed(token: Int)
    case shutterTapped
    case captureFinished
}

/// Aufträge an die Umgebung (Kamera, Analyse, Tracking, Uhr, Haptik).
public enum GuideEffect: Sendable, Equatable {
    case startAnalysis(generation: Int)
    case startTracking(generation: Int, rect: NormRect)
    case stopTracking
    case scheduleLossTimeout(token: Int, after: TimeInterval)
    case hapticSuccess
    case capturePhoto
}

/// Der Zustandsautomat der Bildführung. Reine Logik ohne Uhr, Kamera oder UI:
/// Jeder Eingang geht durch `send(_:)` und liefert die nötigen Aufträge zurück.
public struct GuideStateMachine: Sendable, Equatable {
    public private(set) var phase: GuidePhase = .idle
    public private(set) var rollDegrees: Double = 0
    public private(set) var zoom: Double = 1
    public let configuration: GuideConfiguration

    private var lastGeneration = 0
    private var lastTimeoutToken = 0

    public init(configuration: GuideConfiguration = GuideConfiguration(), zoom: Double = 1) {
        self.configuration = configuration
        self.zoom = zoom
    }

    @discardableResult
    public mutating func send(_ event: GuideEvent) -> [GuideEffect] {
        switch event {
        case .scanTapped:
            return startScan()

        case .cancelTapped:
            switch phase {
            case .scanning, .guiding, .ready, .lost, .failed:
                let wasTracking = isTracking
                phase = .idle
                return wasTracking ? [.stopTracking] : []
            case .idle, .capturing:
                return []
            }

        case .analysisFinished(let generation, let suggestion):
            guard case .scanning(let current) = phase, current == generation else { return [] }
            let factor = zoom / suggestion.analysisZoom
            let target = SceneTarget(
                generation: generation,
                subject: suggestion.subject,
                rect: suggestion.rect.scaledAroundViewfinderCenter(by: factor),
                desiredZoom: suggestion.desiredZoom,
                lightHintKey: suggestion.lightHintKey,
                recommendedLookID: suggestion.recommendedLookID
            )
            phase = .guiding(target)
            var effects: [GuideEffect] = [.startTracking(generation: generation, rect: target.rect)]
            effects += evaluateReadiness()
            return effects

        case .analysisFailed(let generation):
            guard case .scanning(let current) = phase, current == generation else { return [] }
            phase = .failed(generation: generation, reason: .analysisFailed)
            return []

        case .tracking(let sample):
            return handleTracking(sample)

        case .motion(let roll):
            rollDegrees = roll
            return evaluateReadiness()

        case .zoomChanged(let newZoom):
            guard newZoom > 0 else { return [] }
            let factor = newZoom / zoom
            zoom = newZoom
            updateTarget { $0.rect = $0.rect.scaledAroundViewfinderCenter(by: factor) }
            return evaluateReadiness()

        case .lossTimeoutElapsed(let token):
            guard case .lost(let target, let current) = phase, current == token else { return [] }
            phase = .failed(generation: target.generation, reason: .subjectLost)
            return [.stopTracking]

        case .shutterTapped:
            guard phase != .capturing else { return [] }
            let wasTracking = isTracking
            phase = .capturing
            return (wasTracking ? [.stopTracking] : []) + [.capturePhoto]

        case .captureFinished:
            guard phase == .capturing else { return [] }
            phase = .idle
            return []
        }
    }

    // MARK: - Ablauf

    private var isTracking: Bool {
        switch phase {
        case .guiding, .ready, .lost: true
        default: false
        }
    }

    private mutating func startScan() -> [GuideEffect] {
        guard phase != .capturing else { return [] }
        let wasTracking = isTracking
        lastGeneration += 1
        phase = .scanning(generation: lastGeneration)
        return (wasTracking ? [.stopTracking] : []) + [.startAnalysis(generation: lastGeneration)]
    }

    private mutating func handleTracking(_ sample: TrackingSample) -> [GuideEffect] {
        guard sample.generation == phase.generation else { return [] }

        if sample.isLost(configuration) {
            switch phase {
            case .guiding(let target), .ready(let target):
                // „Bereit“ endet im selben Eingang, ohne Verzögerung.
                lastTimeoutToken += 1
                phase = .lost(target, timeoutToken: lastTimeoutToken)
                return [
                    .scheduleLossTimeout(token: lastTimeoutToken, after: configuration.lossTimeout)
                ]
            default:
                return []
            }
        }

        guard let rect = sample.rect else { return [] }
        switch phase {
        case .guiding(var target), .ready(var target):
            target.rect = rect
            phase = phase.replacingTarget(with: target)
            return evaluateReadiness()
        case .lost(var target, _):
            // Rückkehr: die laufende Frist verliert ihre Wirkung, weil ihr Token nicht mehr passt.
            target.rect = rect
            phase = .guiding(target)
            return evaluateReadiness()
        default:
            return []
        }
    }

    private mutating func updateTarget(_ change: (inout SceneTarget) -> Void) {
        switch phase {
        case .guiding(var target):
            change(&target)
            phase = .guiding(target)
        case .ready(var target):
            change(&target)
            phase = .ready(target)
        case .lost(var target, let token):
            change(&target)
            phase = .lost(target, timeoutToken: token)
        default:
            break
        }
    }

    /// Wechselt zwischen Führung und „bereit“ mit Hysterese.
    private mutating func evaluateReadiness() -> [GuideEffect] {
        switch phase {
        case .guiding(let target):
            guard meetsEntryConditions(target) else { return [] }
            phase = .ready(target)
            return [.hapticSuccess]
        case .ready(let target):
            if violatesExitConditions(target) { phase = .guiding(target) }
            return []
        default:
            return []
        }
    }

    public func centerOffset(of target: SceneTarget) -> Double {
        target.rect.center.distance(to: .center)
    }

    public func zoomDeviation(of target: SceneTarget) -> Double {
        guard target.desiredZoom > 0 else { return 0 }
        return abs(zoom / target.desiredZoom - 1)
    }

    private func meetsEntryConditions(_ target: SceneTarget) -> Bool {
        centerOffset(of: target) < configuration.readyCenterTolerance
            && abs(rollDegrees) <= configuration.readyRollTolerance
            && zoomDeviation(of: target) <= configuration.readyZoomTolerance + 1e-9
    }

    private func violatesExitConditions(_ target: SceneTarget) -> Bool {
        centerOffset(of: target) > configuration.exitCenterTolerance
            || abs(rollDegrees) > configuration.exitRollTolerance
            || zoomDeviation(of: target) > configuration.exitZoomTolerance + 1e-9
    }
}

extension GuidePhase {
    fileprivate func replacingTarget(with target: SceneTarget) -> GuidePhase {
        switch self {
        case .guiding: .guiding(target)
        case .ready: .ready(target)
        case .lost(_, let token): .lost(target, timeoutToken: token)
        default: self
        }
    }
}
