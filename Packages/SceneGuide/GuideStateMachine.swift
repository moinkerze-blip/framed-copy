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

    /// Beim Auslösen zählt nur ein aktuell verfolgtes Motiv.
    public var captureLookID: String? {
        switch self {
        case .guiding(let target), .ready(let target): target.recommendedLookID
        case .idle, .scanning, .lost, .failed, .capturing: nil
        }
    }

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
    case manualTarget(NormRect, desiredZoom: Double)
    case cancelTapped
    case analysisFinished(generation: Int, SceneSuggestion)
    case analysisFailed(generation: Int)
    case tracking(TrackingSample)
    case motion(rollDegrees: Double)
    case zoomChanged(Double)
    case lossTimeoutElapsed(token: Int)
    /// Die Frist für den zweiten Scan-Hinweis ist abgelaufen (plant `GuideController`).
    case scanHintElapsed(generation: Int)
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
    /// Zoom einstellen. `animated: true` fährt weich an (DESIGN.md Auto-Zoom, ~1,0 s, easeInOut).
    /// `animated: false` mit dem aktuellen Wert hält eine laufende Zoomfahrt an.
    case setZoom(Double, animated: Bool)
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
    /// Zielzoom der laufenden Auto-Zoom-Fahrt; `nil`, wenn keine läuft.
    private var autoZoomTarget: Double?
    /// Zoom vor dem ersten Scan; × kehrt dorthin zurück (PRD F11).
    private var manualZoom: Double?
    /// Generation des Scans, für den „Halte still …“ schon gilt.
    private(set) var scanHoldGeneration: Int?

    public init(configuration: GuideConfiguration = GuideConfiguration(), zoom: Double = 1) {
        self.configuration = configuration
        self.zoom = zoom.isFinite && zoom > 0 ? zoom : 1
    }

    @discardableResult
    public mutating func send(_ event: GuideEvent) -> [GuideEffect] {
        switch event {
        case .manualTarget(let rect, let desiredZoom):
            guard case .idle = phase, desiredZoom.isFinite, desiredZoom > 0,
                  rect.width > 0, rect.height > 0, rect.minX >= 0, rect.minY >= 0,
                  rect.maxX <= 1, rect.maxY <= 1 else { return [] }
            lastGeneration += 1
            manualZoom = zoom
            phase = .guiding(SceneTarget(
                generation: lastGeneration, subject: SubjectNamer.manualTarget, rect: rect,
                desiredZoom: desiredZoom, lightHintKey: "guide.light.neutral", recommendedLookID: nil
            ))
            var effects: [GuideEffect] = [.startTracking(generation: lastGeneration, rect: rect)]
            effects += evaluateReadiness()
            return effects

        case .scanTapped:
            return startScan()

        case .cancelTapped:
            switch phase {
            case .scanning, .guiding, .ready, .lost, .failed:
                let wasTracking = isTracking
                phase = .idle
                var effects: [GuideEffect] = wasTracking ? [.stopTracking] : []
                if let manual = manualZoom, abs(zoom / manual - 1) > 0.01 {
                    autoZoomTarget = nil
                    effects.append(.setZoom(manual, animated: true))
                } else {
                    effects += stopAutoZoom()
                }
                manualZoom = nil
                return effects
            case .idle, .capturing:
                return []
            }

        case .analysisFinished(let generation, let suggestion):
            guard case .scanning(let current) = phase, current == generation else { return [] }
            let rect = suggestion.rect.scaledAroundViewfinderCenter(by: zoom / suggestion.analysisZoom)
            guard suggestion.analysisZoom.isFinite, suggestion.analysisZoom > 0,
                suggestion.desiredZoom.isFinite, suggestion.desiredZoom > 0,
                rect.isValidTrackingRect
            else {
                // Die Kamera verfolgt den Vorschlag schon, bevor er hier ankommt.
                phase = .failed(generation: generation, reason: .analysisFailed)
                return [.stopTracking]
            }
            let target = SceneTarget(
                generation: generation,
                subject: suggestion.subject,
                rect: rect,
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
            let factor = newZoom / zoom
            guard factor.isFinite, factor > 0 else { return [] }
            switch phase {
            case .guiding(var target), .ready(var target), .lost(var target, _):
                target.rect = target.rect.scaledAroundViewfinderCenter(by: factor)
                guard target.rect.isValidTrackingRect else { return [] }
                phase = phase.replacingTarget(with: target)
            default:
                break
            }
            zoom = newZoom
            return evaluateReadiness()

        case .scanHintElapsed(let generation):
            guard case .scanning(let current) = phase, current == generation else { return [] }
            scanHoldGeneration = generation
            return []

        case .lossTimeoutElapsed(let token):
            guard case .lost(let target, let current) = phase, current == token else { return [] }
            phase = .failed(generation: target.generation, reason: .subjectLost)
            return [.stopTracking] + stopAutoZoom()

        case .shutterTapped:
            guard phase != .capturing else { return [] }
            let wasTracking = isTracking
            let hold = stopAutoZoom()
            phase = .capturing
            manualZoom = nil
            return (wasTracking ? [.stopTracking] : []) + hold + [.capturePhoto]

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
        if manualZoom == nil { manualZoom = zoom }
        let held = stopAutoZoom()
        lastGeneration += 1
        phase = .scanning(generation: lastGeneration)
        return (wasTracking ? [.stopTracking] : []) + held
            + [.startAnalysis(generation: lastGeneration)]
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
                ] + stopAutoZoom()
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

    /// Wechselt zwischen Führung und „bereit“ mit Hysterese, danach Auto-Zoom.
    private mutating func evaluateReadiness() -> [GuideEffect] {
        switch phase {
        case .guiding(let target):
            guard meetsEntryConditions(target) else { return evaluateAutoZoom() }
            phase = .ready(target)
            return [.hapticSuccess]
        case .ready(let target):
            if violatesExitConditions(target) { phase = .guiding(target) }
            return evaluateAutoZoom()
        default:
            return []
        }
    }

    // MARK: - Auto-Zoom (C2)

    /// Fährt den Zielzoom an, sobald der Rahmen zentriert ist, und hält an, wenn er die Mitte
    /// wieder verlässt. Ein- und Austritt nutzen dieselbe Hysterese wie „bereit“
    /// (< `readyCenterTolerance` / > `exitCenterTolerance`), damit der Zoom nicht ruckelt.
    private mutating func evaluateAutoZoom() -> [GuideEffect] {
        guard case .guiding(let target) = phase else { return [] }
        let offset = centerOffset(of: target)
        if autoZoomTarget == nil {
            guard offset < configuration.readyCenterTolerance,
                zoomDeviation(of: target) > configuration.readyZoomTolerance + 1e-9
            else { return [] }
            autoZoomTarget = target.desiredZoom
            return [.setZoom(target.desiredZoom, animated: true)]
        }
        return offset > configuration.exitCenterTolerance ? stopAutoZoom() : []
    }

    /// Beendet die Auto-Zoom-Fahrt. Ist das Ziel noch nicht erreicht, wird angehalten.
    private mutating func stopAutoZoom() -> [GuideEffect] {
        guard let target = autoZoomTarget else { return [] }
        autoZoomTarget = nil
        guard target > 0, abs(zoom / target - 1) > configuration.readyZoomTolerance + 1e-9 else {
            return []
        }
        return [.setZoom(zoom, animated: false)]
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
